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
            XCTAssertEqual(clockSettings.isDark, clock.isPhosphor || clock.id == "pixel" || clock.id == "blueprint")
            XCTAssertEqual(SettingsTab.text.palette(text: text, clock: clock), text)
        }
        let darkText = ThemePalette.mono(.black)
        XCTAssertEqual(SettingsTab.text.palette(text: darkText, clock: clockThemes[0]), darkText)
    }

    func testReminderScheduleAndLegacyCompanionDisplayMigration() throws {
        let name = "dengzai-progress-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(NumberVisibility.hideAll.rawValue, forKey: "numberVisibility")
        let model = ClockModel(defaults: defaults)
        XCTAssertEqual(model.numberVisibility, .hideSeconds)
        model.nudgeInterval = 25
        let deadline = try XCTUnwrap(model.nextNudgeDate)
        model.date = deadline.addingTimeInterval(-900)
        XCTAssertTrue(model.consumeNudge(at: deadline))
        XCTAssertFalse(model.consumeNudge(at: deadline))
        XCTAssertEqual(model.nextNudgeDate, deadline.addingTimeInterval(1500))
        let afterSleep = deadline.addingTimeInterval(5000)
        XCTAssertTrue(model.consumeNudge(at: afterSleep))
        XCTAssertFalse(model.consumeNudge(at: afterSleep))
        model.calmMode = true
    }

    func testElectronicDigitsAreDistinctAndUseSevenSegments() {
        let masks = Array("0123456789").map { SevenSegmentEncoding.mask(for: $0) }
        XCTAssertEqual(Set(masks).count, 10)
        XCTAssertEqual(SevenSegmentEncoding.mask(for: "1"), 0b0000110)
        XCTAssertEqual(SevenSegmentEncoding.mask(for: "8"), 0b1111111)
        XCTAssertEqual(SevenSegmentEncoding.mask(for: "0") & 0b1000000, 0)
        XCTAssertEqual(SevenSegmentEncoding.mask(for: " "), 0)
    }

    @MainActor func testGlintTextThemesPersistExactColorsAndRemainReadable() throws {
        let name = "dengzai-text-themes-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertEqual(clockThemes.map(\.id), ["metal", "terminal", "lamp", "silicone", "pixel", "blueprint"])
        XCTAssertEqual(ThemePresetGroup.allCases.map(\.rawValue), ["预设", "定制"])
        XCTAssertFalse(ThemePresets.all.contains { $0.id.hasPrefix("glint-") || $0.id == "metal" })
        for preset in [ThemePresets.terminal] {
            let theme = ThemeStore(defaults: defaults)
            theme.applyPreset(preset)
            let restored = ThemeStore(defaults: defaults)
            XCTAssertEqual(restored.presetID, preset.id)
            XCTAssertTrue(ThemePalette.contrast(restored.palette.nsInk, restored.palette.nsPaper) >= 7)
        }
        for old in ["indigo", "midnight", "forest", "slate", "crimson", "phosphor"] {
            defaults.set("glint-" + old, forKey: "LearningNotes.Theme.preset")
            let restored = ThemeStore(defaults: defaults)
            XCTAssertEqual(restored.presetID, old == "phosphor" ? "terminal" : "lamp")
        }
        for old in 0...5 {
            defaults.removeObject(forKey: "instrumentTheme")
            defaults.set(old, forKey: "themeIndex")
            let clock = ClockModel(defaults: defaults)
            XCTAssertEqual(clock.theme.id, old == 5 ? "terminal" : "metal")
            clock.themeIndex = 1
            XCTAssertEqual(ClockModel(defaults: defaults).theme.id, "terminal")
        }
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
        XCTAssertEqual(clock.fontStyle, .rounded)
        clock.fontStyle = .digital
        XCTAssertEqual(clockThemes.map(\.name), ["金属", "终端", "灯仔", "软胶", "像素", "蓝图"])
        clock.themeIndex = 1
        clock.calmMode = true
        clock.nudgeInterval = 25
        let restored = ClockModel(defaults: defaults)
        XCTAssertEqual(restored.theme.name, "终端")
        XCTAssertEqual(restored.fontStyle, .digital)
        XCTAssertTrue(restored.calmMode)
        XCTAssertEqual(restored.nudgeInterval, 25)
        // Corrupt persisted theme indices cannot crash the face.
        clock.themeIndex = 999
        XCTAssertEqual(clock.theme.name, "蓝图")
        clock.themeIndex = -1
        XCTAssertEqual(clock.theme.name, "金属")
    }
}

@MainActor func testClockScreenContentRotation() throws {
    let domain = "dengzai-screen-content-" + UUID().uuidString
    let defaults = UserDefaults(suiteName: domain)!
    defer { defaults.removePersistentDomain(forName: domain) }
    // Older preferences only knew the flight screen; the snake now lives here too.
    let fresh = ClockModel(defaults: defaults)
    XCTAssertEqual(fresh.screenContent, .alternate)
    XCTAssertTrue(fresh.showsFlightDisplay)

    // Each choice reduces to the faces it cycles through.
    XCTAssertEqual(ClockScreenContent.flight.panels, [.flight])
    XCTAssertEqual(ClockScreenContent.snake.panels, [.snake])
    XCTAssertEqual(ClockScreenContent.alternate.panels, [.flight, .snake])
    XCTAssertFalse(ClockScreenContent.flight.rotates)
    XCTAssertTrue(ClockScreenContent.alternate.rotates)

    // Rotation is a pure function of the minute, so it needs no timer of its own.
    XCTAssertEqual(ClockScreenPanel.active(choice: .alternate, minute: 0), .flight)
    XCTAssertEqual(ClockScreenPanel.active(choice: .alternate, minute: 1), .snake)
    XCTAssertEqual(ClockScreenPanel.active(choice: .alternate, minute: 2), .flight)
    XCTAssertEqual(ClockScreenPanel.active(choice: .alternate, minute: 59), .snake)
    XCTAssertEqual(ClockScreenPanel.active(choice: .flight, minute: 59), .flight)
    XCTAssertEqual(ClockScreenPanel.active(choice: .snake, minute: 0), .snake)

    // A face whose plugin is missing never joins the rotation.
    XCTAssertEqual(ClockScreenPanel.active(panels: [.snake], minute: 0), .snake)
    XCTAssertEqual(ClockScreenPanel.active(panels: [.snake], minute: 7), .snake)
    XCTAssertEqual(fresh.screenPanel(at: Date(), available: [.snake]), .snake)
    XCTAssertEqual(fresh.screenPanel(at: Date(), available: [.flight]), .flight)
    // Without any usable face the screen falls back instead of rotating to nothing.
    XCTAssertEqual(ClockScreenPanel.active(panels: [], minute: 3), .flight)

    fresh.screenContentRaw = ClockScreenContent.snake.rawValue
    XCTAssertEqual(ClockModel(defaults: defaults).screenContent, .snake)
    fresh.screenContentRaw = ClockScreenContent.flight.rawValue
    XCTAssertEqual(ClockModel(defaults: defaults).screenContent, .flight)
    // Unknown stored values fall back rather than leaving the screen blank.
    defaults.set("nonsense", forKey: "screenContent")
    XCTAssertEqual(ClockModel(defaults: defaults).screenContent, .alternate)

    // The readout keeps the same shape as the flight screen.
    XCTAssertEqual(ClockSnakeReadout.text(total: 0), "0m")
    XCTAssertEqual(ClockSnakeReadout.text(total: 47 * 60 + 59), "47m")
    XCTAssertEqual(ClockSnakeReadout.text(total: 3600), "1h 0m")
    XCTAssertEqual(ClockSnakeReadout.text(total: 5 * 3600 + 12 * 60), "5h 12m")
}

@MainActor func testClockScreenCornerTransparency() throws {
    let model = ClockModel(defaults:AuditTests().defaults())
    model.themeIndex = 0
    do {
        let view = ClockView().environmentObject(model)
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
