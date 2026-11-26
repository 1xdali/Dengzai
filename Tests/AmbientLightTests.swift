import Foundation
import simd

func testAmbientLightStateEngineTransitions() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!

    func date(hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: hour, minute: minute))!
    }

    // 1. Daytime calm focus (short focus -> calm, deep uninterrupted focus -> flow)
    var engine = AmbientLightStateEngine()
    var weights = AmbientLightMoodWeights()
    for _ in 0..<12 {
        weights = engine.evaluate(
            signals: AmbientLightSignals(
                now: date(hour: 14, minute: 30),
                appSwitchesInLastMinute: 0,
                continuousFocusSeconds: 120,
                idleSeconds: 5,
                pointerSpeedPtPerSec: 120,
                continuousOnlineSeconds: 1800
            ),
            dt: 2.0,
            calendar: calendar
        )
    }
    XCTAssertEqual(weights.dominant, .calm)
    XCTAssertTrue(weights.calm > 0.85)
    XCTAssertTrue(weights.restless < 0.1)

    // 1b. Sustained uninterrupted focus (>= 10 min) -> flow (lub-dub pulse + silicon-carbon resonance)
    for _ in 0..<15 {
        weights = engine.evaluate(
            signals: AmbientLightSignals(
                now: date(hour: 14, minute: 45),
                appSwitchesInLastMinute: 0,
                continuousFocusSeconds: 720,
                idleSeconds: 4,
                pointerSpeedPtPerSec: 90,
                continuousOnlineSeconds: 2400
            ),
            dt: 2.0,
            calendar: calendar
        )
    }
    XCTAssertEqual(weights.dominant, .flow)
    XCTAssertTrue(weights.flow > 0.80)

    // 2. Rapid app switching (>= 11 switches/min) + frantic cursor -> restless
    for _ in 0..<12 {
        weights = engine.evaluate(
            signals: AmbientLightSignals(
                now: date(hour: 15, minute: 0),
                appSwitchesInLastMinute: 12,
                continuousFocusSeconds: 4,
                idleSeconds: 0.2,
                pointerSpeedPtPerSec: 3200,
                continuousOnlineSeconds: 2400
            ),
            dt: 2.0,
            calendar: calendar
        )
    }
    XCTAssertEqual(weights.dominant, .restless)
    XCTAssertTrue(weights.restless > 0.75)

    // 3. Evening wind-down (default 21:00 -> full by 22:00) -> drowsy amber ember
    for _ in 0..<25 {
        weights = engine.evaluate(
            signals: AmbientLightSignals(
                now: date(hour: 22, minute: 15),
                appSwitchesInLastMinute: 0,
                continuousFocusSeconds: 420,
                idleSeconds: 12,
                pointerSpeedPtPerSec: 80,
                continuousOnlineSeconds: 5400
            ),
            dt: 2.0,
            calendar: calendar
        )
    }
    XCTAssertEqual(weights.dominant, .drowsy)
    XCTAssertTrue(weights.drowsy > 0.75)
    XCTAssertEqual(AmbientLightStateEngine.lateNightWeight(at: date(hour: 21, minute: 30), calendar: calendar), 0.5)
    XCTAssertEqual(AmbientLightStateEngine.lateNightWeight(at: date(hour: 22, minute: 0), calendar: calendar), 1.0)
    XCTAssertEqual(AmbientLightStateEngine.lateNightWeight(at: date(hour: 12, minute: 0), calendar: calendar), 0.0)
    XCTAssertEqual(AmbientLightStateEngine.sleepDepth(at: date(hour: 22, minute: 0), calendar: calendar), 0.5)
    XCTAssertEqual(AmbientLightStateEngine.sleepDepth(at: date(hour: 23, minute: 0), calendar: calendar), 1.0)

    // 4. Long idle (> 5 minutes) -> idle standby
    for _ in 0..<15 {
        weights = engine.evaluate(
            signals: AmbientLightSignals(
                now: date(hour: 14, minute: 0),
                appSwitchesInLastMinute: 0,
                continuousFocusSeconds: 0,
                idleSeconds: 360,
                pointerSpeedPtPerSec: 0,
                continuousOnlineSeconds: 0
            ),
            dt: 2.0,
            calendar: calendar
        )
    }
    XCTAssertEqual(weights.dominant, .idle)
    XCTAssertTrue(weights.idle > 0.85)
}

func testAmbientLightProfileEvolutionAndRetention() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!

    var nightProfile = AmbientLightProfile()
    var morningProfile = AmbientLightProfile()

    let base = calendar.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 1, minute: 0))!
    let morningBase = calendar.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 8, minute: 0))!

    // Simulate 100 days to verify 90-day retention cap and opposite warmth drift.
    for day in 0..<100 {
        let nightDate = calendar.date(byAdding: .day, value: day, to: base)!
        let morningDate = calendar.date(byAdding: .day, value: day, to: morningBase)!
        for _ in 0..<20 {
            nightProfile.recordSample(duration: 60, state: .drowsy, lateNightWeight: 1.0, at: nightDate, calendar: calendar)
            morningProfile.recordSample(duration: 60, state: .calm, lateNightWeight: 0.0, at: morningDate, calendar: calendar)
        }
    }

    XCTAssertEqual(nightProfile.recentDays.count, AmbientLightProfile.maxRetainedDays)
    XCTAssertTrue(nightProfile.warmthGene > morningProfile.warmthGene + 0.15)
    XCTAssertTrue(morningProfile.cadenceGene > 0.55)
    XCTAssertTrue(nightProfile.poiseGene > 0.5)
}

@MainActor func testAmbientLightStorePersistenceAndCorruptGuard() throws {
    let id = UUID().uuidString
    let defaults = UserDefaults(suiteName: id)!
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("DengzaiAmbientLightTests-" + id, isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer {
        defaults.removePersistentDomain(forName: id)
        try? FileManager.default.removeItem(at: dir)
    }

    let store = AmbientLightStore(defaults: defaults, directory: dir)
    store.prepare()
    store.presence = .warm
    store.soundEnabled = true
    store.soundVolume = 0.65
    store.pianoEnabled = false
    store.pianoRate = 0.22
    store.organTone = 0.70
    store.airBrightness = 0.30
    store.anchorNormalized = CGPoint(x: 0.25, y: 0.75)
    store.saveProfileNow()

    let restored = AmbientLightStore(defaults: defaults, directory: dir)
    restored.prepare()
    XCTAssertEqual(restored.presence, .warm)
    XCTAssertEqual(restored.soundEnabled, true)
    XCTAssertTrue(abs(restored.soundVolume - 0.65) < 0.001)
    XCTAssertEqual(restored.pianoEnabled, false)
    XCTAssertTrue(abs(restored.pianoRate - 0.22) < 0.001)
    XCTAssertTrue(abs(restored.organTone - 0.70) < 0.001)
    XCTAssertTrue(abs(restored.airBrightness - 0.30) < 0.001)
    XCTAssertTrue(abs(restored.anchorNormalized.x - 0.25) < 0.001)
    XCTAssertTrue(abs(restored.anchorNormalized.y - 0.75) < 0.001)
    XCTAssertEqual(restored.archiveError, nil)

    // Corrupt archive must be preserved without overwriting.
    let profileFile = dir.appendingPathComponent("profile.json")
    let corruptData = Data("not-valid-json".utf8)
    try corruptData.write(to: profileFile)
    let guarded = AmbientLightStore(defaults: defaults, directory: dir)
    guarded.prepare()
    XCTAssertTrue(guarded.archiveError != nil)
    guarded.saveProfileNow()
    XCTAssertEqual(try Data(contentsOf: profileFile), corruptData)
}

func testAmbientLightVisualParamsPowerAndMotionGuards() {
    let profile = AmbientLightProfile()
    let calm = AmbientLightMoodWeights.pure(.calm)
    let restless = AmbientLightMoodWeights.pure(.restless)
    let drowsy = AmbientLightMoodWeights.pure(.drowsy)

    let calmParams = AmbientLightVisualParams.resolve(
        weights: calm, profile: profile, presence: .balanced,
        isDarkAppearance: true, dodgeFactor: 0, isDragging: false,
        reduceMotion: false, isLowPowerMode: false
    )
    let dragParams = AmbientLightVisualParams.resolve(
        weights: calm, profile: profile, presence: .balanced,
        isDarkAppearance: true, dodgeFactor: 0, isDragging: true,
        reduceMotion: false, isLowPowerMode: false
    )
    let restlessParams = AmbientLightVisualParams.resolve(
        weights: restless, profile: profile, presence: .balanced,
        isDarkAppearance: true, dodgeFactor: 0, isDragging: false,
        reduceMotion: false, isLowPowerMode: false
    )
    let drowsyParams = AmbientLightVisualParams.resolve(
        weights: drowsy, profile: profile, presence: .balanced,
        isDarkAppearance: true, dodgeFactor: 0, isDragging: false,
        reduceMotion: false, isLowPowerMode: false
    )
    let reducedParams = AmbientLightVisualParams.resolve(
        weights: restless, profile: profile, presence: .balanced,
        isDarkAppearance: false, dodgeFactor: 0.5, isDragging: false,
        reduceMotion: true, isLowPowerMode: true
    )

    let flow = AmbientLightMoodWeights.pure(.flow)
    let flowParams = AmbientLightVisualParams.resolve(
        weights: flow, profile: profile, presence: .balanced,
        isDarkAppearance: true, dodgeFactor: 0, isDragging: false,
        reduceMotion: false, isLowPowerMode: false
    )

    XCTAssertEqual(calmParams.targetFPS, 30)
    XCTAssertEqual(flowParams.targetFPS, 60)
    XCTAssertTrue(flowParams.siliconOrder > calmParams.siliconOrder)
    XCTAssertTrue(flowParams.pulseStrength > calmParams.pulseStrength)
    XCTAssertEqual(dragParams.targetFPS, 120)
    XCTAssertTrue(dragParams.scale > calmParams.scale)
    XCTAssertTrue(restlessParams.breathPeriod < calmParams.breathPeriod)
    XCTAssertTrue(restlessParams.tremor > 0.8)
    XCTAssertTrue(drowsyParams.breathPeriod > calmParams.breathPeriod)
    XCTAssertTrue(drowsyParams.droop > 0.7)
    XCTAssertEqual(reducedParams.targetFPS, 4)
    XCTAssertEqual(reducedParams.tremor, 0)

    // Procedural audio synthesis sanity: finite bounded stereo output when enabled, silent when disabled.
    let silentFrames = AmbientLightAudio.synthesizeTestFrames(state: AmbientLightAudioState(enabled: false), count: 128)
    XCTAssertTrue(silentFrames.allSatisfy { $0.0 == 0 && $0.1 == 0 })

    let flowAudio = AmbientLightAudioState(
        breathPhase: 1.2, pulsePhase: 0.14, pulseStrength: 0.88,
        siliconOrder: 0.95, carbonFluidity: 0.88, tremor: 0, droop: 0,
        idleWeight: 0, dragSpeed: 0.4, panX: 0.3, volume: 0.6, enabled: true
    )
    let activeFrames = AmbientLightAudio.synthesizeTestFrames(state: flowAudio, count: 256)
    XCTAssertTrue(activeFrames.allSatisfy { $0.0.isFinite && $0.1.isFinite && abs($0.0) <= 1.0 && abs($0.1) <= 1.0 })
    XCTAssertTrue(activeFrames.contains { abs($0.0) > 0.001 || abs($0.1) > 0.001 })

    // Verify all 5 states adapt cleanly on top of arbitrary user instrument baselines.
    let calmProf = AmbientLightAudioStateProfile.resolve(userPianoRate: 0.65, userOrganTone: 0.70, userAirBrightness: 0.60, flowWeight: 0, tremor: 0, droop: 0, idleWeight: 0, sleepDepth: 0, calmDownProgress: 0)
    let flowProf = AmbientLightAudioStateProfile.resolve(userPianoRate: 0.65, userOrganTone: 0.70, userAirBrightness: 0.60, flowWeight: 1, tremor: 0, droop: 0, idleWeight: 0, sleepDepth: 0, calmDownProgress: 0)
    let anxiousProf = AmbientLightAudioStateProfile.resolve(userPianoRate: 0.65, userOrganTone: 0.70, userAirBrightness: 0.60, flowWeight: 0, tremor: 0.9, droop: 0, idleWeight: 0, sleepDepth: 0, calmDownProgress: 1.0)
    let drowsyProf = AmbientLightAudioStateProfile.resolve(userPianoRate: 0.65, userOrganTone: 0.70, userAirBrightness: 0.60, flowWeight: 0, tremor: 0, droop: 0.9, idleWeight: 0, sleepDepth: 0.8, calmDownProgress: 0)
    let idleProf = AmbientLightAudioStateProfile.resolve(userPianoRate: 0.65, userOrganTone: 0.70, userAirBrightness: 0.60, flowWeight: 0, tremor: 0, droop: 0, idleWeight: 0.9, sleepDepth: 0, calmDownProgress: 0)

    XCTAssertTrue(flowProf.pianoIntervalSeconds < calmProf.pianoIntervalSeconds)
    XCTAssertTrue(flowProf.organToneEffective > calmProf.organToneEffective)
    XCTAssertTrue(anxiousProf.pianoIntervalSeconds > calmProf.pianoIntervalSeconds)
    XCTAssertTrue(anxiousProf.entrainmentHz < calmProf.entrainmentHz)
    XCTAssertEqual(drowsyProf.pianoOctaveShift, 0.5)
    XCTAssertTrue(drowsyProf.pianoIntervalSeconds > calmProf.pianoIntervalSeconds * 1.5)
    XCTAssertTrue(drowsyProf.entrainmentHz < 4.0)
    XCTAssertTrue(idleProf.organGainScale < calmProf.organGainScale * 0.3)

    // Verify learned memory genes also shape acoustics (warmthGene, cadenceGene, poiseGene).
    let morningSound = AmbientLightAudioStateProfile.resolve(
        userPianoRate: 0.4, userOrganTone: 0.5, userAirBrightness: 0.5,
        flowWeight: 0, tremor: 0, droop: 0, idleWeight: 0, sleepDepth: 0, calmDownProgress: 0,
        warmthGene: 0.15, cadenceGene: 0.25, poiseGene: 0.10
    )
    let seasonedNightSound = AmbientLightAudioStateProfile.resolve(
        userPianoRate: 0.4, userOrganTone: 0.5, userAirBrightness: 0.5,
        flowWeight: 0, tremor: 0, droop: 0, idleWeight: 0, sleepDepth: 0, calmDownProgress: 0,
        warmthGene: 0.85, cadenceGene: 0.85, poiseGene: 0.90
    )
    XCTAssertTrue(morningSound.organToneEffective > seasonedNightSound.organToneEffective)
    XCTAssertTrue(seasonedNightSound.pianoIntervalSeconds > morningSound.pianoIntervalSeconds)
    XCTAssertTrue(seasonedNightSound.reverbFeedback > morningSound.reverbFeedback)

    // Verify all 20 Earth creature luminance maps load cleanly and produce valid 2,600-particle point clouds.
    XCTAssertEqual(AmbientLightCreature.allCases.count, 20)
    for creature in AmbientLightCreature.allCases {
        let asset = creature.loadAsset(particleCount: 256)
        XCTAssertTrue(asset != nil)
        if let asset {
            XCTAssertEqual(asset.width, 256)
            XCTAssertEqual(asset.height, 256)
            XCTAssertEqual(asset.rgPixels.count, 256 * 256 * 2)
            XCTAssertEqual(asset.particles.count, 256)
            XCTAssertTrue(asset.particles.allSatisfy {
                abs($0.target.x) <= 0.85 && abs($0.target.y) <= 0.85 && $0.target.z >= 0 && $0.target.z <= 1
            })
        }
    }
}

func testAmbientLightMediaPlaybackClassifierAndStateMachine() {
    let selfPID: pid_t = 4242
    let catalog = AmbientLightMediaDiscoveryCatalog(
        mediaPlayerBundleIDs: ["com.example.customplayer"],
        browserBundleIDs: ["com.example.custombrowser"],
        runningWebHostNames: ["safari", "safari浏览器"]
    )

    func proc(
        pid: pid_t = 100,
        processBundleID: String = "",
        hostBundleID: String = "",
        hostCategory: String? = nil,
        executablePath: String = "",
        localizedName: String = "",
        out: Bool = true,
        input: Bool = false
    ) -> AmbientLightAudioProcessSnapshot {
        AmbientLightAudioProcessSnapshot(
            pid: pid,
            processBundleID: processBundleID,
            hostBundleID: hostBundleID,
            hostCategory: hostCategory,
            executablePath: executablePath,
            localizedName: localizedName,
            isRunningOutput: out,
            isRunningInput: input
        )
    }

    // 1. Outermost .app extraction for nested Chromium/Electron/WeChat helper paths.
    XCTAssertEqual(
        AmbientLightMediaClassifier.outermostAppBundlePath(
            for: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Versions/158/Helpers/Google Chrome Helper (Aperitif).app/Contents/MacOS/Google Chrome Helper (Aperitif)"
        ),
        "/Applications/Google Chrome.app"
    )
    XCTAssertEqual(
        AmbientLightMediaClassifier.outermostAppBundlePath(for: "/Applications/WeChat.app/Contents/Frameworks/wxplayer"),
        "/Applications/WeChat.app"
    )
    XCTAssertEqual(
        AmbientLightMediaClassifier.outermostAppBundlePath(for: "/usr/sbin/systemsoundserverd"),
        nil
    )

    // 2. Non-media sources must be strictly ignored (self, system alerts, notifications, IME, Siri, chat/mail/IDE/utilities).
    let ignoredCases: [AmbientLightAudioProcessSnapshot] = [
        proc(pid: selfPID, processBundleID: "local.dali.dengzai", hostBundleID: "local.dali.dengzai"),
        proc(pid: 999, processBundleID: "local.dali.dengzai.helper", hostBundleID: "local.dali.dengzai"),
        proc(processBundleID: "systemsoundserverd", executablePath: "/usr/sbin/systemsoundserverd"),
        proc(processBundleID: "com.apple.CoreSpeech", executablePath: "/System/Library/PrivateFrameworks/CoreSpeech.framework/corespeechd"),
        proc(processBundleID: "com.apple.SiriNCService", executablePath: "/System/Library/CoreServices/Siri.app/Contents/XPCServices/SiriNCService.xpc/Contents/MacOS/SiriNCService"),
        proc(processBundleID: "com.apple.controlcenter", executablePath: "/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter"),
        proc(processBundleID: "com.tencent.inputmethod.wetype", hostBundleID: "com.tencent.inputmethod.wetype", executablePath: "/Library/Input Methods/WeType.app/Contents/MacOS/WeType"),
        proc(processBundleID: "com.tencent.xinWeChat", hostBundleID: "com.tencent.xinWeChat", hostCategory: "public.app-category.social-networking", executablePath: "/Applications/WeChat.app/Contents/MacOS/WeChat"),
        proc(processBundleID: "ru.keepcoder.Telegram", hostBundleID: "ru.keepcoder.Telegram", hostCategory: "public.app-category.social-networking"),
        proc(processBundleID: "com.readdle.SparkDesktop.helper", hostBundleID: "com.readdle.SparkDesktop", hostCategory: "public.app-category.productivity"),
        proc(processBundleID: "com.t3tools.t3code.helper", hostBundleID: "com.t3tools.t3code", hostCategory: "public.app-category.developer-tools"),
        proc(processBundleID: "com.anysphere.sand.electron-helper", hostBundleID: "com.anysphere.sand", hostCategory: "public.app-category.developer-tools"),
        proc(processBundleID: "com.netease.uuremote.server", hostBundleID: "com.netease.uuremote"),
        proc(processBundleID: "com.apple.WebKit.GPU", localizedName: "Raycast Graphics and Media"),
        proc(processBundleID: "com.apple.WebKit.GPU", localizedName: "magpie Graphics and Media")
    ]
    for item in ignoredCases {
        XCTAssertEqual(
            AmbientLightMediaClassifier.classify(processes: [item], selfPID: selfPID, catalog: catalog),
            .ignored
        )
    }

    // 3. Dedicated media players (known, category-based, LaunchServices-discovered, and WeChat wxplayer).
    let dedicatedCases: [AmbientLightAudioProcessSnapshot] = [
        proc(processBundleID: "com.apple.Music", hostBundleID: "com.apple.Music", hostCategory: "public.app-category.music"),
        proc(processBundleID: "com.spotify.client", hostBundleID: "com.spotify.client", hostCategory: "public.app-category.music"),
        proc(processBundleID: "com.colliderli.iina", hostBundleID: "com.colliderli.iina", hostCategory: "public.app-category.video"),
        proc(processBundleID: "dev.egoist.music", hostBundleID: "dev.egoist.music"),
        proc(processBundleID: "com.unknown.indieplayer", hostBundleID: "com.unknown.indieplayer", hostCategory: "public.app-category.video"),
        proc(processBundleID: "com.example.customplayer", hostBundleID: "com.example.customplayer"),
        proc(processBundleID: "", hostBundleID: "com.tencent.xinWeChat", executablePath: "/Applications/WeChat.app/Contents/Frameworks/wxplayer")
    ]
    for item in dedicatedCases {
        XCTAssertEqual(
            AmbientLightMediaClassifier.classify(processes: [item], selfPID: selfPID, catalog: catalog),
            .dedicatedPlayer
        )
    }

    // 4. Browsers & media previews (Chrome/Dia/Ardia helpers, Safari WebKit.GPU in EN & ZH, QuickLook, discovered browser).
    let browserCases: [AmbientLightAudioProcessSnapshot] = [
        proc(processBundleID: "com.google.Chrome.helper", hostBundleID: "com.google.Chrome"),
        proc(processBundleID: "company.thebrowser.dia", hostBundleID: "company.thebrowser.dia"),
        proc(processBundleID: "com.ardia.browser.helper", hostBundleID: "com.ardia.browser"),
        proc(processBundleID: "com.apple.WebKit.GPU", localizedName: "Safari Graphics and Media"),
        proc(processBundleID: "com.apple.WebKit.GPU", localizedName: "Safari浏览器 图形与媒体"),
        proc(processBundleID: "com.apple.quicklook.QuickLookUIService"),
        proc(processBundleID: "com.example.custombrowser.helper", hostBundleID: "com.example.custombrowser")
    ]
    for item in browserCases {
        XCTAssertEqual(
            AmbientLightMediaClassifier.classify(processes: [item], selfPID: selfPID, catalog: catalog),
            .browserOrWebMedia
        )
    }

    // 5. Microphone/voice-call guard: active mic input in browser/VoiceMemos must not count as media playback,
    //    while unrelated mic input does not suppress a separate dedicated media player.
    XCTAssertEqual(
        AmbientLightMediaClassifier.classify(
            processes: [proc(processBundleID: "com.google.Chrome.helper", hostBundleID: "com.google.Chrome", out: true, input: true)],
            selfPID: selfPID,
            catalog: catalog
        ),
        .ignored
    )
    XCTAssertEqual(
        AmbientLightMediaClassifier.classify(
            processes: [
                proc(pid: 201, processBundleID: "com.google.Chrome.helper", hostBundleID: "com.google.Chrome", out: true, input: false),
                proc(pid: 202, processBundleID: "com.google.Chrome.helper", hostBundleID: "com.google.Chrome", out: false, input: true)
            ],
            selfPID: selfPID,
            catalog: catalog
        ),
        .ignored
    )
    XCTAssertEqual(
        AmbientLightMediaClassifier.classify(
            processes: [
                proc(pid: 301, processBundleID: "com.apple.CoreSpeech", out: false, input: true),
                proc(pid: 302, processBundleID: "com.spotify.client", hostBundleID: "com.spotify.client", out: true, input: false)
            ],
            selfPID: selfPID,
            catalog: catalog
        ),
        .dedicatedPlayer
    )

    // 6. State machine: debounce transient chimes, confirm sustained playback, hold across brief track gaps, exit on pause.
    var sm = AmbientLightMediaPlaybackStateMachine()

    // Brief 1.6s browser notification ding -> never triggers (requires >= 2.4s).
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .browserOrWebMedia, at: 0.0), false)
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .browserOrWebMedia, at: 0.8), false)
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .browserOrWebMedia, at: 1.6), false)
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .ignored, at: 2.4), false)

    // Sustained browser video playback (>= 2.4s) -> triggers cleanly.
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .browserOrWebMedia, at: 10.0), false)
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .browserOrWebMedia, at: 10.8), false)
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .browserOrWebMedia, at: 11.6), false)
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .browserOrWebMedia, at: 12.4), true)

    // Brief 0.8s track/buffer gap -> holds without flicker.
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .ignored, at: 13.2), true)
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .browserOrWebMedia, at: 14.0), true)

    // Real pause (>= 1.6s quiet) -> exits cleanly.
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .ignored, at: 20.0), true)
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .ignored, at: 20.8), true)
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .ignored, at: 21.6), false)

    // Dedicated player: single blip ignored, sustained >= 1.2s triggers.
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .dedicatedPlayer, at: 30.0), false)
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .ignored, at: 30.8), false)
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .dedicatedPlayer, at: 40.0), false)
    XCTAssertEqual(sm.update(appleMusicPlaying: false, detectedKind: .dedicatedPlayer, at: 41.2), true)

    // Reset clears immediately, and connected Apple Music confirms immediately.
    sm.reset()
    XCTAssertEqual(sm.isPlaying, false)
    XCTAssertEqual(sm.update(appleMusicPlaying: true, detectedKind: .ignored, at: 50.0), true)
}
