import Foundation
import Combine

enum EdgeLightColorPreset: String, CaseIterable, Identifiable, Sendable {
    case aqua
    case emerald
    case sunrise
    case iceBlue
    case coral
    case amber

    var id: String { rawValue }

    var title: String {
        switch self {
        case .aqua: return L("水蓝")
        case .emerald: return L("翡翠")
        case .sunrise: return L("日出")
        case .iceBlue: return L("月蓝")
        case .coral: return L("珊瑚")
        case .amber: return L("琥珀")
        }
    }

    var primaryHex: UInt {
        switch self {
        case .aqua: return 0x38BDF8
        case .emerald: return 0x4ADE9E
        case .sunrise: return 0xFF7A45
        case .iceBlue: return 0x8BB2FF
        case .coral: return 0xFF6B8B
        case .amber: return 0xF59E0B
        }
    }

    var secondaryHex: UInt {
        switch self {
        case .aqua: return 0x0284C7
        case .emerald: return 0x22C5A0
        case .sunrise: return 0xFFC44A
        case .iceBlue: return 0xA78BFA
        case .coral: return 0xE11D48
        case .amber: return 0xFBBF24
        }
    }

    var highlightHex: UInt {
        switch self {
        case .aqua: return 0xBAE6FD
        case .emerald: return 0xBBF7D0
        case .sunrise: return 0xFFD6A5
        case .iceBlue: return 0xE0F2FE
        case .coral: return 0xFECDD3
        case .amber: return 0xFEF08A
        }
    }
}

enum HealthReminderPace: String, CaseIterable, Identifiable, Sendable {
    case gentle
    case balanced
    case proactive

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gentle: return L("轻柔")
        case .balanced: return L("均衡")
        case .proactive: return L("积极")
        }
    }

    var badgeText: String? {
        self == .balanced ? L("推荐") : nil
    }

    var summary: String {
        switch self {
        case .gentle: return L("至少间隔 20 分钟 · 尽量合并 · 以柔光为主")
        case .balanced: return L("至少间隔 10 分钟 · 适当合并 · 柔光与胶囊")
        case .proactive: return L("至少间隔 5 分钟 · 尽量保留每项 · 完整提醒")
        }
    }

    var cooldownSeconds: TimeInterval {
        switch self {
        case .gentle: return 20 * 60
        case .balanced: return 10 * 60
        case .proactive: return 5 * 60
        }
    }

    var mergeWindowSeconds: TimeInterval {
        switch self {
        case .gentle: return 15 * 60
        case .balanced: return 8 * 60
        case .proactive: return 3 * 60
        }
    }
}

enum EdgeLightScene: String, CaseIterable, Identifiable, Sendable {
    case hydration
    case lookFar
    case standUp
    case deepBreath

    var id: String { rawValue }

    var title: String {
        switch self {
        case .hydration: return L("喝水")
        case .lookFar: return L("看远处")
        case .standUp: return L("站起来")
        case .deepBreath: return L("深呼吸")
        }
    }

    var subtitle: String {
        switch self {
        case .hydration: return L("不统计水量，按间隔轻提醒补充水分")
        case .lookFar: return L("眺望 6 米外 20 秒，让睫状肌放松")
        case .standUp: return L("离开屏幕站立伸展，唤醒身体循环")
        case .deepBreath: return L("跟随 4-3-5 节拍完成 2 轮深呼吸")
        }
    }

    var defaultColor: EdgeLightColorPreset {
        switch self {
        case .hydration: return .aqua
        case .lookFar: return .emerald
        case .standUp: return .sunrise
        case .deepBreath: return .iceBlue
        }
    }

    var defaultDuration: TimeInterval {
        switch self {
        case .hydration: return 12
        case .lookFar: return 20
        case .standUp: return 18
        case .deepBreath: return 24
        }
    }

    var previewDuration: TimeInterval {
        switch self {
        case .hydration: return 7
        case .lookFar: return 8
        case .standUp: return 8
        case .deepBreath: return 12
        }
    }
}

@MainActor
final class EdgeLightPreferences: ObservableObject {
    static let shared = EdgeLightPreferences()

    static let lookFarIntervals = [15, 20, 30, 45, 60]
    static let standUpIntervals = [30, 45, 50, 60, 90]
    static let deepBreathIntervals = [30, 45, 60, 90, 120]

    private let defaults: UserDefaults

    @Published var enabled: Bool {
        didSet { defaults.set(enabled, forKey: "enabled") }
    }
    @Published var intensity: Double {
        didSet {
            let clamped = Self.clampIntensity(intensity)
            if clamped != intensity { intensity = clamped; return }
            defaults.set(clamped, forKey: "intensity")
        }
    }
    @Published var hideInFullscreen: Bool {
        didSet { defaults.set(hideInFullscreen, forKey: "hideInFullscreen") }
    }
    @Published var lookFarEnabled: Bool {
        didSet { defaults.set(lookFarEnabled, forKey: "lookFarEnabled") }
    }
    @Published var lookFarIntervalMinutes: Int {
        didSet {
            let clamped = max(5, min(180, lookFarIntervalMinutes))
            if clamped != lookFarIntervalMinutes { lookFarIntervalMinutes = clamped; return }
            defaults.set(clamped, forKey: "lookFarIntervalMinutes")
        }
    }
    @Published var standUpEnabled: Bool {
        didSet { defaults.set(standUpEnabled, forKey: "standUpEnabled") }
    }
    @Published var standUpIntervalMinutes: Int {
        didSet {
            let clamped = max(10, min(180, standUpIntervalMinutes))
            if clamped != standUpIntervalMinutes { standUpIntervalMinutes = clamped; return }
            defaults.set(clamped, forKey: "standUpIntervalMinutes")
        }
    }
    @Published var deepBreathEnabled: Bool {
        didSet { defaults.set(deepBreathEnabled, forKey: "deepBreathEnabled") }
    }
    @Published var deepBreathIntervalMinutes: Int {
        didSet {
            let clamped = max(10, min(240, deepBreathIntervalMinutes))
            if clamped != deepBreathIntervalMinutes { deepBreathIntervalMinutes = clamped; return }
            defaults.set(clamped, forKey: "deepBreathIntervalMinutes")
        }
    }
    @Published var showsToast: Bool {
        didSet { defaults.set(showsToast, forKey: "showsToast") }
    }
    @Published var reminderPace: HealthReminderPace {
        didSet { defaults.set(reminderPace.rawValue, forKey: "reminderPace") }
    }
    @Published private(set) var sceneColors: [EdgeLightScene: EdgeLightColorPreset]

    func color(for scene: EdgeLightScene) -> EdgeLightColorPreset {
        sceneColors[scene] ?? scene.defaultColor
    }

    func setColor(_ color: EdgeLightColorPreset, for scene: EdgeLightScene) {
        guard sceneColors[scene] != color else { return }
        sceneColors[scene] = color
        defaults.set(color.rawValue, forKey: Self.colorKey(for: scene))
    }

    private static func colorKey(for scene: EdgeLightScene) -> String {
        "color.\(scene.rawValue)"
    }

    static func clampIntensity(_ value: Double) -> Double {
        guard value.isFinite else { return 0.68 }
        return min(1.0, max(0.25, value))
    }

    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.EdgeLight")!) {
        self.defaults = defaults
        enabled = defaults.object(forKey: "enabled") as? Bool ?? false
        intensity = Self.clampIntensity(defaults.object(forKey: "intensity") as? Double ?? 0.68)
        hideInFullscreen = defaults.object(forKey: "hideInFullscreen") as? Bool ?? true
        lookFarEnabled = defaults.object(forKey: "lookFarEnabled") as? Bool ?? true
        let savedLookFar = defaults.integer(forKey: "lookFarIntervalMinutes")
        lookFarIntervalMinutes = savedLookFar > 0 ? max(5, min(180, savedLookFar)) : 20
        standUpEnabled = defaults.object(forKey: "standUpEnabled") as? Bool ?? true
        let savedStandUp = defaults.integer(forKey: "standUpIntervalMinutes")
        standUpIntervalMinutes = savedStandUp > 0 ? max(10, min(180, savedStandUp)) : 50
        deepBreathEnabled = defaults.object(forKey: "deepBreathEnabled") as? Bool ?? false
        let savedBreath = defaults.integer(forKey: "deepBreathIntervalMinutes")
        deepBreathIntervalMinutes = savedBreath > 0 ? max(10, min(240, savedBreath)) : 45
        showsToast = defaults.object(forKey: "showsToast") as? Bool ?? true
        if let rawPace = defaults.string(forKey: "reminderPace"),
           let pace = HealthReminderPace(rawValue: rawPace) {
            reminderPace = pace
        } else {
            reminderPace = .balanced
        }

        var loadedColors: [EdgeLightScene: EdgeLightColorPreset] = [:]
        for scene in EdgeLightScene.allCases {
            if let raw = defaults.string(forKey: Self.colorKey(for: scene)),
               let preset = EdgeLightColorPreset(rawValue: raw) {
                loadedColors[scene] = preset
            } else {
                loadedColors[scene] = scene.defaultColor
            }
        }
        sceneColors = loadedColors
    }

    func resetToDefaults() {
        enabled = false
        intensity = 0.68
        hideInFullscreen = true
        lookFarEnabled = true
        lookFarIntervalMinutes = 20
        standUpEnabled = true
        standUpIntervalMinutes = 50
        deepBreathEnabled = false
        deepBreathIntervalMinutes = 45
        showsToast = true
        reminderPace = .balanced
        for scene in EdgeLightScene.allCases {
            setColor(scene.defaultColor, for: scene)
        }
    }
}

enum EdgeLightEnvelope {
    /// Smooth fade-in and fade-out envelope in [0, 1].
    static func alpha(elapsed: TimeInterval, duration: TimeInterval, fadeIn: TimeInterval = 1.2, fadeOut: TimeInterval = 1.6) -> Double {
        guard duration > 0, elapsed >= 0, elapsed <= duration else { return 0 }
        let inFactor = fadeIn > 0 ? min(1, elapsed / fadeIn) : 1
        let remaining = duration - elapsed
        let outFactor = fadeOut > 0 ? min(1, remaining / fadeOut) : 1
        let raw = min(inFactor, outFactor)
        return raw * raw * (3 - 2 * raw)
    }

    /// 4s inhale -> 3s hold -> 5s exhale = 12s breath cycle phase label.
    static func breathPhaseTitle(elapsed: TimeInterval) -> String {
        let cycle = elapsed.truncatingRemainder(dividingBy: 12.0)
        let t = cycle < 0 ? cycle + 12.0 : cycle
        if t < 4.0 { return L("慢慢吸气…") }
        if t < 7.0 { return L("保持屏息…") }
        return L("缓缓呼气…")
    }

    /// 4s inhale -> 3s hold -> 5s exhale = 12s breath cycle in [0.18, 1.0].
    static func breathPulse(elapsed: TimeInterval) -> Double {
        let cycle = elapsed.truncatingRemainder(dividingBy: 12.0)
        let t = cycle < 0 ? cycle + 12.0 : cycle
        if t < 4.0 {
            let p = t / 4.0
            let eased = p * p * (3 - 2 * p)
            return 0.18 + 0.82 * eased
        } else if t < 7.0 {
            let p = (t - 4.0) / 3.0
            return 1.0 - 0.06 * sin(p * .pi)
        } else {
            let p = (t - 7.0) / 5.0
            let eased = p * p * (3 - 2 * p)
            return 1.0 - 0.82 * eased
        }
    }

    static func scenePulse(scene: EdgeLightScene, elapsed: TimeInterval) -> Double {
        switch scene {
        case .deepBreath:
            return breathPulse(elapsed: elapsed)
        case .lookFar:
            let wave = 0.5 - 0.5 * cos(elapsed * 2 * .pi / 5.2)
            return 0.36 + 0.64 * wave
        case .standUp:
            let wave = 0.5 - 0.5 * cos(elapsed * 2 * .pi / 4.4)
            return 0.38 + 0.62 * wave
        case .hydration:
            let wave = 0.5 - 0.5 * cos(elapsed * 2 * .pi / 3.4)
            return 0.34 + 0.66 * wave
        }
    }

    /// Computes today's scheduled minute slots within [startMinute, endMinute], respecting optional lunch break.
    static func dailySlots(startMinute: Int, endMinute: Int, intervalMinutes: Int, skipLunch: Bool) -> [Int] {
        guard intervalMinutes >= 5, endMinute > startMinute else { return [] }
        var slots: [Int] = []
        var m = startMinute + intervalMinutes
        while m <= endMinute {
            if !(skipLunch && m > 12 * 60 && m < 13 * 60 + 30) {
                slots.append(m)
            }
            m += intervalMinutes
        }
        return slots
    }
}
