import AppKit
import SwiftUI
import QuartzCore

typealias ClockHostingView<Content: View> = ClockPointerHostingView<Content>

struct ClockSurfaceLayout: Equatable {
    let flight: Bool
    let market: Bool
}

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
        FlightWindowController.shared.setClockVisible(PluginManager.shared.installed.contains("flight") && onboarding == nil && modes.mode == .clock && !NSApp.isHidden && !modeTransitioning)
        // The clock's left screen carries the snake itself, so the floating edge
        // dock would only repeat it. The records panel still opens from there.
        let screenShowsSnake = glint.model.showsFlightDisplay && glint.model.screenContent.panels.contains(.snake)
        hissory.setClockVisible(PluginManager.shared.installed.contains("hissory") && onboarding == nil && modes.mode == .clock && !NSApp.isHidden && !modeTransitioning,screen:window.screen,docked:!screenShowsSnake)
        let visible = onboarding == nil && !NSApp.isHidden && !modeTransitioning && window.occlusionState.contains(.visible)
        let notch = NotchPreferences.shared.enabled
        market?.setVisible(modes.mode == .clock && visible && (!notch || NotchPreferences.shared.displaysMarket), overrideEnabled: notch && NotchPreferences.shared.displaysMarket)
        AppleMusicStore.shared.setVisible(modes.mode == .clock && notch && NotchPreferences.shared.displaysMusic && visible)
        foreignExchange?.setVisible(PluginManager.shared.installed.contains("exchange") && modes.mode == .text && store?.showSettings == false && visible)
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
        window.backgroundColor = clockWindowBacking
        clockHost?.needsDisplay = true
        window.appearance = NSAppearance(named: currentPalette.isDark ? .darkAqua : .aqua)
    }
    /// A nonzero native window backing prevents transparent-window mouse
    /// pass-through before AppKit's hitTest can run. The opaque native cabinet
    /// covers this; only its tiny outer margin carries the 1% neutral backing.
    private var clockWindowBacking: NSColor {
        modes.mode == .clock && !NotchPreferences.shared.enabled
            ? NSColor(calibratedWhite: 0.8, alpha: 0.01) : .clear
    }
    func makeNotebookHost(surface: NotebookSurface) -> NSView {
        let host = NSHostingView(rootView: NotebookView(surface: surface, store: store, modes: modes, clock: glint.model, market: market, foreignExchange: foreignExchange).ignoresSafeArea())
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        host.identifier = NSUserInterfaceItemIdentifier(surface == .settings ? "settings.surface" : "text.surface")
        return host
    }
    func currentNotchGeometry() -> NotchGeometry {
        NotchGeometry.resolve(screen: window?.screen ?? NSScreen.main, showsMusic: NotchPreferences.shared.displaysMusic, showsMarket: NotchPreferences.shared.displaysMarket, showsSeconds: false, expandable: NotchPreferences.shared.allowsExpansion)
            .expanded(NotchPreferences.shared.allowsExpansion && notchExpansion.expanded)
    }
    func makeClockHost(showsBorder: Bool = true) -> NSView {
        renderedNotch = NotchPreferences.shared.enabled
        if renderedNotch {
            renderedClockLayout = nil
            let geometry = currentNotchGeometry()
            renderedNotchGeometry = geometry
            let host = NotchHostingView(rootView: NotchPresentationView(model: glint.model, preferences: .shared, music: .shared, market: market, geometry: geometry, expansion: notchExpansion, write: { [weak self] in
                guard let self else { return }; self.modes.showText(self.store)
            }, settings: { [weak self] in
                guard let self else { return }; self.modes.openSettings(self.store, tab: .companion)
            }).ignoresSafeArea())
            host.sizingOptions = []
            if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
            return host
        }
        let layout = ClockSurfaceLayout(flight: glint.model.showsFlightDisplay, market: market?.enabled == true)
        renderedClockLayout = layout
        return ClockHostingView(rootView: ClockModeView(model: glint.model, showsBorder: showsBorder, market: market,
            flightDisplayOverride: layout.flight, marketDisplayOverride: layout.market, hissory: hissory.tracker, write: { [weak self] in
            guard let self else { return }; self.modes.showText(self.store)
        }, settings: { [weak self] in
            guard let self else { return }; self.modes.openSettings(self.store, tab: .clock)
        }), cabinetColor: { [model = glint.model] in model.theme.instrument.shell[0] })
    }
    func applyMode() {
        if onboarding != nil { window?.orderOut(nil); return }
        guard window != nil else { return }
        if modeTransitioning { pendingModeUpdate = true; return }
        let modeChanged = appliedMode != nil && appliedMode != modes.mode
        if modeChanged || preparedSnapshot != nil { feedbackToast.hide() }
        let notch = modes.mode == .clock && NotchPreferences.shared.enabled
        let wasNotch = renderedNotch
        let desiredLayout = ClockSurfaceLayout(flight: glint.model.showsFlightDisplay, market: market?.enabled == true)
        let layoutChanged = modes.mode == .clock && !notch && renderedClockLayout != desiredLayout
        let animate = !notch && !wasNotch && (modeChanged || layoutChanged || preparedSnapshot != nil) && window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let outgoing = animate ? window.contentView : nil
        let snapshot: NSView?
        if let preparedSnapshot { snapshot = preparedSnapshot }
        else if outgoing === clockHost || outgoing === noteHost { snapshot = outgoing }
        else { snapshot = outgoing.flatMap { snapshotView($0) } }
        preparedSnapshot = nil
        let clock = modes.mode == .clock
        (window as? DengzaiPanel)?.filtersClockClicks = clock && !notch
        window.hasShadow = !clock
        if appliedMode == .clock && !wasNotch { classicClockFrame = window.frame }
        let expectedNotchGeometry = currentNotchGeometry()
        if clock && (wasNotch != notch || (notch && renderedNotchGeometry != expectedNotchGeometry)) { clockHost = makeClockHost() }
        if appliedMode == .text && clock {
            window.makeFirstResponder(nil)
            store.flush()
            noteSize = window.frame.size
        }
        if clock && layoutChanged {
            clockHost = makeClockHost()
        }
        let old = window.frame
        window.minSize = .zero
        let sharedStyle: NSWindow.StyleMask = [.borderless, .closable, .miniaturizable, .resizable, .nonactivatingPanel]
        if window.styleMask != sharedStyle { window.styleMask = sharedStyle }
        // Clock mode moves via DengzaiPanel once a drag is detected; background-move alone
        // fails on some Macs when SwiftUI hosts the entire face.
        window.isMovableByWindowBackground = !clock
        window.isOpaque = false
        window.backgroundColor = clockWindowBacking
        window.appearance = NSAppearance(named: currentPalette.isDark ? .darkAqua : .aqua)
        window.level = notch ? NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1) : clock || store.pinned ? .floating : .normal
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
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
            let resizingClock = layoutChanged && !modeChanged
            modeTransitioning = true
            window.isOpaque = false
            window.backgroundColor = clockWindowBacking
            // Both surfaces keep their own geometry while the window changes size.
            // In particular, the clock ring never sees the outgoing note's bounds.
            let stage = NSView(frame: NSRect(origin: .zero, size: old.size))
            stage.wantsLayer = true
            stage.layer?.masksToBounds = true
            stage.layer?.cornerRadius = clock ? 12 : 10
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
            // Structural clock changes reveal/clip the new cabinet from the
            // bottom-right. Keep the time fully opaque and stationary relative
            // to the controls; never crossfade two copies of its bright digits.
            transitionContent.frame = NSRect(x: old.width - size.width, y: resizingClock ? 0 : old.height - size.height, width: size.width, height: size.height)
            transitionContent.autoresizingMask = resizingClock ? [.minXMargin, .maxYMargin] : [.minXMargin, .minYMargin]
            transitionContent.alphaValue = resizingClock ? 1 : 0
            if !resizingClock { stage.addSubview(snapshot) }
            stage.addSubview(transitionContent)
            // AppKit schedules window and opacity animation together. A 60Hz
            // main-run-loop Timer both capped high-refresh displays and competed
            // with window resize/layout work for each frame.
            NSAnimationContext.runAnimationGroup { context in
                context.duration = resizingClock ? 0.26 : 0.24
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
                context.allowsImplicitAnimation = true
                window.animator().setFrame(target, display: true)
                if !resizingClock {
                    transitionContent.animator().alphaValue = 1
                    snapshot.animator().alphaValue = 0
                }
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.window.setFrame(target, display: true)
                    // Reuse the already laid out surface. Reconstructing a
                    // clock here caused a second layout/mount hitch at settle.
                    let finalContent = incoming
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
