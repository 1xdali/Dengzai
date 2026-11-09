#if WINDOW_TRANSITION_TEST
import AppKit
import SwiftUI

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
        model.showDepletion = true
        model.depletionStyleRaw = DepletionStyle.ring.rawValue
        model.timeTimerMode = false
        let app = AppDelegate(clockModel: model)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        app.store = NoteStore(directory: directory, targetDefaults: defaults, readToken: { "" })
        app.store.connected = false
        try app.store.setTarget(NotionTarget(dataSource: Notebook.dataSource, name: "测试笔记", titleProperty: "title", linkProperty: "any-url-id"))
        app.store.edit(\.body, "切换后应保留的草稿")
        app.glint.model.startFocus(minutes: 25)
        let deadline = app.glint.model.focusEnd
        app.window = DengzaiPanel(contentRect: NSRect(x: 300, y: 250, width: 360, height: 420), styleMask: [.borderless, .closable, .miniaturizable, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
        app.window.isReleasedWhenClosed = false
        app.window.delegate = app
        let note = NSHostingView(rootView: NotebookView(store: app.store, modes: app.modes, clock: app.glint.model).ignoresSafeArea())
        if #available(macOS 13.3, *) { note.safeAreaRegions = [] }
        app.noteHost = note
        app.clockHost = NSHostingView(rootView: ClockModeView(model: app.glint.model, write: {}, settings: {}))
        func hasEditor(_ view: NSView) -> Bool {
            view is PaperTextView || view.subviews.contains { hasEditor($0) }
        }
        func wait(_ seconds: Double = 0.4) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        let warmStart = ProcessInfo.processInfo.systemUptime
        app.warmNotebookHost()
        print(String(format: "Editor warm-up: %.1f ms", (ProcessInfo.processInfo.systemUptime - warmStart) * 1000))
        precondition(hasEditor(note), "Startup warm-up must instantiate the retained editor")
        app.applyMode(); wait()
        let window = app.window!
        for iteration in 0..<3 {
            var lastSample = ProcessInfo.processInfo.systemUptime
            var longestGap = 0.0
            let sampler = Timer(timeInterval: 1.0 / 60, repeats: true) { _ in
                let now = ProcessInfo.processInfo.systemUptime
                longestGap = max(longestGap, now - lastSample)
                lastSample = now
            }
            RunLoop.main.add(sampler, forMode: .common)
            let expansionStart = ProcessInfo.processInfo.systemUptime
            app.modes.showText(app.store); app.applyMode()
            precondition(hasEditor(window.contentView!), "Expansion must display the live editor rather than a cached bitmap")
            let setupMilliseconds = (ProcessInfo.processInfo.systemUptime - expansionStart) * 1000
            wait(); sampler.invalidate()
            if iteration == 0 {
                print(String(format: "First expansion setup: %.1f ms; longest main-loop sample gap: %.1f ms", setupMilliseconds, longestGap * 1000))
                print("Preparation detail (ms):", app.transitionPreparation)
            }
            for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                precondition(window.standardWindowButton(kind)?.isHidden != false)
            }
            let oldClock = app.clockHost!
            let anchor = window.frame
            app.modes.showClock(app.store); app.applyMode()
            let transitionClock = app.clockHost!
            precondition(transitionClock !== oldClock)
            precondition((transitionClock as! NSHostingView<ClockModeView>).rootView.showsBorder == false)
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
            precondition(app.clockHost !== transitionClock)
            precondition(window.contentView === app.clockHost)
            precondition((app.clockHost as! NSHostingView<ClockModeView>).rootView.showsBorder)
            precondition(app.glint.model.focusEnd == deadline)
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
        precondition(app.glint.model.focusEnd == deadline)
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
        precondition(window.contentView?.subviews.first?.alphaValue == 1)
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
        print("PASS: border absent during contraction, freshly mounted at final size; fixed anchor, repeated switching, rapid reversal, draft and focus preserved")
    }
}
#endif
