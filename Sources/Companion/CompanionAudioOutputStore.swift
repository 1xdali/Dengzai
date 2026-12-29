import AudioToolbox
import CoreAudio
import Foundation

enum AudioOutputTransport: Equatable, Sendable {
    case builtIn
    case bluetooth
    case usb
    case airPlay
    case hdmi
    case virtual
    case aggregate
    case other

    var symbolName: String {
        switch self {
        case .builtIn: return "laptopcomputer"
        case .bluetooth: return "headphones"
        case .usb: return "hifispeaker.fill"
        case .airPlay: return "airplayaudio"
        case .hdmi: return "display"
        case .virtual: return "waveform"
        case .aggregate: return "hifispeaker.2.fill"
        case .other: return "speaker.wave.2.fill"
        }
    }

    var label: String {
        switch self {
        case .builtIn: return L("内置")
        case .bluetooth: return L("蓝牙")
        case .usb: return "USB"
        case .airPlay: return L("隔空播放")
        case .hdmi: return "HDMI"
        case .virtual: return L("虚拟设备")
        case .aggregate: return L("聚合设备")
        case .other: return L("外接音频")
        }
    }

    init(coreAudioTransport: UInt32) {
        switch coreAudioTransport {
        case kAudioDeviceTransportTypeBuiltIn:
            self = .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            self = .bluetooth
        case kAudioDeviceTransportTypeUSB:
            self = .usb
        case kAudioDeviceTransportTypeAirPlay:
            self = .airPlay
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort:
            self = .hdmi
        case kAudioDeviceTransportTypeVirtual:
            self = .virtual
        case kAudioDeviceTransportTypeAggregate:
            self = .aggregate
        default:
            self = .other
        }
    }
}

struct RawAudioOutputDevice: Equatable, Sendable {
    let uid: String
    let deviceID: AudioDeviceID
    let name: String
    let transport: AudioOutputTransport
    let isAggregate: Bool
    let subDeviceUIDs: [String]
    let volume: Float
    let isMuted: Bool
    let canControlVolume: Bool
    let canHardwareMute: Bool
}

struct AudioOutputDevice: Identifiable, Equatable, Sendable {
    let id: String
    let deviceID: AudioDeviceID
    let name: String
    let transport: AudioOutputTransport
    let isAggregate: Bool
    var volume: Float
    var isMuted: Bool
    let canControlVolume: Bool
    let canHardwareMute: Bool
    var isSelected: Bool

    var canMute: Bool { canHardwareMute || canControlVolume }
    var volumePercent: Int { Int((max(0, min(1, volume)) * 100).rounded()) }
}

protocol AudioOutputBackend: AnyObject, Sendable {
    func listOutputDevices() -> [RawAudioOutputDevice]
    func defaultOutputDeviceID() -> AudioDeviceID?
    func setDefaultOutputDevice(_ deviceID: AudioDeviceID) -> Bool
    func setVolume(_ volume: Float, for deviceID: AudioDeviceID) -> Bool
    func setMute(_ muted: Bool, for deviceID: AudioDeviceID) -> Bool
    func createMultiOutputDevice(
        uid: String,
        name: String,
        subDeviceUIDs: [String],
        masterUID: String,
        driftCorrectedUIDs: Set<String>
    ) -> AudioDeviceID?
    func destroyAggregateDevice(_ deviceID: AudioDeviceID) -> Bool
    func startMonitoring(onChange: @escaping @Sendable () -> Void)
    func stopMonitoring()
    func updateVolumeMonitoring(deviceIDs: [AudioDeviceID])
}

extension AudioOutputBackend {
    func updateVolumeMonitoring(deviceIDs: [AudioDeviceID]) {}
}

final class CoreAudioOutputBackend: AudioOutputBackend, @unchecked Sendable {
    private let listenerQueue = DispatchQueue(label: "local.dali.dengzai.audio-output.listener")
    private var devicesListener: AudioObjectPropertyListenerBlock?
    private var defaultListener: AudioObjectPropertyListenerBlock?
    private var onChangeCallback: (@Sendable () -> Void)?
    private var monitoredDeviceIDs: [AudioDeviceID] = []
    private var volumeListeners: [(AudioDeviceID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []

    deinit {
        stopMonitoring()
    }

    func listOutputDevices() -> [RawAudioOutputDevice] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else {
            return []
        }

        return ids.compactMap { id -> RawAudioOutputDevice? in
            guard isDeviceAlive(id), hasOutputChannels(id),
                  let uid = copyStringProperty(objectID: id, selector: kAudioDevicePropertyDeviceUID),
                  !uid.isEmpty else { return nil }
            let name = copyStringProperty(objectID: id, selector: kAudioObjectPropertyName) ?? uid
            let transportRaw = readUInt32Property(objectID: id, selector: kAudioDevicePropertyTransportType) ?? 0
            let transport = AudioOutputTransport(coreAudioTransport: transportRaw)
            let isAggregate = transport == .aggregate
            let subUIDs = isAggregate ? copySubDeviceUIDs(aggregateID: id) : []
            let (volume, canControlVolume) = readOutputVolume(deviceID: id)
            let (isMuted, canHardwareMute) = readOutputMute(deviceID: id)
            return RawAudioOutputDevice(
                uid: uid,
                deviceID: id,
                name: name,
                transport: transport,
                isAggregate: isAggregate,
                subDeviceUIDs: subUIDs,
                volume: volume,
                isMuted: isMuted,
                canControlVolume: canControlVolume,
                canHardwareMute: canHardwareMute
            )
        }
    }

    func defaultOutputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID)
        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }

    func setDefaultOutputDevice(_ deviceID: AudioDeviceID) -> Bool {
        var mutableID = deviceID
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        return AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, size, &mutableID) == noErr
    }

    func setVolume(_ volume: Float, for deviceID: AudioDeviceID) -> Bool {
        var clamped = max(0, min(1, volume))
        let size = UInt32(MemoryLayout<Float32>.size)

        var virtualAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &virtualAddr), isSettable(deviceID, &virtualAddr) {
            return AudioObjectSetPropertyData(deviceID, &virtualAddr, 0, nil, size, &clamped) == noErr
        }

        var mainAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &mainAddr), isSettable(deviceID, &mainAddr) {
            return AudioObjectSetPropertyData(deviceID, &mainAddr, 0, nil, size, &clamped) == noErr
        }

        var updated = false
        for channel: UInt32 in [1, 2] {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: channel
            )
            if AudioObjectHasProperty(deviceID, &chAddr), isSettable(deviceID, &chAddr) {
                if AudioObjectSetPropertyData(deviceID, &chAddr, 0, nil, size, &clamped) == noErr {
                    updated = true
                }
            }
        }
        return updated
    }

    func setMute(_ muted: Bool, for deviceID: AudioDeviceID) -> Bool {
        var value: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)

        var mainAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &mainAddr), isSettable(deviceID, &mainAddr) {
            return AudioObjectSetPropertyData(deviceID, &mainAddr, 0, nil, size, &value) == noErr
        }

        var updated = false
        for channel: UInt32 in [1, 2] {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: channel
            )
            if AudioObjectHasProperty(deviceID, &chAddr), isSettable(deviceID, &chAddr) {
                if AudioObjectSetPropertyData(deviceID, &chAddr, 0, nil, size, &value) == noErr {
                    updated = true
                }
            }
        }
        return updated
    }

    func createMultiOutputDevice(
        uid: String,
        name: String,
        subDeviceUIDs: [String],
        masterUID: String,
        driftCorrectedUIDs: Set<String>
    ) -> AudioDeviceID? {
        guard subDeviceUIDs.count >= 2 else { return nil }
        let subDevices: [[String: Any]] = subDeviceUIDs.map { subUID in
            let enableDrift = subUID != masterUID && driftCorrectedUIDs.contains(subUID)
            var entry: [String: Any] = [
                kAudioSubDeviceUIDKey as String: subUID,
                kAudioSubDeviceDriftCompensationKey as String: NSNumber(value: enableDrift ? 1 : 0)
            ]
            if enableDrift {
                entry[kAudioSubDeviceDriftCompensationQualityKey as String] = NSNumber(value: kAudioAggregateDriftCompensationHighQuality)
            }
            return entry
        }
        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey as String: name,
            kAudioAggregateDeviceUIDKey as String: uid,
            kAudioAggregateDeviceIsPrivateKey as String: NSNumber(value: 0),
            kAudioAggregateDeviceIsStackedKey as String: NSNumber(value: 1),
            kAudioAggregateDeviceMainSubDeviceKey as String: masterUID,
            kAudioAggregateDeviceClockDeviceKey as String: masterUID,
            kAudioAggregateDeviceSubDeviceListKey as String: subDevices
        ]
        var aggregateID = AudioDeviceID(kAudioObjectUnknown)
        let status = AudioHardwareCreateAggregateDevice(description as CFDictionary, &aggregateID)
        guard status == noErr, aggregateID != kAudioObjectUnknown else { return nil }
        return aggregateID
    }

    func destroyAggregateDevice(_ deviceID: AudioDeviceID) -> Bool {
        AudioHardwareDestroyAggregateDevice(deviceID) == noErr
    }

    func startMonitoring(onChange: @escaping @Sendable () -> Void) {
        stopMonitoring()
        listenerQueue.sync {
            onChangeCallback = onChange
        }
        let sys = AudioObjectID(kAudioObjectSystemObject)
        let block: AudioObjectPropertyListenerBlock = { _, _ in onChange() }

        var devicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectAddPropertyListenerBlock(sys, &devicesAddr, listenerQueue, block) == noErr {
            devicesListener = block
        }

        var defaultAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectAddPropertyListenerBlock(sys, &defaultAddr, listenerQueue, block) == noErr {
            defaultListener = block
        }
    }

    func updateVolumeMonitoring(deviceIDs: [AudioDeviceID]) {
        let unique = Array(Set(deviceIDs)).sorted()
        listenerQueue.async { [weak self] in
            guard let self, unique != self.monitoredDeviceIDs else { return }
            self.removeVolumeListenersLocked()
            self.monitoredDeviceIDs = unique
            guard let onChange = self.onChangeCallback else { return }
            let block: AudioObjectPropertyListenerBlock = { _, _ in onChange() }

            for deviceID in unique {
                var candidates: [AudioObjectPropertyAddress] = [
                    AudioObjectPropertyAddress(
                        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                        mScope: kAudioDevicePropertyScopeOutput,
                        mElement: kAudioObjectPropertyElementMain
                    )
                ]
                for ch: UInt32 in [0, 1, 2] {
                    candidates.append(AudioObjectPropertyAddress(
                        mSelector: kAudioDevicePropertyVolumeScalar,
                        mScope: kAudioDevicePropertyScopeOutput,
                        mElement: ch
                    ))
                    candidates.append(AudioObjectPropertyAddress(
                        mSelector: kAudioDevicePropertyMute,
                        mScope: kAudioDevicePropertyScopeOutput,
                        mElement: ch
                    ))
                }
                for var addr in candidates where AudioObjectHasProperty(deviceID, &addr) {
                    if AudioObjectAddPropertyListenerBlock(deviceID, &addr, self.listenerQueue, block) == noErr {
                        self.volumeListeners.append((deviceID, addr, block))
                    }
                }
            }
        }
    }

    private func removeVolumeListenersLocked() {
        for (deviceID, var addr, block) in volumeListeners {
            AudioObjectRemovePropertyListenerBlock(deviceID, &addr, listenerQueue, block)
        }
        volumeListeners.removeAll()
        monitoredDeviceIDs.removeAll()
    }

    func stopMonitoring() {
        listenerQueue.sync {
            removeVolumeListenersLocked()
            onChangeCallback = nil
        }
        let sys = AudioObjectID(kAudioObjectSystemObject)
        if let block = devicesListener {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDevices,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(sys, &addr, listenerQueue, block)
            devicesListener = nil
        }
        if let block = defaultListener {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(sys, &addr, listenerQueue, block)
            defaultListener = nil
        }
    }

    // MARK: - CoreAudio Property Helpers

    private func isSettable(_ objectID: AudioObjectID, _ address: inout AudioObjectPropertyAddress) -> Bool {
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(objectID, &address, &settable) == noErr else { return false }
        return settable.boolValue
    }

    private func isDeviceAlive(_ deviceID: AudioDeviceID) -> Bool {
        guard let alive = readUInt32Property(objectID: deviceID, selector: kAudioDevicePropertyDeviceIsAlive) else {
            return true
        }
        return alive != 0
    }

    private func hasOutputChannels(_ deviceID: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectHasProperty(deviceID, &addr),
              AudioObjectGetPropertyDataSize(deviceID, &addr, 0, nil, &size) == noErr,
              size > 0 else { return false }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, raw) == noErr else { return false }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) } > 0
    }

    private func copyStringProperty(objectID: AudioObjectID, selector: AudioObjectPropertySelector) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(objectID, &addr) else { return nil }
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &value) == noErr,
              let cf = value?.takeRetainedValue() else { return nil }
        return cf as String
    }

    private func readUInt32Property(objectID: AudioObjectID, selector: AudioObjectPropertySelector) -> UInt32? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(objectID, &addr) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(objectID, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private func copySubDeviceUIDs(aggregateID: AudioDeviceID) -> [String] {
        var activeAddr = AudioObjectPropertyAddress(
            mSelector: kAudioAggregateDevicePropertyActiveSubDeviceList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        if AudioObjectHasProperty(aggregateID, &activeAddr),
           AudioObjectGetPropertyDataSize(aggregateID, &activeAddr, 0, nil, &size) == noErr,
           size > 0 {
            let count = Int(size) / MemoryLayout<AudioDeviceID>.size
            var ids = [AudioDeviceID](repeating: 0, count: count)
            if AudioObjectGetPropertyData(aggregateID, &activeAddr, 0, nil, &size, &ids) == noErr {
                let uids = ids
                    .filter { isDeviceAlive($0) }
                    .compactMap { copyStringProperty(objectID: $0, selector: kAudioDevicePropertyDeviceUID) }
                if !uids.isEmpty {
                    return uids
                }
            }
        }

        var fullAddr = AudioObjectPropertyAddress(
            mSelector: kAudioAggregateDevicePropertyFullSubDeviceList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(aggregateID, &fullAddr) {
            var value: Unmanaged<CFArray>?
            var fullSize = UInt32(MemoryLayout<Unmanaged<CFArray>?>.size)
            if AudioObjectGetPropertyData(aggregateID, &fullAddr, 0, nil, &fullSize, &value) == noErr,
               let list = value?.takeRetainedValue() as? [String], !list.isEmpty {
                return list
            }
        }
        return []
    }

    private func readOutputVolume(deviceID: AudioDeviceID) -> (Float, Bool) {
        var value: Float32 = 1.0
        var size = UInt32(MemoryLayout<Float32>.size)

        var virtualAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &virtualAddr),
           AudioObjectGetPropertyData(deviceID, &virtualAddr, 0, nil, &size, &value) == noErr {
            return (max(0, min(1, value)), isSettable(deviceID, &virtualAddr))
        }

        var mainAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &mainAddr),
           AudioObjectGetPropertyData(deviceID, &mainAddr, 0, nil, &size, &value) == noErr {
            return (max(0, min(1, value)), isSettable(deviceID, &mainAddr))
        }

        var sum: Float = 0
        var count = 0
        var settable = false
        for channel: UInt32 in [1, 2] {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: channel
            )
            var chVal: Float32 = 0
            var chSize = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectHasProperty(deviceID, &chAddr),
               AudioObjectGetPropertyData(deviceID, &chAddr, 0, nil, &chSize, &chVal) == noErr {
                sum += max(0, min(1, chVal))
                count += 1
                if isSettable(deviceID, &chAddr) { settable = true }
            }
        }
        if count > 0 {
            return (sum / Float(count), settable)
        }
        return (1.0, false)
    }

    private func readOutputMute(deviceID: AudioDeviceID) -> (Bool, Bool) {
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)

        var mainAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &mainAddr),
           AudioObjectGetPropertyData(deviceID, &mainAddr, 0, nil, &size, &value) == noErr {
            return (value != 0, isSettable(deviceID, &mainAddr))
        }

        var mutedCount = 0
        var foundCount = 0
        var settable = false
        for channel: UInt32 in [1, 2] {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: channel
            )
            var chVal: UInt32 = 0
            var chSize = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectHasProperty(deviceID, &chAddr),
               AudioObjectGetPropertyData(deviceID, &chAddr, 0, nil, &chSize, &chVal) == noErr {
                foundCount += 1
                if chVal != 0 { mutedCount += 1 }
                if isSettable(deviceID, &chAddr) { settable = true }
            }
        }
        if foundCount > 0 {
            return (mutedCount == foundCount, settable)
        }
        return (false, false)
    }
}

private final class CoalescedVolumeDispatch: @unchecked Sendable {
    private let lock = NSLock()
    private var pending: [AudioDeviceID: Float] = [:]
    private var scheduled = false

    func enqueue(deviceID: AudioDeviceID, volume: Float, queue: DispatchQueue, backend: AudioOutputBackend) {
        lock.lock()
        pending[deviceID] = volume
        let shouldSchedule = !scheduled
        scheduled = true
        lock.unlock()

        guard shouldSchedule else { return }
        queue.async { [weak self] in
            self?.drain(backend: backend)
        }
    }

    private func drain(backend: AudioOutputBackend) {
        while true {
            lock.lock()
            let batch = pending
            pending.removeAll(keepingCapacity: true)
            if batch.isEmpty {
                scheduled = false
                lock.unlock()
                return
            }
            lock.unlock()

            for (deviceID, volume) in batch {
                _ = backend.setVolume(volume, for: deviceID)
            }
        }
    }
}

@MainActor
final class CompanionAudioOutputStore: ObservableObject {
    static let shared = CompanionAudioOutputStore()
    nonisolated static let managedAggregateUID = "local.dali.dengzai.multi-output"
    nonisolated static let managedAggregateName = "Dengzai Multi-Output"

    @Published private(set) var devices: [AudioOutputDevice] = []
    @Published private(set) var activeDeviceUIDs: [String] = []
    @Published private(set) var isMultiOutputActive: Bool = false
    @Published private(set) var isRouting: Bool = false
    @Published private(set) var masterClockUID: String?
    @Published private(set) var driftDisabledUIDs: Set<String> = []
    @Published private(set) var volumeKeyTapActive: Bool = false
    @Published private(set) var volumeKeyNeedsPermission: Bool = false
    @Published private(set) var lastError: String?

    private let backend: AudioOutputBackend
    private let halQueue = DispatchQueue(label: "local.dali.dengzai.audio-output.hal", qos: .userInitiated)
    private let volumeDispatch = CoalescedVolumeDispatch()
    private let runSynchronously: Bool
    private let enableVolumeKeyInterceptor: Bool
    private var volumeKeyInterceptor: CompanionVolumeKeyInterceptor?
    private var managedAggregateID: AudioDeviceID?
    private var lastAutoHealedAggregateID: AudioDeviceID?
    private var preMuteVolumes: [String: Float] = [:]
    private var monitoring = false
    private var operationGeneration: UInt64 = 0

    init(
        backend: AudioOutputBackend = CoreAudioOutputBackend(),
        autoStart: Bool = true,
        runSynchronously: Bool = false,
        enableVolumeKeyInterceptor: Bool = true
    ) {
        self.backend = backend
        self.runSynchronously = runSynchronously
        self.enableVolumeKeyInterceptor = enableVolumeKeyInterceptor
        if autoStart {
            startIfNeeded()
        }
    }

    private var lastLocalVolumeWriteAt: Date = .distantPast
    private var coalescedRefreshWork: DispatchWorkItem?

    func startIfNeeded() {
        guard !monitoring else { return }
        monitoring = true
        backend.startMonitoring { [weak self] in
            Task { @MainActor [weak self] in
                self?.scheduleCoalescedRefresh()
            }
        }
        refresh()
    }

    private func scheduleCoalescedRefresh() {
        guard !isRouting else { return }
        if Date().timeIntervalSince(lastLocalVolumeWriteAt) < 0.14 { return }
        coalescedRefreshWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isRouting else { return }
            self.coalescedRefreshWork = nil
            self.refresh()
        }
        coalescedRefreshWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.035, execute: work)
    }

    func isDriftCorrectionEnabled(for uid: String) -> Bool {
        guard isMultiOutputActive, uid != masterClockUID else { return false }
        return !driftDisabledUIDs.contains(uid)
    }

    func toggleDriftCorrection(for uid: String) {
        guard isMultiOutputActive, uid != masterClockUID else { return }
        if driftDisabledUIDs.contains(uid) {
            driftDisabledUIDs.remove(uid)
        } else {
            driftDisabledUIDs.insert(uid)
        }
        applySelection(activeDeviceUIDs)
    }

    func refresh() {
        let generation = operationGeneration
        let backend = self.backend
        if runSynchronously {
            let raw = backend.listOutputDevices()
            let defaultID = backend.defaultOutputDeviceID()
            applySnapshot(rawDevices: raw, defaultID: defaultID)
            return
        }
        halQueue.async { [weak self] in
            let raw = backend.listOutputDevices()
            let defaultID = backend.defaultOutputDeviceID()
            Task { @MainActor [weak self] in
                guard let self, self.operationGeneration == generation else { return }
                self.applySnapshot(rawDevices: raw, defaultID: defaultID)
            }
        }
    }

    private func applySnapshot(rawDevices: [RawAudioOutputDevice], defaultID: AudioDeviceID?) {
        let managed = rawDevices.first { $0.uid == Self.managedAggregateUID }
        managedAggregateID = managed?.deviceID

        let selectableRaw = rawDevices.filter { $0.uid != Self.managedAggregateUID }
        let rawByUID = Dictionary(uniqueKeysWithValues: selectableRaw.map { ($0.uid, $0) })

        var activeUIDs: [String] = []
        var multiActive = false
        var shouldAutoHealToUID: String?
        var autoHealSourceID: AudioDeviceID?

        if let defaultID, let defaultRaw = rawDevices.first(where: { $0.deviceID == defaultID }) {
            if defaultRaw.uid == Self.managedAggregateUID || defaultRaw.isAggregate {
                activeUIDs = defaultRaw.subDeviceUIDs.filter { rawByUID[$0] != nil }
                if activeUIDs.count < 2, !isRouting, lastAutoHealedAggregateID != defaultRaw.deviceID {
                    shouldAutoHealToUID = activeUIDs.first
                        ?? selectableRaw.first(where: { $0.transport == .builtIn && !$0.isAggregate })?.uid
                        ?? selectableRaw.first(where: { !$0.isAggregate })?.uid
                    autoHealSourceID = defaultRaw.deviceID
                }
                multiActive = activeUIDs.count >= 2
            } else if rawByUID[defaultRaw.uid] != nil {
                activeUIDs = [defaultRaw.uid]
                multiActive = false
            }
        }

        let activeSet = Set(activeUIDs)
        let mapped = selectableRaw.map { raw -> AudioOutputDevice in
            let softMuted = !raw.canHardwareMute && raw.canControlVolume && raw.volume <= 0.001 && preMuteVolumes[raw.uid] != nil
            return AudioOutputDevice(
                id: raw.uid,
                deviceID: raw.deviceID,
                name: raw.name,
                transport: raw.transport,
                isAggregate: raw.isAggregate,
                volume: raw.volume,
                isMuted: raw.isMuted || softMuted,
                canControlVolume: raw.canControlVolume,
                canHardwareMute: raw.canHardwareMute,
                isSelected: activeSet.contains(raw.uid)
            )
        }
        .sorted { lhs, rhs in
            if lhs.transport == .builtIn, rhs.transport != .builtIn { return true }
            if rhs.transport == .builtIn, lhs.transport != .builtIn { return false }
            if lhs.isSelected != rhs.isSelected { return lhs.isSelected }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        let nextMaster = multiActive ? resolveMasterUID(in: activeUIDs, devices: mapped) : nil
        if devices != mapped { devices = mapped }
        if activeDeviceUIDs != activeUIDs { activeDeviceUIDs = activeUIDs }
        if isMultiOutputActive != multiActive { isMultiOutputActive = multiActive }
        if masterClockUID != nextMaster { masterClockUID = nextMaster }
        syncVolumeKeyInterceptor()

        if let fallbackUID = shouldAutoHealToUID, let orphanedID = autoHealSourceID {
            lastAutoHealedAggregateID = orphanedID
            applySelection([fallbackUID])
        } else if monitoring {
            backend.updateVolumeMonitoring(deviceIDs: devices.filter(\.isSelected).map(\.deviceID))
        }
    }

    func syncVolumeKeyInterceptor() {
        guard enableVolumeKeyInterceptor else { return }
        let shouldIntercept = isMultiOutputActive && !activeControllableDevices.isEmpty
        if shouldIntercept {
            if volumeKeyInterceptor == nil {
                volumeKeyInterceptor = CompanionVolumeKeyInterceptor { [weak self] event in
                    self?.handleVolumeKey(event)
                }
            }
            let started = volumeKeyInterceptor?.setActive(true) ?? false
            volumeKeyTapActive = started
            volumeKeyNeedsPermission = !started
        } else {
            volumeKeyInterceptor?.setActive(false)
            volumeKeyTapActive = false
            volumeKeyNeedsPermission = false
        }
    }

    func requestVolumeKeyPermission() {
        _ = CompanionVolumeKeyInterceptor.requestAccessibilityPermission()
        syncVolumeKeyInterceptor()
    }

    func stepMasterVolume(by delta: Float) {
        let controllable = activeControllableDevices
        guard !controllable.isEmpty else { return }
        if delta > 0, isAllActiveMuted {
            toggleMasterMute()
        }
        let next = max(0, min(1, masterVolume + delta))
        setMasterVolume(next)
    }

    func handleVolumeKey(_ event: VolumeKeyEvent, showHUD: Bool = true) {
        guard isMultiOutputActive else { return }
        switch event {
        case .up(let fine):
            stepMasterVolume(by: fine ? VolumeKeyEvent.fineStep : VolumeKeyEvent.standardStep)
        case .down(let fine):
            stepMasterVolume(by: -(fine ? VolumeKeyEvent.fineStep : VolumeKeyEvent.standardStep))
        case .mute:
            toggleMasterMute()
        }
        if showHUD {
            CompanionVolumeHUDController.shared.show(
                volume: masterVolume,
                isMuted: isAllActiveMuted,
                deviceCount: activeDeviceUIDs.count,
                style: NotchPreferences.shared.appearanceStyle
            )
        }
    }

    var activeControllableDevices: [AudioOutputDevice] {
        devices.filter { $0.isSelected && $0.canControlVolume }
    }

    var masterVolume: Float {
        let controllable = activeControllableDevices
        guard !controllable.isEmpty else { return 0 }
        let sum = controllable.reduce(Float(0)) { $0 + ($1.isMuted ? 0 : $1.volume) }
        return sum / Float(controllable.count)
    }

    var isAllActiveMuted: Bool {
        let muteable = devices.filter { $0.isSelected && $0.canMute }
        return !muteable.isEmpty && muteable.allSatisfy(\.isMuted)
    }

    func toggleDevice(_ uid: String) {
        lastError = nil
        guard let target = devices.first(where: { $0.id == uid }) else { return }

        if activeDeviceUIDs.contains(uid) {
            guard activeDeviceUIDs.count > 1 else { return }
            let remaining = activeDeviceUIDs.filter { $0 != uid }
            applySelection(remaining)
        } else {
            if target.isAggregate {
                applySelection([uid])
                return
            }
            let nonAggregateActive = activeDeviceUIDs.filter { activeUID in
                devices.first(where: { $0.id == activeUID })?.isAggregate != true
            }
            applySelection(nonAggregateActive + [uid])
        }
    }

    func selectSingleDevice(_ uid: String) {
        lastError = nil
        guard devices.contains(where: { $0.id == uid }) else { return }
        applySelection([uid])
    }

    func setVolume(_ volume: Float, for uid: String) {
        let clamped = max(0, min(1, volume))
        guard let index = devices.firstIndex(where: { $0.id == uid }) else { return }
        let device = devices[index]
        guard device.canControlVolume else { return }

        if clamped > 0.001, device.isMuted {
            preMuteVolumes.removeValue(forKey: uid)
            devices[index].isMuted = false
            if device.canHardwareMute {
                dispatchMute(false, for: device.deviceID)
            }
        }

        devices[index].volume = clamped
        dispatchVolume(clamped, for: device.deviceID)
    }

    func toggleMute(for uid: String) {
        guard let index = devices.firstIndex(where: { $0.id == uid }) else { return }
        let device = devices[index]
        guard device.canMute else { return }

        if device.canHardwareMute {
            let nextMuted = !device.isMuted
            devices[index].isMuted = nextMuted
            dispatchMute(nextMuted, for: device.deviceID)
        } else if device.canControlVolume {
            if device.isMuted {
                let restored = max(0.05, preMuteVolumes.removeValue(forKey: uid) ?? 0.5)
                devices[index].volume = restored
                devices[index].isMuted = false
                dispatchVolume(restored, for: device.deviceID)
            } else {
                preMuteVolumes[uid] = max(0.05, device.volume)
                devices[index].volume = 0
                devices[index].isMuted = true
                dispatchVolume(0, for: device.deviceID)
            }
        }
    }

    func toggleMasterMute() {
        let muteable = devices.filter { $0.isSelected && $0.canMute }
        guard !muteable.isEmpty else { return }
        let shouldMute = !isAllActiveMuted
        for device in muteable where device.isMuted != shouldMute {
            toggleMute(for: device.id)
        }
    }

    func setMasterVolume(_ target: Float) {
        let clampedTarget = max(0, min(1, target))
        let controllable = activeControllableDevices
        guard !controllable.isEmpty else { return }
        for device in controllable {
            setVolume(clampedTarget, for: device.id)
        }
    }

    private func dispatchVolume(_ volume: Float, for deviceID: AudioDeviceID) {
        lastLocalVolumeWriteAt = Date()
        if runSynchronously {
            _ = backend.setVolume(volume, for: deviceID)
        } else {
            volumeDispatch.enqueue(deviceID: deviceID, volume: volume, queue: halQueue, backend: backend)
        }
    }

    private func dispatchMute(_ muted: Bool, for deviceID: AudioDeviceID) {
        lastLocalVolumeWriteAt = Date()
        if runSynchronously {
            _ = backend.setMute(muted, for: deviceID)
        } else {
            let backend = self.backend
            halQueue.async {
                _ = backend.setMute(muted, for: deviceID)
            }
        }
    }

    private func resolveMasterUID(in uids: [String], devices: [AudioOutputDevice]) -> String? {
        guard !uids.isEmpty else { return nil }
        return uids.first { uid in
            devices.first(where: { $0.id == uid })?.transport == .builtIn
        } ?? uids[0]
    }

    private func applySelection(_ requestedUIDs: [String]) {
        var uniqueUIDs: [String] = []
        for uid in requestedUIDs where !uniqueUIDs.contains(uid) {
            if devices.contains(where: { $0.id == uid }) {
                uniqueUIDs.append(uid)
            }
        }
        guard !uniqueUIDs.isEmpty else { return }

        operationGeneration &+= 1
        let generation = operationGeneration
        let oldManagedID = managedAggregateID
        let deviceIDsByUID = Dictionary(uniqueKeysWithValues: devices.map { ($0.id, $0.deviceID) })
        let masterUID = resolveMasterUID(in: uniqueUIDs, devices: devices) ?? uniqueUIDs[0]
        let orderedUIDs = uniqueUIDs.count >= 2
            ? [masterUID] + uniqueUIDs.filter { $0 != masterUID }
            : uniqueUIDs
        let driftUIDs = Set(orderedUIDs.filter { $0 != masterUID && !driftDisabledUIDs.contains($0) })

        // Optimistic UI update on main thread for zero-jank 120Hz responsiveness
        let activeSet = Set(orderedUIDs)
        activeDeviceUIDs = orderedUIDs
        isMultiOutputActive = orderedUIDs.count >= 2
        masterClockUID = orderedUIDs.count >= 2 ? masterUID : nil
        for i in devices.indices {
            devices[i].isSelected = activeSet.contains(devices[i].id)
        }
        isRouting = true
        syncVolumeKeyInterceptor()

        let backend = self.backend
        let executeRouting: @Sendable () -> (AudioDeviceID?, String?, [RawAudioOutputDevice], AudioDeviceID?) = {
            if orderedUIDs.count == 1, let singleUID = orderedUIDs.first,
               let targetID = deviceIDsByUID[singleUID] {
                let ok = backend.setDefaultOutputDevice(targetID)
                if let oldManagedID {
                    _ = backend.destroyAggregateDevice(oldManagedID)
                }
                let raw = backend.listOutputDevices()
                let def = backend.defaultOutputDeviceID()
                return (nil, ok ? nil : L("切换音频输出设备失败"), raw, def)
            }

            if let oldManagedID {
                if let masterID = deviceIDsByUID[masterUID] {
                    _ = backend.setDefaultOutputDevice(masterID)
                }
                _ = backend.destroyAggregateDevice(oldManagedID)
            }

            guard let newAggregateID = backend.createMultiOutputDevice(
                uid: Self.managedAggregateUID,
                name: Self.managedAggregateName,
                subDeviceUIDs: orderedUIDs,
                masterUID: masterUID,
                driftCorrectedUIDs: driftUIDs
            ) else {
                let raw = backend.listOutputDevices()
                let def = backend.defaultOutputDeviceID()
                return (nil, L("创建多输出设备失败"), raw, def)
            }

            if !backend.setDefaultOutputDevice(newAggregateID) {
                _ = backend.destroyAggregateDevice(newAggregateID)
                let raw = backend.listOutputDevices()
                let def = backend.defaultOutputDeviceID()
                return (nil, L("切换到多输出设备失败"), raw, def)
            }

            let raw = backend.listOutputDevices()
            let def = backend.defaultOutputDeviceID()
            return (newAggregateID, nil, raw, def)
        }

        if runSynchronously {
            let (newID, err, raw, def) = executeRouting()
            managedAggregateID = newID
            if newID != nil { lastAutoHealedAggregateID = nil }
            lastError = err
            isRouting = false
            applySnapshot(rawDevices: raw, defaultID: def)
            return
        }

        halQueue.async { [weak self] in
            let (newID, err, raw, def) = executeRouting()
            Task { @MainActor [weak self] in
                guard let self, self.operationGeneration == generation else { return }
                self.managedAggregateID = newID
                if newID != nil { self.lastAutoHealedAggregateID = nil }
                self.lastError = err
                self.isRouting = false
                self.applySnapshot(rawDevices: raw, defaultID: def)
            }
        }
    }
}
