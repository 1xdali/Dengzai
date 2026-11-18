#if WINDOW_TRANSITION_TEST
import AppKit
import Combine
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
        checkHissoryUpdates()
        let domain = "dengzai-window-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let previousNotch = NotchPreferences.shared.enabled
        NotchPreferences.shared.enabled = false
        defer { NotchPreferences.shared.enabled = previousNotch }
        let model = ClockModel(defaults: defaults)
        defaults.set(false, forKey: "enabled")
        let market = MarketStore(defaults: defaults, provider: TransitionMarket())
        let app = AppDelegate(clockModel: model, market: market, preferencesFrameName: nil)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        app.store = NoteStore(directory: directory, targetDefaults: defaults, readToken: { "" })
        app.store.connected = false
        try app.store.setTarget(NotionTarget(dataSource: Notebook.dataSource, name: "测试笔记", titleProperty: "title", linkProperty: "any-url-id"))
        app.store.edit(\.body, "切换后应保留的草稿")
        app.window = DengzaiPanel(contentRect: NSRect(x: 300, y: 250, width: 360, height: 420), styleMask: [.borderless, .closable, .miniaturizable, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
        app.window.isReleasedWhenClosed = false
        app.window.delegate = app
        let note = app.makeNotebookHost()
        app.noteHost = note
        app.clockHost = app.makeClockHost()
        func hasEditor(_ view: NSView) -> Bool {
            view is PaperTextView || view.subviews.contains { hasEditor($0) }
        }
        func wait(_ seconds: Double = 0.4) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        app.applyMode(); wait()
        let window = app.window!
        func containsPlane(_ view: NSView) -> Bool {
            view is EfficientFlightIconView || view.subviews.contains(where: containsPlane)
        }
        let readoutHost = app.clockHost!
        let readoutFrame = window.frame
        for previous in [ClockScreenContent.snake, .alternate] {
            model.screenContentRaw = previous.rawValue
            wait(0.08)
            if previous == .snake { precondition(!containsPlane(readoutHost)) }
            model.screenContentRaw = ClockScreenContent.flight.rawValue
            wait(0.08)
            precondition(containsPlane(readoutHost), "The flight face must update without waiting for the next minute")
            precondition(window.contentView === readoutHost && window.frame == readoutFrame)
        }
        precondition(EfficientFlightIconView.siliconeArtwork != nil)
        print("PASS: fixed flight selection takes effect immediately in the retained clock host")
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
        let clockFrame = window.frame
        app.settings(); wait(0.08)
        guard let preferences = app.preferences,
              let settingsWindow = NSApp.windows.first(where: { $0.title == "灯仔设置" && $0.isVisible }) else {
            fatalError("The menu must open a native preferences window")
        }
        precondition(settingsWindow !== window && preferences.selectedPage == .clock)
        precondition(window.contentView === app.clockHost && window.frame == clockFrame && app.modes.mode == .clock)
        precondition(!hasEditor(settingsWindow.contentView!))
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
        lazyApp.window.orderOut(nil)
        print("PASS: mounting the clock and opening settings do not allocate the editor until first edit")
        print("PASS: flight/market visibility transitions, fixed anchor and geometry, cached surface reuse, rapid changes, draft and focus preserved")
    }

    @MainActor private static func checkHissoryUpdates() {
        let calendar=Calendar.current
        let today=calendar.startOfDay(for:Date())
        let tomorrow=calendar.date(byAdding:.day,value:1,to:today)!
        let yesterday=calendar.date(byAdding:.day,value:-1,to:today)!
        let older=(1...5000).map { second in
            let start=yesterday.addingTimeInterval(Double(second))
            return HissorySession(app:"Earlier",bundle:"example.earlier",start:start,end:start.addingTimeInterval(1))
        }
        let first=HissorySession(app:"Editor",bundle:"example.editor",start:today,end:today.addingTimeInterval(2))
        var extended=first
        extended.end=today.addingTimeInterval(4)
        let next=HissorySession(app:"Browser",bundle:"example.browser",start:extended.end,end:extended.end.addingTimeInterval(3))
        let tracker=HissoryTracker()
        func state(history:[HissorySession]?=nil,records:[HissorySession],date:Date)->HissoryPluginState {
            HissoryPluginState(history:history,today:records,date:date,current:"Editor",bundle:first.bundle,idle:false,mood:.roaming,currentSession:records.last,previousSession:nil,loading:false,error:nil)
        }
        tracker.apply(state(history:older+[first],records:[first],date:first.end))
        var updates=0
        let observation=tracker.objectWillChange.sink { updates += 1 }
        let live=state(records:[extended,next],date:next.end)
        tracker.apply(live)
        precondition(updates>0 && tracker.sessions(on:today)==[extended,next] && tracker.total==7)
        precondition(tracker.sessions(on:yesterday)==older)
        precondition(tracker.recordedDays(in:today..<tomorrow)==[today])
        updates=0
        tracker.apply(live)
        precondition(updates==0,"Unchanged worker state must not invalidate the UI")
        tracker.apply(state(records:[],date:tomorrow))
        precondition(tracker.day==tomorrow && tracker.visible.isEmpty && tracker.sessions(on:today)==[extended,next])
        tracker.day=yesterday
        tracker.apply(state(records:[],date:calendar.date(byAdding:.day,value:1,to:tomorrow)!))
        precondition(tracker.day==yesterday && tracker.visible==older)
        withExtendedLifetime(observation) {}
        print("PASS: Hissory updates one day, keeps history, skips duplicate notifications and follows midnight only on today")
    }
}
#endif
