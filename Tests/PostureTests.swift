import Foundation

final class PostureTests: XCTestCase {
    @MainActor func testHourReminderAlternationAndPersistence() {
        let audit = AuditTests(), prefs = audit.defaults()
        let model = ClockModel(defaults: prefs)
        model.postureEnabled = true
        model.workIntervalMinutes = 60
        let now = Date()
        model.sessionStart = now.addingTimeInterval(-3600)
        var reminders = 0
        let controller = GlintController(model: model)
        controller.postureReminder = { reminders += 1 }
        controller.tick(at: now.addingTimeInterval(-1))
        XCTAssertEqual(reminders, 0)
        controller.tick(at: now)
        XCTAssertEqual(reminders, 1); XCTAssertTrue(model.postureDue)
        controller.tick(at: now.addingTimeInterval(10))
        XCTAssertEqual(reminders, 1)
        let restored = ClockModel(defaults: prefs)
        XCTAssertTrue(restored.postureEnabled); XCTAssertTrue(restored.postureDue)
        XCTAssertFalse(restored.consumePostureReminder(at: now.addingTimeInterval(20)))
        model.togglePosture(at: now)
        XCTAssertTrue(model.isStanding); XCTAssertFalse(model.postureDue)
        controller.tick(at: now.addingTimeInterval(119))
        XCTAssertEqual(model.completedBreaksToday, 0)
        controller.tick(at: now.addingTimeInterval(120))
        XCTAssertEqual(model.completedBreaksToday, 0)
        controller.tick(at: now.addingTimeInterval(180))
        XCTAssertEqual(model.completedBreaksToday, 0)
        XCTAssertEqual(model.standingMinutesToday, 3)
        XCTAssertEqual(reminders, 2)
        XCTAssertTrue(ClockModel(defaults: prefs).isStanding)
        model.togglePosture(at: now.addingTimeInterval(180))
        XCTAssertFalse(model.isStanding); XCTAssertEqual(model.elapsedText, "0m")
        XCTAssertEqual(model.completedBreaksToday, 1)
        XCTAssertEqual(model.standingMinutesToday, 3)
        controller.tick(at: now.addingTimeInterval(3780))
        XCTAssertEqual(reminders, 3)
    }
    @MainActor func testDisabledAndDailyRewards() {
        let audit = AuditTests(), model = ClockModel(defaults: audit.defaults())
        let now = Date()
        model.sessionStart = now.addingTimeInterval(-7200)
        XCTAssertFalse(model.consumePostureReminder(at: now))
        model.togglePosture(at: now); XCTAssertTrue(model.isStanding)
        model.togglePosture(at: now); XCTAssertFalse(model.isStanding)
        model.postureEnabled = true
        model.sessionStart = now.addingTimeInterval(-3600)
        model.togglePosture(at: now)
        _ = model.consumePostureReminder(at: now.addingTimeInterval(180))
        XCTAssertEqual(model.completedBreaksToday, 0)
        model.togglePosture(at: now.addingTimeInterval(180))
        XCTAssertEqual(model.completedBreaksToday, 1)
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now)!
        _ = model.consumePostureReminder(at: tomorrow)
        XCTAssertEqual(model.completedBreaksToday, 0)
        model.startFocus(minutes: 1)
        let end = model.focusEnd!
        XCTAssertTrue(model.updateFocus(at: end))
        XCTAssertEqual(model.focusCompletionsToday, 1)
        XCTAssertFalse(model.updateFocus(at: end.addingTimeInterval(1)))
        XCTAssertEqual(model.focusCompletionsToday, 1)
        model.startFocus(minutes: 1); model.stopFocus()
        XCTAssertFalse(model.updateFocus(at: end.addingTimeInterval(120)))
        XCTAssertEqual(model.focusCompletionsToday, 1)
    }
    @MainActor func testFlexibleCycleThresholds() {
        let audit = AuditTests()
        let now = Date()
        for (sitting, standing, reward) in [(1800.0, 179.0, 0), (1800.0, 180.0, 1), (1800.0, 300.0, 1), (1799.0, 300.0, 0), (3600.0, 1.0, 0)] {
            let model = ClockModel(defaults: audit.defaults())
            model.postureEnabled = true
            model.sessionStart = now.addingTimeInterval(-sitting)
            model.togglePosture(at: now)
            _ = model.consumePostureReminder(at: now.addingTimeInterval(standing))
            XCTAssertEqual(model.completedBreaksToday, 0)
            model.togglePosture(at: now.addingTimeInterval(standing))
            XCTAssertEqual(model.completedBreaksToday, reward)
        }
    }
    @MainActor func testStopwatchPrecisionAndPause() {
        let parts = StopwatchPrecision.parts(62.34)
        XCTAssertEqual(parts.main, "01:02"); XCTAssertEqual(parts.fraction, ".34")
        XCTAssertEqual(StopwatchPrecision.parts(59.999).fraction, ".99")
        XCTAssertEqual(StopwatchPrecision.parts(3600).main, "1:00:00")
        let audit = AuditTests(), model = ClockModel(defaults: audit.defaults())
        model.startStopwatch()
        let now = Date(), before = model.stopwatchElapsed(at: now)
        XCTAssertTrue(model.stopwatchElapsed(at: now.addingTimeInterval(0.05)) > before)
        model.pauseStopwatch()
        XCTAssertEqual(model.stopwatchElapsed(at: now), model.stopwatchElapsed(at: now.addingTimeInterval(100)))
        model.resetStopwatch(); XCTAssertEqual(model.stopwatchElapsed(at: now), 0)
    }
    @MainActor func testIndependentReminderAndTakeover() {
        let audit = AuditTests(), prefs = audit.defaults()
        let model = ClockModel(defaults: prefs)
        let now = Date().addingTimeInterval(-1000)
        model.workIntervalMinutes = 2; model.activityIntervalMinutes = 1
        model.sessionStart = now; model.date = now.addingTimeInterval(119)
        model.postureEnabled = true
        let start = model.sessionStart, count = model.completedBreaksToday
        model.postureEnabled = false; model.postureEnabled = true
        XCTAssertEqual(model.sessionStart, start); XCTAssertFalse(model.isStanding)
        XCTAssertEqual(model.completedBreaksToday, count)
        XCTAssertFalse(model.consumePostureReminder(at: now.addingTimeInterval(119)))
        XCTAssertTrue(model.consumePostureReminder(at: now.addingTimeInterval(120)))
        XCTAssertTrue(model.postureDue); XCTAssertEqual(model.postureReminderText, "起来活动")
        XCTAssertFalse(model.consumePostureReminder(at: now.addingTimeInterval(130)))
        XCTAssertTrue(model.postureDue); XCTAssertFalse(model.isStanding)
        model.workIntervalMinutes = 240
        XCTAssertTrue(ClockModel(defaults: prefs).postureDue)
        model.workIntervalMinutes = 5
        XCTAssertTrue(model.postureDue) // A latched reminder stays until manual switch.
        model.togglePosture(at: now.addingTimeInterval(140))
        XCTAssertTrue(model.isStanding); XCTAssertFalse(model.postureDue)
        XCTAssertFalse(model.consumePostureReminder(at: now.addingTimeInterval(199)))
        XCTAssertTrue(model.consumePostureReminder(at: now.addingTimeInterval(200)))
        XCTAssertEqual(model.postureReminderText, "继续工作")
        let activityStart = model.sessionStart
        model.postureEnabled = false
        XCTAssertFalse(model.postureDue); XCTAssertTrue(model.isStanding)
        XCTAssertEqual(model.sessionStart, activityStart)
        let restored = ClockModel(defaults: prefs)
        XCTAssertFalse(restored.postureEnabled); XCTAssertTrue(restored.isStanding)
        XCTAssertEqual(restored.sessionStart, activityStart)
        XCTAssertEqual(restored.workIntervalMinutes, 5); XCTAssertEqual(restored.activityIntervalMinutes, 1)
        restored.togglePosture(at: now.addingTimeInterval(210))
        XCTAssertFalse(restored.isStanding) // Reminder-off still tracks and switches.
        let fresh = audit.defaults()
        let first = ClockModel(defaults: fresh)
        XCTAssertEqual(ClockModel(defaults: fresh).sessionStart, first.sessionStart)
        let custom = ClockModel(defaults: audit.defaults())
        custom.workIntervalMinutes = 2; custom.activityIntervalMinutes = 1
        custom.sessionStart = now.addingTimeInterval(-120)
        custom.togglePosture(at: now); custom.togglePosture(at: now.addingTimeInterval(60))
        XCTAssertEqual(custom.completedBreaksToday, 1)
        model.workIntervalMinutes = 0; XCTAssertEqual(model.workIntervalMinutes, 5)
        model.activityIntervalMinutes = 100; XCTAssertEqual(model.activityIntervalMinutes, 1)
    }

}
