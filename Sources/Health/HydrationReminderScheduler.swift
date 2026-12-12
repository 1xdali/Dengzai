import Foundation
import Combine
import AppKit

@MainActor final class HydrationReminderScheduler: NSObject, ObservableObject {
    static let shared = HydrationReminderScheduler()
    @Published private(set) var reminderActive = false
    private var subscriptions = Set<AnyCancellable>()
    private var nextTimer: Timer?
    private var snoozeDate: Date?
    private(set) var started = false

    func triggerReminder() {
        if !reminderActive { reminderActive = true }
    }

    func clearReminder() {
        if reminderActive { reminderActive = false }
    }

    func start() {
        guard !started else { return }
        started = true
        HealthRhythmCoordinator.shared.start()
    }

    func stop() {
        started = false
        subscriptions.removeAll()
        nextTimer?.invalidate()
        nextTimer = nil
        snoozeDate = nil
        clearReminder()
        HydrationReminderToastController.shared.hide()
        HealthRhythmCoordinator.shared.stop()
    }

    func snooze(minutes: Int = 15) {
        clearReminder()
        snoozeDate = Date().addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        HealthRhythmCoordinator.shared.snoozeHydration(minutes: minutes)
    }

    func reschedule() {
        HealthRhythmCoordinator.shared.reschedule()
    }

    nonisolated static func plan(
        from now: Date,
        interval: Int,
        start: Int,
        end: Int,
        skipLunch: Bool,
        pausedUntil: Date?,
        calendar: Calendar = .current,
        limit: Int = 48
    ) -> [Date] {
        guard (15...1440).contains(interval), start >= 0, end <= 1440, end > start, limit > 0 else { return [] }
        var result: [Date] = []
        let begin = max(now, pausedUntil ?? now)
        for dayOffset in 0..<3 {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: calendar.startOfDay(for: now)) else { continue }
            var minute = start + interval
            while minute <= end {
                if !(skipLunch && minute > 12 * 60 && minute < 13 * 60 + 30),
                   let date = calendar.date(byAdding: .minute, value: minute, to: day),
                   date > begin {
                    result.append(date)
                    if result.count >= limit { return result }
                }
                minute += interval
            }
        }
        return result
    }

    static func plan(from now: Date, preferences: HydrationPreferences, limit: Int = 48) -> [Date] {
        plan(
            from: now,
            interval: preferences.reminderIntervalMinutes,
            start: preferences.reminderStart,
            end: preferences.reminderEnd,
            skipLunch: preferences.skipLunch,
            pausedUntil: preferences.reminderPausedUntil,
            limit: limit
        )
    }
}
