import Foundation
import Combine

/// A complete instrument theme, including enclosure, screens and semantic highlights.
struct ClockTheme {
    let themeID: ClockThemeID
    var id: String { themeID.rawValue }
    let name: String
    let baseTop: UInt
    let baseBottom: UInt
    let glow: UInt
    var isPhosphor: Bool { themeID == .terminal }
    var instrument: ClockInstrumentStyle {
        switch themeID {
        case .metal: return .metal
        case .terminal: return .terminal
        case .lamp: return .paper
        case .silicone: return .silicone
        case .pixel: return .pixel
        case .blueprint: return .blueprint
        case .white: return .pureWhite
        case .black: return .pureBlack
        case .trading: return .trading
        }
    }
}

let clockThemes: [ClockTheme] = [
    .init(themeID: .metal, name: "金属", baseTop: 0x20292C, baseBottom: 0x11181C, glow: 0xB8D5DC),
    .init(themeID: .terminal, name: "终端", baseTop: 0x08120C, baseBottom: 0x030906, glow: 0x74DC8F),
    .init(themeID: .lamp, name: "灯仔", baseTop: 0xF7F0DF, baseBottom: 0xEEE2CA, glow: 0x9B693D),
    // Appended so stored indices of the earlier themes keep their meaning.
    .init(themeID: .silicone, name: "软胶", baseTop: 0xF2EAE0, baseBottom: 0xE9DED1, glow: 0xA44730),
    .init(themeID: .pixel, name: "像素", baseTop: 0x0E1430, baseBottom: 0x0E1430, glow: 0xFFD565),
    .init(themeID: .blueprint, name: "蓝图", baseTop: 0x053878, baseBottom: 0x053170, glow: 0xA5E8FF),
    .init(themeID: .white, name: "纯白", baseTop: 0xFAFAFA, baseBottom: 0xF5F5F5, glow: 0x555555),
    .init(themeID: .black, name: "纯黑", baseTop: 0x0A0A0A, baseBottom: 0x060606, glow: 0xA8A8A8),
    .init(themeID: .trading, name: "交易", baseTop: 0x0A0F16, baseBottom: 0x06090E, glow: 0xF5B041),
]

/// How strong the change flashes are.
enum FlashIntensity: Int, CaseIterable {
    case subtle, normal, strong
    var scale: Double { [Self.subtle: 0.55, .normal: 0.85, .strong: 1.0][self]! }
    var label: String { [Self.subtle: L("轻"), .normal: L("标准"), .strong: L("强")][self]! }
}

/// Companion seconds preference; hideAll is retained only for migration of older preferences.
enum NumberVisibility: Int, CaseIterable {
    case full, hideSeconds, hideAll
    var label: String {
        [Self.full: L("全部显示"), .hideSeconds: L("隐藏秒数"), .hideAll: L("隐藏全部数字")][self]!
    }
}

enum ClockFontStyle: Int, CaseIterable {
    case rounded, digital
    var label: String { self == .rounded ? L("圆润") : L("电子数码") }
}

/// Which live readout fills the clock's left screen, or rotates through it.
enum ClockScreenContent: String, CaseIterable, Identifiable {
    case flight, snake, weather, alternate
    var id: String { rawValue }
    var label: String {
        [.flight: L("专注航程"), .snake: L("时间小蛇"), .weather: L("天气"), .alternate: L("轮动")][self]!
    }
    var detail: String {
        [.flight: L("显示本轮航程计时与航线"),
         .snake: L("显示小蛇与今天的使用时长"),
         .weather: L("显示所选城市的天气和温度"),
         .alternate: L("每分钟切换一个小屏内容")][self]!
    }
    /// Screens the rotation cycles through; single choices hold one still picture.
    var panels: [ClockScreenPanel] {
        switch self {
        case .flight: return [.flight]
        case .snake: return [.snake]
        case .weather: return [.weather]
        case .alternate: return [.flight, .snake, .weather]
        }
    }
    var rotates: Bool { self == .alternate }

    static func choices(installed: [ClockScreenPanel]) -> [Self] {
        allCases.filter { $0 == .weather || ($0.rotates ? !installed.isEmpty : $0.panels.contains(where: installed.contains)) }
    }

    func displayPanels(installed: [ClockScreenPanel], weatherConfigured: Bool) -> [ClockScreenPanel] {
        if self == .weather { return [.weather] }
        let available = installed + (weatherConfigured || installed.isEmpty ? [.weather] : [])
        let preferred = panels.filter(available.contains)
        if !preferred.isEmpty { return preferred }
        return [available.first ?? .weather]
    }
}

enum ClockScreenPanel: String, CaseIterable {
    case flight, snake, weather
    static func installed(in plugins: Set<String>) -> [ClockScreenPanel] {
        [plugins.contains(.flight) ? .flight : nil, plugins.contains(.hissory) ? .snake : nil].compactMap { $0 }
    }
    /// The panel that holds the screen during `minute`, so both a rotation and a
    /// single choice are a pure function of the clock's current minute.
    static func active(choice: ClockScreenContent, minute: Int) -> ClockScreenPanel {
        active(panels: choice.panels, minute: minute)
    }
    /// `panels` is the rotation's live face list: a face whose plugin is missing
    /// is left out rather than shown as an install prompt.
    static func active(panels: [ClockScreenPanel], minute: Int) -> ClockScreenPanel {
        guard !panels.isEmpty else { return .weather }
        return panels[((minute % panels.count) + panels.count) % panels.count]
    }
}

/// Holds the current time, user preferences (persisted), and the session timer.
final class ClockModel: ObservableObject {
    @Published var date = Date()
    private(set) var nextNudgeDate: Date?

    // MARK: Preferences (persisted in UserDefaults)
    @Published var muted: Bool                { didSet { save() } }
    @Published var nudgeInterval: Int         { didSet { nextNudgeDate = nudgeInterval > 0 ? Date().addingTimeInterval(Double(nudgeInterval * 60)) : nil; save() } }
    @Published var use24Hour: Bool            { didSet { save() } }
    @Published var fontStyle: ClockFontStyle { didSet { save() } }
    @Published var intensity: FlashIntensity  { didSet { save() } }
    @Published var themeIndex: Int            { didSet { if themeIndex != oldValue { saveTheme() } } }
    @Published var numberVisibilityRaw: Int   { didSet { save() } }
    @Published var showsFlightDisplay: Bool   { didSet { save() } }
    @Published var showsThemeLever: Bool      { didSet { save() } }
    @Published var screenContentRaw: String   { didSet { save() } }
    @Published var calmMode: Bool             { didSet { save() } }

    var theme: ClockTheme { clockThemes[min(max(0, themeIndex), clockThemes.count - 1)] }
    private var leverThemeRound: [Int] = []
    private var lastLeverThemeIndex: Int?

    func advanceLeverTheme() {
        if leverThemeRound.isEmpty || lastLeverThemeIndex != themeIndex {
            leverThemeRound = clockThemes.indices.shuffled()
        }
        let currentID = theme.id
        guard let position = leverThemeRound.firstIndex(where: { clockThemes[$0].id != currentID }) else { return }
        let next = leverThemeRound.remove(at: position)
        lastLeverThemeIndex = next
        themeIndex = next
    }

    var numberVisibility: NumberVisibility { numberVisibilityRaw == NumberVisibility.hideAll.rawValue ? .hideSeconds : NumberVisibility(rawValue: numberVisibilityRaw) ?? .full }
    var screenContent: ClockScreenContent { ClockScreenContent(rawValue: screenContentRaw) ?? .alternate }
    /// The panel the left screen shows right now. Rotation is tied to the clock's
    /// own minute, so it changes exactly when the minute readout does and never
    /// needs a second timer of its own.
    func screenPanel(at date: Date? = nil, installed: [ClockScreenPanel], weatherConfigured: Bool = false) -> ClockScreenPanel {
        let minute = Calendar.current.component(.minute, from: date ?? self.date)
        return ClockScreenPanel.active(panels: screenContent.displayPanels(installed: installed, weatherConfigured: weatherConfigured), minute: minute)
    }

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
    var postureReminderText: String { isStanding ? L("继续工作") : L("起来活动") }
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

    var postureTitle: String { isStanding ? L("活动中") : L("工作中") }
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
        celebrate(isStanding ? L("动一动，松一松") : rewarded ? L("本轮完成，继续加油 ✓") : L("专心工作，加油"), at: now)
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

    // MARK: Call state (for auto-mute)
    @Published var callActive = false

    /// True when sound should be silenced — manual mute, or auto-mute in a call.
    var soundSuppressed: Bool { muted || callActive }

    private let defaults: UserDefaults
    private var loaded = false

    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.Glint")!) {
        self.defaults = defaults
        let d = defaults
        fontStyle = ClockFontStyle(rawValue: d.integer(forKey: "fontStyle")) ?? .rounded
        muted = d.object(forKey: "muted") as? Bool ?? true
        let savedInterval = d.integer(forKey: "nudgeInterval")
        nudgeInterval = (0...1440).contains(savedInterval) ? savedInterval : 0
        use24Hour = d.bool(forKey: "use24Hour")
        intensity = FlashIntensity(rawValue: d.object(forKey: "intensity") as? Int ?? FlashIntensity.normal.rawValue) ?? .normal
        if let id = d.string(forKey: "instrumentTheme") {
            themeIndex = clockThemes.firstIndex { $0.id == id } ?? 0
        } else {
            // Old Phosphor was index 5. All retired colorways become Metal.
            themeIndex = d.integer(forKey: "themeIndex") == 5 ? 1 : 0
        }
        let savedVisibility = d.integer(forKey: "numberVisibility")
        numberVisibilityRaw = savedVisibility == NumberVisibility.hideAll.rawValue ? NumberVisibility.hideSeconds.rawValue : savedVisibility
        showsFlightDisplay = d.object(forKey: "showsFlightDisplay") as? Bool ?? true
        showsThemeLever = d.object(forKey: "showsThemeLever") as? Bool ?? true
        // The snake now lives on the clock screen, so rotation is the default;
        // older preferences only knew the flight screen.
        screenContentRaw = ClockScreenContent(rawValue: d.string(forKey: "screenContent") ?? "")?.rawValue ?? ClockScreenContent.alternate.rawValue
        calmMode = d.bool(forKey: "calmMode")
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
        d.set(theme.id, forKey: "instrumentTheme")
        loaded = true
        refreshActivityDay(at: Date())
        updateElapsed()
        savePosture()
    }

    private func save() {
        guard loaded else { return }
        defaults.set(fontStyle.rawValue, forKey: "fontStyle")
        defaults.set(muted, forKey: "muted")
        defaults.set(nudgeInterval, forKey: "nudgeInterval")
        defaults.set(use24Hour, forKey: "use24Hour")
        defaults.set(intensity.rawValue, forKey: "intensity")
        defaults.set(numberVisibilityRaw, forKey: "numberVisibility")
        defaults.set(showsFlightDisplay, forKey: "showsFlightDisplay")
        defaults.set(showsThemeLever, forKey: "showsThemeLever")
        defaults.set(screenContentRaw, forKey: "screenContent")
        defaults.set(calmMode, forKey: "calmMode")
    }

    private func saveTheme() {
        guard loaded else { return }
        defaults.set(themeIndex, forKey: "themeIndex")
        defaults.set(theme.id, forKey: "instrumentTheme")
    }

    func consumeNudge(at date: Date) -> Bool {
        guard nudgeInterval > 0, let deadline = nextNudgeDate, date >= deadline else { return false }
        nextNudgeDate = date.addingTimeInterval(Double(nudgeInterval * 60))
        return true
    }

    /// Refresh the "time sitting" string (e.g. "1h 23m").
    func updateElapsed(at date: Date = Date()) {
        let total = max(0, Int(postureElapsed(at:date)))
        let h = total / 3600, m = (total % 3600) / 60
        let next = h > 0 ? "\(h)h \(m)m" : "\(m)m"
        if elapsedText != next { elapsedText = next }
    }
}

