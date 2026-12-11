#if WINDOW_TRANSITION_TEST
import AppKit
import ApplicationServices
import Combine
import QuartzCore
import SwiftUI

private struct TransitionMarket: MarketDataProviding {
    func quote(asset: MarketAsset) async throws -> MarketQuote { throw CancellationError() }
    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        for (index, asset) in MarketAsset.presets.enumerated() {
            receive(asset, MarketQuote(price: [98_233.1, 3_811.4, 47.23, 4_010.2][index], changePercent: Double(index) - 1.35, time: Date()))
        }
        try await Task.sleep(nanoseconds: 60_000_000_000)
    }
}

private struct TransitionAppleNotes: AppleNotesSaving {
    func availableFolders() async throws -> [AppleNotesFolder] { [] }
    func createNote(title: String, body: String, link: String, folderID: String?) async throws -> String {
        preconditionFailure("The settings test must not send a note")
    }
}

@main struct WindowTransitionTests {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApplication.shared.finishLaunching()
        if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--fullscreen-fixture" {
            runFullscreenFixture(directory: URL(fileURLWithPath: CommandLine.arguments[2]),
                                 display: CGDirectDisplayID(CommandLine.arguments[3])!)
            return
        }
        let verifyFullscreen = CommandLine.arguments.contains("--companion-fullscreen")
        if !verifyFullscreen {
            _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
            checkCreationThemeSwatches()
            try checkCreationCollaboration()
        }
        if CommandLine.arguments.contains("--creation-theme") { return }
        let domain = "dengzai-window-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let zenKeys = [CreationZenPreferences.storageKey, CreationZenPreferences.windowFrameKey]
        let previousZenValues = zenKeys.map { UserDefaults.standard.object(forKey: $0) }
        UserDefaults.standard.set(false, forKey: CreationZenPreferences.storageKey)
        defer {
            for (key, value) in zip(zenKeys, previousZenValues) { UserDefaults.standard.set(value, forKey: key) }
        }
        let previousNotch = NotchPreferences.shared.enabled
        let previousAutoHide = NotchPreferences.shared.autoHide
        let previousFullscreen = NotchPreferences.shared.hideInFullscreen
        NotchPreferences.shared.enabled = false
        NotchPreferences.shared.autoHide = false
        defer {
            NotchPreferences.shared.enabled = previousNotch
            NotchPreferences.shared.autoHide = previousAutoHide
            if verifyFullscreen { NotchPreferences.shared.hideInFullscreen = previousFullscreen }
        }
        let model = ClockModel(defaults: defaults)
        defaults.set(false, forKey: "enabled")
        let market = MarketStore(defaults: defaults, provider: TransitionMarket())
        let app = AppDelegate(clockModel: model, market: market, preferencesFrameName: nil)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var flomoURL = ""
        app.store = NoteStore(directory: directory, targetDefaults: defaults, readToken: { "" },
                              makeAppleNotesClient: { TransitionAppleNotes() }, readFlomoURL: { flomoURL }, writeFlomoURL: { flomoURL = $0 })
        app.store.connected = false
        try app.store.setTarget(NotionTarget(dataSource: Notebook.dataSource, name: "测试笔记", titleProperty: "title", linkProperty: "any-url-id"))
        app.store.edit(\.body, "切换后应保留的草稿")
        app.window = DengzaiPanel(contentRect: NSRect(x: 300, y: 250, width: 360, height: 420), styleMask: [.borderless, .closable, .miniaturizable, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
        app.window.isReleasedWhenClosed = false
        app.window.delegate = app
        if verifyFullscreen {
            try checkCompanionFullscreen(app, directory: directory)
            return
        }
        let note = app.makeNotebookHost()
        app.noteHost = note
        app.clockHost = app.makeClockHost()
        func hasEditor(_ view: NSView) -> Bool {
            view is PaperTextView || view.subviews.contains { hasEditor($0) }
        }
        func wait(_ seconds: Double = 0.4) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        if ProcessInfo.processInfo.environment["DENGZAI_VERIFY_ZEN_ONLY"] == "1" {
            app.modes.showText(); app.applyMode(); wait()
            checkZenWindow(app, note: note)
            app.window.orderOut(nil)
            return
        }
        app.applyMode(); wait()
        let window = app.window!
        func containsLever(_ view: NSView) -> Bool {
            view is ClockThemeLeverView || view.subviews.contains(where: containsLever)
        }
        precondition(containsLever(app.clockHost), "Desktop clock must contain the theme lever")
        let desktopFrame = window.frame
        NotchPreferences.shared.enabled = true
        app.applyMode(); wait(0.08)
        precondition(!containsLever(app.clockHost), "Companion must not contain a theme lever")
        if ProcessInfo.processInfo.environment["DENGZAI_VERIFY_POINTER"] == "1" {
            precondition(CGPreflightPostEventAccess(), "System pointer automation unavailable")
            func pump(_ interval: TimeInterval) {
                let deadline = Date().addingTimeInterval(interval)
                while Date() < deadline {
                    if let event = NSApp.nextEvent(matching: .any, until: deadline, inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
                }
            }
            let oldPointer = CGEvent(source: nil)?.location
            let previousApp = NSWorkspace.shared.frontmostApplication
            defer {
                if let oldPointer { CGWarpMouseCursorPosition(oldPointer) }
                previousApp?.activate(options: [])
            }
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate(options: [])
            pump(0.15)
            let bar = window.frame
            let primaryTop = NSScreen.screens.first!.frame.maxY
            // Test beside the camera notch, rather than trying to reach through it.
            let x = bar.minX + 12
            func move(_ x: CGFloat, _ y: CGFloat) {
                CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                        mouseCursorPosition: CGPoint(x: x, y: primaryTop - y), mouseButton: .left)?.post(tap: .cghidEventTap)
            }
            move(x, bar.minY - 80); pump(0.05)
            NotchPreferences.shared.autoHide = true
            app.applyMode(); pump(0.55)
            precondition(!window.isVisible, "Companion should retract when the pointer is away")
            move(bar.minX - 18, bar.maxY - 2); pump(0.13)
            precondition(!window.isVisible, "Unrelated parts of the menu bar must not reveal the companion")
            move(x, bar.maxY - 2); pump(0.25)
            precondition(window.isVisible && window.frame == bar, "Top edge must reveal the bar without moving its window; mouse: \(NSEvent.mouseLocation), expected: \(x), \(bar.maxY - 2), hidden: \(app.companionAutoHide.hidden), window: \(window.frame), original: \(bar)")
            move(x, bar.midY); pump(0.5)
            precondition(window.isVisible, "The bar must stay visible while using its own controls")
            move(x, bar.minY - 80); pump(0.55)
            precondition(!window.isVisible, "Leaving the companion must hide the window again")
            NotchPreferences.shared.autoHide = false
            app.applyMode(); pump(0.15)
            precondition(window.isVisible && window.frame == bar, "Turning off auto hide must restore the bar immediately")
            print("PASS: companion hides, reveals at its edge with Finder active, and restores when disabled")
        }

        NotchPreferences.shared.enabled = false
        app.applyMode(); wait(0.08)
        precondition(containsLever(app.clockHost) && abs(window.frame.maxX - desktopFrame.maxX) < 1,
                     "Returning to the desktop clock must restore its lever and right anchor")
        // Visibility changes use the same fixed-geometry staging path as modes.
        // The old surface must not collapse before the window starts moving.
        for change in [
            { model.showsFlightDisplay = false },
            { model.showsFlightDisplay = true },
            { market.enabled = true },
            { market.enabled = false }
        ] {
            let oldHost = app.clockHost!
            let oldSize = oldHost.fittingSize
            let anchor = window.frame
            change()
            wait(0.02)
            precondition(oldHost.fittingSize == oldSize, "Outgoing geometry must remain frozen")
            app.applyMode()
            precondition(app.modeTransitioning, "Visibility changes must animate")
            let incoming = app.clockHost!
            precondition(incoming !== oldHost)
            let expected = incoming.fittingSize
            for _ in 0..<4 {
                wait(0.025)
                precondition(incoming.frame.size == expected, "Incoming content must not stretch")
                precondition(incoming.alphaValue == 1, "Visibility changes must never fade the time")
                precondition(window.contentView?.subviews.count == 1, "Only one clock may be visible during resizing")
                precondition(abs(window.frame.maxX - anchor.maxX) < 1)
                precondition(abs(window.frame.maxY - anchor.maxY) < 1)
            }
            wait()
            precondition(window.contentView === incoming && !app.modeTransitioning)
            precondition(window.backgroundColor == .clear, "Desktop clock outer window backing must stay clear")
        }
        // A change during settling is coalesced and applied after this pass.
        model.showsFlightDisplay = false; app.applyMode(); wait(0.04)
        model.showsFlightDisplay = true; app.applyMode(); wait(0.7)
        precondition(app.renderedClockLayout?.flight == true && !app.modeTransitioning)
        for _ in 0..<3 {
            app.modes.showText(); app.applyMode()
            precondition(hasEditor(window.contentView!), "Expansion must keep the live editor")
            wait()
            for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                precondition(window.standardWindowButton(kind)?.isHidden != false)
            }
            let oldClock = app.clockHost!
            let anchor = window.frame
            app.modes.showClock(app.store); app.applyMode()
            let transitionClock = app.clockHost!
            precondition(transitionClock === oldClock, "Mode changes must reuse the prepared clock")
            let expected = transitionClock.fittingSize
            for _ in 0..<5 {
                wait(0.02)
                precondition(abs(transitionClock.frame.width - expected.width) < 1)
                precondition(abs(transitionClock.frame.height - expected.height) < 1)
                precondition(abs(window.frame.maxX - anchor.maxX) < 1)
                precondition(abs(window.frame.maxY - anchor.maxY) < 1)
            }
            wait()
            precondition(!app.modeTransitioning)
            precondition(app.clockHost === transitionClock, "Settling must not rebuild the clock")
            precondition(window.contentView === app.clockHost)
            precondition(app.store.draft.body == "切换后应保留的草稿")
        }
        app.modes.showText(); app.applyMode(); wait(0.04)
        app.modes.showClock(app.store); app.applyMode(); wait(0.04)
        app.modes.showText(); app.applyMode(); wait(0.6)
        precondition(!app.modeTransitioning && app.appliedMode == .text)
        precondition(app.window === window)
        // Native close requests remain compatible even with traffic lights hidden.
        window.performClose(nil); wait()
        precondition(app.modes.mode == .clock && !app.modeTransitioning)
        precondition(window.isVisible && window.contentView === app.clockHost)
        precondition(app.store.draft.body == "切换后应保留的草稿")
        let restored = NoteStore(directory: directory, readToken: { "" })
        precondition(restored.draft.body == app.store.draft.body)
        print("PASS: native editor close returns to the clock and persists the draft")
        if let area = NSScreen.main?.visibleFrame {
            window.setFrameOrigin(NSPoint(x: area.maxX - window.frame.width - 28, y: area.minY + 28))
        }
        market.enabled = true; app.applyMode(); wait()
        market.setVisible(true)
        let quoteDeadline = Date().addingTimeInterval(MarketRetryPolicy.minimumSpacing + 2)
        while market.quotes.count < MarketAsset.presets.count && Date() < quoteDeadline { wait(0.02) }
        precondition(market.quotes.count == MarketAsset.presets.count, "Synthetic ticker quotes did not arrive")
        func findTicker(in view: NSView) -> ClockMarketStripView? {
            (view as? ClockMarketStripView) ?? view.subviews.lazy.compactMap { findTicker(in: $0) }.first
        }
        let tickerHost = app.clockHost!
        guard let ticker = findTicker(in: tickerHost) else { fatalError("Missing live contract ticker") }
        let clockFrame = window.frame
        app.settings(); wait(0.08)
        guard let preferences = app.preferences,
              let settingsWindow = NSApp.windows.first(where: { $0.title == "灯仔设置" && $0.isVisible }) else {
            fatalError("The menu must open a native preferences window")
        }
        precondition(settingsWindow !== window && preferences.selectedPage == .clock)
        precondition(window.contentView === app.clockHost && window.frame == clockFrame && app.modes.mode == .clock)
        precondition(!hasEditor(settingsWindow.contentView!))
        let sidebarWindowFrame = settingsWindow.frame
        func toggleSidebar(_ name: String) {
            guard let item = settingsWindow.toolbar?.items.first(where: { $0.label == name }),
                  let action = item.action else { fatalError("Missing sidebar toolbar button: \(name)") }
            precondition(NSApp.sendAction(action, to: item.target, from: item))
            wait(0.16)
        }
        func sidebarEntry(_ name: String, role: String = "AXButton") -> NSObject {
            guard let entry = nodes(settingsWindow).first(where: {
                (named(name, in: $0) || (attribute($0, "accessibilityPlaceholderValue") as? String) == name)
                    && (attribute($0, "accessibilityRole") as? String) == role
            }) else { fatalError("Missing sidebar entry: \(name) (\(role))") }
            return entry
        }
        toggleSidebar("收起侧栏")
        precondition(settingsWindow.frame == sidebarWindowFrame && preferences.selectedPage == .clock)
        _ = sidebarEntry("关于灯仔")
        press(sidebarEntry("陪伴")); wait(0.16)
        precondition(preferences.selectedPage == .companion)
        press(sidebarEntry("时钟")); wait(0.16)
        press(sidebarEntry("搜索设置")); wait(0.16)
        _ = sidebarEntry("搜索设置", role:"AXTextField")
        precondition(settingsWindow.toolbar?.items.contains(where: { $0.label == "收起侧栏" }) == true)
        precondition(settingsWindow.frame == sidebarWindowFrame && preferences.selectedPage == .clock)
        print("PASS: compact settings sidebar preserves navigation, and search reopens the full sidebar without resizing")
        let tickerFrame = window.convertToScreen(ticker.convert(ticker.bounds, to: nil))
        let tickerTrack = ticker.layer?.sublayers?.first(where: { $0.animation(forKey: "ticker") != nil })
        let tickerStart = tickerTrack?.animation(forKey: "ticker")?.beginTime
        if WindowVisibility.isActive(ticker) && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            precondition(tickerStart != nil, "The visible ticker must be scrolling before toggling the lever")
        }
        for showsLever in [false, true] {
            guard let toggle = nodes(settingsWindow).first(where: {
                named("显示换肤摇杆", in: $0) && ["AXCheckBox", "AXSwitch"].contains(attribute($0, "accessibilityRole") as? String ?? "")
            }) else { fatalError("Missing 显示换肤摇杆 switch in clock settings") }
            press(toggle)
            wait(0.08)
            precondition(model.showsThemeLever == showsLever && ClockModel(defaults: defaults).showsThemeLever == showsLever)
            app.applyMode()
            precondition(!app.modeTransitioning && window.contentView === tickerHost,
                         "The lever preference must not transition or replace the clock host")
            wait(0.08)
            let expectedWidth = clockFrame.width - (showsLever ? 0 : ClockThemeLeverView.leadingInset)
            precondition(containsLever(window.contentView!) == showsLever && abs(window.frame.width - expectedWidth) < 1)
            precondition(abs(window.frame.maxX - clockFrame.maxX) < 1 && abs(window.frame.maxY - clockFrame.maxY) < 1)
            precondition(findTicker(in: tickerHost) === ticker && ticker.window === window)
            precondition(window.convertToScreen(ticker.convert(ticker.bounds, to: nil)) == tickerFrame,
                         "The ticker must stay in the same screen position")
            precondition(tickerTrack?.animation(forKey: "ticker")?.beginTime == tickerStart,
                         "The ticker scroll animation must not restart")
        }
        print("PASS: settings switch preserves the ticker view and screen position across both lever states")
        if tickerStart != nil { print("PASS: ticker animation keeps the same start time") }
        else { print("SKIP: ticker animation is paused by window visibility or reduced motion") }
        let settingsFrame=settingsWindow.frame
        settingsWindow.performClose(nil); wait(0.08)
        precondition(!preferences.isVisible && window.isVisible && window.contentView === app.clockHost)
        precondition(settingsWindow.contentViewController == nil, "Closed settings must not retain its hosted page")

        app.modes.showText(); app.applyMode(); wait()
        let editorFrame = window.frame
        app.settings(); wait(0.08)
        precondition(preferences.isVisible && preferences.selectedPage == .creation)
        precondition(NSApp.windows.first(where: { $0.title == "灯仔设置" && $0.isVisible }) === settingsWindow)
        precondition(settingsWindow.contentViewController != nil && settingsWindow.frame == settingsFrame,
                     "Reopening settings must preserve \(settingsFrame); got \(settingsWindow.frame)")
        try checkSaveTargetSettings(in: settingsWindow, editorWindow: window, store: app.store)
        app.modes.openPreferences(.companion); wait(0.08)
        precondition(preferences.selectedPage == .companion)
        settingsWindow.performClose(nil); wait(0.08)
        precondition(!preferences.isVisible && window.contentView === note && window.frame == editorFrame)
        precondition(app.modes.mode == .text && !app.modeTransitioning && window.contentView?.layer?.cornerRadius == 10)
        precondition(app.store.draft.body == restored.draft.body)
        print("PASS: independent preferences routes and reuses its window without replacing or resizing the editor/clock")
        var link = ""
        let linkHost = NSHostingView(rootView: NoteLinkInput(text: Binding(get: { link }, set: { link = $0 }), palette: ThemeStore.shared.palette, locked: false))
        for width in [280.0, 360.0, 600.0] {
            for value in ["", "https://example.com/" + String(repeating: "long-path", count: 30), ""] {
                link = value
                linkHost.rootView = NoteLinkInput(text: Binding(get: { link }, set: { link = $0 }), palette: ThemeStore.shared.palette, locked: false)
                linkHost.frame = NSRect(x: 0, y: 0, width: width, height: 32)
                linkHost.layoutSubtreeIfNeeded()
                precondition(abs(linkHost.fittingSize.height - 32) < 0.5, "Link row must remain 32pt for placeholder, long paste and clearing")
            }
        }
        print("PASS: link row stays 32pt across placeholder, long pasted URL, clearing and window widths")
        guard let editor = findEditor(note) else { fatalError("Missing retained editor") }
        precondition(window.makeFirstResponder(editor), "Borderless text panel must accept keyboard input")
        precondition(window.firstResponder === editor)
        let resized = window.frame.insetBy(dx: -20, dy: -20)
        window.setFrame(resized, display: true); wait(0.05)
        precondition(abs(window.frame.width - resized.width) < 1)
        precondition(abs(window.frame.height - resized.height) < 1)
        print("PASS: shared borderless text panel accepts editor focus and resizing")
        checkZenWindow(app, note: note)
        window.orderOut(nil)
        let lazyApp = AppDelegate(clockModel:ClockModel(defaults:defaults), preferencesFrameName: nil)
        lazyApp.store = NoteStore(directory:directory.appendingPathComponent("lazy"),readToken:{ "" })
        lazyApp.window = DengzaiPanel(contentRect:NSRect(x:300,y:250,width:360,height:420),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        lazyApp.window.isReleasedWhenClosed = false
        lazyApp.clockHost = lazyApp.makeClockHost()
        lazyApp.applyMode(); wait()
        precondition(lazyApp.noteHost == nil && lazyApp.preferences == nil,"Mounting the clock must not allocate editor/settings windows")
        lazyApp.settings(); wait(0.08)
        precondition(lazyApp.preferences?.isVisible == true && lazyApp.noteHost == nil)
        lazyApp.preferences?.dismiss()
        lazyApp.modes.showText(); lazyApp.applyMode(); wait()
        precondition(lazyApp.noteHost != nil && hasEditor(lazyApp.noteHost),"First edit opens the lazy editor")
        precondition(!containsLever(lazyApp.noteHost), "The editor must not contain a theme lever")
        lazyApp.window.orderOut(nil)
        print("PASS: mounting the clock and opening settings do not allocate the editor until first edit")
        print("PASS: flight/market visibility transitions, fixed anchor and geometry, cached surface reuse, rapid changes, draft and focus preserved")
    }

    @MainActor private static func checkCompanionFullscreen(_ app: AppDelegate, directory: URL) throws {
        let screen = NSScreen.screens.last!
        let display = screen.companionDisplayID!
        let previousApp = NSWorkspace.shared.frontmostApplication
        defer { previousApp?.activate(options: []) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let command = directory.appendingPathComponent("fullscreen-command")
        let ready = directory.appendingPathComponent("fullscreen-ready")
        let fixture = Process()
        fixture.executableURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
        fixture.arguments = ["--fullscreen-fixture", directory.path, String(display)]
        try fixture.run()
        func waitFor(_ description: String, until predicate: () -> Bool) throws {
            let deadline = Date().addingTimeInterval(5)
            while !predicate() && Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            }
            guard predicate() else {
                throw NSError(domain: "DengzaiFullscreenTest", code: 1, userInfo: [NSLocalizedDescriptionKey: description])
            }
        }
        defer {
            try? "quit".write(to: command, atomically: true, encoding: .utf8)
            try? waitFor("Fixture should quit") { !fixture.isRunning }
            if fixture.isRunning { fixture.terminate() }
            app.companionFullscreen.stop()
            app.companionAutoHide.stop()
            app.window.orderOut(nil)
        }
        try waitFor("Fixture should show a regular window") { FileManager.default.fileExists(atPath: ready.path) }
        NotchPreferences.shared.enabled = true
        NotchPreferences.shared.hideInFullscreen = true
        app.window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        app.window.setFrame(screen.frame.insetBy(dx: screen.frame.width / 4, dy: screen.frame.height / 4), display: false)
        app.clockHost = app.makeClockHost()
        app.notchExpansion.expanded = true
        app.applyMode()
        func companionOnScreen() -> Bool {
            guard app.window.isVisible, app.window.screen?.companionDisplayID == display,
                  let visibleWindows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] else {
                return false
            }
            return visibleWindows.contains { $0[kCGWindowNumber as String] as? Int == app.window.windowNumber }
        }
        try waitFor("Companion should show before fullscreen", until: companionOnScreen)
        try "native".write(to: command, atomically: true, encoding: .utf8)
        try waitFor("Native fullscreen should hide the companion and collapse its tray") {
            app.companionFullscreen.isFullscreen && !app.window.isVisible && !app.notchExpansion.expanded
        }
        NotchPreferences.shared.hideInFullscreen = false
        app.applyMode()
        try waitFor("Disabling fullscreen auto-hide should show the companion on the same display", until: companionOnScreen)
        NotchPreferences.shared.hideInFullscreen = true
        app.applyMode()
        try waitFor("Enabling fullscreen auto-hide should hide the companion again") {
            app.companionFullscreen.isFullscreen && !app.window.isVisible
        }
        try "windowed".write(to: command, atomically: true, encoding: .utf8)
        try waitFor("Exiting native fullscreen should restore the companion on the original display") {
            !app.companionFullscreen.isFullscreen && companionOnScreen()
        }
        try "borderless".write(to: command, atomically: true, encoding: .utf8)
        try waitFor("Borderless fullscreen in the same Space should hide the companion") {
            app.companionFullscreen.isFullscreen && !app.window.isVisible
        }
        NotchPreferences.shared.autoHide = true
        app.applyMode()
        let edge = NSPoint(x: app.window.frame.midX, y: app.window.frame.maxY - 2)
        app.companionAutoHide.updatePointer(at: edge)
        precondition(!app.window.isVisible, "The pointer must not reveal the companion during fullscreen")
        try "windowed".write(to: command, atomically: true, encoding: .utf8)
        try waitFor("Exiting borderless fullscreen should release fullscreen suppression") {
            !app.companionFullscreen.isFullscreen
        }
        try waitFor("Exiting borderless fullscreen should restore the companion") {
            app.companionAutoHide.updatePointer(at: edge)
            return companionOnScreen()
        }
        print("PASS: native and same-Space fullscreen hide and restore the companion on display \(display), including live preference changes (Screen Recording: \(CGPreflightScreenCaptureAccess()))")
    }

    @MainActor private static func runFullscreenFixture(directory: URL, display: CGDirectDisplayID) {
        let screen = NSScreen.screens.first { $0.companionDisplayID == display }!
        let command = directory.appendingPathComponent("fullscreen-command")
        let ready = directory.appendingPathComponent("fullscreen-ready")
        NSApp.setActivationPolicy(.regular)
        let window = NSWindow(contentRect: screen.frame.insetBy(dx: screen.frame.width / 4, dy: screen.frame.height / 4),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false, screen: screen)
        window.collectionBehavior = .fullScreenPrimary
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        let borderless = NSWindow(contentRect: screen.frame, styleMask: [.borderless],
                                  backing: .buffered, defer: false, screen: screen)
        borderless.setFrame(screen.frame, display: false)
        borderless.level = .floating
        var lastCommand = ""
        let deadline = Date().addingTimeInterval(45)
        try? Data().write(to: ready)
        while Date() < deadline {
            if let next = try? String(contentsOf: command, encoding: .utf8), next != lastCommand {
                lastCommand = next
                switch next {
                case "native": window.toggleFullScreen(nil)
                case "windowed":
                    borderless.orderOut(nil)
                    if window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
                case "borderless": borderless.orderFrontRegardless()
                case "quit": return
                default: break
                }
            }
            let end = Date().addingTimeInterval(0.05)
            if let event = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) {
                NSApp.sendEvent(event)
            }
        }
    }

    @MainActor private static func checkZenWindow(_ app: AppDelegate, note: NSView) {
        let window = app.window!
        let editor = findEditor(note)!
        func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        if let screen = NSScreen.screens.first {
            let area = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: area.midX - window.frame.width / 2, y: area.midY - window.frame.height / 2))
        }
        wait(0.08)
        let full = window.frame
        func paperBounds() -> NSRect {
            let scroll = editor.enclosingScrollView!
            return window.convertToScreen(scroll.convert(scroll.bounds, to: nil))
        }
        let fullPaper = paperBounds()
        app.settings(); wait(0.2)
        let settingsWindow = NSApp.windows.first { $0.title == "灯仔设置" && $0.isVisible }!
        guard let zenToggle = nodes(settingsWindow).first(where: { named("禅模式", in: $0) }) else {
            fatalError("Missing Zen setting")
        }
        press(zenToggle); wait(0.3)
        settingsWindow.performClose(nil); wait(0.15)
        let cropped = window.frame
        let savedFrame = UserDefaults.standard.string(forKey: CreationZenPreferences.windowFrameKey)
        func checkZen(_ chrome: CreationChrome) {
            precondition(window.frame == chrome.frame(from: full),
                         "Zen expected \(chrome.frame(from: full)), got \(window.frame), pointer at \(NSEvent.mouseLocation), target \(app.noteChrome.visible), insets \(app.noteChrome.insets)")
            precondition(paperBounds() == fullPaper && findEditor(note) === editor,
                         "Zen paper expected \(fullPaper), got \(paperBounds())")
            precondition(nodes(window).contains { named("创作设置", in: $0) } == chrome.contains(.top))
            precondition(nodes(window).contains { named("保存到 \(app.store.destinationName)", in: $0) } == chrome.contains(.bottom))
            precondition(UserDefaults.standard.string(forKey: CreationZenPreferences.windowFrameKey) == savedFrame)
        }
        checkZen([])
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let zenPaper = paperBounds()
            app.setCreationChrome(.top)
            let deadline = Date().addingTimeInterval(0.18)
            while window.frame == cropped && Date() < deadline { wait(0.01) }
            precondition(window.frame.height > cropped.height && window.frame.height < CreationChrome.top.frame(from: full).height,
                         "Zen must reach an intermediate window frame")
            precondition(paperBounds() == zenPaper, "Paper must stay fixed during animation")
            let interrupted = window.frame
            app.setCreationChrome([])
            precondition(window.frame == interrupted, "Reversing must start at the current frame")
            wait(0.27); checkZen([])
        }
        if ProcessInfo.processInfo.environment["DENGZAI_VERIFY_POINTER"] == "1" {
            let previousPointer = CGEvent(source: nil)?.location
            defer { if let previousPointer { CGWarpMouseCursorPosition(previousPointer) } }
            let displayTop = NSScreen.screens.first!.frame.maxY
            func hover(_ y: CGFloat) {
                CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                        mouseCursorPosition: CGPoint(x: cropped.midX, y: displayTop - y), mouseButton: .left)?.post(tap: .cghidEventTap)
                let deadline = Date().addingTimeInterval(0.29)
                while Date() < deadline {
                    if let event = NSApp.nextEvent(matching: .any, until: deadline, inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
                }
            }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            hover(cropped.midY); checkZen([])
            hover(cropped.maxY - 4); checkZen(.top)
            hover(full.maxY - 20); checkZen(.top)
            hover(cropped.midY); checkZen([])
            hover(cropped.minY + 4); checkZen(.bottom)
            hover(full.minY + 20); checkZen(.bottom)
            hover(cropped.midY); checkZen([])
        } else {
            for chrome: CreationChrome in [.top, [], .bottom, []] {
                app.setCreationChrome(chrome); wait(0.28); checkZen(chrome)
            }
        }
        UserDefaults.standard.set(false, forKey: CreationZenPreferences.storageKey)
        wait(0.28)
        checkZen(.all)
        for enabled in [true, false, true, false] {
            UserDefaults.standard.set(enabled, forKey: CreationZenPreferences.storageKey)
            wait(0.07)
            precondition(paperBounds() == fullPaper, "Toggling Zen repeatedly must not shift the paper")
        }
        wait(0.25)
        checkZen(.all)
        print("PASS: Zen crops the native window, reveals one edge at a time, and keeps the paper fixed")
    }

    @MainActor private static func attribute(_ element: NSObject, _ key: String) -> Any? {
        element.responds(to: NSSelectorFromString(key)) ? element.value(forKey: key) : nil
    }

    @MainActor private static func nodes(_ element: NSObject) -> [NSObject] {
        [element] + ((attribute(element, "accessibilityChildren") as? [NSObject]) ?? []).flatMap(nodes)
    }

    @MainActor private static func named(_ name: String, in element: NSObject) -> Bool {
        (attribute(element, "accessibilityLabel") as? String) == name || (attribute(element, "accessibilityTitle") as? String) == name
    }

    @MainActor private static func press(_ element: NSObject) {
        let selector = NSSelectorFromString("accessibilityPerformPress")
        typealias Press = @convention(c) (AnyObject, Selector) -> Bool
        precondition(element.responds(to: selector) && unsafeBitCast(element.method(for: selector), to: Press.self)(element, selector))
    }

    @MainActor private static func findEditor(_ view: NSView) -> PaperTextView? {
        if let editor = view as? PaperTextView { return editor }
        return view.subviews.lazy.compactMap { findEditor($0) }.first
    }

    @MainActor private static func checkCreationThemeSwatches() {
        let suite = "dengzai-theme-test-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let theme = ThemeStore(defaults: defaults)
        let model = ThemeOrbModel()
        model.availableHeight = 720
        let host = NSHostingView(rootView: ThemePickerPopover(theme: theme, model: model))
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 320, height: 630),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        func refresh() {
            RunLoop.main.run(until: Date().addingTimeInterval(0.25))
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
        }
        func button(_ name: String) -> NSObject {
            guard let button = nodes(window).first(where: { named(name, in: $0) && attribute($0, "accessibilityRole") as? String == "AXButton" }) else {
                fatalError("Missing creation theme button: \(name)")
            }
            return button
        }
        func lampSwatchBrightness() -> CGFloat {
            let frame = (attribute(button("主题：灯仔"), "accessibilityFrame") as! NSValue).rectValue
            let center = host.convert(window.convertPoint(fromScreen: NSPoint(x: frame.midX, y: frame.midY)), from: nil)
            let sample = NSRect(x: center.x + 3, y: center.y - 1, width: 2, height: 2)
            let bitmap = host.bitmapImageRepForCachingDisplay(in: sample)!
            host.cacheDisplay(in: sample, to: bitmap)
            return bitmap.colorAt(x: 0, y: 0)!.usingColorSpace(.sRGB)!.brightnessComponent
        }
        refresh()
        let lamp = ThemePresets.lamp
        precondition(theme.presetID == lamp.id)
        precondition(attribute(button("主题：灯仔"), "accessibilityValue") as? String == "已选中")
        let factorySeed = ThemePalette.lampSeed
        let factoryColors = ThemeStore.buildColors(hue: Double(factorySeed.hueComponent),
                                                  radius: (Double(factorySeed.brightnessComponent) - 0.15) / 0.75, count: 1)
        var brightnessByMode: [CGFloat] = []
        for mode in [AppearanceMode.light, .dark] {
            press(button(mode.title)); refresh()
            let dark = mode == .dark
            let original = ThemePalette.derive(colors: factoryColors, intensity: 0.5, dark: dark)
            precondition(theme.night == dark && theme.palette == original && theme.grain == 0.7 && theme.material == .grain)
            precondition(lamp.swatchColors(dark: dark) == original.stops)
            let brightness = lampSwatchBrightness()
            brightnessByMode.append(brightness)
            press(button("主题：日落")); refresh()
            precondition(theme.presetID == "sunset" && theme.palette != original)
            press(button("主题：灯仔")); refresh()
            precondition(theme.presetID == lamp.id && theme.palette == original && theme.grain == 0.7 && theme.material == .grain)
            precondition(abs(lampSwatchBrightness() - brightness) < 0.02)
        }
        precondition(brightnessByMode[0] - brightnessByMode[1] > 0.25)
        let reloaded = ThemeStore(defaults: defaults)
        precondition(reloaded.presetID == lamp.id && reloaded.night && reloaded.palette == theme.palette)
        defaults.removeObject(forKey: "Dengzai.Theme.preset")
        defaults.set(0.33, forKey: "Dengzai.Theme.hue")
        let custom = ThemeStore(defaults: defaults)
        precondition(custom.presetID == nil && custom.hue == 0.33 && custom.palette != theme.palette)
        print("PASS: fresh creation starts on Lamp; its swatch and preset match the original paper, and custom preferences stay custom")
    }

    @MainActor private static func checkCreationCollaboration() throws {
        let suite = "dengzai-collaboration-test-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
        let theme = ThemeStore(defaults: defaults)
        theme.setAppearance(.light)
        let note = NoteStore(directory: folder, targetDefaults: defaults, readToken: { "" })
        try note.setService(.appleNotes)
        let sample = "蜡笔画在纸边，正文还在这里。"
        note.edit(\.body, sample)
        let host = NSHostingView(rootView: NotebookView(store: note, modes: ModeState(), theme: theme))
        host.wantsLayer = true
        host.layer?.cornerRadius = 10
        host.layer?.cornerCurve = .continuous
        host.layer?.masksToBounds = true
        let window = DengzaiPanel(
            contentRect: NSRect(x: 360, y: 340, width: 360, height: 440),
            styleMask: [.borderless, .closable, .miniaturizable, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.level = .floating
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { window.orderOut(nil) }
        func refresh() {
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
        }
        func button(_ name: String) -> NSObject {
            guard let element = NSApp.windows.filter(\.isVisible).lazy.flatMap({ nodes($0) }).first(where: {
                named(name, in: $0) && attribute($0, "accessibilityRole") as? String == "AXButton"
            }) else { fatalError("Missing creation collaboration button: \(name)") }
            return element
        }
        func checkEditor(preset: ThemePreset, dark: Bool, prefix: String) throws {
            let expected = preset.palette(dark: dark)
            precondition(theme.palette == expected && theme.night == dark)
            precondition(ThemePalette.contrast(expected.nsInk, expected.nsPaper) >= 7)
            precondition(ThemePalette.contrast(expected.nsAccent, NSColor(expected.onAccent)) >= 4.5)
            precondition(findEditor(host) === editor && editor.string == sample)
            precondition(editor.notebookLineColor == expected.nsInk.withAlphaComponent(0.26))
            // Verify borderless non-opaque panel receives hit-testing across margins, titlebar, and body (no pass-through).
            let probeRatios: [(CGFloat, CGFloat)] = [(0.50, 0.94), (0.50, 0.50), (0.12, 0.08), (0.90, 0.50)]
            for (rx, ry) in probeRatios {
                let local = NSPoint(x: host.bounds.width * rx, y: host.bounds.height * ry)
                precondition(host.hitTest(local) != nil, "\(prefix) hitTest failed at (\(rx), \(ry))")
                let screenPoint = window.convertPoint(toScreen: local)
                let topWindow = NSWindow.windowNumber(at: screenPoint, belowWindowWithWindowNumber: 0)
                precondition(topWindow == window.windowNumber || NSApp.windows.contains(where: { $0.isVisible && $0.windowNumber == topWindow }),
                             "\(prefix) WindowServer hit-test passed through at (\(rx), \(ry)): got \(topWindow), expected \(window.windowNumber)")
            }
            let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(
                to: URL(fileURLWithPath: ".build/\(prefix)-\(dark ? "dark" : "light").png"))
        }
        func hasVisibleNode(_ name: String) -> Bool {
            NSApp.windows.filter(\.isVisible).lazy.flatMap { nodes($0) }.contains { named(name, in: $0) }
        }
        refresh()
        let editor = findEditor(host)!
        press(button("创作主题")); refresh()
        precondition(hasVisibleNode("纹理") && hasVisibleNode("染色"), "Presets tab should show color/paper controls")
        press(button("联名")); refresh()
        precondition(!hasVisibleNode("纹理") && !hasVisibleNode("染色"), "Collaborations tab should hide color/paper controls")
        precondition(theme.presetID == ThemePresets.lamp.id, "Browsing collaborations must not apply a skin")
        press(button("主题：蜡笔小新")); refresh()
        try checkEditor(preset: ThemePresets.shinchan, dark: false, prefix: "shinchan")
        precondition(attribute(button("主题：蜡笔小新"), "accessibilityValue") as? String == "已选中")
        press(button("夜间")); refresh()
        try checkEditor(preset: ThemePresets.shinchan, dark: true, prefix: "shinchan")
        press(button("主题：迪迦奥特曼")); refresh()
        try checkEditor(preset: ThemePresets.tiga, dark: true, prefix: "tiga")
        precondition(attribute(button("主题：迪迦奥特曼"), "accessibilityValue") as? String == "已选中")
        press(button("日间")); refresh()
        try checkEditor(preset: ThemePresets.tiga, dark: false, prefix: "tiga")
        for skin in HeroSkin.allCases {
            let preset = skin.preset
            let label = "主题：\(preset.name)"
            press(button("日间")); refresh()
            press(button(label)); refresh()
            try checkEditor(preset: preset, dark: false, prefix: preset.id)
            if skin == .ironMan {
                let extra = String(repeating: "字", count: 250)
                let end = (sample as NSString).length
                editor.insertText(extra, replacementRange: NSRange(location: end, length: 0))
                refresh()
                let displayedCount = "\(sample.count + 250) / 1000 字"
                precondition(note.draft.textCount == sample.count + 250)
                precondition(nodes(window).contains { named(displayedCount, in: $0) || attribute($0, "accessibilityValue") as? String == displayedCount })
                editor.insertText("", replacementRange: NSRange(location: end, length: 250))
                refresh()
            }
            precondition(attribute(button(label), "accessibilityValue") as? String == "已选中")
            let panel = NSApp.windows.first { candidate in
                candidate !== window && candidate.isVisible && nodes(candidate).contains { named(label, in: $0) }
            }
            if let content = panel?.contentView, let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds) {
                content.cacheDisplay(in: content.bounds, to: bitmap)
                try bitmap.representation(using: .png, properties: [:])!.write(
                    to: URL(fileURLWithPath: ".build/\(preset.id)-picker.png"))
            }
            press(button("夜间")); refresh()
            try checkEditor(preset: preset, dark: true, prefix: preset.id)
            window.setContentSize(NSSize(width: 280, height: 380)); refresh()
            let scroll = editor.enclosingScrollView!
            let editorFrame = scroll.convert(scroll.bounds, to: host)
            precondition(host.bounds.minX < editorFrame.minX && editorFrame.maxX < host.bounds.maxX)
            precondition(editorFrame.width >= 200 && editorFrame.height >= 100 && findEditor(host) === editor)
            window.setContentSize(NSSize(width: 360, height: 440)); refresh()
            let reloaded = ThemeStore(defaults: defaults)
            precondition(reloaded.presetID == preset.id && reloaded.palette.heroSkin == skin && reloaded.palette == theme.palette)
        }
        var probeLink = ""
        for palette in [
            ThemePalette.tiga(dark: false), ThemePalette.tiga(dark: true),
            HeroSkin.ironMan.palette(dark: false), HeroSkin.ironMan.palette(dark: true),
            HeroSkin.wukong.palette(dark: false), HeroSkin.wukong.palette(dark: true),
            HeroSkin.batman.palette(dark: false), HeroSkin.batman.palette(dark: true)
        ] {
            let linkHost = NSHostingView(rootView: NoteLinkInput(
                text: Binding(get: { probeLink }, set: { probeLink = $0 }),
                palette: palette,
                locked: false
            ))
            linkHost.frame = NSRect(x: 0, y: 0, width: 240, height: 32)
            linkHost.layoutSubtreeIfNeeded()
            precondition(abs(linkHost.fittingSize.height - 32) < 0.5, "Collaboration NoteLinkInput must stay 32pt tall")
        }
        let restored = ThemeStore(defaults: defaults)
        press(button("创作主题")); refresh()
        press(button("创作主题")); refresh()
        precondition(attribute(button("主题：蝙蝠侠"), "accessibilityValue") as? String == "已选中")
        press(button("定制")); refresh()
        precondition(hasVisibleNode("纹理") && hasVisibleNode("染色"), "Custom tab should show color/paper controls")
        precondition(theme.presetID == HeroSkin.batman.rawValue)
        press(button("主题：纯白")); refresh()
        precondition(theme.mono == .white && theme.palette.heroSkin == nil && findEditor(host) === editor && editor.string == sample)
        restored.setGrain(0.6)
        precondition(restored.presetID == nil && restored.palette.heroSkin == nil)
        print("PASS: four collaborations update the same editor in light and dark; hero selection persists and switches back without draft loss")
    }

    @MainActor private static func checkSaveTargetSettings(in window: NSWindow, editorWindow: NSWindow, store: NoteStore) throws {
        func targetButton(_ name: String) -> NSObject {
            let elements=nodes(window)
            guard let button = elements.first(where:{ named(name,in:$0) && (attribute($0,"accessibilityRole") as? String) == "AXButton" }) else {
                let summary=elements.map { "\(attribute($0,"accessibilityRole") ?? "–"):\(attribute($0,"accessibilityLabel") ?? attribute($0,"accessibilityTitle") ?? "–")" }
                fatalError("Missing save target \(name): \(summary)")
            }
            return button
        }
        func select(_ name: String) {
            press(targetButton(name))
            RunLoop.main.run(until:Date().addingTimeInterval(0.15))
        }
        let frame=window.frame
        window.setFrame(NSRect(origin:frame.origin,size:NSSize(width:740,height:560)),display:true)
        defer { window.setFrame(frame,display:true) }
        RunLoop.main.run(until:Date().addingTimeInterval(0.2))
        store.edit(\.title, "切换保存目标后保留的标题")
        let original = store.draft
        func editorHasTitle() -> Bool { nodes(editorWindow).contains { named("笔记标题", in: $0) } }
        precondition(editorHasTitle(), "The Notion editor must show the title")
        select("flomo")
        precondition(store.service == .flomo && store.draft == original && !store.showsTitle && !store.showsLink && !store.acceptsLocalImages)
        precondition(!editorHasTitle(), "The flomo editor must hide the title")
        guard let editor = editorWindow.contentView.flatMap(findEditor) else { fatalError("Missing flomo editor") }
        let end = NSRange(location: original.body.utf16.count, length: 0)
        let tag = " #读书/摘录 "
        editor.setSelectedRange(end)
        editor.insertText(tag, replacementRange: end)
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        let tagLocation = end.location + 1
        func hasTagHighlight() -> Bool {
            editor.textStorage?.attribute(.backgroundColor, at: tagLocation, effectiveRange: nil) != nil
        }
        precondition(store.draft.body == original.body + tag && editor.string == store.draft.body)
        precondition(hasTagHighlight() && editor.selectedRange().location == end.location + tag.utf16.count)
        func flomoField() -> NSObject? {
            nodes(window).first { named("flomo 记录 API 地址", in: $0) && (attribute($0, "accessibilitySubrole") as? String) == "AXSecureTextField" }
        }
        precondition(flomoField() != nil)
        try store.setFlomoURL("https://flomoapp.com/iwh/test/fixture/")
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        precondition(flomoField() == nil, "Configured flomo should hide the address field")
        press(targetButton("更换地址"))
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        guard let field = flomoField() else { fatalError("Missing flomo replacement field") }
        precondition((attribute(field, "accessibilityValue") as? String ?? "").isEmpty)
        press(targetButton("收起"))
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        precondition(flomoField() == nil)
        var previous = -CGFloat.infinity
        for service in [NoteService.appleNotes, .notion, .flomo, .obsidian] {
            guard let rect = (attribute(targetButton(service.displayName),"accessibilityFrame") as? NSValue)?.rectValue else {
                fatalError("Missing save target geometry for \(service.displayName)")
            }
            precondition((80...160).contains(rect.width) && rect.minX > previous && window.frame.contains(rect),
                         "Save target cards must be evenly laid out and ordered with Apple Notes first: \(service.displayName) \(rect)")
            previous = rect.minX
        }
        select("Apple 备忘录")
        precondition(!hasTagHighlight() && editor.string == original.body + tag && store.draft.body == editor.string)
        precondition(store.service == .appleNotes && editorHasTitle())
        select("Obsidian")
        precondition(store.service == .obsidian && editorHasTitle() && store.showsLink && store.acceptsLocalImages)
        precondition(hasTagHighlight() && editor.string == original.body + tag)
        _ = targetButton("选择文件夹…")
        editor.insertText("", replacementRange: NSRange(location: end.location, length: tag.utf16.count))
        select("Notion")
        precondition(store.service == .notion && store.draft == original && editor.string == original.body && editorHasTitle())
        print("PASS: icon-only save targets start with Apple Notes; flomo hides its configured address; Obsidian keeps Markdown tags highlighted")
    }

}
#endif
