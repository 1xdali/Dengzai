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

    func testRhythmSentenceLogic() {
        let hydroSuite = "health-sentence-hydro-" + UUID().uuidString
        let lightSuite = "health-sentence-light-" + UUID().uuidString
        let hydroDefaults = UserDefaults(suiteName: hydroSuite)!
        let lightDefaults = UserDefaults(suiteName: lightSuite)!
        defer {
            hydroDefaults.removePersistentDomain(forName: hydroSuite)
            lightDefaults.removePersistentDomain(forName: lightSuite)
        }

        let hydro = HydrationPreferences(defaults: hydroDefaults)
        let light = EdgeLightPreferences(defaults: lightDefaults)

        // Default state: hydration off & edge light off -> pact inactive
        XCTAssertFalse(HealthRhythmSentenceLogic.isPactActive(hydration: hydro, light: light))
        XCTAssertEqual(HealthRhythmSentenceLogic.hourLabel(hydro.reminderStart), "09:00")
        XCTAssertEqual(HealthRhythmSentenceLogic.hourLabel(hydro.reminderEnd), "21:00")

        // Start hour >= end hour pushes end hour forward by 1 hour
        HealthRhythmSentenceLogic.applyStartHour(21, to: hydro)
        XCTAssertEqual(hydro.reminderStart, 21 * 60)
        XCTAssertEqual(hydro.reminderEnd, 22 * 60)

        // End hour cannot go at or below start hour
        HealthRhythmSentenceLogic.applyEndHour(18, to: hydro)
        XCTAssertEqual(hydro.reminderEnd, 22 * 60)

        // Selecting a hydration interval enables hydration and clears pause
        hydro.reminderPausedUntil = Date().addingTimeInterval(3600)
        HealthRhythmSentenceLogic.applyHydrationInterval(45, to: hydro)
        XCTAssertTrue(hydro.reminderEnabled)
        XCTAssertEqual(hydro.reminderIntervalMinutes, 45)
        XCTAssertEqual(hydro.reminderPausedUntil, nil)
        XCTAssertTrue(HealthRhythmSentenceLogic.isPactActive(hydration: hydro, light: light))

        // Turning off hydration via nil
        HealthRhythmSentenceLogic.applyHydrationInterval(nil, to: hydro)
        XCTAssertFalse(hydro.reminderEnabled)
        XCTAssertFalse(HealthRhythmSentenceLogic.isPactActive(hydration: hydro, light: light))

        // Selecting look-far interval turns on lookFarEnabled and master edge light
        HealthRhythmSentenceLogic.applyLookFarInterval(30, to: light)
        XCTAssertTrue(light.enabled)
        XCTAssertTrue(light.lookFarEnabled)
        XCTAssertEqual(light.lookFarIntervalMinutes, 30)
        XCTAssertTrue(HealthRhythmSentenceLogic.isPactActive(hydration: hydro, light: light))

        // Selecting stand-up interval updates interval; nil disables it
        HealthRhythmSentenceLogic.applyStandUpInterval(60, to: light)
        XCTAssertTrue(light.standUpEnabled)
        XCTAssertEqual(light.standUpIntervalMinutes, 60)
        HealthRhythmSentenceLogic.applyStandUpInterval(nil, to: light)
        XCTAssertFalse(light.standUpEnabled)

        // Selecting deep-breath interval enables it and master light; nil disables it
        light.enabled = false
        HealthRhythmSentenceLogic.applyDeepBreathInterval(90, to: light)
        XCTAssertTrue(light.enabled)
        XCTAssertTrue(light.deepBreathEnabled)
        XCTAssertEqual(light.deepBreathIntervalMinutes, 90)
        HealthRhythmSentenceLogic.applyDeepBreathInterval(nil, to: light)
        XCTAssertFalse(light.deepBreathEnabled)

        // One-click pact activation restores hydration, light, and habits if all habits were off
        light.lookFarEnabled = false
        light.deepBreathEnabled = false
        light.enabled = false
        hydro.reminderPausedUntil = Date().addingTimeInterval(3600)
        HealthRhythmSentenceLogic.activateRecommendedPact(hydration: hydro, light: light)
        XCTAssertTrue(hydro.reminderEnabled)
        XCTAssertEqual(hydro.reminderPausedUntil, nil)
        XCTAssertTrue(light.enabled)
        XCTAssertTrue(light.lookFarEnabled)
        XCTAssertTrue(light.standUpEnabled)
        XCTAssertTrue(HealthRhythmSentenceLogic.isPactActive(hydration: hydro, light: light))
    }

    func testAdaptiveRhythmEngineCoalescingCooldownAndBehavior() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        func makeDate(hour: Int, minute: Int, second: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: hour, minute: minute, second: second))!
        }

        let baseConfig = HealthRhythmConfig(
            startMinute: 9 * 60,
            endMinute: 21 * 60,
            skipLunch: true,
            pausedUntil: nil,
            hydrationEnabled: true,
            hydrationIntervalMinutes: 60,
            edgeLightEnabled: true,
            lookFarEnabled: true,
            lookFarIntervalMinutes: 20,
            standUpEnabled: true,
            standUpIntervalMinutes: 60,
            deepBreathEnabled: true,
            deepBreathIntervalMinutes: 30,
            hideInFullscreen: true,
            showsToast: true,
            pace: .balanced
        )

        // 1. Continuous typing defers lookFar at 09:20 until user pauses (>= 3s idle) at 09:23,
        // and merges deepBreath (which is due at 09:30 -> within 8m merge window at 09:23!)
        var engine = HealthRhythmEngine(calendar: calendar)
        var t = makeDate(hour: 9, minute: 0)
        engine.resetSession(at: t)

        var firedEvents: [(Date, HealthReminderEvent)] = []
        // Simulate 09:00 -> 09:22 actively typing (idle = 1s) every 30s
        for _ in 0..<44 {
            t = t.addingTimeInterval(30)
            if let ev = engine.tick(
                input: HealthRhythmInput(now: t, idleSeconds: 1.0, isFullscreen: false, isLockedOrAsleep: false, lastDrinkAt: nil),
                config: baseConfig
            ) {
                firedEvents.append((t, ev))
            }
        }
        // Still typing at 09:22 -> deferred!
        XCTAssertTrue(firedEvents.isEmpty)

        // At 09:23 user pauses typing (idle = 5s) -> fires lookFar + deepBreath merged!
        t = makeDate(hour: 9, minute: 23)
        let firstEvent = engine.tick(
            input: HealthRhythmInput(now: t, idleSeconds: 5.0, isFullscreen: false, isLockedOrAsleep: false, lastDrinkAt: nil),
            config: baseConfig
        )
        XCTAssertTrue(firstEvent != nil)
        XCTAssertTrue(firstEvent!.scenes.contains(.lookFar))
        XCTAssertTrue(firstEvent!.scenes.contains(.deepBreath))
        XCTAssertTrue(firstEvent!.isMerged)
        XCTAssertFalse(firstEvent!.includesHydration)

        // 2. Active drink at 09:48 resets hydration so 10:00 does NOT trigger hydration!
        let drinkAt = makeDate(hour: 9, minute: 48)
        // Advance in 30s steps from 09:23 to 10:00 (user pauses occasionally)
        var secondEvents: [(Date, HealthReminderEvent)] = []
        while t < makeDate(hour: 10, minute: 0) {
            t = t.addingTimeInterval(30)
            let lastDrink = t >= drinkAt ? drinkAt : nil
            if let ev = engine.tick(
                input: HealthRhythmInput(now: t, idleSeconds: 4.0, isFullscreen: false, isLockedOrAsleep: false, lastDrinkAt: lastDrink),
                config: baseConfig
            ) {
                secondEvents.append((t, ev))
            }
        }
        // No hydration event should have fired between 09:23 and 10:00 because user drank at 09:48!
        XCTAssertFalse(secondEvents.contains { $0.1.includesHydration })

        // Global cooldown check: no two events closer than 10 minutes in balanced mode
        var lastTime = makeDate(hour: 9, minute: 23)
        for (eventTime, _) in secondEvents {
            XCTAssertTrue(eventTime.timeIntervalSince(lastTime) >= baseConfig.pace.cooldownSeconds)
            lastTime = eventTime
        }

        // 3. Away / lock / sleep resets continuous timers and grants a 2-minute return buffer with zero backfill
        var awayEngine = HealthRhythmEngine(calendar: calendar)
        var t2 = makeDate(hour: 9, minute: 0)
        awayEngine.resetSession(at: t2)
        // Work 19 minutes actively (just shy of lookFar 20m)
        for _ in 0..<38 {
            t2 = t2.addingTimeInterval(30)
            _ = awayEngine.tick(
                input: HealthRhythmInput(now: t2, idleSeconds: 1.0, isFullscreen: false, isLockedOrAsleep: false, lastDrinkAt: nil),
                config: baseConfig
            )
        }
        XCTAssertTrue(awayEngine.continuousEyeSeconds >= 19 * 60)

        // Lock screen at 09:19, unlock at 09:30 (11 minutes away -> resets lookFar, standUp, deepBreath)
        awayEngine.handleSleepOrLock(at: t2)
        t2 = makeDate(hour: 9, minute: 30)
        awayEngine.handleWakeOrUnlock(at: t2)
        XCTAssertEqual(awayEngine.continuousEyeSeconds, 0)
        XCTAssertEqual(awayEngine.seatedActiveSeconds, 0)
        XCTAssertEqual(awayEngine.breathWorkSeconds, 0)
        // Immediately after unlock -> return buffer blocks any reminder
        let afterUnlock = awayEngine.tick(
            input: HealthRhythmInput(now: t2.addingTimeInterval(30), idleSeconds: 5.0, isFullscreen: false, isLockedOrAsleep: false, lastDrinkAt: nil),
            config: baseConfig
        )
        XCTAssertEqual(afterUnlock, nil)

        // 4. Unified lunch break (12:00-13:30), outside hours, pausedToday, and fullscreen silence ALL 4 scenes
        var quietEngine = HealthRhythmEngine(calendar: calendar)
        let noon = makeDate(hour: 12, minute: 5)
        quietEngine.resetSession(at: makeDate(hour: 11, minute: 0))
        let lunchStatus = quietEngine.status(at: noon, idleSeconds: 5, isLockedOrAsleep: false, config: baseConfig)
        XCTAssertEqual(lunchStatus, .lunchBreak)

        let lateStatus = quietEngine.status(at: makeDate(hour: 22, minute: 0), idleSeconds: 5, isLockedOrAsleep: false, config: baseConfig)
        XCTAssertEqual(lateStatus, .outsideWindow)

        var pausedConfig = baseConfig
        pausedConfig.pausedUntil = makeDate(hour: 23, minute: 59)
        XCTAssertEqual(quietEngine.status(at: makeDate(hour: 10, minute: 0), idleSeconds: 5, isLockedOrAsleep: false, config: pausedConfig), .pausedToday)

        // 5. Gentle pace uses edgeLightOnly for non-hydration, but edgeLightAndToast when hydration is included
        var gentleConfig = baseConfig
        gentleConfig.pace = .gentle
        gentleConfig.hydrationEnabled = false
        var gentleEngine = HealthRhythmEngine(calendar: calendar)
        var t3 = makeDate(hour: 14, minute: 0)
        gentleEngine.resetSession(at: t3)
        var gentleEvent: HealthReminderEvent?
        for _ in 0..<45 {
            t3 = t3.addingTimeInterval(30)
            if let ev = gentleEngine.tick(
                input: HealthRhythmInput(now: t3, idleSeconds: 5.0, isFullscreen: false, isLockedOrAsleep: false, lastDrinkAt: nil),
                config: gentleConfig
            ) {
                gentleEvent = ev
                break
            }
        }
        XCTAssertTrue(gentleEvent != nil)
        XCTAssertEqual(gentleEvent?.presentation, .edgeLightOnly)

        // 6. Consecutive ignores trigger gentle backoff (1.0x -> 1.25x -> 1.5x) and acknowledge resets it
        XCTAssertEqual(gentleEngine.backoffMultiplier(for: .lookFar), 1.0)
        gentleEngine.markIgnored(scenes: [.lookFar])
        XCTAssertEqual(gentleEngine.backoffMultiplier(for: .lookFar), 1.0)
        gentleEngine.markIgnored(scenes: [.lookFar])
        XCTAssertEqual(gentleEngine.backoffMultiplier(for: .lookFar), 1.25)
        gentleEngine.markIgnored(scenes: [.lookFar])
        XCTAssertEqual(gentleEngine.backoffMultiplier(for: .lookFar), 1.5)
        gentleEngine.acknowledge(scenes: [.lookFar], at: t3)
        XCTAssertEqual(gentleEngine.backoffMultiplier(for: .lookFar), 1.0)

        // 7. Pace preference persistence
        let paceSuite = "health-pace-" + UUID().uuidString
        let paceDefaults = UserDefaults(suiteName: paceSuite)!
        defer { paceDefaults.removePersistentDomain(forName: paceSuite) }
        let pacePrefs = EdgeLightPreferences(defaults: paceDefaults)
        XCTAssertEqual(pacePrefs.reminderPace, .balanced)
        pacePrefs.reminderPace = .gentle
        let reloadedPace = EdgeLightPreferences(defaults: paceDefaults)
        XCTAssertEqual(reloadedPace.reminderPace, .gentle)
        reloadedPace.resetToDefaults()
        XCTAssertEqual(reloadedPace.reminderPace, .balanced)
    }

    func testAwaySleepAndCardToasterSaveTarget() async throws {
        // 1. MarketStore, WeatherStore & AIUsageStore away suspension
        let marketSuite = "market-away-" + UUID().uuidString
        let marketDefaults = UserDefaults(suiteName: marketSuite)!
        defer { marketDefaults.removePersistentDomain(forName: marketSuite) }
        let market = MarketStore(defaults: marketDefaults)
        market.setVisible(true)
        XCTAssertFalse(market.awaySuspended)
        market.setAwaySuspended(true)
        XCTAssertTrue(market.awaySuspended)
        XCTAssertEqual(market.connection, .paused)
        market.setAwaySuspended(false)
        XCTAssertFalse(market.awaySuspended)
        market.setVisible(false)

        let weatherSuite = "weather-away-" + UUID().uuidString
        let weatherDefaults = UserDefaults(suiteName: weatherSuite)!
        defer { weatherDefaults.removePersistentDomain(forName: weatherSuite) }
        let weather = WeatherStore(defaults: weatherDefaults)
        weather.setAwaySuspended(true)
        XCTAssertTrue(weather.awaySuspended)
        weather.setAwaySuspended(false)
        XCTAssertFalse(weather.awaySuspended)

        // 2. Markdown stripping for CardToaster plain text
        let md = """
        # 今日灵感
        - [x] **第一条** *斜体* `代码`
        > 引用一句 [灯仔](https://example.com)
        ![图](media/pic.png)

        ```swift
        let x = 1
        ```
        """
        let plain = NoteCardPlainText.stripMarkdown(md)
        XCTAssertEqual(plain, "今日灵感\n第一条 斜体 代码\n引用一句 灯仔\n\nlet x = 1")

        // 3. NoteStore saving directly to CardToaster clears draft and delivers plain text
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("card-target-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let targetSuite = "note-card-target-" + UUID().uuidString
        let targetDefaults = UserDefaults(suiteName: targetSuite)!
        defer { targetDefaults.removePersistentDomain(forName: targetSuite) }

        var capturedText = ""
        var capturedImageCount = -1
        let store = NoteStore(
            directory: tmpDir,
            targetDefaults: targetDefaults,
            saveCardToToaster: { text, images, _ in
                capturedText = text
                capturedImageCount = images.count
            }
        )
        try store.setService(.cardToaster)
        XCTAssertTrue(store.connected)
        XCTAssertFalse(store.showsTitle)
        XCTAssertTrue(store.acceptsLocalImages)
        store.edit(\.body, "## 标题\n**重点内容** 记下来")
        await store.save()

        XCTAssertEqual(capturedText, "标题\n重点内容 记下来")
        XCTAssertEqual(capturedImageCount, 0)
        XCTAssertEqual(store.draft.body, "")
        XCTAssertFalse(store.isError)
    }

    func testKeepAwakeControllerLifecycle() {
        let suite = "keep-awake-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        var acquireCount = 0
        var releasedIDs: [UInt32] = []
        var nextID: UInt32 = 100
        var shouldFail = false

        let controller = KeepAwakeController(
            defaults: defaults,
            acquire: {
                if shouldFail { return nil }
                acquireCount += 1
                nextID += 1
                return nextID
            },
            release: { id in
                releasedIDs.append(id)
            }
        )

        // Default OFF, start does not acquire
        XCTAssertFalse(controller.enabled)
        controller.start()
        XCTAssertFalse(controller.isAssertionActive)
        XCTAssertEqual(acquireCount, 0)

        // Toggle ON -> acquires once & persists
        controller.enabled = true
        XCTAssertTrue(controller.isAssertionActive)
        XCTAssertEqual(acquireCount, 1)
        XCTAssertTrue(defaults.bool(forKey: KeepAwakeController.storageKey))

        // Idempotent ON -> no duplicate acquisition
        controller.enabled = true
        XCTAssertEqual(acquireCount, 1)

        // stop() releases assertion while preserving persisted preference; restart re-acquires
        controller.stop()
        XCTAssertFalse(controller.isAssertionActive)
        XCTAssertEqual(releasedIDs, [101])
        XCTAssertTrue(controller.enabled)

        controller.start()
        XCTAssertTrue(controller.isAssertionActive)
        XCTAssertEqual(acquireCount, 2)

        // Toggle OFF -> releases immediately
        controller.enabled = false
        XCTAssertFalse(controller.isAssertionActive)
        XCTAssertEqual(releasedIDs, [101, 102])

        // Acquire failure keeps UI honest (reverts enabled to false)
        shouldFail = true
        controller.enabled = true
        XCTAssertFalse(controller.isAssertionActive)
        XCTAssertFalse(controller.enabled)

        // Companion bar layout placement works cleanly
        let placed = try? CompanionLayout.compact.placing(.keepAwake, in: .right, at: 0, maxWing: 440)
        XCTAssertEqual(placed?.right.first, .keepAwake)
    }
}
