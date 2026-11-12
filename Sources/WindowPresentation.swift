import AppKit
import SwiftUI
import QuartzCore

@MainActor extension AppDelegate {
    func prepareSurfaceTransition() {
        // The clock does not observe the mode/settings route. Keep its existing
        // fixed-size host as the source instead of synchronously redrawing it
        // into a bitmap on the click path.
        if let window, window.contentView === clockHost || window.contentView === noteHost { return }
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
        if !modeTransitioning && modes.mode == .clock {
            settingsHost = nil
            ThumbnailCache.shared.removeAll()
        }
        FlightWindowController.shared.setClockVisible(modes.mode == .clock && !NSApp.isHidden && !modeTransitioning)
        hissory.setClockVisible(modes.mode == .clock && !NSApp.isHidden && !modeTransitioning,screen:window.screen)
        let visible = !NSApp.isHidden && !modeTransitioning && window.occlusionState.contains(.visible)
        let notch = NotchPreferences.shared.enabled
        market?.setVisible(modes.mode == .clock && visible && (!notch || NotchPreferences.shared.displaysMarket), overrideEnabled: notch && NotchPreferences.shared.displaysMarket)
        AppleMusicStore.shared.setVisible(modes.mode == .clock && notch && NotchPreferences.shared.displaysMusic && visible)
        foreignExchange?.setVisible(modes.mode == .text && store?.showSettings == false && visible)
    }
    func windowDidChangeOcclusionState(_ notification: Notification) {
        if !modeTransitioning { updateDataVisibility() }
    }
    func windowDidMove(_ notification: Notification) {
        (window as? DengzaiPanel)?.recordClockWindowMove()
        if !modeTransitioning, appliedMode == .text, modes.mode == .text, !store.showSettings, window.contentView === noteHost {
            noteFrame = window.frame
            window.saveFrame(usingName: "LearningNotes.EditorWindow")
            window.saveFrame(usingName: "LearningNotes.CompactWindow")
        }
        if let window { feedbackToast.reposition(below: window) }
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
    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        // Clock presets control its dimensions; only text mode permits live resizing.
        modes.mode == .clock && sender.inLiveResize ? sender.frame.size : frameSize
    }
    func windowDidResize(_ notification: Notification) {
        if !modeTransitioning && modes.mode == .text && appliedMode == .text { noteSize = window.frame.size; if window.contentView === noteHost && !store.showSettings { noteFrame = window.frame; window.saveFrame(usingName: "LearningNotes.EditorWindow") }; window.saveFrame(usingName: "LearningNotes.CompactWindow") }
        hideWindowControls(window)
        if let window { feedbackToast.reposition(below: window) }
    }
    private var currentPalette: ThemePalette {
        if modes.mode == .clock { return .glint(glint.model.theme) }
        let text = ThemeStore.shared.palette
        return store?.showSettings == true ? modes.settingsTab.palette(text: text, clock: glint.model.theme) : text
    }
    func refreshWindowPalette() {
        guard let window, !modeTransitioning, preparedSnapshot == nil else { return }
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: currentPalette.isDark ? .darkAqua : .aqua)
    }
    func makeNotebookHost(surface: NotebookSurface) -> NSView {
        let host = NSHostingView(rootView: NotebookView(surface: surface, store: store, modes: modes, clock: glint.model, market: market, foreignExchange: foreignExchange).ignoresSafeArea())
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        host.identifier = NSUserInterfaceItemIdentifier(surface == .settings ? "settings.surface" : "text.surface")
        return host
    }
    /// Build TextKit, glyphs and the current paper tile before the first expansion.
    /// The existing editor stays retained, so draft/undo state is not reconstructed.
    func warmNotebookHost() {
        guard let noteHost else { return }
        noteHost.frame = NSRect(origin: .zero, size: noteSize)
        noteHost.layoutSubtreeIfNeeded()
        _ = snapshotView(noteHost) // warm drawing resources; no image is retained or displayed
    }
    func currentNotchGeometry() -> NotchGeometry {
        NotchGeometry.resolve(screen: window?.screen ?? NSScreen.main, showsMusic: NotchPreferences.shared.displaysMusic, showsMarket: NotchPreferences.shared.displaysMarket, showsSeconds: glint.model.numberVisibility == .full, expandable: NotchPreferences.shared.allowsExpansion)
            .expanded(NotchPreferences.shared.allowsExpansion && notchExpansion.expanded)
    }
    func makeClockHost(showsBorder: Bool = true) -> NSView {
        renderedNotch = NotchPreferences.shared.enabled
        if renderedNotch {
            let geometry = currentNotchGeometry()
            renderedNotchGeometry = geometry
            let host = NotchHostingView(rootView: NotchPresentationView(model: glint.model, preferences: .shared, music: .shared, market: market, geometry: geometry, expansion: notchExpansion, write: { [weak self] in
                guard let self else { return }; self.modes.showText(self.store)
            }, settings: { [weak self] in
                guard let self else { return }; self.modes.openSettings(self.store, tab: .clock)
            }).ignoresSafeArea())
            host.sizingOptions = []
            if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
            return host
        }
        return NSHostingView(rootView: ClockModeView(model: glint.model, showsBorder: showsBorder, market: market, write: { [weak self] in
            guard let self else { return }; self.modes.showText(self.store)
        }, settings: { [weak self] in
            guard let self else { return }; self.modes.openSettings(self.store, tab: .clock)
        }))
    }
    func applyMode() {
        guard window != nil else { return }
        if modeTransitioning { pendingModeUpdate = true; return }
        let modeChanged = appliedMode != nil && appliedMode != modes.mode
        if modeChanged || preparedSnapshot != nil { feedbackToast.hide() }
        let notch = modes.mode == .clock && NotchPreferences.shared.enabled
        let wasNotch = renderedNotch
        let animate = !notch && !wasNotch && (modeChanged || preparedSnapshot != nil) && window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let outgoing = animate ? window.contentView : nil
        let snapshot: NSView?
        if let preparedSnapshot { snapshot = preparedSnapshot }
        else if outgoing === clockHost || outgoing === noteHost { snapshot = outgoing }
        else { snapshot = outgoing.flatMap { snapshotView($0) } }
        preparedSnapshot = nil
        let clock = modes.mode == .clock
        (window as? DengzaiPanel)?.filtersClockClicks = clock && !notch
        window.hasShadow = !notch
        if appliedMode == .clock && !wasNotch { classicClockFrame = window.frame }
        let expectedNotchGeometry = currentNotchGeometry()
        if clock && (wasNotch != notch || (notch && renderedNotchGeometry != expectedNotchGeometry)) { clockHost = makeClockHost() }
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
        #if WINDOW_TRANSITION_TEST
        var preparationStart = ProcessInfo.processInfo.systemUptime
        #endif
        window.minSize = .zero
        let sharedStyle: NSWindow.StyleMask = [.borderless, .closable, .miniaturizable, .resizable, .nonactivatingPanel]
        if window.styleMask != sharedStyle { window.styleMask = sharedStyle }
        // Clock mode moves via DengzaiPanel once a drag is detected; background-move alone
        // fails on some Macs when SwiftUI hosts the entire face.
        window.isMovableByWindowBackground = !clock
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: currentPalette.isDark ? .darkAqua : .aqua)
        window.level = notch ? NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1) : clock || store.pinned ? .floating : .normal
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        #if WINDOW_TRANSITION_TEST
        transitionPreparation["window style"] = (ProcessInfo.processInfo.systemUptime - preparationStart) * 1000
        preparationStart = ProcessInfo.processInfo.systemUptime
        #endif
        let size: NSSize
        if clock { clockHost.layoutSubtreeIfNeeded(); size = notch ? currentNotchGeometry().size : clockHost.fittingSize }
        else {
            let preferred = !store.showSettings ? (noteFrame?.size ?? noteSize) : noteSize
            size = NSSize(width: max(280, preferred.width), height: max(380, preferred.height))
        }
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
        var target = NSRect(origin: origin, size: size)
        if notch, let screen {
            target = currentNotchGeometry().frame(on: screen.frame)
        } else if !clock && wasNotch && modeChanged, let saved = noteFrame {
            target = NSRect(origin: saved.origin, size: size)
            let area = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: saved.midX, y: saved.midY)) })?.visibleFrame ?? screen?.visibleFrame
            if let area {
                target.origin.x = min(max(area.minX, target.minX), max(area.minX, area.maxX - size.width))
                target.origin.y = min(max(area.minY, target.minY), max(area.minY, area.maxY - size.height))
            }
        } else if clock && wasNotch, let saved = classicClockFrame {
            target.origin = NSPoint(x: saved.maxX - size.width, y: saved.maxY - size.height)
        }
        if !clock && store.showSettings && settingsHost == nil {
            settingsHost = makeNotebookHost(surface: .settings)
        }
        if !clock && !store.showSettings && noteHost == nil {
            noteHost = makeNotebookHost(surface:.editor)
        }
        let incoming = (clock ? clockHost : store.showSettings ? settingsHost : noteHost)!
        if !clock {
            incoming.wantsLayer = true
            incoming.layer?.cornerRadius = 10
            incoming.layer?.cornerCurve = .continuous
            incoming.layer?.masksToBounds = true
        }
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
            // Keep live content at its final size. Only its origin and opacity
            // change during the native window animation; no bitmap is scaled.
            incoming.frame = NSRect(origin: .zero, size: size)
            incoming.alphaValue = 1
            incoming.layoutSubtreeIfNeeded()
            let transitionContent = incoming
            transitionContent.frame = NSRect(x: old.width - size.width, y: old.height - size.height, width: size.width, height: size.height)
            transitionContent.autoresizingMask = [.minXMargin, .minYMargin]
            transitionContent.alphaValue = 0
            stage.addSubview(snapshot)
            stage.addSubview(transitionContent)
            #if WINDOW_TRANSITION_TEST
            transitionPreparation["live stage"] = (ProcessInfo.processInfo.systemUptime - preparationStart) * 1000
            #endif
            // AppKit schedules window and opacity animation together. A 60Hz
            // main-run-loop Timer both capped high-refresh displays and competed
            // with window resize/layout work for each frame.
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
                context.allowsImplicitAnimation = true
                window.animator().setFrame(target, display: true)
                transitionContent.animator().alphaValue = 1
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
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
                    self.window.minSize = clock ? NSSize(width: 80, height: notch ? 1 : 80) : NSSize(width: 280, height: 380)
                    self.modeTransitioning = false
                    self.updateDataVisibility()
                    self.window.isOpaque = false
                    self.window.invalidateShadow()
                    self.hideWindowControls(self.window)
                    if self.pendingModeUpdate {
                        self.pendingModeUpdate = false
                        self.applyMode()
                    } else { self.refreshWindowPalette() }
                }
            }

        } else {
            // Set the final frame before attaching live SwiftUI content.
            if window.contentView !== incoming {
                // Keep the existing surface visible until its replacement is ready.
                incoming.frame = NSRect(origin: .zero, size: size)
                incoming.autoresizingMask = [.width, .height]
                incoming.alphaValue = 1
                if notch && wasNotch && !modeChanged && window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    window.contentView = incoming
                    NSAnimationContext.runAnimationGroup { context in
                        context.duration = 0.22
                        context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
                        window.animator().setFrame(target, display: true)
                    }
                } else {
                    window.setFrame(target, display: false)
                    window.contentView = incoming
                }
            } else if window.frame != target {
                window.setFrame(target, display: true)
            }
            window.minSize = clock ? NSSize(width: 80, height: notch ? 1 : 80) : NSSize(width: 280, height: 380)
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
