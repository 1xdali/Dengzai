#if WINDOW_TRANSITION_TEST
import AppKit
import SwiftUI

@main struct WindowTransitionTests {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "dengzai-window-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let model = ClockModel(defaults: defaults)
        model.showDepletion = true
        model.depletionStyleRaw = DepletionStyle.ring.rawValue
        model.timeTimerMode = false
        let app = AppDelegate(clockModel: model)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        app.store = NoteStore(directory: directory, readToken: { "" })
        app.store.edit(\.body, "切换后应保留的草稿")
        app.glint.model.startFocus(minutes: 25)
        let deadline = app.glint.model.focusEnd
        app.window = DengzaiPanel(contentRect: NSRect(x: 300, y: 250, width: 360, height: 420), styleMask: [.titled, .resizable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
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
        app.applyMode(); wait()
        let window = app.window!
        for _ in 0..<3 {
            app.modes.showText(app.store); app.applyMode(); wait()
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
        precondition(!app.modeTransitioning && window.isOpaque)
        print("PASS: dedicated settings surface; editor never mounts during Done-to-clock; duplicate refresh retains content; Done follows selected tab; Done-to-text crossfade")
        window.orderOut(nil)
        print("PASS: border absent during contraction, freshly mounted at final size; fixed anchor, repeated switching, rapid reversal, draft and focus preserved")
    }
}
#endif
