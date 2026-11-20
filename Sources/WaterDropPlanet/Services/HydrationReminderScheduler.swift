import Foundation
import Combine
import AppKit

/// In-app hydration reminder scheduler that drops a pixel-art Toast from the Companion/Notch bar
/// (or top of the main screen when not in Companion mode), without relying on macOS system notifications.
@MainActor final class HydrationReminderScheduler: NSObject {
    static let shared = HydrationReminderScheduler()
    private var subscriptions = Set<AnyCancellable>()
    private var nextTimer: Timer?
    private var snoozeDate: Date?
    private(set) var started = false
    @Published private(set) var permissionDenied = false

    static var available: Bool { true }

    func start() {
        guard !started else { return }
        started = true
        let prefs = WaterDropPlanetPreferences.shared
        Publishers.MergeMany([
            prefs.$reminderEnabled.map { _ in () }.eraseToAnyPublisher(),
            prefs.$reminderIntervalMinutes.map { _ in () }.eraseToAnyPublisher(),
            prefs.$reminderStart.map { _ in () }.eraseToAnyPublisher(),
            prefs.$reminderEnd.map { _ in () }.eraseToAnyPublisher(),
            prefs.$skipLunch.map { _ in () }.eraseToAnyPublisher(),
            prefs.$reminderPausedUntil.map { _ in () }.eraseToAnyPublisher()
        ]).debounce(for: .milliseconds(250), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.reschedule() }.store(in: &subscriptions)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in self?.reschedule() }.store(in: &subscriptions)
        reschedule()
    }

    func stop() {
        started = false
        subscriptions.removeAll()
        nextTimer?.invalidate()
        nextTimer = nil
        snoozeDate = nil
        HydrationReminderToastController.shared.hide()
    }

    /// Enables pixel Toast reminders immediately — no macOS system notification permission required.
    func requestPermissionAndEnable(_ completion: @escaping @MainActor (Bool) -> Void) {
        if !started { start() }
        permissionDenied = false
        WaterDropPlanetPreferences.shared.reminderEnabled = true
        reschedule()
        completion(true)
    }

    func snooze(minutes: Int = 15) {
        snoozeDate = Date().addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        reschedule()
    }

    func reschedule() {
        nextTimer?.invalidate()
        nextTimer = nil
        guard started else { return }
        let prefs = WaterDropPlanetPreferences.shared
        guard prefs.reminderEnabled else { return }

        let now = Date()
        let planned = Self.plan(from: now, preferences: prefs).first
        let nextFire: Date?
        if let snoozeDate, snoozeDate > now {
            nextFire = planned.map { min(snoozeDate, $0) } ?? snoozeDate
        } else {
            snoozeDate = nil
            nextFire = planned
        }
        guard let fireAt = nextFire else { return }
        let interval = max(1, fireAt.timeIntervalSince(now))
        nextTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.started, WaterDropPlanetPreferences.shared.reminderEnabled else { return }
                self.snoozeDate = nil
                HydrationReminderToastController.shared.show()
                self.reschedule()
            }
        }
    }

    /// Pure planning so the window rules (quiet hours, lunch, pause) are testable.
    nonisolated static func plan(from now: Date, interval: Int, start: Int, end: Int, skipLunch: Bool, pausedUntil: Date?,
                                 calendar: Calendar = .current, limit: Int = 48) -> [Date] {
        guard interval >= 15, end > start else { return [] }
        var result: [Date] = []
        let begin = max(now, pausedUntil ?? now)
        for dayOffset in 0..<3 {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: calendar.startOfDay(for: now)) else { continue }
            var minute = start + interval
            while minute <= end {
                if !(skipLunch && minute > 12 * 60 && minute < 13 * 60 + 30), let date = calendar.date(byAdding: .minute, value: minute, to: day), date > begin {
                    result.append(date)
                    if result.count >= limit { return result }
                }
                minute += interval
            }
        }
        return result
    }

    static func plan(from now: Date, preferences: WaterDropPlanetPreferences) -> [Date] {
        plan(from: now, interval: preferences.reminderIntervalMinutes, start: preferences.reminderStart, end: preferences.reminderEnd,
             skipLunch: preferences.skipLunch, pausedUntil: preferences.reminderPausedUntil)
    }
}
