import Foundation

@MainActor
struct EdgeLightTests {
    func testPreferencesPersistenceEnvelopeAndHydrationLink() {
        let suite = "edge-light-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let prefs = EdgeLightPreferences(defaults: defaults)
        XCTAssertFalse(prefs.enabled)
        XCTAssertEqual(prefs.lookFarIntervalMinutes, 20)
        XCTAssertEqual(prefs.standUpIntervalMinutes, 50)
        XCTAssertEqual(prefs.deepBreathIntervalMinutes, 45)
        XCTAssertTrue(prefs.hideInFullscreen)
        XCTAssertTrue(prefs.showsToast)
        XCTAssertEqual(prefs.color(for: .hydration), .aqua)
        XCTAssertEqual(prefs.color(for: .lookFar), .emerald)
        XCTAssertEqual(prefs.color(for: .standUp), .sunrise)
        XCTAssertEqual(prefs.color(for: .deepBreath), .iceBlue)

        prefs.enabled = true
        prefs.intensity = 2.5
        XCTAssertEqual(prefs.intensity, 1.0)
        prefs.intensity = 0.05
        XCTAssertEqual(prefs.intensity, 0.25)
        prefs.intensity = 0.75
        prefs.lookFarIntervalMinutes = 30
        prefs.standUpIntervalMinutes = 60
        prefs.deepBreathEnabled = true
        prefs.deepBreathIntervalMinutes = 90
        prefs.setColor(.coral, for: .lookFar)
        prefs.setColor(.amber, for: .hydration)

        let reloaded = EdgeLightPreferences(defaults: defaults)
        XCTAssertTrue(reloaded.enabled)
        XCTAssertEqual(reloaded.intensity, 0.75)
        XCTAssertEqual(reloaded.lookFarIntervalMinutes, 30)
        XCTAssertEqual(reloaded.standUpIntervalMinutes, 60)
        XCTAssertTrue(reloaded.deepBreathEnabled)
        XCTAssertEqual(reloaded.deepBreathIntervalMinutes, 90)
        XCTAssertEqual(reloaded.color(for: .lookFar), .coral)
        XCTAssertEqual(reloaded.color(for: .hydration), .amber)

        // Envelope fade-in / steady / fade-out
        XCTAssertEqual(EdgeLightEnvelope.alpha(elapsed: 0, duration: 10), 0)
        XCTAssertTrue(EdgeLightEnvelope.alpha(elapsed: 0.6, duration: 10) > 0.4)
        XCTAssertEqual(EdgeLightEnvelope.alpha(elapsed: 5, duration: 10), 1)
        XCTAssertEqual(EdgeLightEnvelope.alpha(elapsed: 10, duration: 10), 0)
        XCTAssertEqual(EdgeLightEnvelope.alpha(elapsed: 11, duration: 10), 0)

        // 4-3-5 breath cycle
        let startBreath = EdgeLightEnvelope.breathPulse(elapsed: 0)
        let peakBreath = EdgeLightEnvelope.breathPulse(elapsed: 4.0)
        let endBreath = EdgeLightEnvelope.breathPulse(elapsed: 11.99)
        XCTAssertTrue(peakBreath > startBreath + 0.7)
        XCTAssertTrue(endBreath < 0.25)

        // Daily slots calculation skips lunch 12:00-13:30
        let slots = EdgeLightEnvelope.dailySlots(startMinute: 9 * 60, endMinute: 15 * 60, intervalMinutes: 60, skipLunch: true)
        XCTAssertEqual(slots, [10 * 60, 11 * 60, 12 * 60, 14 * 60, 15 * 60])

        // Automatic hydration link (when EdgeLight enabled), custom color forwarding & fullscreen guard
        var presented: [(EdgeLightScene, EdgeLightColorPreset)] = []
        var toasted: [(EdgeLightScene, EdgeLightColorPreset)] = []
        var fullscreen = false
        let scheduler = EdgeLightScheduler(
            preferences: reloaded,
            present: { scene, color, _, _ in presented.append((scene, color)) },
            presentToast: { scene, color, _, _ in toasted.append((scene, color)) },
            dismissOverlay: {},
            isFullscreen: { fullscreen }
        )

        reloaded.enabled = false
        XCTAssertFalse(scheduler.triggerHydrationIfLinked())
        XCTAssertTrue(presented.isEmpty)

        reloaded.enabled = true
        fullscreen = true
        reloaded.hideInFullscreen = true
        XCTAssertFalse(scheduler.triggerHydrationIfLinked())

        fullscreen = false
        XCTAssertTrue(scheduler.triggerHydrationIfLinked())
        XCTAssertEqual(presented.count, 1)
        XCTAssertEqual(presented[0].0, .hydration)
        XCTAssertEqual(presented[0].1, .amber)

        // Manual preview works even in fullscreen, triggers toast with custom color, and toggles off
        fullscreen = true
        scheduler.preview(.lookFar)
        XCTAssertEqual(scheduler.activeScene, .lookFar)
        XCTAssertEqual(toasted.count, 1)
        XCTAssertEqual(toasted[0].0, .lookFar)
        XCTAssertEqual(toasted[0].1, .coral)
        scheduler.preview(.lookFar)
        XCTAssertEqual(scheduler.activeScene, nil)

        // Reset to defaults restores colors, switches, intervals & keeps drink count
        reloaded.showsToast = false
        reloaded.resetToDefaults()
        XCTAssertFalse(reloaded.enabled)
        XCTAssertEqual(reloaded.intensity, 0.68)
        XCTAssertEqual(reloaded.lookFarIntervalMinutes, 20)
        XCTAssertEqual(reloaded.standUpIntervalMinutes, 50)
        XCTAssertEqual(reloaded.deepBreathIntervalMinutes, 45)
        XCTAssertTrue(reloaded.showsToast)
        XCTAssertEqual(reloaded.color(for: .lookFar), .emerald)
        XCTAssertEqual(reloaded.color(for: .hydration), .aqua)

        let hydroDefaults = UserDefaults(suiteName: "health-reset-" + UUID().uuidString)!
        let hydro = HydrationPreferences(defaults: hydroDefaults)
        hydro.reminderEnabled = true
        hydro.reminderIntervalMinutes = 30
        hydro.recordDrink()
        hydro.resetReminderDefaults()
        XCTAssertFalse(hydro.reminderEnabled)
        XCTAssertEqual(hydro.reminderIntervalMinutes, 60)
        XCTAssertEqual(hydro.todayDrinkCount, 1)
        scheduler.stop()
    }
}
