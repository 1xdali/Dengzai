import Foundation
import Combine

/// Persistence store for the Hydration track within the unified Health module.
/// Compatibility boundary: keep `defaultSuite` (`local.dali.dengzai.WaterDropPlanet`) and all
/// existing UserDefaults keys unchanged so upgraded users retain their schedules and drink counts.
final class HydrationPreferences: ObservableObject {
    static let shared = HydrationPreferences()
    private let defaults: UserDefaults

    @Published var reminderEnabled: Bool { didSet { defaults.set(reminderEnabled, forKey: "hydrationReminderEnabled") } }
    @Published var reminderIntervalMinutes: Int { didSet { defaults.set(reminderIntervalMinutes, forKey: "reminderInterval") } }
    @Published var reminderStart: Int { didSet { defaults.set(reminderStart, forKey: "reminderStartTime") } }
    @Published var reminderEnd: Int { didSet { defaults.set(reminderEnd, forKey: "reminderEndTime") } }
    @Published var skipLunch: Bool { didSet { defaults.set(skipLunch, forKey: "reminderSkipLunch") } }
    @Published var reminderPausedUntil: Date? { didSet { defaults.set(reminderPausedUntil, forKey: "reminderPausedUntil") } }
    @Published private(set) var todayDrinkCount: Int
    @Published private(set) var lastDrinkAt: Date?
    private var drinkDayKey: String

    static var defaultSuite: String {
        ProcessInfo.processInfo.environment["DENGZAI_WATER_DROP_DEFAULTS"] ?? "local.dali.dengzai.WaterDropPlanet"
    }

    init(defaults: UserDefaults = UserDefaults(suiteName: HydrationPreferences.defaultSuite) ?? .standard) {
        self.defaults = defaults
        reminderEnabled = defaults.bool(forKey: "hydrationReminderEnabled")
        reminderIntervalMinutes = (defaults.object(forKey: "reminderInterval") as? Int).map { max(15, min(240, $0)) } ?? 60
        reminderStart = defaults.object(forKey: "reminderStartTime") as? Int ?? 9 * 60
        reminderEnd = defaults.object(forKey: "reminderEndTime") as? Int ?? 21 * 60
        skipLunch = defaults.object(forKey: "reminderSkipLunch") as? Bool ?? true
        reminderPausedUntil = defaults.object(forKey: "reminderPausedUntil") as? Date

        let todayKey = Self.dayKey(for: Date())
        let savedDay = defaults.string(forKey: "hydrationDrinkDay") ?? ""
        if savedDay == todayKey {
            drinkDayKey = savedDay
            todayDrinkCount = max(0, defaults.integer(forKey: "hydrationDrinkCount"))
            lastDrinkAt = defaults.object(forKey: "hydrationLastDrinkAt") as? Date
        } else {
            drinkDayKey = todayKey
            todayDrinkCount = 0
            lastDrinkAt = nil
        }
    }

    func refreshDayIfNeeded(at now: Date = Date()) {
        let key = Self.dayKey(for: now)
        guard key != drinkDayKey else { return }
        drinkDayKey = key
        todayDrinkCount = 0
        lastDrinkAt = nil
        defaults.set(drinkDayKey, forKey: "hydrationDrinkDay")
        defaults.set(0, forKey: "hydrationDrinkCount")
        defaults.removeObject(forKey: "hydrationLastDrinkAt")
    }

    func recordDrink(at now: Date = Date()) {
        refreshDayIfNeeded(at: now)
        todayDrinkCount = min(99, todayDrinkCount + 1)
        lastDrinkAt = now
        defaults.set(drinkDayKey, forKey: "hydrationDrinkDay")
        defaults.set(todayDrinkCount, forKey: "hydrationDrinkCount")
        defaults.set(now, forKey: "hydrationLastDrinkAt")
    }

    func resetReminderDefaults() {
        reminderEnabled = false
        reminderIntervalMinutes = 60
        reminderStart = 9 * 60
        reminderEnd = 21 * 60
        skipLunch = true
        reminderPausedUntil = nil
    }

    private static func dayKey(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
