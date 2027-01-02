import AppKit
import SwiftUI
import QuartzCore

typealias ClockHostingView<Content: View> = ClockPointerHostingView<Content>

struct ClockSurfaceLayout: Equatable {
    let flight: Bool
    let market: Bool
}

@MainActor extension AppDelegate {
    func updateDataVisibility() {
        if !modeTransitioning && modes.mode == .clock { ThumbnailCache.shared.removeAll() }
        let notch = NotchPreferences.shared.enabled
        let companionSuppressed = notch && (companionFullscreen.isFullscreen || companionAutoHide.hidden)
        let visible = onboarding == nil && !NSApp.isHidden && !modeTransitioning && !companionSuppressed
            && window?.isVisible == true && window.occlusionState.contains(.visible)
        market?.setVisible(modes.mode == .clock && visible && (!notch || NotchPreferences.shared.displaysMarket), overrideEnabled: notch && NotchPreferences.shared.displaysMarket)
        AppleMusicStore.shared.setVisible(modes.mode == .clock && notch && NotchPreferences.shared.displaysMusic && visible)
    }

    func windowDidChangeOcclusionState(_ notification: Notification) { if !modeTransitioning { updateDataVisibility() } }
    func windowDidMove(_ notification: Notification) {
        (window as? DengzaiPanel)?.recordClockWindowMove()
        recordNotebookFrame()
        if let window, !modeTransitioning { feedbackToast.reposition(below: window) }
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender === window else { return true }
        returnToClock()
        return false
    }
    func windowWillClose(_ notification: Notification) { flushNotebookFrame(); store.flush(); glint.silence() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func windowDidBecomeKey(_ notification: Notification) {
        store.refreshDefaultDate()
        clearTitlebarMaterial(window)
        hideWindowControls(window)
    }
    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        guard sender === window, sender.inLiveResize else { return frameSize }
        guard !modeTransitioning, modes.mode == .text, sender.contentView === noteHost else { return sender.frame.size }
        let minimum = noteChrome.insets.minimumSize
        return NSSize(width: max(minimum.width, frameSize.width), height: max(minimum.height, frameSize.height))
    }
    func windowDidResize(_ notification: Notification) {
        recordNotebookFrame()
        if !changingNoteChrome, NSEvent.pressedMouseButtons == 0 { hideWindowControls(window) }
        if let window, !modeTransitioning { feedbackToast.reposition(below: window) }
    }

    private func recordNotebookFrame() {
        guard !modeTransitioning, !changingNoteChrome, noteChromeAnimation == nil, appliedMode == .text, modes.mode == .text, window.contentView === noteHost else { return }
        let fullFrame = noteChrome.insets.fullFrame(from: window.frame)
        noteFrame = fullFrame
        noteSize = fullFrame.size
        noteFrameSaveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let frame = self.noteFrame else { return }
            UserDefaults.standard.set(NSStringFromRect(frame), forKey: CreationZenPreferences.windowFrameKey)
            self.noteFrameSaveWorkItem = nil
        }
        noteFrameSaveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    func flushNotebookFrame() {
        guard let work = noteFrameSaveWorkItem else { return }
        work.cancel()
        noteFrameSaveWorkItem = nil
        if let frame = noteFrame {
            UserDefaults.standard.set(NSStringFromRect(frame), forKey: CreationZenPreferences.windowFrameKey)
        }
    }

    func setCreationChrome(_ visible: CreationChrome) {
        guard !modeTransitioning, modes.mode == .text, appliedMode == .text, window.contentView === noteHost, noteChrome.visible != visible else { return }
        let start = noteChrome.insets
        let target = visible.insets
        let fullFrame = start.fullFrame(from: window.frame)
        noteChromeAnimation?.stop()
        noteChromeAnimation = nil
        noteChrome.visible = visible
        if start == target || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || !window.isVisible {
            applyCreationChrome(target, fullFrame: fullFrame)
            return
        }
        let animation = CreationChromeAnimation(duration: start.animationDuration(to: target)) { [weak self] progress, finished in
            guard let self else { return }
            self.applyCreationChrome(finished ? target : start.interpolated(to: target, progress: progress), fullFrame: fullFrame, settled: finished)
            if finished { self.noteChromeAnimation = nil }
        }
        noteChromeAnimation = animation
        animation.start(in: window)
    }

    private func applyCreationChrome(_ insets: CreationChromeInsets, fullFrame: NSRect, settled: Bool = true) {
        changingNoteChrome = true
        defer { changingNoteChrome = false }
        if noteChrome.insets != insets { noteChrome.insets = insets }
        let minimum = insets.minimumSize
        let frame = insets.frame(from: fullFrame)
        if minimum.height < window.minSize.height { window.minSize = minimum }
        if frame != window.frame { window.setFrame(frame, display: false) }
        if minimum != window.minSize { window.minSize = minimum }
        if settled {
            hideWindowControls(window)
            window.invalidateShadow()
        }
    }

    private var currentPalette: ThemePalette {
        if modes.mode == .clock { return .glint(glint.model.theme) }
        return ThemeStore.shared.palette
    }

    func refreshWindowPalette() {
        guard let window, !modeTransitioning else { return }
        let backing = clockWindowBacking
        if window.backgroundColor != backing { window.backgroundColor = backing }
        clockHost?.needsDisplay = true
        let appearance: NSAppearance.Name = currentPalette.isDark ? .darkAqua : .aqua
        if window.appearance?.name != appearance { window.appearance = NSAppearance(named: appearance) }
    }

    private var clockWindowBacking: NSColor { .clear }

    func makeNotebookHost() -> NSView {
        let host = NSHostingView(rootView: NotebookView(
            store: store,
            modes: modes,
            chrome: noteChrome,
            updateChrome: { [weak self] in self?.setCreationChrome($0) },
            openNotionForm: { [weak self] in self?.showNotionForm() },
            openCardToaster: { [weak self] in self?.toggleCardToaster() }
        ).ignoresSafeArea())
        host.sizingOptions = []
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        host.identifier = NSUserInterfaceItemIdentifier("text.surface")
        return host
    }

    private var companionScreen: NSScreen? {
        if let display = companionDisplayID,
           let screen = NSScreen.screens.first(where: { $0.companionDisplayID == display }) { return screen }
        if let window {
            let center = NSPoint(x: window.frame.midX, y: window.frame.midY)
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) { return screen }
            if let screen = window.screen { return screen }
        }
        return NSScreen.main
    }

    func currentNotchGeometry() -> NotchGeometry {
        let layout = NotchPreferences.shared.layout
        let style = NotchPreferences.shared.appearanceStyle
        let measured = measuredCompanionBar.flatMap { $0.layout == layout && $0.style == style ? $0 : nil }
        let base = NotchGeometry.resolve(
            screen: companionScreen,
            layout: layout,
            use24Hour: glint.model.use24Hour,
            compactWidth: notchExpansion.mode == .collapsed ? NotchPreferences.shared.compactWidth.fraction : 0,
            style: style,
            contentWidths: notchExpansion.mode == .collapsed ? measured?.widths ?? [:] : [:]
        )
        switch notchExpansion.mode {
        case .collapsed: return base
        case .tray: return base.expanded(layout.expandable, layout: layout, panelHeight: 32, style: style)
        case .audio:
            let trayHeight: CGFloat = layout.expandable ? 32 : 0
            return base.expanded(true, layout: layout, panelHeight: trayHeight + notchExpansion.audioDrawerHeight, style: style)
        case .countdown:
            let trayHeight: CGFloat = layout.expandable ? 32 : 0
            return base.expanded(true, layout: layout, panelHeight: trayHeight + notchExpansion.countdownDrawerHeight, style: style)
        }
    }

    func resizeCompactBar() {
        guard let window, let screen = companionScreen, modes.mode == .clock, appliedMode == .clock, renderedNotch, NotchPreferences.shared.enabled,
              !modeTransitioning, onboarding == nil, notchExpansion.mode == .collapsed, renderedNotchGeometry?.expansionHeight == 0,
              let host = clockHost as? NotchHostingView<NotchPresentationView>, window.contentView === host else { return }
        let geometry = currentNotchGeometry()
        guard geometry != renderedNotchGeometry else { return }
        var content = host.rootView
        content.geometry = geometry
        host.rootView = content
        renderedNotchGeometry = geometry
        window.setFrame(geometry.frame(on: screen.frame), display: false)
    }

    private var desktopClockLayout: ClockSurfaceLayout {
        let showsTopTicker = glint.model.topTickerMode == .aiUsage || market?.enabled == true
        return ClockSurfaceLayout(flight: glint.model.showsFlightDisplay, market: showsTopTicker)
    }

    func makeClockHost(showsBorder: Bool = true) -> NSView {
        renderedNotch = NotchPreferences.shared.enabled
        if renderedNotch {
            renderedClockLayout = nil
            let geometry = currentNotchGeometry()
            renderedNotchGeometry = geometry
            let host = NotchHostingView(rootView: NotchPresentationView(
                model: glint.model,
                preferences: .shared,
                music: .shared,
                market: market,
                geometry: geometry,
                expansion: notchExpansion,
                autoHide: companionAutoHide,
                write: { [weak self] in self?.modes.showText() },
                settings: { [weak self] in self?.modes.openPreferences(.companion) },
                onBarMeasure: { [weak self] measurement in
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.measuredCompanionBar != measurement,
                              NotchPreferences.shared.layout == measurement.layout,
                              NotchPreferences.shared.appearanceStyle == measurement.style else { return }
                        self.measuredCompanionBar = measurement
                        self.resizeCompactBar()
                    }
                }
            ))
            host.sizingOptions = []
            if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
            return host
        }
        let layout = desktopClockLayout
        renderedClockLayout = layout
        return ClockHostingView(
            rootView: ClockModeView(
                model: glint.model,
                showsBorder: showsBorder,
                market: market,
                flightDisplayOverride: layout.flight,
                marketDisplayOverride: layout.market,
                write: { [weak self] in self?.modes.showText() },
                settings: { [weak self] in self?.modes.openPreferences(.clock) }
            ),
            leverModel: glint.model.showsThemeLever ? glint.model : nil,
            cabinetColor: { [model = glint.model] in model.theme.instrument.shell[0] }
        )
    }

    func temporarilyHideCompanion() {
        guard let window, modes.mode == .clock, NotchPreferences.shared.enabled,
              !companionFullscreen.isFullscreen, !NSApp.isHidden else { return }
        notchExpansion.collapse()
        let seconds = TimeInterval(NotchPreferences.shared.temporaryHideDuration)
        companionAutoHide.temporarilyHide(
            window: window,
            duration: seconds,
            shouldRestore: { [weak self] in
                guard let self else { return false }
                return self.modes.mode == .clock && NotchPreferences.shared.enabled
                    && !self.companionFullscreen.isFullscreen && !NSApp.isHidden
            },
            visibilityChanged: { [weak self] in
                self?.updateDataVisibility()
            }
        )
    }

    private func hideCompanionForFullscreen() {
        if notchExpansion.expanded { notchExpansion.collapse() }
        companionAutoHide.stop()
        feedbackToast.hide()
        window.orderOut(nil)
        updateDataVisibility()
    }

    func applyMode() {
        modeUpdateGeneration &+= 1
        modeUpdateScheduled = false
        if onboarding != nil {
            companionAutoHide.stop()
            companionFullscreen.stop()
            window?.orderOut(nil)
            updateDataVisibility()
            return
        }
        guard window != nil else { return }
        if modeTransitioning { pendingModeUpdate = true; return }
        if let noteChromeAnimation {
            let fullFrame = noteChrome.insets.fullFrame(from: window.frame)
            noteChromeAnimation.stop()
            self.noteChromeAnimation = nil
            applyCreationChrome(noteChrome.visible.insets, fullFrame: fullFrame)
        }
        let modeChanged = appliedMode != nil && appliedMode != modes.mode
        if modeChanged { feedbackToast.hide() }
        let notch = modes.mode == .clock && NotchPreferences.shared.enabled
        let autoHide = notch && NotchPreferences.shared.autoHide
        let notchScreen = notch ? companionScreen : nil
        companionDisplayID = notchScreen?.companionDisplayID
        if !notch || (!autoHide && !companionAutoHide.isTemporarilyHidden) { companionAutoHide.stop() }
        if notch && NotchPreferences.shared.hideInFullscreen && !NSApp.isHidden {
            companionFullscreen.start(on: notchScreen) { [weak self] fullscreen in
                guard let self, self.modes.mode == .clock, NotchPreferences.shared.enabled,
                      NotchPreferences.shared.hideInFullscreen, !NSApp.isHidden else { return }
                if fullscreen { self.hideCompanionForFullscreen() }
                else { self.scheduleModeUpdate(clockOnly: true) }
            }
            if companionFullscreen.isFullscreen { hideCompanionForFullscreen() }
        } else {
            companionFullscreen.stop()
        }
        let wasNotch = renderedNotch
        let layoutChanged = modes.mode == .clock && !notch && renderedClockLayout != desktopClockLayout
        let animate = !notch && !wasNotch && (modeChanged || layoutChanged) && window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let outgoing = animate ? window.contentView : nil
        let clock = modes.mode == .clock
        (window as? DengzaiPanel)?.filtersClockClicks = clock && !notch
        window.hasShadow = !clock
        if appliedMode == .clock && !wasNotch { classicClockFrame = window.frame }
        let expectedNotchGeometry = currentNotchGeometry()
        var rebuiltClockHost = false
        if clock && wasNotch != notch {
            clockHost = makeClockHost()
            rebuiltClockHost = true
        } else if clock && notch && renderedNotchGeometry != expectedNotchGeometry {
            if let host = clockHost as? NotchHostingView<NotchPresentationView> {
                var content = host.rootView
                content.geometry = expectedNotchGeometry
                host.rootView = content
                renderedNotchGeometry = expectedNotchGeometry
            } else {
                clockHost = makeClockHost()
                rebuiltClockHost = true
            }
        }
        if appliedMode == .text && clock {
            window.makeFirstResponder(nil)
            store.flush()
            let fullFrame = noteChrome.insets.fullFrame(from: window.frame)
            noteFrame = fullFrame
            noteSize = fullFrame.size
        }
        if clock && layoutChanged && !rebuiltClockHost { clockHost = makeClockHost() }
        let old = window.frame
        window.minSize = .zero
        let sharedStyle: NSWindow.StyleMask = [.borderless, .closable, .miniaturizable, .resizable, .nonactivatingPanel]
        if window.styleMask != sharedStyle { window.styleMask = sharedStyle }
        window.isMovableByWindowBackground = !clock
        window.isOpaque = false
        window.backgroundColor = clockWindowBacking
        window.appearance = NSAppearance(named: currentPalette.isDark ? .darkAqua : .aqua)
        window.level = notch ? NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1) : clock || store.pinned ? .floating : .normal
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none

        let size: NSSize
        if clock {
            clockHost.layoutSubtreeIfNeeded()
            if let desktopHost = clockHost as? ClockHostingView<ClockModeView> {
                desktopHost.updateThemeLever(model: glint.model.showsThemeLever ? glint.model : nil)
            }
            size = notch ? expectedNotchGeometry.size : clockHost.fittingSize
        } else {
            let preferred = noteFrame?.size ?? noteSize
            size = NSSize(width: max(CreationChrome.minimumWidth, preferred.width), height: max(CreationChrome.minimumFullHeight, preferred.height))
        }

        let screen = notch ? notchScreen : window.screen ?? NSScreen.main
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
            target = expectedNotchGeometry.frame(on: screen.frame)
        } else if !clock && appliedMode == .text && !modeChanged && window.contentView === noteHost {
            target = noteChrome.insets.fullFrame(from: old)
        } else if !clock && (!modeChanged || wasNotch), let saved = noteFrame {
            target = NSRect(origin: saved.origin, size: size)
            let area = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: saved.midX, y: saved.midY)) })?.visibleFrame ?? screen?.visibleFrame
            if let area {
                target.origin.x = min(max(area.minX, target.minX), max(area.minX, area.maxX - size.width))
                target.origin.y = min(max(area.minY, target.minY), max(area.minY, area.maxY - size.height))
            }
        } else if clock && wasNotch, let saved = classicClockFrame {
            target.origin = NSPoint(x: saved.maxX - size.width, y: saved.maxY - size.height)
        }

        if !clock {
            let zen = UserDefaults.standard.bool(forKey: CreationZenPreferences.storageKey)
            if modeChanged || window.contentView !== noteHost || !zen { noteChrome.snap(to: zen ? [] : .all) }
            noteFrame = target
            target = noteChrome.visible.frame(from: target)
        }

        let presentationSize = target.size
        if !clock && noteHost == nil { noteHost = makeNotebookHost() }
        let incoming = (clock ? clockHost : noteHost)!
        if !clock {
            incoming.wantsLayer = true
            incoming.layer?.cornerRadius = 10
            incoming.layer?.cornerCurve = .continuous
            incoming.layer?.masksToBounds = true
        }

        if let outgoing {
            let resizingClock = layoutChanged && !modeChanged
            modeTransitioning = true
            window.isOpaque = false
            window.backgroundColor = clockWindowBacking
            let stage = NSView(frame: NSRect(origin: .zero, size: old.size))
            stage.wantsLayer = true
            stage.layer?.masksToBounds = true
            stage.layer?.cornerRadius = clock ? 12 : 10
            stage.layer?.cornerCurve = .continuous
            stage.autoresizingMask = [.width, .height]
            window.setFrame(old, display: false)
            window.contentView = stage
            outgoing.frame = NSRect(origin: .zero, size: old.size)
            outgoing.autoresizingMask = [.minXMargin, .minYMargin]
            incoming.frame = NSRect(origin: .zero, size: presentationSize)
            incoming.alphaValue = 1
            incoming.layoutSubtreeIfNeeded()
            let transitionContent = incoming
            transitionContent.frame = NSRect(x: old.width - presentationSize.width, y: resizingClock ? 0 : old.height - presentationSize.height, width: presentationSize.width, height: presentationSize.height)
            transitionContent.autoresizingMask = resizingClock ? [.minXMargin, .maxYMargin] : [.minXMargin, .minYMargin]
            transitionContent.alphaValue = resizingClock ? 1 : 0
            if !resizingClock { stage.addSubview(outgoing) }
            stage.addSubview(transitionContent)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = resizingClock ? 0.26 : 0.24
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
                context.allowsImplicitAnimation = true
                window.animator().setFrame(target, display: true)
                if !resizingClock {
                    transitionContent.animator().alphaValue = 1
                    outgoing.animator().alphaValue = 0
                }
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if self.onboarding != nil {
                        self.modeTransitioning = false
                        self.pendingModeUpdate = false
                        self.window.orderOut(nil)
                        return
                    }
                    self.window.setFrame(target, display: true)
                    let finalContent = incoming
                    finalContent.frame = NSRect(origin: .zero, size: target.size)
                    finalContent.alphaValue = 1
                    finalContent.autoresizingMask = [.width, .height]
                    self.window.contentView = finalContent
                    if clock && self.modes.mode == .clock { self.noteHost = nil }
                    self.feedbackToast.reposition(below: self.window)
                    self.window.minSize = clock ? NSSize(width: 80, height: notch ? 1 : 80) : self.noteChrome.insets.minimumSize
                    self.modeTransitioning = false
                    self.updateDataVisibility()
                    self.window.isOpaque = false
                    self.window.invalidateShadow()
                    self.hideWindowControls(self.window)
                    if self.pendingModeUpdate {
                        self.pendingModeUpdate = false
                        self.applyMode()
                    } else {
                        self.refreshWindowPalette()
                    }
                }
            }
        } else {
            if window.contentView !== incoming {
                incoming.frame = NSRect(origin: .zero, size: presentationSize)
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
            window.minSize = clock ? NSSize(width: 80, height: notch ? 1 : 80) : noteChrome.insets.minimumSize
            if clock { noteHost = nil }
        }

        if !modeTransitioning { feedbackToast.reposition(below: window) }
        if !companionFullscreen.isFullscreen {
            if window.isMiniaturized { window.deminiaturize(nil) }
            if clock {
                if autoHide && !NSApp.isHidden {
                    companionAutoHide.start(window: window, didHide: { [weak self] in
                        if self?.notchExpansion.expanded == true { self?.notchExpansion.collapse() }
                        self?.feedbackToast.hide()
                    }, visibilityChanged: { [weak self] in self?.updateDataVisibility() })
                }
                if !companionAutoHide.hidden && !NSApp.isHidden { window.orderFrontRegardless() }
            } else {
                glint.silence()
                window.appearance = NSAppearance(named: currentPalette.isDark ? .darkAqua : .aqua)
                clearTitlebarMaterial(window)
                hideWindowControls(window)
                window.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
        }
        updateDataVisibility()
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

    func hideWindowControls(_ window: NSWindow) {
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(kind)?.isHidden = true
            window.standardWindowButton(kind)?.setAccessibilityHidden(true)
        }
    }
}
