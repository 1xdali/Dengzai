import CoreAudio
import Foundation

private final class FakeAudioOutputBackend: AudioOutputBackend, @unchecked Sendable {
    var rawDevices: [RawAudioOutputDevice]
    var defaultID: AudioDeviceID?
    var nextAggregateID: AudioDeviceID = 900
    var createdAggregates: [(uid: String, subDeviceUIDs: [String], masterUID: String, driftCorrectedUIDs: Set<String>)] = []
    var destroyedAggregateIDs: [AudioDeviceID] = []
    var volumeHistory: [(deviceID: AudioDeviceID, volume: Float)] = []
    var muteHistory: [(deviceID: AudioDeviceID, muted: Bool)] = []
    var failCreateAggregate = false
    private var changeHandler: (@Sendable () -> Void)?

    init(devices: [RawAudioOutputDevice], defaultID: AudioDeviceID?) {
        self.rawDevices = devices
        self.defaultID = defaultID
    }

    func listOutputDevices() -> [RawAudioOutputDevice] { rawDevices }
    func defaultOutputDeviceID() -> AudioDeviceID? { defaultID }

    func setDefaultOutputDevice(_ deviceID: AudioDeviceID) -> Bool {
        guard rawDevices.contains(where: { $0.deviceID == deviceID }) else { return false }
        defaultID = deviceID
        return true
    }

    func setVolume(_ volume: Float, for deviceID: AudioDeviceID) -> Bool {
        guard let idx = rawDevices.firstIndex(where: { $0.deviceID == deviceID }),
              rawDevices[idx].canControlVolume else { return false }
        let d = rawDevices[idx]
        rawDevices[idx] = RawAudioOutputDevice(
            uid: d.uid, deviceID: d.deviceID, name: d.name, transport: d.transport,
            isAggregate: d.isAggregate, subDeviceUIDs: d.subDeviceUIDs,
            volume: volume, isMuted: d.isMuted,
            canControlVolume: d.canControlVolume, canHardwareMute: d.canHardwareMute
        )
        volumeHistory.append((deviceID, volume))
        return true
    }

    func setMute(_ muted: Bool, for deviceID: AudioDeviceID) -> Bool {
        guard let idx = rawDevices.firstIndex(where: { $0.deviceID == deviceID }),
              rawDevices[idx].canHardwareMute else { return false }
        let d = rawDevices[idx]
        rawDevices[idx] = RawAudioOutputDevice(
            uid: d.uid, deviceID: d.deviceID, name: d.name, transport: d.transport,
            isAggregate: d.isAggregate, subDeviceUIDs: d.subDeviceUIDs,
            volume: d.volume, isMuted: muted,
            canControlVolume: d.canControlVolume, canHardwareMute: d.canHardwareMute
        )
        muteHistory.append((deviceID, muted))
        return true
    }

    func createMultiOutputDevice(
        uid: String,
        name: String,
        subDeviceUIDs: [String],
        masterUID: String,
        driftCorrectedUIDs: Set<String>
    ) -> AudioDeviceID? {
        if failCreateAggregate { return nil }
        guard !rawDevices.contains(where: { $0.uid == uid }) else { return nil }
        let newID = nextAggregateID
        nextAggregateID += 1
        createdAggregates.append((uid, subDeviceUIDs, masterUID, driftCorrectedUIDs))
        rawDevices.append(RawAudioOutputDevice(
            uid: uid, deviceID: newID, name: name, transport: .aggregate,
            isAggregate: true, subDeviceUIDs: subDeviceUIDs,
            volume: 1.0, isMuted: false, canControlVolume: false, canHardwareMute: false
        ))
        return newID
    }

    func destroyAggregateDevice(_ deviceID: AudioDeviceID) -> Bool {
        guard let idx = rawDevices.firstIndex(where: { $0.deviceID == deviceID && $0.isAggregate }) else { return false }
        rawDevices.remove(at: idx)
        destroyedAggregateIDs.append(deviceID)
        return true
    }

    func startMonitoring(onChange: @escaping @Sendable () -> Void) { changeHandler = onChange }
    func stopMonitoring() { changeHandler = nil }
}

@MainActor
func testCompanionAudioOutputMultiDeviceAndPerDeviceVolume() throws {
    let builtIn = RawAudioOutputDevice(
        uid: "builtin-speaker", deviceID: 10, name: "MacBook Pro 扬声器", transport: .builtIn,
        isAggregate: false, subDeviceUIDs: [], volume: 0.6, isMuted: false,
        canControlVolume: true, canHardwareMute: true
    )
    let btSpeaker = RawAudioOutputDevice(
        uid: "bt-homepod", deviceID: 20, name: "Marshall Stanmore", transport: .bluetooth,
        isAggregate: false, subDeviceUIDs: [], volume: 0.8, isMuted: false,
        canControlVolume: true, canHardwareMute: false // tests software-mute fallback
    )
    let usbDAC = RawAudioOutputDevice(
        uid: "usb-dac", deviceID: 30, name: "USB Studio DAC", transport: .usb,
        isAggregate: false, subDeviceUIDs: [], volume: 0.5, isMuted: false,
        canControlVolume: true, canHardwareMute: true
    )
    let hdmiMonitor = RawAudioOutputDevice(
        uid: "hdmi-display", deviceID: 40, name: "Studio Display HDMI", transport: .hdmi,
        isAggregate: false, subDeviceUIDs: [], volume: 1.0, isMuted: false,
        canControlVolume: false, canHardwareMute: false
    )

    let backend = FakeAudioOutputBackend(devices: [btSpeaker, builtIn, usbDAC, hdmiMonitor], defaultID: builtIn.deviceID)
    let store = CompanionAudioOutputStore(
        backend: backend,
        autoStart: false,
        runSynchronously: true,
        enableVolumeKeyInterceptor: false
    )
    store.refresh()

    // 1. Built-in sorted first, single output active
    XCTAssertEqual(store.devices.first?.id, builtIn.uid)
    XCTAssertEqual(store.activeDeviceUIDs, [builtIn.uid])
    XCTAssertFalse(store.isMultiOutputActive)

    // Cannot uncheck the last active device
    store.toggleDevice(builtIn.uid)
    XCTAssertEqual(store.activeDeviceUIDs, [builtIn.uid])

    // 2. Enable multi-output with Bluetooth speaker (Built-in is master clock, Bluetooth gets drift correction by default)
    store.toggleDevice(btSpeaker.uid)
    XCTAssertTrue(store.isMultiOutputActive)
    XCTAssertEqual(store.activeDeviceUIDs, [builtIn.uid, btSpeaker.uid])
    XCTAssertEqual(store.masterClockUID, builtIn.uid)
    XCTAssertFalse(store.isDriftCorrectionEnabled(for: builtIn.uid))
    XCTAssertTrue(store.isDriftCorrectionEnabled(for: btSpeaker.uid))
    XCTAssertEqual(backend.createdAggregates.count, 1)
    XCTAssertEqual(backend.createdAggregates[0].masterUID, builtIn.uid)
    XCTAssertEqual(backend.createdAggregates[0].driftCorrectedUIDs, [btSpeaker.uid])
    XCTAssertEqual(backend.defaultID, 900)
    // Managed aggregate itself is hidden from selectable devices
    XCTAssertFalse(store.devices.contains(where: { $0.id == CompanionAudioOutputStore.managedAggregateUID }))

    // Toggling drift correction off & back on rebuilds aggregate with updated drift set
    store.toggleDriftCorrection(for: btSpeaker.uid)
    XCTAssertFalse(store.isDriftCorrectionEnabled(for: btSpeaker.uid))
    XCTAssertEqual(backend.createdAggregates.last?.driftCorrectedUIDs, [])
    store.toggleDriftCorrection(for: btSpeaker.uid)
    XCTAssertTrue(store.isDriftCorrectionEnabled(for: btSpeaker.uid))
    XCTAssertEqual(backend.createdAggregates.last?.driftCorrectedUIDs, [btSpeaker.uid])

    // 3. Independent per-device volume control
    store.setVolume(0.35, for: builtIn.uid)
    store.setVolume(0.90, for: btSpeaker.uid)
    let builtInAfter = try XCTUnwrap(store.devices.first(where: { $0.id == builtIn.uid }))
    let btAfter = try XCTUnwrap(store.devices.first(where: { $0.id == btSpeaker.uid }))
    XCTAssertTrue(abs(builtInAfter.volume - 0.35) < 0.001)
    XCTAssertTrue(abs(btAfter.volume - 0.90) < 0.001)

    // 4. Hardware mute vs software-mute fallback
    store.toggleMute(for: builtIn.uid)
    XCTAssertEqual(store.devices.first(where: { $0.id == builtIn.uid })?.isMuted, true)
    // Raising volume on a muted device automatically unmutes it
    store.setVolume(0.40, for: builtIn.uid)
    XCTAssertEqual(store.devices.first(where: { $0.id == builtIn.uid })?.isMuted, false)

    // Software mute on btSpeaker (canHardwareMute == false) saves volume and restores it
    store.toggleMute(for: btSpeaker.uid)
    XCTAssertEqual(store.devices.first(where: { $0.id == btSpeaker.uid })?.isMuted, true)
    XCTAssertEqual(store.devices.first(where: { $0.id == btSpeaker.uid })?.volume, 0)
    store.toggleMute(for: btSpeaker.uid)
    XCTAssertEqual(store.devices.first(where: { $0.id == btSpeaker.uid })?.isMuted, false)
    XCTAssertTrue(abs((store.devices.first(where: { $0.id == btSpeaker.uid })?.volume ?? 0) - 0.90) < 0.001)

    // 5. Linked Master Volume preserves relative balance (0.40 & 0.90 -> avg 0.65; shift to 0.55 -> -0.10 each -> 0.30 & 0.80)
    XCTAssertTrue(abs(store.masterVolume - 0.65) < 0.001)
    store.setMasterVolume(0.55)
    XCTAssertTrue(abs((store.devices.first(where: { $0.id == builtIn.uid })?.volume ?? 0) - 0.30) < 0.001)
    XCTAssertTrue(abs((store.devices.first(where: { $0.id == btSpeaker.uid })?.volume ?? 0) - 0.80) < 0.001)

    // Master mute toggles all active outputs together and restores them
    XCTAssertFalse(store.isAllActiveMuted)
    store.toggleMasterMute()
    XCTAssertTrue(store.isAllActiveMuted)
    store.toggleMasterMute()
    XCTAssertFalse(store.isAllActiveMuted)

    // Keyboard volume key parsing & Linked Master Volume stepping
    let volUpData1 = (Int(VolumeKeyEvent.nxKeyTypeSoundUp) << 16) | (0x0A << 8)
    let volDownData1 = (Int(VolumeKeyEvent.nxKeyTypeSoundDown) << 16) | (0x0A << 8)
    let muteData1 = (Int(VolumeKeyEvent.nxKeyTypeMute) << 16) | (0x0A << 8)
    let muteRepeatData1 = muteData1 | 0x01
    let keyUpData1 = (Int(VolumeKeyEvent.nxKeyTypeSoundUp) << 16) | (0x0B << 8)

    XCTAssertEqual(VolumeKeyEvent.parse(subtype: 8, data1: volUpData1, modifierFlags: []), .up(fine: false))
    XCTAssertEqual(VolumeKeyEvent.parse(subtype: 8, data1: volUpData1, modifierFlags: [.option, .shift]), .up(fine: true))
    XCTAssertEqual(VolumeKeyEvent.parse(subtype: 8, data1: volDownData1, modifierFlags: []), .down(fine: false))
    XCTAssertEqual(VolumeKeyEvent.parse(subtype: 8, data1: muteData1, modifierFlags: []), .mute)
    XCTAssertEqual(VolumeKeyEvent.parse(subtype: 8, data1: muteRepeatData1, modifierFlags: []), nil)
    XCTAssertEqual(VolumeKeyEvent.parse(subtype: 8, data1: keyUpData1, modifierFlags: []), nil)

    let beforeStep = store.masterVolume
    store.handleVolumeKey(.up(fine: false), showHUD: false)
    XCTAssertTrue(abs(store.masterVolume - (beforeStep + VolumeKeyEvent.standardStep)) < 0.002)
    store.handleVolumeKey(.down(fine: false), showHUD: false)
    XCTAssertTrue(abs(store.masterVolume - beforeStep) < 0.002)
    store.handleVolumeKey(.mute, showHUD: false)
    XCTAssertTrue(store.isAllActiveMuted)
    store.handleVolumeKey(.up(fine: true), showHUD: false)
    XCTAssertFalse(store.isAllActiveMuted)

    // 6. Add 3rd device cleanly replaces previous managed aggregate
    let prevAggregateID = backend.defaultID
    store.toggleDevice(usbDAC.uid)
    XCTAssertEqual(store.activeDeviceUIDs, [builtIn.uid, btSpeaker.uid, usbDAC.uid])
    XCTAssertTrue(backend.destroyedAggregateIDs.contains(try XCTUnwrap(prevAggregateID)))
    XCTAssertEqual(backend.createdAggregates.last?.driftCorrectedUIDs, [btSpeaker.uid, usbDAC.uid])

    // 7. Solo / switch back to single device destroys managed aggregate
    let latestAggregateID = backend.defaultID
    store.selectSingleDevice(btSpeaker.uid)
    XCTAssertFalse(store.isMultiOutputActive)
    XCTAssertEqual(store.activeDeviceUIDs, [btSpeaker.uid])
    XCTAssertEqual(backend.defaultID, btSpeaker.deviceID)
    XCTAssertTrue(backend.destroyedAggregateIDs.contains(try XCTUnwrap(latestAggregateID)))

    // 8. Auto-heal when Bluetooth speaker powers off while Multi-Output is active
    store.toggleDevice(builtIn.uid)
    XCTAssertTrue(store.isMultiOutputActive)
    let activeMultiID = try XCTUnwrap(backend.defaultID)
    // Simulate Bluetooth speaker disconnecting while macOS still keeps Multi-Output as default
    backend.rawDevices.removeAll { $0.uid == btSpeaker.uid }
    store.refresh()
    XCTAssertFalse(store.isMultiOutputActive)
    XCTAssertEqual(store.activeDeviceUIDs, [builtIn.uid])
    XCTAssertEqual(backend.defaultID, builtIn.deviceID)
    XCTAssertTrue(backend.destroyedAggregateIDs.contains(activeMultiID))

    // 8b. Auto-heal when a system Audio MIDI Setup Multi-Output Device loses its Bluetooth sub-device
    // (switches default back to Built-In WITHOUT destroying the user's own aggregate)
    let systemMulti = RawAudioOutputDevice(
        uid: "~:AMS2_StackedOutput:0", deviceID: 140, name: "多输出设备", transport: .aggregate,
        isAggregate: true, subDeviceUIDs: [builtIn.uid], volume: 1.0, isMuted: false,
        canControlVolume: false, canHardwareMute: false
    )
    backend.rawDevices.append(systemMulti)
    backend.defaultID = systemMulti.deviceID
    store.refresh()
    XCTAssertFalse(store.isMultiOutputActive)
    XCTAssertEqual(store.activeDeviceUIDs, [builtIn.uid])
    XCTAssertEqual(backend.defaultID, builtIn.deviceID)
    XCTAssertFalse(backend.destroyedAggregateIDs.contains(systemMulti.deviceID))

    // 9. CompanionLayout integration
    XCTAssertEqual(CompanionItem.audioOutput.group, .control)
    XCTAssertEqual(CompanionItem.audioOutput.slotWidth(), 24)
    let layout = try CompanionLayout.compact.placing(.audioOutput, in: .right, maxWing: 320)
    XCTAssertTrue(layout.right.contains(.audioOutput))
}
