import Foundation
import Combine

/// A color theme: the card's base gradient plus the accent/glow color.
/// (The change flashes — teal minute, orange hour, violet nudge — stay constant
/// so their meaning is always recognizable.)
struct ClockTheme {
    let name: String
    let baseTop: UInt
    let baseBottom: UInt
    let glow: UInt
    var isPhosphor: Bool { name == "Phosphor" }
}

let clockThemes: [ClockTheme] = [
    .init(name: "Indigo",   baseTop: 0x1A1A2E, baseBottom: 0x16213E, glow: 0x00F5D4),
    .init(name: "Midnight", baseTop: 0x0D1B2A, baseBottom: 0x1B263B, glow: 0xE0AAFF),
    .init(name: "Forest",   baseTop: 0x1B2A1B, baseBottom: 0x14241C, glow: 0x95D5B2),
    .init(name: "Slate",    baseTop: 0x2B2D42, baseBottom: 0x1D1E2C, glow: 0x8ECAE6),
    .init(name: "Crimson",  baseTop: 0x2A0E0E, baseBottom: 0x1A0606, glow: 0xFF6B6B),
    .init(name: "Phosphor", baseTop: 0x050b07, baseBottom: 0x08120b, glow: 0x74DC8F),
]

/// Clock face size presets.
enum ClockSize: Int, CaseIterable {
    case small, medium, large
    var scale: Double { [Self.small: 0.8, .medium: 1.0, .large: 1.3][self]! }
    var label: String { [Self.small: "小", .medium: "中", .large: "大"][self]! }
}

/// How strong the change flashes are.
enum FlashIntensity: Int, CaseIterable {
    case subtle, normal, strong
    var scale: Double { [Self.subtle: 0.55, .normal: 0.85, .strong: 1.0][self]! }
    var label: String { [Self.subtle: "轻", .normal: "标准", .strong: "强"][self]! }
}

/// Which numerals the face shows. Time Timer research: pure visual depletion
/// (no numbers) is easier to *feel* for time-blind users.
enum NumberVisibility: Int, CaseIterable {
    case full, hideSeconds, hideAll
    var label: String {
        [Self.full: "全部显示", .hideSeconds: "隐藏秒数", .hideAll: "隐藏全部数字"][self]!
    }
}

/// How remaining time is drawn — a perimeter ring or a Time Timer-style disk.
enum DepletionStyle: Int, CaseIterable {
    case ring, disk
    var label: String { [Self.ring: "圆环", .disk: "圆盘"][self]! }
}

enum DialAppearance: Int, CaseIterable {
    case classicWhite, themed
    var label: String { self == .classicWhite ? "白底红盘" : "跟随主题" }
}

enum ClockFontStyle: Int, CaseIterable {
    case rounded, digital
    var label: String { self == .rounded ? "圆润" : "电子数码" }
}

/// Holds the current time, user preferences (persisted), and the session timer.
final class ClockModel: ObservableObject {
    @Published var date = Date()
    private(set) var nextNudgeDate: Date?

    // MARK: Preferences (persisted in UserDefaults)
    @Published var muted: Bool                { didSet { save() } }
    @Published var nudgeInterval: Int         { didSet { nextNudgeDate = nudgeInterval > 0 ? Date().addingTimeInterval(Double(nudgeInterval * 60)) : nil; save() } }
    @Published var use24Hour: Bool            { didSet { save() } }
    @Published var dialAppearance: DialAppearance { didSet { save() } }
    @Published var fontStyle: ClockFontStyle { didSet { save() } }
    @Published var size: ClockSize            { didSet { save() } }
    @Published var intensity: FlashIntensity  { didSet { save() } }
    @Published var autoMuteInCalls: Bool      { didSet { save() } }
    @Published var showElapsed: Bool          { didSet { save() } }
    @Published var themeIndex: Int            { didSet { save() } }
    @Published var showDepletion: Bool        { didSet { save() } }
    @Published var numberVisibilityRaw: Int   { didSet { save() } }
    @Published var depletionStyleRaw: Int     { didSet { save() } }
    @Published var calmMode: Bool             { didSet { save() } }
    @Published var timeTimerMode: Bool        { didSet { save() } }

    var theme: ClockTheme { clockThemes[min(max(0, themeIndex), clockThemes.count - 1)] }
    var numberVisibility: NumberVisibility { numberVisibilityRaw == NumberVisibility.hideAll.rawValue ? .hideSeconds : NumberVisibility(rawValue: numberVisibilityRaw) ?? .full }
    var depletionStyle: DepletionStyle { DepletionStyle(rawValue: depletionStyleRaw) ?? .ring }

    // MARK: Animation triggers (view watches these)
    @Published var minuteTick = 0
    @Published var hourTick = 0
    @Published var nudgeTick = 0

    // MARK: Session ("time sitting")
    @Published var sessionStart = Date()
    @Published var elapsedText = "0m"
    private var posturePauses: [DateInterval] = []
    private var posturePausedAt: Date?
    /// One clock for readouts, reminders, daily totals and rewards.
    func postureElapsed(at now: Date) -> TimeInterval { postureOnlineDuration(from:sessionStart,to:now) }
    private func postureOnlineDuration(from start:Date,to now:Date) -> TimeInterval {
        let end=min(now,posturePausedAt ?? now)
        guard end>start else { return 0 }
        let excluded=posturePauses.reduce(0.0) { total, interval in
            total + max(0,min(end,interval.end).timeIntervalSince(max(start,interval.start)))
        }
        return max(0,end.timeIntervalSince(start)-excluded)
    }
    func setPostureTrackingActive(_ active:Bool, at now:Date = Date()) {
        if active {
            guard let paused=posturePausedAt else { return }
            if now>paused { posturePauses.append(DateInterval(start:paused,end:now)) }
            posturePausedAt=nil
        } else {
            guard posturePausedAt == nil else { return }
            posturePausedAt=now
        }
        refreshActivityDay(at:now)
        date=now;updateElapsed(at:now);refreshPostureDue(at:now);savePosture()
    }
    private func resetPosturePauses(at now:Date) {
        posturePauses.removeAll()
        if posturePausedAt != nil { posturePausedAt=now }
    }


    // Tracking is always active. This switch controls reminders ONLY.
    @Published var postureEnabled = false {
        didSet { guard loaded else { return }; refreshPostureDue(at: date); savePosture() }
    }
    @Published var workIntervalMinutes = 30 {
        didSet {
            guard loaded else { return }
            guard (1...240).contains(workIntervalMinutes) else { workIntervalMinutes = oldValue; return }
            refreshPostureDue(at: date); if !postureDue { postureNotified = false }; savePosture()
        }
    }
    @Published var activityIntervalMinutes = 3 {
        didSet {
            guard loaded else { return }
            guard (1...60).contains(activityIntervalMinutes) else { activityIntervalMinutes = oldValue; return }
            refreshPostureDue(at: date); if !postureDue { postureNotified = false }; savePosture()
        }
    }
    var postureReminderText: String { isStanding ? "继续工作" : "起来活动" }
    var postureIntervalSeconds: TimeInterval { Double((isStanding ? activityIntervalMinutes : workIntervalMinutes) * 60) }
    private func refreshPostureDue(at now: Date) {
        let due = postureEnabled && (postureDue || postureElapsed(at:now) >= postureIntervalSeconds)
        if postureDue != due { postureDue = due }
    }
    @Published private(set) var isStanding = false
    @Published private(set) var postureDue = false
    @Published private(set) var completedBreaksToday = 0
    @Published private(set) var focusCompletionsToday = 0
    @Published private(set) var celebrationText = ""
    private(set) var celebrationUntil = Date.distantPast
    private var postureNotified = false
    private var cycleSittingSeconds: TimeInterval = 0
    private var standingAccumulated: TimeInterval = 0
    private var activityDay = Date()

    var postureTitle: String { isStanding ? "活动中" : "工作中" }
    var cycleSittingElapsed: TimeInterval { isStanding ? cycleSittingSeconds : postureElapsed(at:date) }
    var cycleStandingElapsed: TimeInterval { isStanding ? postureElapsed(at:date) : 0 }
    var standingMinutesToday: Int {
        Int((standingAccumulated + (isStanding ? postureOnlineDuration(from:max(sessionStart,Calendar.current.startOfDay(for:date)),to:date) : 0)) / 60)
    }
    func celebrate(_ text: String, at now: Date) {
        celebrationText = text; celebrationUntil = now.addingTimeInterval(5)
    }
    private func refreshActivityDay(at now: Date) {
        if !Calendar.current.isDate(activityDay, inSameDayAs: now) {
            activityDay = now; standingAccumulated = 0
            if completedBreaksToday != 0 { completedBreaksToday = 0 }
            if focusCompletionsToday != 0 { focusCompletionsToday = 0 }
        }
    }
    func togglePosture(at now: Date = Date()) {
        refreshActivityDay(at: now)
        var rewarded = false
        if isStanding {
            let standing = postureElapsed(at:now)
            standingAccumulated += postureOnlineDuration(from:max(sessionStart,Calendar.current.startOfDay(for:now)),to:now)
            rewarded = standing >= Double(activityIntervalMinutes * 60) && cycleSittingSeconds >= Double(workIntervalMinutes * 60)
            if rewarded { completedBreaksToday = min(100000, completedBreaksToday + 1) }
            cycleSittingSeconds = 0
        } else { cycleSittingSeconds = postureElapsed(at:now) }
        resetPosturePauses(at:now)
        isStanding.toggle(); sessionStart = now; date = now
        postureDue = false; postureNotified = false
        celebrate(isStanding ? "动一动，松一松" : rewarded ? "本轮完成，继续加油 ✓" : "专心工作，加油", at: now)
        updateElapsed(at: now); savePosture()
    }
    /// One optional system alert per phase; in-app takeover persists until manual switch.
    func consumePostureReminder(at now: Date) -> Bool {
        refreshActivityDay(at: now)
        guard posturePausedAt == nil else { return false }
        refreshPostureDue(at: now)
        guard postureDue, !postureNotified else { return false }
        postureNotified = true
        savePosture()
        return true
    }
    private func savePosture() {
        guard loaded else { return }
        defaults.set(posturePauses.map { ["start":$0.start,"end":$0.end] },forKey:"posture.pauses")
        defaults.set(posturePausedAt,forKey:"posture.pausedAt")
        defaults.set(postureEnabled, forKey: "posture.enabled")
        defaults.set(workIntervalMinutes, forKey: "posture.workMinutes")
        defaults.set(activityIntervalMinutes, forKey: "posture.activityMinutes")
        defaults.set(isStanding, forKey: "posture.standing")
        defaults.set(sessionStart, forKey: "posture.started")
        defaults.set(postureNotified, forKey: "posture.notified")
        defaults.set(postureDue, forKey: "posture.due")
        defaults.set(cycleSittingSeconds, forKey: "posture.cycleSitting")
        defaults.set(standingAccumulated, forKey: "posture.totalStanding")
        defaults.set(completedBreaksToday, forKey: "posture.breaks")
        defaults.set(focusCompletionsToday, forKey: "posture.focusCompletions")
        defaults.set(activityDay, forKey: "posture.day")
    }

    // MARK: Focus block (Pomodoro-style countdown)
    @Published var focusEnd: Date?
    @Published var focusRemaining = ""
    @Published var focusEndedTick = 0
    var focusActive: Bool { focusEnd != nil }
    var focusStartedAt: Date { (focusEnd ?? date).addingTimeInterval(-focusTotalSeconds) }
    private(set) var focusTotalSeconds: Double = 0

    // MARK: Stopwatch (manual count-up)
    @Published var stopwatchRunning = false
    @Published var stopwatchText = ""
    private var stopwatchAccumulated: TimeInterval = 0
    private var stopwatchStart: Date?
    var stopwatchActive: Bool { stopwatchRunning || stopwatchAccumulated > 0 }

    // MARK: Call state (for auto-mute)
    @Published var callActive = false

    /// True when sound should be silenced — manual mute, or auto-mute in a call.
    var soundSuppressed: Bool { muted || (autoMuteInCalls && callActive) }

    private let defaults: UserDefaults
    private var loaded = false

    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.Glint")!) {
        self.defaults = defaults
        let d = defaults
        dialAppearance = DialAppearance(rawValue: d.object(forKey: "dialAppearance") as? Int ?? DialAppearance.themed.rawValue) ?? .themed
        fontStyle = ClockFontStyle(rawValue: d.integer(forKey: "fontStyle")) ?? .rounded
        muted = d.object(forKey: "muted") as? Bool ?? true
        let savedInterval = d.integer(forKey: "nudgeInterval")
        nudgeInterval = (0...1440).contains(savedInterval) ? savedInterval : 0
        use24Hour = d.bool(forKey: "use24Hour")
        size = ClockSize(rawValue: d.object(forKey: "size") as? Int ?? ClockSize.medium.rawValue) ?? .medium
        intensity = FlashIntensity(rawValue: d.object(forKey: "intensity") as? Int ?? FlashIntensity.normal.rawValue) ?? .normal
        autoMuteInCalls = d.bool(forKey: "autoMuteInCalls")
        showElapsed = d.bool(forKey: "showElapsed")
        themeIndex = d.integer(forKey: "themeIndex")
        showDepletion = d.bool(forKey: "showDepletion")
        let savedVisibility = d.integer(forKey: "numberVisibility")
        numberVisibilityRaw = savedVisibility == NumberVisibility.hideAll.rawValue ? NumberVisibility.hideSeconds.rawValue : savedVisibility
        depletionStyleRaw = d.integer(forKey: "depletionStyle")
        calmMode = d.bool(forKey: "calmMode")
        timeTimerMode = d.bool(forKey: "timeTimerMode")
        nextNudgeDate = nudgeInterval > 0 ? date.addingTimeInterval(Double(nudgeInterval * 60)) : nil
        postureEnabled = d.bool(forKey: "posture.enabled")
        let savedWork = d.object(forKey: "posture.workMinutes") as? Int ?? 30
        let savedActivity = d.object(forKey: "posture.activityMinutes") as? Int ?? 3
        workIntervalMinutes = (1...240).contains(savedWork) ? savedWork : 30
        activityIntervalMinutes = (1...60).contains(savedActivity) ? savedActivity : 3
        isStanding = d.bool(forKey: "posture.standing")
        sessionStart = min(Date(), d.object(forKey: "posture.started") as? Date ?? Date())
        posturePauses=(d.array(forKey:"posture.pauses") as? [[String:Date]] ?? []).compactMap { item in
            guard let start=item["start"],let end=item["end"],end>start else { return nil }
            return DateInterval(start:start,end:end)
        }
        posturePausedAt=d.object(forKey:"posture.pausedAt") as? Date
        postureNotified = d.bool(forKey: "posture.notified")
        postureDue = d.bool(forKey: "posture.due")
        let savedCycle = d.double(forKey: "posture.cycleSitting")
        cycleSittingSeconds = savedCycle.isFinite ? min(604800, max(0, savedCycle)) : 0
        refreshPostureDue(at: Date())
        activityDay = d.object(forKey: "posture.day") as? Date ?? Date()
        completedBreaksToday = min(100000, max(0, d.integer(forKey: "posture.breaks")))
        focusCompletionsToday = min(100000, max(0, d.integer(forKey: "posture.focusCompletions")))
        let savedStanding = d.double(forKey: "posture.totalStanding")
        standingAccumulated = savedStanding.isFinite ? min(86400, max(0, savedStanding)) : 0
        loaded = true
        refreshActivityDay(at: Date())
        updateElapsed()
        savePosture()
    }

    private func save() {
        guard loaded else { return }
        defaults.set(dialAppearance.rawValue, forKey: "dialAppearance")
        defaults.set(fontStyle.rawValue, forKey: "fontStyle")
        defaults.set(muted, forKey: "muted")
        defaults.set(nudgeInterval, forKey: "nudgeInterval")
        defaults.set(use24Hour, forKey: "use24Hour")
        defaults.set(size.rawValue, forKey: "size")
        defaults.set(intensity.rawValue, forKey: "intensity")
        defaults.set(autoMuteInCalls, forKey: "autoMuteInCalls")
        defaults.set(showElapsed, forKey: "showElapsed")
        defaults.set(themeIndex, forKey: "themeIndex")
        defaults.set(showDepletion, forKey: "showDepletion")
        defaults.set(numberVisibilityRaw, forKey: "numberVisibility")
        defaults.set(depletionStyleRaw, forKey: "depletionStyle")
        defaults.set(calmMode, forKey: "calmMode")
        defaults.set(timeTimerMode, forKey: "timeTimerMode")
    }

    var showsTimeProgress: Bool { !timeTimerMode && showDepletion }

    var progressRemaining: TimeInterval {
        if let focusEnd { return max(0, focusEnd.timeIntervalSince(date)) }
        if nudgeInterval > 0, let nextNudgeDate { return max(0, nextNudgeDate.timeIntervalSince(date)) }
        let components = Calendar.current.dateComponents([.minute, .second], from: date)
        return Double(3600 - (components.minute ?? 0) * 60 - (components.second ?? 0))
    }
    var progressDuration: TimeInterval {
        if focusActive { return max(1, focusTotalSeconds) }
        return nudgeInterval > 0 ? Double(nudgeInterval * 60) : 3600
    }
    var progressFraction: Double { min(1, max(0, progressRemaining / progressDuration)) }
    /// Dial labels are always actual minutes, never a normalized focus percentage.
    var dialFraction: Double { min(1, max(0, progressRemaining / 3600)) }
    var progressTitle: String { focusActive ? "专注剩余" : nudgeInterval > 0 ? "下次提醒" : "本小时剩余" }
    var progressText: String {
        let seconds = Int(ceil(progressRemaining))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
    func consumeNudge(at date: Date) -> Bool {
        guard nudgeInterval > 0, let deadline = nextNudgeDate, date >= deadline else { return false }
        nextNudgeDate = date.addingTimeInterval(Double(nudgeInterval * 60))
        return true
    }

    func resetSession() {
        resetPosturePauses(at:Date())
        sessionStart = Date(); postureDue = false; postureNotified = false; cycleSittingSeconds = 0
        updateElapsed(); savePosture()
    }

    /// Refresh the "time sitting" string (e.g. "1h 23m").
    func updateElapsed(at date: Date = Date()) {
        let total = max(0, Int(postureElapsed(at:date)))
        let h = total / 3600, m = (total % 3600) / 60
        let next = h > 0 ? "\(h)h \(m)m" : "\(m)m"
        if elapsedText != next { elapsedText = next }
    }

    func startFocus(minutes: Int) {
        focusTotalSeconds = Double(minutes * 60)
        focusEnd = Date().addingTimeInterval(focusTotalSeconds)
        _ = updateFocus()
    }

    func stopFocus() {
        focusEnd = nil
        focusRemaining = ""
        focusTotalSeconds = 0
    }

    // MARK: Stopwatch controls

    func startStopwatch() {
        guard !stopwatchRunning else { return }
        stopwatchStart = Date()
        stopwatchRunning = true
        updateStopwatch()
    }

    func pauseStopwatch() {
        guard stopwatchRunning, let start = stopwatchStart else { return }
        stopwatchAccumulated += Date().timeIntervalSince(start)
        stopwatchStart = nil
        stopwatchRunning = false
        updateStopwatch()
    }

    func toggleStopwatch() {
        stopwatchRunning ? pauseStopwatch() : startStopwatch()
    }

    func resetStopwatch() {
        stopwatchRunning = false
        stopwatchStart = nil
        stopwatchAccumulated = 0
        stopwatchText = ""
    }

    func stopwatchElapsed(at date: Date = Date()) -> TimeInterval {
        max(0, stopwatchAccumulated + (stopwatchRunning ? date.timeIntervalSince(stopwatchStart ?? date) : 0))
    }
    func updateStopwatch(at date: Date = Date()) {
        let elapsed = stopwatchElapsed(at: date)
        let t = max(0, Int(elapsed))
        let h = t / 3600, m = (t % 3600) / 60, s = t % 60
        let next = h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%d:%02d", m, s)
        if stopwatchText != next { stopwatchText = next }
    }

    /// Refresh the focus countdown string. Returns true if it just hit zero.
    @discardableResult
    func updateFocus(at date: Date = Date()) -> Bool {
        guard let end = focusEnd else { return false }
        let remaining = end.timeIntervalSince(date)
        if remaining <= 0 {
            focusEnd = nil
            focusRemaining = ""
            refreshActivityDay(at: date); focusCompletionsToday = min(100000, focusCompletionsToday + 1)
            celebrate("专注完成 ★", at: date); savePosture()
            return true
        }
        let s = Int(remaining.rounded(.up))
        let next = String(format: "%d:%02d", s / 60, s % 60)
        if focusRemaining != next { focusRemaining = next }
        return false
    }
}

