import AppKit
import Combine
import CoreAudio
import CoreGraphics
import Foundation

@MainActor final class AmbientLightStore: ObservableObject {
    static let shared = AmbientLightStore()

    private enum Keys {
        static let enabled = "Dengzai.AmbientLight.enabled"
        static let presence = "Dengzai.AmbientLight.presence"
        static let soundEnabled = "Dengzai.AmbientLight.soundEnabled"
        static let soundVolume = "Dengzai.AmbientLight.soundVolume"
        static let pianoEnabled = "Dengzai.AmbientLight.pianoEnabled"
        static let pianoRate = "Dengzai.AmbientLight.pianoRate"
        static let organEnabled = "Dengzai.AmbientLight.organEnabled"
        static let organTone = "Dengzai.AmbientLight.organTone"
        static let airEnabled = "Dengzai.AmbientLight.airEnabled"
        static let airBrightness = "Dengzai.AmbientLight.airBrightness"
        static let bedtimeStartHour = "Dengzai.AmbientLight.bedtimeStartHour"
        static let anchorX = "Dengzai.AmbientLight.anchorX"
        static let anchorY = "Dengzai.AmbientLight.anchorY"
    }

    static let defaultAnchor = CGPoint(x: 0.92, y: 0.14)

    @Published var enabled: Bool {
        didSet { defaults.set(enabled, forKey: Keys.enabled) }
    }
    @Published var presence: AmbientLightPresence {
        didSet { defaults.set(presence.rawValue, forKey: Keys.presence) }
    }
    @Published var soundEnabled: Bool {
        didSet {
            defaults.set(soundEnabled, forKey: Keys.soundEnabled)
            if !soundEnabled { AmbientLightAudio.shared.pauseEngine() }
        }
    }
    @Published var soundVolume: Double {
        didSet { defaults.set(soundVolume, forKey: Keys.soundVolume) }
    }
    @Published var pianoEnabled: Bool {
        didSet { defaults.set(pianoEnabled, forKey: Keys.pianoEnabled) }
    }
    /// 0.0 (sparse, ~2.3s per note) ... 1.0 (lively, ~0.35s per note); default 0.30 (calm, non-intrusive).
    @Published var pianoRate: Double {
        didSet { defaults.set(pianoRate, forKey: Keys.pianoRate) }
    }
    @Published var organEnabled: Bool {
        didSet { defaults.set(organEnabled, forKey: Keys.organEnabled) }
    }
    /// 0.0 (deep warm bass) ... 1.0 (bright ethereal upper harmonics); default 0.42.
    @Published var organTone: Double {
        didSet { defaults.set(organTone, forKey: Keys.organTone) }
    }
    @Published var airEnabled: Bool {
        didSet { defaults.set(airEnabled, forKey: Keys.airEnabled) }
    }
    /// 0.0 (warm night breeze) ... 1.0 (crisp high cosmic air); default 0.45.
    @Published var airBrightness: Double {
        didSet { defaults.set(airBrightness, forKey: Keys.airBrightness) }
    }
    /// Local hour when evening wind-down / sleep entrainment begins (default 21:00).
    @Published var bedtimeStartHour: Int {
        didSet { defaults.set(bedtimeStartHour, forKey: Keys.bedtimeStartHour) }
    }
    /// Normalized position (0...1, 0...1) inside the active screen's visibleFrame.
    @Published var anchorNormalized: CGPoint {
        didSet {
            defaults.set(Double(anchorNormalized.x), forKey: Keys.anchorX)
            defaults.set(Double(anchorNormalized.y), forKey: Keys.anchorY)
        }
    }

    @Published var previewOverride: AmbientLightState? = nil
    @Published private(set) var weights = AmbientLightMoodWeights()
    @Published private(set) var profile = AmbientLightProfile()
    @Published private(set) var isSuspended = false
    @Published private(set) var externalMediaPlaying = false
    @Published private(set) var activeCreature: AmbientLightCreature? = nil
    @Published private(set) var archiveError: String? = nil

    var effectiveWeights: AmbientLightMoodWeights {
        if let previewOverride { return .pure(previewOverride) }
        return weights
    }

    var currentState: AmbientLightState {
        effectiveWeights.dominant
    }

    private let defaults: UserDefaults
    private let directory: URL
    private var fileURL: URL { directory.appendingPathComponent("profile.json") }
    private let writer = DispatchQueue(label: "local.dali.dengzai.ambient-light-save", qos: .utility)

    private var engine = AmbientLightStateEngine()
    private var appSwitchTimestamps: [Date] = []
    private var currentAppBundle: String?
    private var appFocusedSince = Date()
    private var onlineSince = Date()
    private var lastTickAt: Date?
    private var lastPointerLocation: CGPoint?
    private var smoothedPointerSpeed: Double = 0
    private var lastSaveAt = Date.distantPast
    private var suspendReasons = Set<String>()
    private var observations: [(NotificationCenter, NSObjectProtocol)] = []
    private var timer: Timer?
    private var mediaTimer: Timer?
    private var creatureEndWorkItem: DispatchWorkItem?
    private var nextSpontaneousCreatureAt: Date = Date().addingTimeInterval(Double.random(in: 600...1500))
    private var recentCreatures: [AmbientLightCreature] = []
    private var started = false
    private var loaded = false
    private var allowWrites = true

    private static let excludedOverlayBundles: Set<String> = [
        "com.apple.notificationcenterui",
        "com.apple.UserNotificationCenter",
        "com.apple.SecurityAgent",
        "com.apple.LocalAuthentication.UIAgent"
    ]

    init(defaults: UserDefaults = .standard, directory: URL? = nil) {
        self.defaults = defaults
        self.directory = directory ?? DengzaiData.current.directory(.ambientLight)

        if defaults.object(forKey: Keys.enabled) != nil {
            enabled = defaults.bool(forKey: Keys.enabled)
        } else {
            enabled = true
        }
        presence = defaults.string(forKey: Keys.presence).flatMap(AmbientLightPresence.init(rawValue:)) ?? .balanced
        soundEnabled = defaults.object(forKey: Keys.soundEnabled) != nil ? defaults.bool(forKey: Keys.soundEnabled) : false
        soundVolume = defaults.object(forKey: Keys.soundVolume) != nil ? min(max(defaults.double(forKey: Keys.soundVolume), 0), 1) : 0.40
        pianoEnabled = defaults.object(forKey: Keys.pianoEnabled) != nil ? defaults.bool(forKey: Keys.pianoEnabled) : true
        pianoRate = defaults.object(forKey: Keys.pianoRate) != nil ? min(max(defaults.double(forKey: Keys.pianoRate), 0), 1) : 0.30
        organEnabled = defaults.object(forKey: Keys.organEnabled) != nil ? defaults.bool(forKey: Keys.organEnabled) : true
        organTone = defaults.object(forKey: Keys.organTone) != nil ? min(max(defaults.double(forKey: Keys.organTone), 0), 1) : 0.42
        airEnabled = defaults.object(forKey: Keys.airEnabled) != nil ? defaults.bool(forKey: Keys.airEnabled) : true
        airBrightness = defaults.object(forKey: Keys.airBrightness) != nil ? min(max(defaults.double(forKey: Keys.airBrightness), 0), 1) : 0.45
        if defaults.object(forKey: Keys.bedtimeStartHour) != nil {
            bedtimeStartHour = min(max(defaults.integer(forKey: Keys.bedtimeStartHour), 19), 23)
        } else {
            bedtimeStartHour = 21
        }

        if defaults.object(forKey: Keys.anchorX) != nil, defaults.object(forKey: Keys.anchorY) != nil {
            let x = min(max(defaults.double(forKey: Keys.anchorX), 0.02), 0.98)
            let y = min(max(defaults.double(forKey: Keys.anchorY), 0.02), 0.98)
            anchorNormalized = CGPoint(x: x, y: y)
        } else {
            anchorNormalized = Self.defaultAnchor
        }
    }

    func prepare() {
        guard !loaded else { return }
        loaded = true
        loadProfile()
    }

    func start() {
        prepare()
        guard !started else { return }
        started = true
        lastTickAt = Date()
        onlineSince = Date()
        appFocusedSince = Date()
        currentAppBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier

        let workspace = NSWorkspace.shared.notificationCenter
        func observe(_ center: NotificationCenter, _ name: Notification.Name, _ handler: @escaping @MainActor (Notification) -> Void) {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { note in
                MainActor.assumeIsolated { handler(note) }
            }
            observations.append((center, token))
        }

        observe(workspace, NSWorkspace.didActivateApplicationNotification) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.recordAppActivation(bundleID: app?.bundleIdentifier, at: Date())
        }
        observe(workspace, NSWorkspace.willSleepNotification) { [weak self] _ in self?.setSuspended(true, reason: "sleep") }
        observe(workspace, NSWorkspace.didWakeNotification) { [weak self] _ in self?.setSuspended(false, reason: "sleep") }
        observe(workspace, NSWorkspace.screensDidSleepNotification) { [weak self] _ in self?.setSuspended(true, reason: "display") }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { [weak self] _ in self?.setSuspended(false, reason: "display") }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { [weak self] _ in self?.setSuspended(true, reason: "session") }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] _ in self?.setSuspended(false, reason: "session") }

        let distributed = DistributedNotificationCenter.default()
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { [weak self] _ in self?.setSuspended(true, reason: "lock") }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) { [weak self] _ in self?.setSuspended(false, reason: "lock") }

        if CGDisplayIsAsleep(CGMainDisplayID()) != 0 { suspendReasons.insert("display") }
        if let session = CGSessionCopyCurrentDictionary() as? [String: Any] {
            if session["CGSSessionScreenIsLocked"] as? Bool == true { suspendReasons.insert("lock") }
            if session[kCGSessionOnConsoleKey as String] as? Bool == false { suspendReasons.insert("session") }
        }
        isSuspended = !suspendReasons.isEmpty

        let t = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sampleTick() }
        }
        t.tolerance = 0.4
        timer = t

        let mt = Timer.scheduledTimer(withTimeInterval: 0.9, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshExternalMediaState() }
        }
        mt.tolerance = 0.2
        mediaTimer = mt

        sampleTick()
        refreshExternalMediaState()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        mediaTimer?.invalidate()
        mediaTimer = nil
        creatureEndWorkItem?.cancel()
        creatureEndWorkItem = nil
        activeCreature = nil
        externalMediaPlaying = false
        for (center, token) in observations { center.removeObserver(token) }
        observations.removeAll()
        started = false
        saveProfileNow()
    }

    private func refreshExternalMediaState() {
        guard !isSuspended else {
            if externalMediaPlaying { externalMediaPlaying = false }
            return
        }
        let playing = AppleMusicStore.shared.snapshot.playing || Self.detectExternalAudioOutput()
        if externalMediaPlaying != playing {
            externalMediaPlaying = playing
            if playing {
                AmbientLightAudio.shared.pauseEngine()
                clearActiveCreature()
            }
        }
    }

    /// Triggers a spontaneous or preview DNA constellation morph into one of 20 Earth creatures.
    func triggerRandomCreatureMorph(duration: TimeInterval = 11.5) {
        guard !externalMediaPlaying else { return }
        let pool = AmbientLightCreature.allCases.filter { !recentCreatures.contains($0) }
        let chosen = (pool.isEmpty ? AmbientLightCreature.allCases : pool).randomElement() ?? .cat
        recentCreatures.append(chosen)
        if recentCreatures.count > 4 { recentCreatures.removeFirst() }

        creatureEndWorkItem?.cancel()
        activeCreature = chosen
        if !enabled { enabled = true }
        nextSpontaneousCreatureAt = Date().addingTimeInterval(Double.random(in: 600...1500))

        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.activeCreature = nil
            }
        }
        creatureEndWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    func clearActiveCreature() {
        creatureEndWorkItem?.cancel()
        creatureEndWorkItem = nil
        if activeCreature != nil { activeCreature = nil }
    }

    /// Zero-permission CoreAudio check: returns true if any process other than Dengzai itself is outputting audio.
    private static func detectExternalAudioOutput() -> Bool {
        if #available(macOS 14.2, *) {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyProcessObjectList,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var size: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr,
                  size > 0 else { return false }
            let count = Int(size) / MemoryLayout<AudioObjectID>.size
            var objects = [AudioObjectID](repeating: 0, count: count)
            guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &objects) == noErr else {
                return false
            }
            let selfPID = getpid()
            for obj in objects {
                var runAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioProcessPropertyIsRunningOutput,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                var running: UInt32 = 0
                var runSize = UInt32(MemoryLayout<UInt32>.size)
                guard AudioObjectGetPropertyData(obj, &runAddr, 0, nil, &runSize, &running) == noErr,
                      running != 0 else { continue }
                var pidAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioProcessPropertyPID,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                var pid: pid_t = 0
                var pidSize = UInt32(MemoryLayout<pid_t>.size)
                if AudioObjectGetPropertyData(obj, &pidAddr, 0, nil, &pidSize, &pid) == noErr, pid != selfPID {
                    return true
                }
            }
        }
        return false
    }

    func resetAnchor() {
        anchorNormalized = Self.defaultAnchor
    }

    func resetMemory() {
        profile = AmbientLightProfile()
        archiveError = nil
        allowWrites = true
        saveProfileNow()
    }

    func recordAppActivation(bundleID: String?, at now: Date) {
        guard let bundleID, !Self.excludedOverlayBundles.contains(bundleID) else { return }
        guard bundleID != currentAppBundle else { return }
        currentAppBundle = bundleID
        appFocusedSince = now
        appSwitchTimestamps.append(now)
        pruneSwitchWindow(before: now.addingTimeInterval(-60))
    }

    func setSuspended(_ suspended: Bool, reason: String) {
        if suspended {
            suspendReasons.insert(reason)
            saveProfileNow()
        } else {
            suspendReasons.remove(reason)
            if suspendReasons.isEmpty {
                lastTickAt = Date()
                onlineSince = Date()
            }
        }
        let next = !suspendReasons.isEmpty
        if isSuspended != next { isSuspended = next }
    }

    private func pruneSwitchWindow(before cutoff: Date) {
        appSwitchTimestamps.removeAll { $0 < cutoff }
    }

    private func sampleTick() {
        guard !isSuspended else { return }
        let now = Date()
        let dt = min(10.0, max(0.5, now.timeIntervalSince(lastTickAt ?? now)))
        lastTickAt = now
        pruneSwitchWindow(before: now.addingTimeInterval(-60))

        // Zero-permission idle seconds since last hardware input.
        let idleSeconds = CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: CGEventType(rawValue: UInt32.max)!
        )
        if idleSeconds > 300 {
            onlineSince = now
        }

        // Zero-permission coarse pointer velocity estimate.
        let pointer = NSEvent.mouseLocation
        if let previous = lastPointerLocation {
            let speed = hypot(pointer.x - previous.x, pointer.y - previous.y) / dt
            smoothedPointerSpeed = smoothedPointerSpeed * 0.65 + speed * 0.35
        }
        lastPointerLocation = pointer

        let signals = AmbientLightSignals(
            now: now,
            appSwitchesInLastMinute: appSwitchTimestamps.count,
            continuousFocusSeconds: max(0, now.timeIntervalSince(appFocusedSince)),
            idleSeconds: max(0, idleSeconds),
            pointerSpeedPtPerSec: smoothedPointerSpeed,
            continuousOnlineSeconds: max(0, now.timeIntervalSince(onlineSince))
        )

        weights = engine.evaluate(signals: signals, dt: dt, bedtimeStartHour: bedtimeStartHour)

        let lateNight = AmbientLightStateEngine.lateNightWeight(at: now, bedtimeStartHour: bedtimeStartHour)
        profile.recordSample(duration: dt, state: weights.dominant, lateNightWeight: lateNight, at: now)

        // Spontaneous DNA creature morph every ~10-25 minutes while calmly active and not playing media.
        if activeCreature == nil,
           !externalMediaPlaying,
           enabled,
           previewOverride == nil,
           weights.dominant != .idle,
           weights.dominant != .restless,
           now >= nextSpontaneousCreatureAt {
            triggerRandomCreatureMorph()
        }

        if now.timeIntervalSince(lastSaveAt) >= 300 {
            saveProfileAsync()
        }
    }

    // MARK: - Persistence

    func loadProfile() {
        let url = fileURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            allowWrites = true
            archiveError = nil
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode(AmbientLightProfile.self, from: data)
            if decoded.version > AmbientLightProfile.currentVersion {
                allowWrites = false
                archiveError = "记忆文件版本较新，已保留原文件并暂停写入。"
                return
            }
            profile = decoded
            allowWrites = true
            archiveError = nil
        } catch {
            allowWrites = false
            archiveError = "记忆文件读取失败，已保留原文件。"
        }
    }

    func saveProfileAsync() {
        guard allowWrites else { return }
        let snapshot = profile
        let dir = directory
        let url = fileURL
        lastSaveAt = Date()
        writer.async {
            try? Self.writeProfile(snapshot, directory: dir, fileURL: url)
        }
    }

    func saveProfileNow() {
        guard allowWrites else { return }
        let snapshot = profile
        let dir = directory
        let url = fileURL
        lastSaveAt = Date()
        writer.sync {
            try? Self.writeProfile(snapshot, directory: dir, fileURL: url)
        }
    }

    private nonisolated static func writeProfile(_ profile: AmbientLightProfile, directory: URL, fileURL: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(profile)
        try data.write(to: fileURL, options: .atomic)
    }
}
