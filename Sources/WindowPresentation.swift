import AppKit
import SwiftUI

@MainActor extension AppDelegate {
    func prepareSurfaceTransition() {
        guard let window, window.isVisible, !modeTransitioning, preparedSnapshot == nil,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let content = window.contentView, let snapshot = snapshotView(content) else { return }
        // Freeze the source before showSettings or the selected tab can change it.
        preparedSnapshot = snapshot
        snapshot.frame = content.bounds
        snapshot.autoresizingMask = [.width, .height]
        window.contentView = snapshot
    }
    func updateDataVisibility() {
        let visible = !NSApp.isHidden && !modeTransitioning && window.occlusionState.contains(.visible)
        market?.setVisible(modes.mode == .clock && visible)
        foreignExchange?.setVisible(modes.mode == .text && store?.showSettings == false && visible)
    }
    func windowDidChangeOcclusionState(_ notification: Notification) {
        if !modeTransitioning { updateDataVisibility() }
    }
    func windowDidMove(_ notification: Notification) {
        (window as? DengzaiPanel)?.recordClockWindowMove()
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender === window else { return true }
        returnToClock()
        return false
    }
    func windowWillClose(_ notification: Notification) { store.flush(); glint.silence() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func windowDidBecomeKey(_ notification: Notification) {
        store.refreshDefaultDate()
        clearTitlebarMaterial(window)
        hideWindowControls(window)
    }
    func windowDidResize(_ notification: Notification) {
        if !modeTransitioning && modes.mode == .text && appliedMode == .text { noteSize = window.frame.size; window.saveFrame(usingName: "LearningNotes.CompactWindow") }
        hideWindowControls(window)
    }
    private var currentPalette: ThemePalette {
        if modes.mode == .clock { return .glint(glint.model.theme) }
        let text = ThemeStore.shared.palette
        return store?.showSettings == true ? modes.settingsTab.palette(text: text, clock: glint.model.theme) : text
    }
    func refreshWindowPalette() {
        guard let window, !modeTransitioning, preparedSnapshot == nil else { return }
        window.backgroundColor = modes.mode == .clock ? .clear : currentPalette.nsPaper
        window.appearance = NSAppearance(named: currentPalette.isDark ? .darkAqua : .aqua)
    }
    func makeNotebookHost(surface: NotebookSurface) -> NSView {
        let host = NSHostingView(rootView: NotebookView(surface: surface, store: store, modes: modes, clock: glint.model, market: market, foreignExchange: foreignExchange).ignoresSafeArea())
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        host.identifier = NSUserInterfaceItemIdentifier(surface == .settings ? "settings.surface" : "text.surface")
        return host
    }
    func makeClockHost(showsBorder: Bool = true) -> NSView {
        NSHostingView(rootView: ClockModeView(model: glint.model, showsBorder: showsBorder, market: market, write: { [weak self] in
            guard let self else { return }; self.modes.showText(self.store)
        }, settings: { [weak self] in
            guard let self else { return }; self.modes.openSettings(self.store, tab: .clock)
        }))
    }
    func applyMode() {
        guard window != nil else { return }
        if modeTransitioning { pendingModeUpdate = true; return }
        let modeChanged = appliedMode != nil && appliedMode != modes.mode
        let animate = (modeChanged || preparedSnapshot != nil) && window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let outgoing = animate ? window.contentView : nil
        let snapshot = preparedSnapshot ?? outgoing.flatMap { snapshotView($0) }
        preparedSnapshot = nil
        let clock = modes.mode == .clock
        (window as? DengzaiPanel)?.filtersClockClicks = clock
        if appliedMode == .text && clock {
            window.makeFirstResponder(nil)
            store.flush()
            noteSize = window.frame.size
        }
        if clock && modeChanged {
            // Never bring a previous border layer back into a differently sized window.
            // The transition surface has no border; the final clock is mounted fresh.
            clockHost = makeClockHost(showsBorder: !animate || snapshot == nil)
        }
        let old = window.frame
        window.minSize = .zero
        window.styleMask = clock ? [.borderless, .nonactivatingPanel] : [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView, .nonactivatingPanel]
        // Clock mode moves via DengzaiPanel once a drag is detected; background-move alone
        // fails on some Macs when SwiftUI hosts the entire face.
        window.isMovableByWindowBackground = !clock
        window.isOpaque = !clock
        window.backgroundColor = clock ? .clear : currentPalette.nsPaper
        window.appearance = NSAppearance(named: currentPalette.isDark ? .darkAqua : .aqua)
        window.level = clock || store.pinned ? .floating : .normal
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        let size: NSSize
        if clock { clockHost.layoutSubtreeIfNeeded(); size = clockHost.fittingSize }
        else { size = noteSize }
        let screen = window.screen ?? NSScreen.main
        var origin = NSPoint(x: old.maxX - size.width, y: old.maxY - size.height)
        if appliedMode == nil, let area = screen?.visibleFrame {
            origin = NSPoint(x: area.maxX - size.width - 24, y: area.maxY - size.height - 24)
        }
        if let area = screen?.visibleFrame {
            origin.x = min(max(area.minX, origin.x), max(area.minX, area.maxX - size.width))
            origin.y = min(max(area.minY, origin.y), max(area.minY, area.maxY - size.height))
        }
        appliedMode = modes.mode
        let target = NSRect(origin: origin, size: size)
        if !clock && store.showSettings && settingsHost == nil {
            settingsHost = makeNotebookHost(surface: .settings)
        }
        let incoming = (clock ? clockHost : store.showSettings ? settingsHost : noteHost)!
        if animate, let snapshot {
            modeTransitioning = true
            window.isOpaque = false
            window.backgroundColor = .clear
            // Both surfaces keep their own geometry while the window changes size.
            // In particular, the clock ring never sees the outgoing note's bounds.
            let stage = NSView(frame: NSRect(origin: .zero, size: old.size))
            stage.wantsLayer = true
            stage.layer?.masksToBounds = true
            stage.layer?.cornerRadius = clock ? 20 : 10
            stage.layer?.cornerCurve = .continuous
            stage.autoresizingMask = [.width, .height]
            window.setFrame(old, display: false)
            window.contentView = stage
            snapshot.frame = NSRect(origin: .zero, size: old.size)
            snapshot.autoresizingMask = [.minXMargin, .minYMargin]
            incoming.frame = NSRect(x: old.width - size.width, y: old.height - size.height, width: size.width, height: size.height)
            incoming.autoresizingMask = [.minXMargin, .minYMargin]
            incoming.alphaValue = 0
            stage.addSubview(snapshot)
            stage.addSubview(incoming)
            incoming.layoutSubtreeIfNeeded()
            let start = ProcessInfo.processInfo.systemUptime
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
                guard let self else { timer.invalidate(); return }
                MainActor.assumeIsolated {
                    let elapsed = ProcessInfo.processInfo.systemUptime - start
                    let t = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1 : min(1, elapsed / 0.22)
                    let progress = 1 - pow(1 - t, 3)
                    func blend(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * progress }
                    let frame = NSRect(x: blend(old.minX, target.minX), y: blend(old.minY, target.minY),
                        width: blend(old.width, target.width), height: blend(old.height, target.height))
                    self.window.setFrame(frame, display: true)
                    let opacityProgress = t * t * (3 - 2 * t)
                    // Keep the source opaque beneath the fade-in: fading both
                    // surfaces would expose the desktop and shift the colors.
                    snapshot.alphaValue = 1
                    incoming.alphaValue = opacityProgress
                    if t >= 1 {
                        timer.invalidate()
                        self.transitionTimer = nil
                        self.window.setFrame(target, display: true)
                        let finalContent: NSView
                        if clock {
                            finalContent = self.makeClockHost()
                            self.clockHost = finalContent
                        } else { finalContent = incoming }
                        finalContent.frame = NSRect(origin: .zero, size: target.size)
                        finalContent.alphaValue = 1
                        finalContent.autoresizingMask = [.width, .height]
                        self.window.contentView = finalContent
                        self.window.minSize = clock ? NSSize(width: 80, height: 80) : NSSize(width: 320, height: 380)
                        self.modeTransitioning = false
                        self.updateDataVisibility()
                        self.window.isOpaque = !clock
                        self.hideWindowControls(self.window)
                        if self.pendingModeUpdate {
                            self.pendingModeUpdate = false
                            self.applyMode()
                        } else { self.refreshWindowPalette() }
                    }
                }
            }
            transitionTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        } else {
            // Set the final frame before attaching live SwiftUI content.
            if window.contentView !== incoming {
                // Keep the existing surface visible until its replacement is ready.
                incoming.frame = NSRect(origin: .zero, size: size)
                incoming.autoresizingMask = [.width, .height]
                incoming.alphaValue = 1
                window.setFrame(target, display: false)
                window.contentView = incoming
            } else if window.frame != target {
                window.setFrame(target, display: true)
            }
            window.minSize = clock ? NSSize(width: 80, height: 80) : NSSize(width: 320, height: 380)
        }
        window.deminiaturize(nil)
        if clock { window.orderFrontRegardless() }
        else {
            glint.silence()
            window.appearance = NSAppearance(named: currentPalette.isDark ? .darkAqua : .aqua)
            clearTitlebarMaterial(window); hideWindowControls(window)
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        updateDataVisibility()
    }
    func snapshotView(_ view: NSView) -> NSImageView? {
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(bitmap)
        let snapshot = NSImageView(frame: view.bounds)
        snapshot.image = image
        snapshot.imageScaling = .scaleAxesIndependently
        return snapshot
    }
    func clearTitlebarMaterial(_ window: NSWindow) {
        guard let titlebar = window.standardWindowButton(.closeButton)?.superview?.superview else { return }
        titlebar.wantsLayer = true
        func scrub(_ view: NSView) {
            let name = String(describing: type(of: view))
            if name.contains("VisualEffect") || name.contains("Decoration") || name.contains("Background") || name.contains("Glass") {
                view.isHidden = true
                view.alphaValue = 0
                view.layer?.opacity = 0
            }
            view.subviews.forEach(scrub)
        }
        scrub(titlebar)
    }
    /// Use the in-content return action in place of native traffic-light controls.
    func hideWindowControls(_ window: NSWindow) {
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(kind)?.isHidden = true
            window.standardWindowButton(kind)?.setAccessibilityHidden(true)
        }
    }
}
