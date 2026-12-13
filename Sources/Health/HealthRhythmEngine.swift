import Foundation

// MARK: - Configuration & Snapshot Models

struct HealthRhythmConfig: Equatable, Sendable {
    var startMinute: Int
    var endMinute: Int
    var skipLunch: Bool
    var pausedUntil: Date?
    var hydrationEnabled: Bool
    var hydrationIntervalMinutes: Int
    var edgeLightEnabled: Bool
    var lookFarEnabled: Bool
    var lookFarIntervalMinutes: Int
    var standUpEnabled: Bool
    var standUpIntervalMinutes: Int
    var deepBreathEnabled: Bool
    var deepBreathIntervalMinutes: Int
    var hideInFullscreen: Bool
    var showsToast: Bool
    var pace: HealthReminderPace

    func isSceneEnabled(_ scene: EdgeLightScene) -> Bool {
        switch scene {
        case .hydration: return hydrationEnabled
        case .lookFar: return edgeLightEnabled && lookFarEnabled
        case .standUp: return edgeLightEnabled && standUpEnabled
        case .deepBreath: return edgeLightEnabled && deepBreathEnabled
        }
    }

    var anySceneEnabled: Bool {
        EdgeLightScene.allCases.contains { isSceneEnabled($0) }
    }

    func baseIntervalSeconds(for scene: EdgeLightScene) -> TimeInterval {
        switch scene {
        case .hydration: return TimeInterval(max(15, hydrationIntervalMinutes) * 60)
        case .lookFar: return TimeInterval(max(5, lookFarIntervalMinutes) * 60)
        case .standUp: return TimeInterval(max(10, standUpIntervalMinutes) * 60)
        case .deepBreath: return TimeInterval(max(10, deepBreathIntervalMinutes) * 60)
        }
    }
}

struct HealthRhythmInput: Sendable {
    var now: Date
    var idleSeconds: TimeInterval
    var isFullscreen: Bool
    var isLockedOrAsleep: Bool
    var lastDrinkAt: Date?
}

enum HealthReminderPresentation: Equatable, Sendable {
    case edgeLightOnly
    case toastOnly
    case edgeLightAndToast
}

struct HealthReminderEvent: Equatable, Sendable {
    let scenes: [EdgeLightScene]
    let primaryScene: EdgeLightScene
    let presentation: HealthReminderPresentation
    let headline: String
    let detail: String
    let doneHeadline: String
    let doneDetail: String
    let actionTitle: String
    let duration: TimeInterval

    var includesHydration: Bool {
        scenes.contains(.hydration)
    }

    var isMerged: Bool {
        scenes.count > 1
    }
}

enum HealthRhythmStatus: Equatable, Sendable {
    case disabled
    case pausedToday
    case lunchBreak
    case outsideWindow
    case away
    case upcoming(scene: EdgeLightScene, remainingSeconds: TimeInterval)
}

// MARK: - Pure Adaptive Health Rhythm Engine

struct HealthRhythmEngine {
    static let lunchStartMinute = 12 * 60
    static let lunchEndMinute = 13 * 60 + 30
    static let activeTypingThreshold: TimeInterval = 3.0
    static let awayIdleThreshold: TimeInterval = 120.0
    static let returnBufferDuration: TimeInterval = 120.0
    static let lookFarResetAwayThreshold: TimeInterval = 180.0
    static let standUpResetAwayThreshold: TimeInterval = 300.0
    static let deepBreathResetAwayThreshold: TimeInterval = 600.0

    private(set) var lastTickAt: Date?
    private(set) var hydrationAnchorAt: Date?
    private(set) var hydrationSnoozeUntil: Date?
    private(set) var continuousEyeSeconds: TimeInterval = 0
    private(set) var seatedActiveSeconds: TimeInterval = 0
    private(set) var breathWorkSeconds: TimeInterval = 0

    private(set) var awayStartedAt: Date?
    private(set) var quietStartedAt: Date?
    private(set) var returnBufferUntil: Date?
    private(set) var lastReminderAt: Date?

    private(set) var deferralCount: [EdgeLightScene: Int] = [:]
    private(set) var consecutiveIgnores: [EdgeLightScene: Int] = [:]
    private var copyRotationIndex: Int = 0
    private var trackedDayKey: String?
    private let calendar: Calendar

    init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    // MARK: - Lifecycle & User Actions

    mutating func resetSession(at now: Date) {
        lastTickAt = now
        hydrationAnchorAt = now
        hydrationSnoozeUntil = nil
        continuousEyeSeconds = 0
        seatedActiveSeconds = 0
        breathWorkSeconds = 0
        awayStartedAt = nil
        quietStartedAt = nil
        returnBufferUntil = nil
        trackedDayKey = dayKey(for: now)
    }

    mutating func handleSleepOrLock(at now: Date) {
        if awayStartedAt == nil {
            awayStartedAt = now
        }
        lastTickAt = now
    }

    mutating func handleWakeOrUnlock(at now: Date) {
        let awayDuration: TimeInterval
        if let started = awayStartedAt {
            awayDuration = max(0, now.timeIntervalSince(started))
        } else if let last = lastTickAt {
            awayDuration = max(0, now.timeIntervalSince(last))
        } else {
            awayDuration = Self.deepBreathResetAwayThreshold
        }
        applyAwayResets(awayDuration: awayDuration)
        awayStartedAt = nil
        returnBufferUntil = now.addingTimeInterval(Self.returnBufferDuration)
        lastTickAt = now
    }

    mutating func recordDrink(at now: Date) {
        hydrationAnchorAt = now
        hydrationSnoozeUntil = nil
        consecutiveIgnores[.hydration] = 0
        deferralCount[.hydration] = 0
    }

    mutating func snoozeHydration(minutes: Int, at now: Date) {
        let duration = TimeInterval(max(1, minutes) * 60)
        hydrationSnoozeUntil = now.addingTimeInterval(duration)
        hydrationAnchorAt = now
    }

    mutating func acknowledge(scenes: [EdgeLightScene], at now: Date) {
        for scene in scenes {
            consecutiveIgnores[scene] = 0
            deferralCount[scene] = 0
            switch scene {
            case .hydration:
                break // Hydration drink count & anchor are updated via recordDrink(at:)
            case .lookFar:
                continuousEyeSeconds = 0
            case .standUp:
                seatedActiveSeconds = 0
            case .deepBreath:
                breathWorkSeconds = 0
            }
        }
        lastTickAt = max(lastTickAt ?? now, now)
    }

    mutating func markIgnored(scenes: [EdgeLightScene]) {
        for scene in scenes {
            let current = consecutiveIgnores[scene] ?? 0
            consecutiveIgnores[scene] = min(5, current + 1)
        }
    }

    func backoffMultiplier(for scene: EdgeLightScene) -> Double {
        let ignores = consecutiveIgnores[scene] ?? 0
        switch ignores {
        case 0, 1: return 1.0
        case 2: return 1.25
        default: return 1.5
        }
    }

    func effectiveIntervalSeconds(for scene: EdgeLightScene, config: HealthRhythmConfig) -> TimeInterval {
        config.baseIntervalSeconds(for: scene) * backoffMultiplier(for: scene)
    }

    // MARK: - Main Tick

    mutating func tick(input: HealthRhythmInput, config: HealthRhythmConfig) -> HealthReminderEvent? {
        let now = input.now
        let today = dayKey(for: now)
        if trackedDayKey != today {
            trackedDayKey = today
            continuousEyeSeconds = 0
            seatedActiveSeconds = 0
            breathWorkSeconds = 0
            hydrationAnchorAt = input.lastDrinkAt ?? now
            hydrationSnoozeUntil = nil
            awayStartedAt = nil
            quietStartedAt = nil
            returnBufferUntil = nil
            lastReminderAt = nil
            deferralCount.removeAll()
            consecutiveIgnores.removeAll()
            lastTickAt = now
            return nil
        }

        // Sync hydration anchor if the user drank outside the engine (e.g. Clock view or URL scheme)
        if let lastDrink = input.lastDrinkAt {
            if hydrationAnchorAt == nil || lastDrink > hydrationAnchorAt! {
                hydrationAnchorAt = lastDrink
                hydrationSnoozeUntil = nil
                consecutiveIgnores[.hydration] = 0
                deferralCount[.hydration] = 0
            }
        } else if hydrationAnchorAt == nil {
            hydrationAnchorAt = now
        }

        let rawDelta: TimeInterval
        if let prev = lastTickAt {
            if now < prev {
                // Backward clock skew (NTP / timezone adjustment): clamp future timestamps to prevent softlocks
                if let lastRem = lastReminderAt, lastRem > now { lastReminderAt = nil }
                if let buffer = returnBufferUntil, buffer.timeIntervalSince(now) > Self.returnBufferDuration {
                    returnBufferUntil = now.addingTimeInterval(Self.returnBufferDuration)
                }
                if let anchor = hydrationAnchorAt, anchor > now { hydrationAnchorAt = now }
                if let qStart = quietStartedAt, qStart > now { quietStartedAt = now }
                if let aStart = awayStartedAt, aStart > now { awayStartedAt = now }
                rawDelta = 0
            } else {
                rawDelta = now.timeIntervalSince(prev)
            }
        } else {
            rawDelta = 0
        }
        lastTickAt = now

        // Large time jump (e.g. sudden sleep without notification) -> treat as away, never backfill
        if rawDelta >= Self.awayIdleThreshold {
            applyAwayResets(awayDuration: rawDelta)
            awayStartedAt = nil
            returnBufferUntil = now.addingTimeInterval(Self.returnBufferDuration)
            return nil
        }

        guard config.anySceneEnabled else { return nil }

        // 1. Unified quiet-period check (paused, outside active hours, lunch break)
        if isPaused(at: now, config: config) || isOutsideActiveHours(at: now, config: config) || isInLunchBreak(at: now, config: config) {
            if quietStartedAt == nil {
                quietStartedAt = now
            }
            let quietDuration = now.timeIntervalSince(quietStartedAt!)
            applyAwayResets(awayDuration: quietDuration)
            return nil
        } else if let qStart = quietStartedAt {
            let quietDuration = max(0, now.timeIntervalSince(qStart))
            applyAwayResets(awayDuration: quietDuration)
            quietStartedAt = nil
            if quietDuration >= Self.awayIdleThreshold {
                // Returning from lunch or starting a new window: reset hydration anchor if it was stale before the break
                if let anchor = hydrationAnchorAt, now.timeIntervalSince(anchor) > effectiveIntervalSeconds(for: .hydration, config: config) {
                    hydrationAnchorAt = now.addingTimeInterval(-effectiveIntervalSeconds(for: .hydration, config: config) * 0.5)
                }
                returnBufferUntil = now.addingTimeInterval(Self.returnBufferDuration)
                return nil
            }
        }

        // 2. Away / Lock / Sleep check
        let isAway = input.isLockedOrAsleep || input.idleSeconds >= Self.awayIdleThreshold
        if isAway {
            if awayStartedAt == nil {
                // Backdate by idleSeconds if idle already accumulated
                let idleBackdate = input.isLockedOrAsleep ? 0 : min(input.idleSeconds, 3600)
                awayStartedAt = now.addingTimeInterval(-idleBackdate)
            }
            let awayDuration = max(input.idleSeconds, now.timeIntervalSince(awayStartedAt!))
            applyAwayResets(awayDuration: awayDuration)
            return nil
        } else if let aStart = awayStartedAt {
            let awayDuration = max(0, now.timeIntervalSince(aStart))
            applyAwayResets(awayDuration: awayDuration)
            awayStartedAt = nil
            returnBufferUntil = now.addingTimeInterval(Self.returnBufferDuration)
            return nil
        }

        // 3. Advance behavior-based active timers
        if rawDelta > 0 {
            if config.isSceneEnabled(.lookFar) {
                continuousEyeSeconds += rawDelta
            } else {
                continuousEyeSeconds = 0
            }
            if config.isSceneEnabled(.standUp) {
                seatedActiveSeconds += rawDelta
            } else {
                seatedActiveSeconds = 0
            }
            if config.isSceneEnabled(.deepBreath) {
                breathWorkSeconds += rawDelta
            } else {
                breathWorkSeconds = 0
            }
        }

        // 4. Return buffer (do not interrupt immediately after unlock/return)
        if let bufferUntil = returnBufferUntil, now < bufferUntil {
            return nil
        }

        // 5. Fullscreen guard (skip without building debt)
        if config.hideInFullscreen && input.isFullscreen {
            return nil
        }

        // 6. Global cooldown check
        if let lastRem = lastReminderAt, now.timeIntervalSince(lastRem) < config.pace.cooldownSeconds {
            // Track deferrals for scenes that are already due so they get priority once cooldown lifts
            for scene in EdgeLightScene.allCases where config.isSceneEnabled(scene) {
                if remainingSeconds(for: scene, at: now, config: config) <= 0 {
                    deferralCount[scene] = min(10, (deferralCount[scene] ?? 0) + 1)
                }
            }
            return nil
        }

        // 7. Determine due scenes and check natural pause / typing window
        let dueScenes = EdgeLightScene.allCases.filter { scene in
            config.isSceneEnabled(scene) && remainingSeconds(for: scene, at: now, config: config) <= 0
        }
        guard !dueScenes.isEmpty else { return nil }

        let isActivelyTyping = input.idleSeconds < Self.activeTypingThreshold
        if isActivelyTyping {
            let anyPastGrace = dueScenes.contains { scene in
                let overdue = -remainingSeconds(for: scene, at: now, config: config)
                return overdue >= graceWindowSeconds(for: scene)
            }
            if !anyPastGrace {
                return nil
            }
        }

        // 8. Smart Merge: gather all enabled scenes that are due OR within the pace's merge window
        let mergeWindow = config.pace.mergeWindowSeconds
        let candidates = EdgeLightScene.allCases.filter { scene in
            guard config.isSceneEnabled(scene) else { return false }
            return remainingSeconds(for: scene, at: now, config: config) <= mergeWindow
        }

        let sortedScenes = candidates.sorted { lhs, rhs in
            priorityScore(for: lhs, at: now, config: config) > priorityScore(for: rhs, at: now, config: config)
        }
        guard let primary = sortedScenes.first else { return nil }

        // 9. Reset timers for all merged scenes (never auto-records drink!)
        for scene in sortedScenes {
            deferralCount[scene] = 0
            switch scene {
            case .hydration:
                hydrationAnchorAt = now
                hydrationSnoozeUntil = nil
            case .lookFar:
                continuousEyeSeconds = 0
            case .standUp:
                seatedActiveSeconds = 0
            case .deepBreath:
                breathWorkSeconds = 0
            }
        }
        lastReminderAt = now

        let event = buildEvent(scenes: sortedScenes, primary: primary, config: config, variant: copyRotationIndex)
        copyRotationIndex &+= 1
        return event
    }

    // MARK: - Status & Remaining Time Queries

    func status(at now: Date, idleSeconds: TimeInterval, isLockedOrAsleep: Bool, config: HealthRhythmConfig) -> HealthRhythmStatus {
        guard config.anySceneEnabled else { return .disabled }
        if isPaused(at: now, config: config) { return .pausedToday }
        if isOutsideActiveHours(at: now, config: config) { return .outsideWindow }
        if isInLunchBreak(at: now, config: config) { return .lunchBreak }
        if isLockedOrAsleep || idleSeconds >= Self.awayIdleThreshold { return .away }

        var earliest: (scene: EdgeLightScene, remaining: TimeInterval)?
        for scene in EdgeLightScene.allCases where config.isSceneEnabled(scene) {
            var rem = max(0, remainingSeconds(for: scene, at: now, config: config))
            if let lastRem = lastReminderAt {
                let cooldownRem = max(0, config.pace.cooldownSeconds - now.timeIntervalSince(lastRem))
                rem = max(rem, cooldownRem)
            }
            if let bufferUntil = returnBufferUntil, bufferUntil > now {
                rem = max(rem, bufferUntil.timeIntervalSince(now))
            }
            if earliest == nil || rem < earliest!.remaining {
                earliest = (scene, rem)
            }
        }
        if let earliest {
            return .upcoming(scene: earliest.scene, remainingSeconds: earliest.remaining)
        }
        return .disabled
    }

    func remainingSeconds(for scene: EdgeLightScene, at now: Date, config: HealthRhythmConfig) -> TimeInterval {
        let interval = effectiveIntervalSeconds(for: scene, config: config)
        switch scene {
        case .hydration:
            if let snooze = hydrationSnoozeUntil {
                return snooze.timeIntervalSince(now)
            }
            let anchor = hydrationAnchorAt ?? now
            return interval - max(0, now.timeIntervalSince(anchor))
        case .lookFar:
            return interval - continuousEyeSeconds
        case .standUp:
            return interval - seatedActiveSeconds
        case .deepBreath:
            return interval - breathWorkSeconds
        }
    }

    // MARK: - Helpers

    private mutating func applyAwayResets(awayDuration: TimeInterval) {
        if awayDuration >= Self.lookFarResetAwayThreshold {
            continuousEyeSeconds = 0
        }
        if awayDuration >= Self.standUpResetAwayThreshold {
            seatedActiveSeconds = 0
        }
        if awayDuration >= Self.deepBreathResetAwayThreshold {
            breathWorkSeconds = 0
        }
    }

    private func isPaused(at now: Date, config: HealthRhythmConfig) -> Bool {
        guard let until = config.pausedUntil else { return false }
        return until > now
    }

    private func isOutsideActiveHours(at now: Date, config: HealthRhythmConfig) -> Bool {
        let m = minuteOfDay(for: now)
        return m < config.startMinute || m >= config.endMinute
    }

    private func isInLunchBreak(at now: Date, config: HealthRhythmConfig) -> Bool {
        guard config.skipLunch else { return false }
        let m = minuteOfDay(for: now)
        return m >= Self.lunchStartMinute && m < Self.lunchEndMinute
    }

    private func minuteOfDay(for date: Date) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private func dayKey(for date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private func graceWindowSeconds(for scene: EdgeLightScene) -> TimeInterval {
        switch scene {
        case .lookFar: return 5 * 60
        case .hydration, .standUp, .deepBreath: return 10 * 60
        }
    }

    private func priorityScore(for scene: EdgeLightScene, at now: Date, config: HealthRhythmConfig) -> Double {
        let base: Double = switch scene {
        case .hydration: 40
        case .standUp: 30
        case .lookFar: 20
        case .deepBreath: 10
        }
        let rem = remainingSeconds(for: scene, at: now, config: config)
        let dueBonus: Double = rem <= 0 ? 15 : 0
        let deferralBonus = Double(deferralCount[scene] ?? 0) * 12
        return base + dueBonus + deferralBonus
    }

    private func resolvePresentation(scenes: [EdgeLightScene], primary: EdgeLightScene, config: HealthRhythmConfig) -> HealthReminderPresentation {
        let hasHydration = scenes.contains(.hydration)
        if !config.edgeLightEnabled {
            return .toastOnly
        }
        if hasHydration {
            return .edgeLightAndToast
        }
        switch config.pace {
        case .gentle:
            return .edgeLightOnly
        case .balanced:
            if scenes.count == 1 && primary == .deepBreath {
                return .edgeLightOnly
            }
            return config.showsToast ? .edgeLightAndToast : .edgeLightOnly
        case .proactive:
            return config.showsToast ? .edgeLightAndToast : .edgeLightOnly
        }
    }

    private func buildEvent(scenes: [EdgeLightScene], primary: EdgeLightScene, config: HealthRhythmConfig, variant: Int) -> HealthReminderEvent {
        let presentation = resolvePresentation(scenes: scenes, primary: primary, config: config)
        let set = Set(scenes)
        let copy = HealthReminderCopy.compose(scenes: set, primary: primary, variant: variant)
        let duration = scenes.map(\.defaultDuration).max() ?? primary.defaultDuration

        return HealthReminderEvent(
            scenes: scenes,
            primaryScene: primary,
            presentation: presentation,
            headline: copy.headline,
            detail: copy.detail,
            doneHeadline: copy.doneHeadline,
            doneDetail: copy.doneDetail,
            actionTitle: copy.actionTitle,
            duration: duration
        )
    }
}

// MARK: - Natural Merged & Rotating Copy

struct HealthReminderCopy: Equatable, Sendable {
    let headline: String
    let detail: String
    let doneHeadline: String
    let doneDetail: String
    let actionTitle: String

    static func compose(scenes: Set<EdgeLightScene>, primary: EdgeLightScene, variant: Int) -> HealthReminderCopy {
        let idx = abs(variant)

        if scenes.count >= 3 {
            let headlines = [
                L("忙了一阵了，起来休息一下吧"),
                L("告一段落，起身歇一歇吧")
            ]
            let details = [
                scenes.contains(.hydration)
                    ? L("站起来走走，看看远处再喝口水")
                    : L("离开屏幕片刻，伸展肩颈看看远处")
            ]
            return HealthReminderCopy(
                headline: headlines[idx % headlines.count],
                detail: details[0],
                doneHeadline: scenes.contains(.hydration) ? L("已休息并补水") : L("已完成休息"),
                doneDetail: L("状态已刷新，继续专注"),
                actionTitle: scenes.contains(.hydration) ? L("喝了") : L("休息好了")
            )
        }

        if scenes.count == 2 {
            if scenes.contains(.hydration) && scenes.contains(.standUp) {
                let headlines = [L("起来走走，顺便接杯水吧"), L("起身伸展一下，顺手喝口水")]
                return HealthReminderCopy(
                    headline: headlines[idx % headlines.count],
                    detail: L("活动肩颈，顺便补充水分"),
                    doneHeadline: L("已起身并喝水"),
                    doneDetail: L("身体重新充满活力"),
                    actionTitle: L("喝了")
                )
            }
            if scenes.contains(.lookFar) && scenes.contains(.deepBreath) {
                let headlines = [L("看看窗外，慢慢呼吸"), L("远眺片刻，顺便缓口气")]
                return HealthReminderCopy(
                    headline: headlines[idx % headlines.count],
                    detail: L("眺望远处 20 秒，放慢呼吸节拍"),
                    doneHeadline: L("已放松身心"),
                    doneDetail: L("眼睛和呼吸都舒缓下来了"),
                    actionTitle: L("好了")
                )
            }
            if scenes.contains(.standUp) && scenes.contains(.lookFar) {
                let headlines = [L("站起来，去窗边看看远处"), L("起身走两步，让眼睛歇歇")]
                return HealthReminderCopy(
                    headline: headlines[idx % headlines.count],
                    detail: L("离开座位伸展，同时眺望远处"),
                    doneHeadline: L("已起身远眺"),
                    doneDetail: L("身体和眼睛都放松好了"),
                    actionTitle: L("站起来了")
                )
            }
            if scenes.contains(.hydration) && scenes.contains(.lookFar) {
                let headlines = [L("喝口水，让眼睛也歇一歇"), L("润润喉，顺便看看远处")]
                return HealthReminderCopy(
                    headline: headlines[idx % headlines.count],
                    detail: L("喝一口水，眺望远处放松眼睛"),
                    doneHeadline: L("已喝水并护眼"),
                    doneDetail: L("继续保持好状态"),
                    actionTitle: L("喝了")
                )
            }
            if scenes.contains(.hydration) && scenes.contains(.deepBreath) {
                let headlines = [L("喝口水，顺便慢慢呼吸"), L("歇口气，喝水缓一缓")]
                return HealthReminderCopy(
                    headline: headlines[idx % headlines.count],
                    detail: L("补充水分，跟着光环深呼吸"),
                    doneHeadline: L("已补水并深呼吸"),
                    doneDetail: L("心率平稳，继续专注"),
                    actionTitle: L("喝了")
                )
            }
            if scenes.contains(.standUp) && scenes.contains(.deepBreath) {
                let headlines = [L("起来伸个懒腰，深呼吸一下"), L("站起来活动下，顺便缓口气")]
                return HealthReminderCopy(
                    headline: headlines[idx % headlines.count],
                    detail: L("起身舒展肩颈，做两次深呼吸"),
                    doneHeadline: L("已起身并深呼吸"),
                    doneDetail: L("精神焕发，继续专注"),
                    actionTitle: L("站起来了")
                )
            }
        }

        // Single-scene natural rotating copy
        switch primary {
        case .hydration:
            let headlines = [L("该喝口水啦"), L("要不要喝口水？"), L("歇口气，喝杯水吧")]
            return HealthReminderCopy(
                headline: headlines[idx % headlines.count],
                detail: L("歇口气，喝一口水"),
                doneHeadline: L("已喝水"),
                doneDetail: L("水分已补充"),
                actionTitle: L("喝了")
            )
        case .lookFar:
            let headlines = [L("抬头看远处"), L("让眼睛歇一歇"), L("看看窗外吧")]
            return HealthReminderCopy(
                headline: headlines[idx % headlines.count],
                detail: L("眺望远处 20 秒，放松眼睛"),
                doneHeadline: L("眼睛放松好了"),
                doneDetail: L("继续保持好状态"),
                actionTitle: L("好了")
            )
        case .standUp:
            let headlines = [L("起来活动一下"), L("坐久了，站起来走走"), L("起身伸个懒腰吧")]
            return HealthReminderCopy(
                headline: headlines[idx % headlines.count],
                detail: L("站起来伸展一下肩颈"),
                doneHeadline: L("已起身活动"),
                doneDetail: L("身体重新充满活力"),
                actionTitle: L("站起来了")
            )
        case .deepBreath:
            let headlines = [L("跟着光环深呼吸"), L("停一停，慢慢呼吸"), L("深呼吸，放松一下")]
            return HealthReminderCopy(
                headline: headlines[idx % headlines.count],
                detail: L("放慢呼吸节拍，放松肩颈"),
                doneHeadline: L("已完成深呼吸"),
                doneDetail: L("心率平稳，继续专注"),
                actionTitle: L("完成")
            )
        }
    }
}
