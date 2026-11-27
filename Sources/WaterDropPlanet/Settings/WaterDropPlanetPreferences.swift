import Foundation
import Combine

enum AquariumQuality: String, CaseIterable, Identifiable {
    case high, balanced, saver
    var id: String { rawValue }
    var name: String { switch self { case .high: return L("精细"); case .balanced: return L("均衡"); case .saver: return L("省电") } }
    var particleScale: Double { switch self { case .high: return 1; case .balanced: return 0.6; case .saver: return 0.25 } }
}

/// Display and reminder preferences. Turning the feature off only changes what the Notch shows;
/// the world, records and reminders keep their own state.
final class WaterDropPlanetPreferences: ObservableObject {
    static let shared = WaterDropPlanetPreferences()
    static let enabledKey = "waterDropPlanetEnabled"
    private let defaults: UserDefaults

    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: Self.enabledKey) } }
    @Published var introDismissed: Bool { didSet { defaults.set(introDismissed, forKey: "introDismissed") } }
    @Published var reminderEnabled: Bool { didSet { defaults.set(reminderEnabled, forKey: "hydrationReminderEnabled") } }
    @Published var reminderIntervalMinutes: Int { didSet { defaults.set(reminderIntervalMinutes, forKey: "reminderInterval") } }
    /// Minutes after local midnight.
    @Published var reminderStart: Int { didSet { defaults.set(reminderStart, forKey: "reminderStartTime") } }
    @Published var reminderEnd: Int { didSet { defaults.set(reminderEnd, forKey: "reminderEndTime") } }
    @Published var skipLunch: Bool { didSet { defaults.set(skipLunch, forKey: "reminderSkipLunch") } }
    @Published var reminderPausedUntil: Date? { didSet { defaults.set(reminderPausedUntil, forKey: "reminderPausedUntil") } }
    @Published var animationQuality: AquariumQuality { didSet { defaults.set(animationQuality.rawValue, forKey: "animationQuality") } }
    @Published var soundEnabled: Bool { didSet { defaults.set(soundEnabled, forKey: "soundEnabled") } }
    @Published var soundVolume: Double { didSet { defaults.set(soundVolume, forKey: "soundVolume") } }
    @Published var sandboxUnlocked: Bool { didSet { defaults.set(sandboxUnlocked, forKey: "sandboxUnlocked") } }
    @Published var sandboxActive: Bool { didSet { defaults.set(sandboxActive, forKey: "sandboxActive") } }
    /// When false (default), Lv.13 renders the three-zone Panorama Aquarium Wall (`lv13.png`);
    /// when true, Lv.13 renders the active biome's full-bleed panoramic ecosystem world.
    @Published var panoramaUsesBiomeArt: Bool { didSet { defaults.set(panoramaUsesBiomeArt, forKey: "panoramaUsesBiomeArt") } }

    /// Probes point this at a throwaway suite so they never touch the user's choice.
    static var defaultSuite: String { ProcessInfo.processInfo.environment["DENGZAI_WATER_DROP_DEFAULTS"] ?? "local.dali.dengzai.WaterDropPlanet" }

    init(defaults: UserDefaults = UserDefaults(suiteName: WaterDropPlanetPreferences.defaultSuite) ?? .standard) {
        self.defaults = defaults
        enabled = defaults.bool(forKey: Self.enabledKey)
        introDismissed = defaults.bool(forKey: "introDismissed")
        reminderEnabled = defaults.bool(forKey: "hydrationReminderEnabled")
        reminderIntervalMinutes = (defaults.object(forKey: "reminderInterval") as? Int).map { max(15, min(240, $0)) } ?? 60
        reminderStart = defaults.object(forKey: "reminderStartTime") as? Int ?? 9 * 60
        reminderEnd = defaults.object(forKey: "reminderEndTime") as? Int ?? 21 * 60
        skipLunch = defaults.object(forKey: "reminderSkipLunch") as? Bool ?? true
        reminderPausedUntil = defaults.object(forKey: "reminderPausedUntil") as? Date
        animationQuality = AquariumQuality(rawValue: defaults.string(forKey: "animationQuality") ?? "") ?? .balanced
        soundEnabled = defaults.object(forKey: "soundEnabled") as? Bool ?? true
        soundVolume = (defaults.object(forKey: "soundVolume") as? Double).map { max(0, min(1, $0)) } ?? 0.65
        sandboxUnlocked = defaults.bool(forKey: "sandboxUnlocked")
        sandboxActive = defaults.bool(forKey: "sandboxUnlocked") && defaults.bool(forKey: "sandboxActive")
        panoramaUsesBiomeArt = defaults.bool(forKey: "panoramaUsesBiomeArt")
    }
}
