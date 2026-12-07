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
        let prefs = HydrationPreferences.shared
        Publishers.MergeMany([
            prefs.$reminderEnabled.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            prefs.$reminderIntervalMinutes.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            prefs.$reminderStart.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            prefs.$reminderEnd.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            prefs.$skipLunch.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            prefs.$reminderPausedUntil.dropFirst().map { _ in () }.eraseToAnyPublisher()
        ])
        .debounce(for: .milliseconds(250), scheduler: DispatchQueue.main)
        .sink { [weak self] in self?.reschedule() }
        .store(in: &subscriptions)

        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reschedule() }
            .store(in: &subscriptions)

        reschedule()
    }

    func stop() {
        started = false
        subscriptions.removeAll()
        nextTimer?.invalidate()
        nextTimer = nil
        snoozeDate = nil
        clearReminder()
        HydrationReminderToastController.shared.hide()
    }

    func snooze(minutes: Int = 15) {
        clearReminder()
        snoozeDate = Date().addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        reschedule()
    }

    func reschedule() {
        nextTimer?.invalidate()
        nextTimer = nil
        guard started else { return }
        let prefs = HydrationPreferences.shared
        let now = Date()
        let isPaused = (prefs.reminderPausedUntil ?? now) > now
        if !prefs.reminderEnabled || isPaused {
            snoozeDate = nil
            clearReminder()
            HydrationReminderToastController.shared.hide()
        }
        guard prefs.reminderEnabled else { return }
        guard let fireAt = snoozeDate.flatMap({ $0 > now ? $0 : nil })
                ?? Self.plan(from: now, preferences: prefs, limit: 1).first else { return }
        let interval = max(1, fireAt.timeIntervalSince(now))
        nextTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] timer in
            Task { @MainActor in
                guard let self, self.nextTimer === timer else { return }
                let prefs = HydrationPreferences.shared
                let now = Date()
                guard prefs.reminderEnabled, (prefs.reminderPausedUntil ?? now) <= now else {
                    self.reschedule()
                    return
                }
                self.snoozeDate = nil
                self.reschedule(from: max(now, fireAt.addingTimeInterval(1)))
                HydrationReminderToastController.shared.show()
                EdgeLightScheduler.shared.triggerHydrationIfLinked()
            }
        }
    }

    private func reschedule(from reference: Date) {
        nextTimer?.invalidate()
        nextTimer = nil
        guard started else { return }
        let prefs = HydrationPreferences.shared
        let isPaused = (prefs.reminderPausedUntil ?? reference) > reference
        if !prefs.reminderEnabled || isPaused {
            snoozeDate = nil
            clearReminder()
            HydrationReminderToastController.shared.hide()
        }
        guard prefs.reminderEnabled else { return }
        guard let fireAt = snoozeDate.flatMap({ $0 > reference ? $0 : nil })
                ?? Self.plan(from: reference, preferences: prefs, limit: 1).first else { return }
        let interval = max(1, fireAt.timeIntervalSince(Date()))
        nextTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] timer in
            Task { @MainActor in
                guard let self, self.nextTimer === timer else { return }
                let prefs = HydrationPreferences.shared
                let now = Date()
                guard prefs.reminderEnabled, (prefs.reminderPausedUntil ?? now) <= now else {
                    self.reschedule()
                    return
                }
                self.snoozeDate = nil
                self.reschedule(from: max(now, fireAt.addingTimeInterval(1)))
                HydrationReminderToastController.shared.show()
                EdgeLightScheduler.shared.triggerHydrationIfLinked()
            }
        }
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
