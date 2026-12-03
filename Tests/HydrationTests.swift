import Foundation

final class HydrationTests: XCTestCase {
    func testHydrationReminderPlan() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 9, minute: 0))!
        let dates = HydrationReminderScheduler.plan(
            from: now,
            interval: 60,
            start: 9 * 60,
            end: 15 * 60,
            skipLunch: true,
            pausedUntil: nil,
            calendar: calendar,
            limit: 10
        )
        // 10:00, 11:00, 12:00 (13:00 skipped for lunch 12:00-13:30), 14:00, 15:00
        let hoursDay0 = dates.prefix(5).map { calendar.component(.hour, from: $0) }
        XCTAssertEqual(hoursDay0, [10, 11, 12, 14, 15])

        let paused = calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 12, minute: 30))!
        let afterPause = HydrationReminderScheduler.plan(
            from: now,
            interval: 60,
            start: 9 * 60,
            end: 15 * 60,
            skipLunch: true,
            pausedUntil: paused,
            calendar: calendar,
            limit: 2
        )
        XCTAssertEqual(afterPause.map { calendar.component(.hour, from: $0) }, [14, 15])

        let invalid = HydrationReminderScheduler.plan(
            from: now,
            interval: 10,
            start: 9 * 60,
            end: 15 * 60,
            skipLunch: false,
            pausedUntil: nil,
            calendar: calendar
        )
        XCTAssertTrue(invalid.isEmpty)
    }
}
