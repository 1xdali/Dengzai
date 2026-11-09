import Foundation
import AppKit
import Combine
import SwiftUI

@MainActor final class FakeLoginItemService: LoginItemManaging {
    var state: LoginItemState = .off
    var registrations = 0
    var removals = 0
    var settingsOpened = 0
    var failure = false
    var needsApproval = false
    func register() throws {
        registrations += 1
        if failure { throw NoteError(message: "test failure") }
        state = needsApproval ? .requiresApproval : .enabled
    }
    func unregister() async throws {
        removals += 1
        if failure { throw NoteError(message: "test failure") }
        state = .off
    }
    func openSettings() { settingsOpened += 1 }
}

private final class ProbeClockSound: ClockSoundPlaying {
    var ticks = 0
    var suspensions = 0
    func clearPending() { suspensions += 1 }
    func play(forSecond second: Int) { ticks += 1 }
    func playChime(times: Int) {}
}

final class GlintTests: XCTestCase {
    func testSilentClockDoesNotAllocateAudioAndSuspendsExistingPlayer() {
        let domain = "clock-sound-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let model = ClockModel(defaults: defaults)
        let player = ProbeClockSound()
        var allocations = 0
        let engine = GlintController(model: model, makePlayer: { allocations += 1; return player })
        engine.soundAllowed = { true }
        let base = Date()
        engine.tick(at: base)
        XCTAssertEqual(allocations, 0)
        model.muted = false
        engine.tick(at: base.addingTimeInterval(1))
        XCTAssertEqual(allocations, 1)
        model.muted = true
        engine.tick(at: base.addingTimeInterval(2))
        XCTAssertEqual(player.suspensions, 1)
        model.muted = false
        engine.tick(at: base.addingTimeInterval(3))
        XCTAssertEqual(allocations, 1)
        engine.soundAllowed = { false }
        engine.tick(at: base.addingTimeInterval(4))
        XCTAssertEqual(player.suspensions, 2)
    }

    func testClockTicksDoNotInvalidateTextPaletteOrPublishUnchangedState() {
        let domain = "clock-refresh-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let model = ClockModel(defaults: defaults)
        let palette = ClockPaletteState(model: model)
        let engine = GlintController(model: model)
        let base = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 9, minute: 1, second: 0))!
        model.sessionStart = base
        var updates = 0, paletteUpdates = 0
        let realtime = model.objectWillChange.sink { updates += 1 }
        let colors = palette.objectWillChange.sink { paletteUpdates += 1 }
        for second in 0..<60 { engine.tick(at: base.addingTimeInterval(Double(second))) }
        XCTAssertEqual(updates, 60) // Date changes; elapsed/call state do not.
        XCTAssertEqual(paletteUpdates, 0)
        engine.tick(at: base.addingTimeInterval(60))
        XCTAssertEqual(model.elapsedText, "1m")
        XCTAssertEqual(model.minuteTick, 1)
        XCTAssertEqual(paletteUpdates, 0)
        model.themeIndex = 2
        XCTAssertEqual(palette.themeIndex, 2)
        XCTAssertEqual(paletteUpdates, 1)
        model.themeIndex = 2
        XCTAssertEqual(paletteUpdates, 1)
        withExtendedLifetime((realtime, colors)) {}
    }

    func testCountdownAndStopwatchUseTheSameTickTimestamp() {
        let domain = "clock-time-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let model = ClockModel(defaults: defaults)
        model.startFocus(minutes: 25)
        let end = model.focusEnd!
        model.updateFocus(at: end.addingTimeInterval(-1))
        XCTAssertEqual(model.focusRemaining, "0:01")
        var updates = 0
        let observation = model.objectWillChange.sink { updates += 1 }
        model.updateFocus(at: end.addingTimeInterval(-1))
        XCTAssertEqual(updates, 0)
        XCTAssertTrue(model.updateFocus(at: end))
        XCTAssertFalse(model.updateFocus(at: end.addingTimeInterval(1)))
        model.startStopwatch()
        let future = Date().addingTimeInterval(65.1)
        model.updateStopwatch(at: future)
        XCTAssertEqual(model.stopwatchText, "1:05")
        updates = 0
        model.updateStopwatch(at: future)
        XCTAssertEqual(updates, 0)
        withExtendedLifetime(observation) {}
    }

    @MainActor func testLaunchAtLoginOnlyChangesAfterUserActionAndHandlesApproval() async {
        let service = FakeLoginItemService()
        let startup = LaunchAtLoginStore(service: service)
        startup.refresh()
        XCTAssertEqual(service.registrations, 0)
        XCTAssertEqual(startup.state, .off)
        await startup.setEnabled(true)
        XCTAssertEqual(startup.state, .enabled)
        XCTAssertEqual(service.registrations, 1)
        await startup.setEnabled(false)
        XCTAssertEqual(startup.state, .off)
        XCTAssertEqual(service.removals, 1)
        service.failure = true
        await startup.setEnabled(true)
        XCTAssertEqual(startup.state, .off)
        XCTAssertTrue(startup.message != nil)
        service.failure = false; service.needsApproval = true
        await startup.setEnabled(true)
        XCTAssertEqual(startup.state, .requiresApproval)
        startup.openSettings()
        XCTAssertEqual(service.settingsOpened, 1)
        let count = service.registrations
        await startup.setEnabled(true)
        XCTAssertEqual(service.registrations, count)
        service.state = .enabled
        startup.refresh()
        XCTAssertEqual(startup.state, .enabled)
        service.failure = true
        await startup.setEnabled(false)
        XCTAssertEqual(startup.state, .enabled)
        XCTAssertTrue(startup.message != nil)
        service.failure = false
        await startup.setEnabled(false)
    }

    @MainActor func testSettingsTabThumbMovesAndReversesWithoutJumping() {
        let thumb = SettingsTabIndicator()
        thumb.move(to: .clock, animated: true)
        thumb.advance(by: 0.06)
        XCTAssertTrue(thumb.position > 0 && thumb.position < 1)
        let middle = thumb.position
        thumb.move(to: .text, animated: true)
        XCTAssertEqual(thumb.position, middle)
        for _ in 0..<60 { thumb.advance(by: 1.0 / 60) }
        XCTAssertEqual(thumb.position, 0)
        thumb.move(to: .clock, animated: false)
        XCTAssertEqual(thumb.position, 1)
        XCTAssertEqual(thumb.velocity, 0)
        thumb.snap(to: .text)
    }

    @MainActor func testOriginalMinuteHourNudgeAndFocusTriggersRemainWired() throws {
        let name = "dengzai-events-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let model = ClockModel(defaults: defaults)
        let engine = GlintController(model: model)
        engine.soundAllowed = { false }
        let base = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 9, minute: 59, second: 59))!
        engine.tick(at: base)
        XCTAssertEqual(model.minuteTick, 0)
        XCTAssertEqual(model.hourTick, 0)
        engine.tick(at: base.addingTimeInterval(1))
        XCTAssertEqual(model.hourTick, 1)
        XCTAssertEqual(model.minuteTick, 0)
        engine.tick(at: base.addingTimeInterval(61))
        XCTAssertEqual(model.minuteTick, 1)
        engine.tick(at: base.addingTimeInterval(62))
        XCTAssertEqual(model.minuteTick, 1)
        model.nudgeInterval = 15
        let deadline = try XCTUnwrap(model.nextNudgeDate)
        engine.tick(at: deadline)
        XCTAssertEqual(model.nudgeTick, 1)
        engine.tick(at: deadline)
        XCTAssertEqual(model.nudgeTick, 1)
        model.startFocus(minutes: 25)
        model.focusEnd = Date(timeIntervalSinceNow: -1)
        engine.tick(at: deadline)
        XCTAssertEqual(model.focusEndedTick, 1)
        engine.tick(at: deadline)
        XCTAssertEqual(model.focusEndedTick, 1)
    }

    @MainActor func testClosingSettingsFreezesSourceBeforeChangingState() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = NoteStore(directory: directory, readToken: { "" })
        let modes = ModeState()
        modes.openSettings(store, tab: .clock)
        var sawOriginalSettings = false
        modes.beforeSurfaceChange = {
            sawOriginalSettings = store.showSettings && modes.settingsTab == .clock && modes.mode == .text
        }
        modes.closeSettings(store)
        modes.beforeSurfaceChange = nil
        XCTAssertTrue(sawOriginalSettings)
        XCTAssertFalse(store.showSettings)
        XCTAssertEqual(modes.mode, .clock)
    }

    func testSettingsPaletteFollowsTabAndDoesNotChangeTextTheme() {
        let text = ThemePalette.mono(.white)
        for clock in clockThemes {
            let clockSettings = SettingsTab.clock.palette(text: text, clock: clock)
            XCTAssertEqual(clockSettings, ThemePalette.glint(clock))
            XCTAssertTrue(clockSettings.isDark)
            XCTAssertEqual(SettingsTab.text.palette(text: text, clock: clock), text)
        }
        let darkText = ThemePalette.mono(.black)
        XCTAssertEqual(SettingsTab.text.palette(text: darkText, clock: clockThemes[0]), darkText)
    }

    func testProgressSemanticsAndLegacyDisplayMigration() throws {
        let name = "dengzai-progress-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(NumberVisibility.hideAll.rawValue, forKey: "numberVisibility")
        let model = ClockModel(defaults: defaults)
        XCTAssertEqual(model.numberVisibility, .hideSeconds)
        model.nudgeInterval = 25
        let deadline = try XCTUnwrap(model.nextNudgeDate)
        model.date = deadline.addingTimeInterval(-900)
        XCTAssertEqual(model.progressRemaining, 900)
        XCTAssertEqual(model.progressFraction, 0.6)
        XCTAssertEqual(model.dialFraction, 0.25)
        XCTAssertTrue(model.consumeNudge(at: deadline))
        XCTAssertFalse(model.consumeNudge(at: deadline))
        XCTAssertEqual(model.nextNudgeDate, deadline.addingTimeInterval(1500))
        let afterSleep = deadline.addingTimeInterval(5000)
        XCTAssertTrue(model.consumeNudge(at: afterSleep))
        XCTAssertFalse(model.consumeNudge(at: afterSleep))
        model.startFocus(minutes: 25)
        model.date = try XCTUnwrap(model.focusEnd).addingTimeInterval(-600)
        XCTAssertEqual(model.progressRemaining, 600)
        XCTAssertEqual(model.progressText, "10:00")
        XCTAssertEqual(model.progressFraction, 0.4)
        XCTAssertEqual(model.dialFraction, 1.0 / 6)
        model.calmMode = true
        model.showDepletion = false
        XCTAssertFalse(model.showsTimeProgress)
        model.showDepletion = true
        XCTAssertTrue(model.showsTimeProgress)
        model.timeTimerMode = true
        XCTAssertFalse(model.showsTimeProgress)
    }

    func testElectronicDigitsAreDistinctAndUseSevenSegments() {
        let masks = Array("0123456789").map { SevenSegmentEncoding.mask(for: $0) }
        XCTAssertEqual(Set(masks).count, 10)
        XCTAssertEqual(SevenSegmentEncoding.mask(for: "1"), 0b0000110)
        XCTAssertEqual(SevenSegmentEncoding.mask(for: "8"), 0b1111111)
        XCTAssertEqual(SevenSegmentEncoding.mask(for: "0") & 0b1000000, 0)
        XCTAssertEqual(SevenSegmentEncoding.mask(for: " "), 0)
    }

    func testHourglassCycleIsContinuousAndReducedMotionIsStill() {
        let start = HourglassMotion.state(elapsed: 0)
        XCTAssertEqual(start.angle, 0)
        XCTAssertEqual(start.topFill, 1)
        let drain = HourglassMotion.state(elapsed: 2.4)
        XCTAssertEqual(drain.topFill, 0.5)
        XCTAssertTrue(drain.flowing)
        let turn = HourglassMotion.state(elapsed: 5.4)
        XCTAssertTrue(abs(turn.angle - 90) < 0.00001)
        XCTAssertFalse(turn.flowing)
        for boundary in [6.0, 12.0, 18.0] {
            let before = HourglassMotion.state(elapsed: boundary - 0.00001)
            let after = HourglassMotion.state(elapsed: boundary)
            XCTAssertTrue(abs(before.angle - after.angle) < 0.001)
            XCTAssertTrue(abs(before.topFill - after.topFill) < 0.001)
        }
        let reduced = HourglassMotion.state(elapsed: 700, reducedMotion: true)
        XCTAssertEqual(reduced.angle, 0)
        XCTAssertEqual(reduced.topFill, 0.5)
        XCTAssertFalse(reduced.flowing)
    }

    @MainActor func testGlintTextThemesPersistExactColorsAndRemainReadable() throws {
        let name = "dengzai-text-themes-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let theme = ThemeStore(defaults: defaults)
        XCTAssertEqual(ThemePresets.glint.count, 6)
        for preset in ThemePresets.glint {
            theme.applyPreset(preset)
            let restored = ThemeStore(defaults: defaults)
            XCTAssertTrue(restored.isGlint)
            XCTAssertEqual(restored.presetID, preset.id)
            let clock = clockThemes[preset.glintIndex!]
            for appearance in AppearanceMode.allCases {
                restored.setAppearance(appearance)
                XCTAssertTrue(restored.palette.isDark)
                XCTAssertTrue(ThemePalette.contrast(restored.palette.nsPaper, ThemePalette.rgb(clock.baseTop)) == 1)
                XCTAssertTrue(ThemePalette.contrast(restored.palette.nsAccent, ThemePalette.rgb(clock.glow)) == 1)
                for background in [clock.baseTop, clock.baseBottom] {
                    XCTAssertTrue(ThemePalette.contrast(restored.palette.nsInk, ThemePalette.rgb(background)) >= 7)
                }
                XCTAssertTrue(ThemePalette.contrast(restored.palette.nsAccent, NSColor(restored.palette.onAccent)) >= 4.5)
            }
        }
        theme.applyPreset(ThemePresets.all.first { $0.id == "lamp" }!)
        XCTAssertFalse(theme.isGlint)
        theme.applyPreset(ThemePresets.glint[0])
        theme.setIntensity(0.7)
        XCTAssertFalse(theme.isGlint)
        theme.endLiveEdit()
    }

    @MainActor func testModesPreserveDraftAndSettingsReturnPath() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = NoteStore(directory: directory, readToken: { "" })
        let modes = ModeState()
        XCTAssertEqual(modes.mode, .clock)
        modes.showText(store)
        store.edit(\.body, "原来的草稿，不应因切换丢失")
        modes.showClock(store)
        let restored = NoteStore(directory: directory, readToken: { "" })
        XCTAssertEqual(restored.draft.body, store.draft.body)
        // The selected tab controls Done, regardless of the entry mode or tab.
        for entryMode in [WindowMode.clock, .text] {
            for entryTab in SettingsTab.allCases {
                for selectedTab in SettingsTab.allCases {
                    if entryMode == .clock { modes.showClock(store) }
                    else { modes.showText(store) }
                    modes.openSettings(store, tab: entryTab)
                    XCTAssertTrue(store.showSettings)
                    XCTAssertEqual(modes.mode, .text)
                    modes.settingsTab = selectedTab
                    modes.closeSettings(store)
                    XCTAssertEqual(modes.mode, selectedTab == .text ? .text : .clock)
                    XCTAssertFalse(store.showSettings)
                    modes.closeSettings(store) // Already closed: preserve the result.
                    XCTAssertEqual(modes.mode, selectedTab == .text ? .text : .clock)
                }
            }
        }
        XCTAssertEqual(store.draft.body, "原来的草稿，不应因切换丢失")
    }

    func testClockPreferencesAndTimerBoundaries() throws {
        let name = "dengzai-glint-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let clock = ClockModel(defaults: defaults)
        XCTAssertTrue(clock.muted)
        XCTAssertEqual(clock.dialAppearance, .themed)
        clock.dialAppearance = .classicWhite
        XCTAssertEqual(clock.fontStyle, .rounded)
        clock.fontStyle = .digital
        XCTAssertEqual(clockThemes.map(\.name), ["Indigo", "Midnight", "Forest", "Slate", "Crimson", "Phosphor"])
        clock.themeIndex = 4
        clock.calmMode = true
        clock.nudgeInterval = 25
        let restored = ClockModel(defaults: defaults)
        XCTAssertEqual(restored.theme.name, "Crimson")
        XCTAssertEqual(restored.fontStyle, .digital)
        XCTAssertEqual(restored.dialAppearance, .classicWhite)
        XCTAssertTrue(restored.calmMode)
        XCTAssertEqual(restored.nudgeInterval, 25)
        // A delayed tick after sleep completes a block exactly once.
        clock.startFocus(minutes: 25)
        XCTAssertTrue(clock.focusActive)
        clock.focusEnd = Date(timeIntervalSinceNow: -3600)
        XCTAssertTrue(clock.updateFocus())
        XCTAssertFalse(clock.updateFocus())
        XCTAssertFalse(clock.focusActive)
        // Paused stopwatch time does not advance with a subsequent UI refresh.
        clock.startStopwatch()
        clock.pauseStopwatch()
        let paused = clock.stopwatchText
        clock.updateStopwatch()
        XCTAssertEqual(clock.stopwatchText, paused)
        XCTAssertFalse(clock.stopwatchRunning)
        clock.resetStopwatch()
        XCTAssertFalse(clock.stopwatchActive)
        // Corrupt persisted theme indices cannot crash the face.
        clock.themeIndex = 999
        XCTAssertEqual(clock.theme.name, "Phosphor")
        clock.themeIndex = -1
        XCTAssertEqual(clock.theme.name, "Indigo")
    }
}

@MainActor func testClockHoverCornerTransparency() throws {
    let model = ClockModel(defaults:AuditTests().defaults())
    model.themeIndex = 0
    for hovered in [false,true] {
        let button = Button {} label: { Image(systemName:"pencil").frame(width:30,height:28) }
            .buttonStyle(ClockWriteButtonStyle(accent:.cyan,ink:.black,hovered:hovered))
        let view = ClockView(footer:AnyView(button.padding(8))).environmentObject(model)
        let renderer = ImageRenderer(content:view)
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.cgImage)
        var pixels = [UInt8](repeating:0,count:image.width*image.height*4)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data:bytes.baseAddress,width:image.width,height:image.height,bitsPerComponent:8,bytesPerRow:image.width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height))
        }
        for (x,y) in [(0,0),(0,image.height-1),(image.width-1,0),(image.width-1,image.height-1)] {
            XCTAssertEqual(pixels[(y*image.width+x)*4+3],0)
        }
    }
}
