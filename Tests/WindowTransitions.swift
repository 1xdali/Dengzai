#if WINDOW_TRANSITION_TEST
import AppKit
import SwiftUI

private struct TransitionMarket: MarketDataProviding {
    func quote(asset: MarketAsset) async throws -> MarketQuote { throw CancellationError() }
    func stream(receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        try await Task.sleep(nanoseconds: 60_000_000_000)
    }
}

@main struct WindowTransitionTests {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "dengzai-window-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let previousNotch = NotchPreferences.shared.enabled
        NotchPreferences.shared.enabled = false
        defer { NotchPreferences.shared.enabled = previousNotch }
        let model = ClockModel(defaults: defaults)
        defaults.set(false, forKey: "enabled")
        let market = MarketStore(defaults: defaults, provider: TransitionMarket())
        let app = AppDelegate(clockModel: model, market: market)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        app.store = NoteStore(directory: directory, targetDefaults: defaults, readToken: { "" })
        app.store.connected = false
        try app.store.setTarget(NotionTarget(dataSource: Notebook.dataSource, name: "测试笔记", titleProperty: "title", linkProperty: "any-url-id"))
        app.store.edit(\.body, "切换后应保留的草稿")
        app.window = DengzaiPanel(contentRect: NSRect(x: 300, y: 250, width: 360, height: 420), styleMask: [.borderless, .closable, .miniaturizable, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
        app.window.isReleasedWhenClosed = false
        app.window.delegate = app
        let note = NSHostingView(rootView: NotebookView(store: app.store, modes: app.modes, clock: app.glint.model).ignoresSafeArea())
        if #available(macOS 13.3, *) { note.safeAreaRegions = [] }
        app.noteHost = note
        app.clockHost = app.makeClockHost()
        func hasEditor(_ view: NSView) -> Bool {
            view is PaperTextView || view.subviews.contains { hasEditor($0) }
        }
        func wait(_ seconds: Double = 0.4) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        app.applyMode(); wait()
        let window = app.window!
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
            precondition(window.backgroundColor.alphaComponent > 0, "Retain the mouse-receiving window backing")
        }
        // A change during settling is coalesced and applied after this pass.
        model.showsFlightDisplay = false; app.applyMode(); wait(0.04)
        model.showsFlightDisplay = true; app.applyMode(); wait(0.7)
        precondition(app.renderedClockLayout?.flight == true && !app.modeTransitioning)
        for _ in 0..<3 {
            app.modes.showText(app.store); app.applyMode()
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
        app.modes.showText(app.store); app.applyMode(); wait(0.04)
        app.modes.showClock(app.store); app.applyMode(); wait(0.04)
        app.modes.showText(app.store); app.applyMode(); wait(0.6)
        precondition(!app.modeTransitioning && app.appliedMode == .text)
        precondition(app.window === window)
        // Native close requests remain compatible even with traffic lights hidden.
        window.performClose(nil); wait()
        precondition(app.modes.mode == .clock && !app.modeTransitioning)
        precondition(window.isVisible && window.contentView === app.clockHost)
        precondition(app.store.draft.body == "切换后应保留的草稿")
        let restored = NoteStore(directory: directory, readToken: { "" })
        precondition(restored.draft.body == app.store.draft.body)
        app.modes.openSettings(app.store, tab: .text); app.applyMode(); wait()
        window.performClose(nil); wait()
        precondition(app.modes.mode == .clock && !app.store.showSettings && window.isVisible)
        print("PASS: native window close returns to clock from editor and settings; draft persisted and session retained")
        for tab in SettingsTab.allCases {
            app.modes.openSettings(app.store, tab: tab); app.applyMode(); wait()
            precondition(window.contentView === app.settingsHost)
            precondition(app.noteHost.window == nil)
            precondition(!hasEditor(app.settingsHost))
            app.modes.settingsTab = .clock
            wait(0.05)
            app.modes.closeSettings(app.store)
            precondition(window.contentView is NSImageView)
            precondition(!app.store.showSettings)
            app.applyMode()
            app.applyMode() // Reproduce a queued duplicate observation during the fade.
            for _ in 0..<16 {
                wait(0.02)
                precondition(app.noteHost.window == nil)
                precondition(window.contentView !== app.noteHost)
                precondition(!hasEditor(window.contentView!))
            }
            wait()
            precondition(window.contentView === app.clockHost && app.modes.mode == .clock)
            let mountedClock = window.contentView
            app.applyMode()
            precondition(window.contentView === mountedClock)
        }
        app.modes.showText(app.store); app.applyMode(); wait()
        app.modes.openSettings(app.store, tab: .clock); app.applyMode(); wait()
        app.modes.settingsTab = .text
        wait(0.05)
        app.modes.closeSettings(app.store)
        precondition(window.contentView is NSImageView)
        app.applyMode()
        precondition(app.modeTransitioning)
        precondition(window.backgroundColor.alphaComponent == 0)
        wait(0.04)
        precondition(window.contentView?.subviews.first?.alphaValue ?? 1 < 1)
        wait()
        precondition(window.contentView === app.noteHost && app.modes.mode == .text)
        precondition(!app.modeTransitioning && !window.isOpaque)
        precondition(window.contentView?.layer?.cornerRadius == 10)
        print("PASS: dedicated settings surface; editor never mounts during Done-to-clock; duplicate refresh retains content; Done follows selected tab; Done-to-text crossfade")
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
        func findEditor(_ view: NSView) -> PaperTextView? {
            if let editor = view as? PaperTextView { return editor }
            return view.subviews.lazy.compactMap { findEditor($0) }.first
        }
        guard let editor = findEditor(note) else { fatalError("Missing retained editor") }
        precondition(window.makeFirstResponder(editor), "Borderless text panel must accept keyboard input")
        precondition(window.firstResponder === editor)
        let resized = window.frame.insetBy(dx: -20, dy: -20)
        window.setFrame(resized, display: true); wait(0.05)
        precondition(abs(window.frame.width - resized.width) < 1)
        precondition(abs(window.frame.height - resized.height) < 1)
        print("PASS: shared borderless text panel accepts editor focus and resizing")
        if let image = app.snapshotView(note)?.image,
           let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: ".build/text-transition-check.png"))
        }
        window.orderOut(nil)
        let lazyApp = AppDelegate(clockModel:ClockModel(defaults:defaults))
        lazyApp.store = NoteStore(directory:directory.appendingPathComponent("lazy"),readToken:{ "" })
        lazyApp.window = DengzaiPanel(contentRect:NSRect(x:300,y:250,width:360,height:420),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        lazyApp.window.isReleasedWhenClosed = false
        lazyApp.clockHost = lazyApp.makeClockHost()
        lazyApp.applyMode(); wait()
        precondition(lazyApp.noteHost == nil && lazyApp.settingsHost == nil,"Clock startup must not allocate editor/settings surfaces")
        lazyApp.modes.showText(lazyApp.store); lazyApp.applyMode(); wait()
        precondition(lazyApp.noteHost != nil && hasEditor(lazyApp.noteHost),"First edit opens the lazy editor")
        lazyApp.modes.openSettings(lazyApp.store,tab:.clock); lazyApp.applyMode(); wait()
        precondition(lazyApp.settingsHost != nil)
        lazyApp.modes.showClock(lazyApp.store); lazyApp.applyMode(); wait()
        precondition(lazyApp.settingsHost == nil,"Returning to clock releases the settings surface")
        lazyApp.window.orderOut(nil)
        print("PASS: clock startup avoids editor/settings, first edit loads lazily and closed settings release")
        print("PASS: flight/market visibility transitions, fixed anchor and geometry, cached surface reuse, rapid changes, draft and focus preserved")
    }
}
#endif
