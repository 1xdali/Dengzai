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
        let engine = GlintController(model: model, makePlayer: { allocations += 1; return player }, isMicrophoneActive: { false })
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

    func testClockTicksDoNotPublishUnchangedState() {
        let domain = "clock-refresh-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let model = ClockModel(defaults: defaults)
        let engine = GlintController(model: model)
        let base = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 9, minute: 1, second: 0))!
        model.sessionStart = base
        engine.tick(at: base)
        var updates = 0
        var glow: [Double] = []
        let realtime = model.objectWillChange.sink { updates += 1 }
        let anticipation = model.clockAnticipation.sink { glow.append($0) }
        for second in 1..<60 { model.date = base.addingTimeInterval(Double(second)) }
        XCTAssertEqual(updates, 0)
        XCTAssertEqual(glow, (0...10).map { Double($0) / 10 })
        engine.tick(at: base.addingTimeInterval(60))
        XCTAssertEqual(glow.last, 0)
        XCTAssertEqual(model.date, base.addingTimeInterval(60))
        XCTAssertTrue(updates >= 3) // The new minute, elapsed value and chime all publish.
        XCTAssertEqual(model.elapsedText, "1m")
        XCTAssertEqual(model.minuteTick, 1)
        withExtendedLifetime((realtime, anticipation)) {}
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

    func testClockPaletteMatchesInstrument() {
        for clock in clockThemes {
            XCTAssertEqual(ThemePalette.glint(clock).isDark, clock.isPhosphor || clock.id == "pixel" || clock.id == "blueprint" || clock.id == "black" || clock.id == "trading")
        }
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
        XCTAssertEqual(clockThemes.map(\.id), ["metal", "terminal", "lamp", "silicone", "pixel", "blueprint", "white", "black", "trading"])
        XCTAssertEqual(ThemePresetGroup.allCases.map(\.rawValue), ["预设", "定制", "联名"])
        XCTAssertFalse(ThemePresets.all.contains { $0.id.hasPrefix("glint-") || $0.id == "metal" })
        for id in ["shinchan", "tiga", "iron-man", "wukong", "batman"] {
            let preset = try XCTUnwrap(ThemePresets.all.first { $0.id == id })
            let theme = ThemeStore(defaults: defaults)
            theme.applyPreset(preset)
            for appearance in [AppearanceMode.light, .dark] {
                theme.setAppearance(appearance)
                let restored = ThemeStore(defaults: defaults)
                XCTAssertEqual(restored.presetID, id)
                XCTAssertEqual(restored.palette, theme.palette)
                XCTAssertTrue(ThemePalette.contrast(restored.palette.nsInk, restored.palette.nsPaper) >= 7)
            }
        }
        for preset in [ThemePresets.terminal, ThemePresets.all.first { $0.id == "lamp" }!] {
            let theme = ThemeStore(defaults: defaults)
            theme.applyPreset(preset)
            let restored = ThemeStore(defaults: defaults)
            XCTAssertEqual(restored.presetID, preset.id)
            XCTAssertEqual(restored.palette, theme.palette)
            XCTAssertTrue(ThemePalette.contrast(restored.palette.nsInk, restored.palette.nsPaper) >= 7)
        }
        let lamp = ThemeStore(defaults: defaults)
        lamp.applyPreset(ThemePresets.all.first { $0.id == "lamp" }!)
        for appearance in [AppearanceMode.light, .dark] {
            lamp.setAppearance(appearance)
            let restored = ThemeStore(defaults: defaults)
            XCTAssertEqual(restored.palette, lamp.palette)
            XCTAssertTrue(ThemePalette.contrast(restored.palette.nsInk, restored.palette.nsPaper) >= 7)
        }
        for old in ["indigo", "midnight", "forest", "slate", "crimson", "phosphor"] {
            defaults.set("glint-" + old, forKey: "Dengzai.Theme.preset")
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

    @MainActor func testModesPreserveDraft() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = NoteStore(directory: directory, readToken: { "" })
        let modes = ModeState()
        XCTAssertEqual(modes.mode, .clock)
        modes.showText()
        store.edit(\.body, "原来的草稿，不应因切换丢失")
        modes.showClock(store)
        let restored = NoteStore(directory: directory, readToken: { "" })
        XCTAssertEqual(restored.draft.body, store.draft.body)
        modes.showText()
        XCTAssertEqual(store.draft.body, "原来的草稿，不应因切换丢失")
    }

    @MainActor func testSaveShortcutIgnoredInClockModeAndShortcutCatalog() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dengzai-save-shortcut-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = "dengzai-save-shortcut-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let delegate = AppDelegate(clockModel: ClockModel(defaults: defaults), preferencesFrameName: nil)
        delegate.store = NoteStore(directory: directory, readToken: { "" })
        let window = NSWindow(contentRect: NSRect(x: -1600, y: 100, width: 320, height: 220),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        delegate.window = window

        let saveItem = NSMenuItem(title: "保存笔记", action: #selector(AppDelegate.saveNote), keyEquivalent: "s")
        XCTAssertEqual(delegate.modes.mode, .clock)
        XCTAssertFalse(delegate.canPerformSaveNote)
        XCTAssertFalse(delegate.validateMenuItem(saveItem))
        delegate.saveNote()
        XCTAssertEqual(delegate.modes.mode, .clock)

        delegate.modes.showText()
        XCTAssertTrue(delegate.canPerformSaveNote)
        XCTAssertTrue(delegate.validateMenuItem(saveItem))

        XCTAssertEqual(InAppShortcutItem.all.map(\.id), ["save-note", "notion-form-submit", "dismiss-panel", "open-settings"])
        XCTAssertTrue(InAppShortcutItem.all.contains { $0.id == "save-note" && $0.keys == "⌘S" && $0.scope == "仅创作模式" })
    }

    @MainActor func testAppLocalizationEnglishAndTraditionalChinese() throws {
        let suite = "dengzai-l10n-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(AppLanguageStore.resolveSystemLanguage(preferred: ["en-US", "zh-Hans-CN"]), .english)
        XCTAssertEqual(AppLanguageStore.resolveSystemLanguage(preferred: ["zh-Hant-TW", "en-US"]), .traditionalChinese)
        XCTAssertEqual(AppLanguageStore.resolveSystemLanguage(preferred: ["zh-HK"]), .traditionalChinese)
        XCTAssertEqual(AppLanguageStore.resolveSystemLanguage(preferred: ["zh-Hans-CN"]), .simplifiedChinese)

        let store = AppLanguageStore(defaults: defaults, preferredLanguages: ["zh-Hans-CN"], syncGlobal: false)
        XCTAssertEqual(store.selection, .system)
        XCTAssertEqual(store.effective, .simplifiedChinese)
        store.set(.english)
        XCTAssertEqual(store.effective, .english)
        XCTAssertEqual(AppLanguageStore(defaults: defaults, preferredLanguages: ["zh-Hans-CN"], syncGlobal: false).effective, .english)

        let previous = AppLocalization.shared.current
        defer { AppLocalization.shared.setEffective(previous) }

        AppLocalization.shared.setEffective(.english)
        XCTAssertEqual(L("灯仔"), "Delight")
        XCTAssertEqual(L("灯仔设置"), "Delight Settings")
        XCTAssertEqual(L("语言"), "Language")
        XCTAssertEqual(L("跟随系统"), "Follow System")
        XCTAssertEqual(L("通用"), "General")
        XCTAssertEqual(L("时钟"), "Clock")
        XCTAssertEqual(L("纯白"), "Pure White")
        XCTAssertEqual(L("纯黑"), "Pure Black")
        XCTAssertEqual(L("交易"), "Trading")
        XCTAssertEqual(L("推文卡片"), "Tweet Card")
        XCTAssertEqual(L("一键 AirDrop"), "AirDrop")
        XCTAssertEqual(PreferencesPage.card.localizedTitle, "Cards")
        XCTAssertEqual(CardExportAspectRatio.auto.shortHardwareLabel, "Long")
        XCTAssertEqual(L("墨水"), "E-Ink")
        let enTable = AppLocalization.shared.table(for: "en")
        XCTAssertTrue(enTable.count >= 1000)

        AppLocalization.shared.setEffective(.traditionalChinese)
        XCTAssertEqual(L("灯仔"), "燈仔")
        XCTAssertEqual(L("设置"), "設定")
        XCTAssertEqual(L("网络与隐私"), "網路與隱私")
        XCTAssertEqual(L("快捷键"), "快速鍵")
        XCTAssertEqual(L("一键 AirDrop"), "一鍵 AirDrop")
        XCTAssertEqual(LF("今天已经翻阅了 %d 次", 3), "今天已經翻閱了 3 次")
        let zhHantTable = AppLocalization.shared.table(for: "zh-Hant")
        XCTAssertTrue(zhHantTable.count >= 1000)
        XCTAssertEqual(Set(enTable.keys), Set(zhHantTable.keys))

        AppLocalization.shared.setEffective(.simplifiedChinese)
        XCTAssertEqual(L("灯仔"), "灯仔")
        XCTAssertEqual(L("设置"), "设置")
    }

    func testClockPreferencesAndTimerBoundaries() throws {
        let name = "dengzai-glint-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let clock = ClockModel(defaults: defaults)
        XCTAssertTrue(clock.muted)
        XCTAssertEqual(clock.fontStyle, .rounded)
        clock.fontStyle = .digital
        XCTAssertEqual(clockThemes.map(\.name), ["金属", "终端", "灯仔", "软胶", "像素", "蓝图", "纯白", "纯黑", "交易"])
        clock.themeIndex = 6
        XCTAssertEqual(ClockModel(defaults: defaults).theme.id, "white")
        clock.themeIndex = 7
        XCTAssertEqual(ClockModel(defaults: defaults).theme.id, "black")
        clock.themeIndex = 8
        XCTAssertEqual(ClockModel(defaults: defaults).theme.id, "trading")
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
        XCTAssertEqual(clock.theme.name, "交易")
        clock.themeIndex = -1
        XCTAssertEqual(clock.theme.name, "金属")
    }
}
