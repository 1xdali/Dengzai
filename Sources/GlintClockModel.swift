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
}

let clockThemes: [ClockTheme] = [
    .init(name: "Indigo",   baseTop: 0x1A1A2E, baseBottom: 0x16213E, glow: 0x00F5D4),
    .init(name: "Midnight", baseTop: 0x0D1B2A, baseBottom: 0x1B263B, glow: 0xE0AAFF),
    .init(name: "Forest",   baseTop: 0x1B2A1B, baseBottom: 0x14241C, glow: 0x95D5B2),
    .init(name: "Slate",    baseTop: 0x2B2D42, baseBottom: 0x1D1E2C, glow: 0x8ECAE6),
    .init(name: "Crimson",  baseTop: 0x2A0E0E, baseBottom: 0x1A0606, glow: 0xFF6B6B),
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

    // MARK: Focus block (Pomodoro-style countdown)
    @Published var focusEnd: Date?
    @Published var focusRemaining = ""
    @Published var focusEndedTick = 0
    var focusActive: Bool { focusEnd != nil }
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
        loaded = true
        updateElapsed()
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
        sessionStart = Date()
        updateElapsed()
    }

    /// Refresh the "time sitting" string (e.g. "1h 23m").
    func updateElapsed(at date: Date = Date()) {
        let total = max(0, Int(date.timeIntervalSince(sessionStart)))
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

    func updateStopwatch(at date: Date = Date()) {
        let elapsed = stopwatchAccumulated
            + (stopwatchRunning ? date.timeIntervalSince(stopwatchStart ?? date) : 0)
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
            return true
        }
        let s = Int(remaining.rounded(.up))
        let next = String(format: "%d:%02d", s / 60, s % 60)
        if focusRemaining != next { focusRemaining = next }
        return false
    }
}

