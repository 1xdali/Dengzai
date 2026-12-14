import AppKit
import CoreGraphics

@MainActor final class CompanionFullscreenMonitor {
    struct WindowSample {
        let id: CGWindowID
        let bounds: CGRect
        let layer: Int
        let alpha: CGFloat
        let pid: pid_t
    }

    private struct Detection {
        let fullscreenWindow: WindowSample?
    }

    var isFullscreen: Bool { fullscreenWindow != nil }
    private static var cachedScreenFullscreen: [CGDirectDisplayID: Bool] = [:]
    private static var cachedRefreshTime: [CGDirectDisplayID: TimeInterval] = [:]
    private static var cachedRefreshInFlight: Set<CGDirectDisplayID> = []

    static func isFullscreen(on screen: NSScreen) -> Bool {
        CompanionFullscreenMonitor().detectFullscreen(on: screen)?.fullscreenWindow != nil
    }

    /// Non-blocking fullscreen query for periodic main-thread ticks (never stalls on CGWindowListCopyWindowInfo).
    static func cachedFullscreen(on screen: NSScreen) -> Bool {
        guard let display = screen.companionDisplayID else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        let cached = cachedScreenFullscreen[display] ?? false
        let last = cachedRefreshTime[display] ?? 0
        if !cachedRefreshInFlight.contains(display), now - last >= 3.0 {
            cachedRefreshInFlight.insert(display)
            cachedRefreshTime[display] = now
            let workspace = NSWorkspace.shared
            let frontPID = workspace.frontmostApplication?.processIdentifier
            let myPID = ProcessInfo.processInfo.processIdentifier
            let appPIDs = Set(workspace.runningApplications.compactMap { app -> pid_t? in
                guard app.processIdentifier != myPID, !app.isHidden,
                      app.activationPolicy == .regular || app.processIdentifier == frontPID else { return nil }
                return app.processIdentifier
            })
            let presentation = NSApp.currentSystemPresentationOptions
            let immersivePresentation = presentation.contains(.fullScreen) ||
                (!presentation.intersection([.hideMenuBar, .autoHideMenuBar]).isEmpty &&
                 !presentation.intersection([.hideDock, .autoHideDock]).isEmpty)
            let bounds = CGDisplayBounds(display)
            let visible = screen.visibleFrame
            let desktop = CGRect(x: bounds.minX + visible.minX - screen.frame.minX,
                                 y: bounds.minY + screen.frame.maxY - visible.maxY,
                                 width: visible.width, height: visible.height)
            let safeTop = screen.safeAreaInsets.top
            detectQueue.async {
                let found = detectFullscreenOffMain(
                    bounds: bounds,
                    desktop: desktop,
                    safeTop: safeTop,
                    appPIDs: appPIDs,
                    frontPID: frontPID,
                    immersivePresentation: immersivePresentation,
                    previous: nil
                ) != nil
                DispatchQueue.main.async {
                    cachedScreenFullscreen[display] = found
                    cachedRefreshInFlight.remove(display)
                }
            }
        }
        return cached
    }
    private var fullscreenWindow: WindowSample?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var presentationObserver: NSKeyValueObservation?
    private var clickMonitor: Any?
    private var fallbackTimer: Timer?
    private var settleWork: DispatchWorkItem?
    private var clickDebounceWork: DispatchWorkItem?
    private var evaluationGeneration: UInt64 = 0
    private var targetDisplay: CGDirectDisplayID?
    private var onChange: ((Bool) -> Void)?
    private static let detectQueue = DispatchQueue(label: "dengzai.fullscreen.detect", qos: .utility)

    func start(on screen: NSScreen?, onChange: @escaping (Bool) -> Void) {
        guard let display = screen?.companionDisplayID else { stop(); return }
        self.onChange = onChange
        guard targetDisplay != display else { return }
        let wasRunning = targetDisplay != nil
        targetDisplay = display
        settleWork?.cancel()
        settleWork = nil
        fullscreenWindow = nil
        if let screen { fullscreenWindow = detectFullscreen(on: screen)?.fullscreenWindow }
        guard !wasRunning else { return }

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            let token = workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleEvaluation() }
            }
            observers.append((workspace, token))
        }
        let appNotifications = NotificationCenter.default
        let screenToken = appNotifications.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleEvaluation() }
        }
        observers.append((appNotifications, screenToken))
        presentationObserver = NSApp.observe(\.currentSystemPresentationOptions) { [weak self] _, _ in
            DispatchQueue.main.async { self?.scheduleEvaluation() }
        }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp, .rightMouseUp, .otherMouseUp]) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleClickEvaluation() }
        }
        // A same-Space fullscreen change can come from a shortcut, a script, or the app itself.
        // Run in .default mode (never .common) so it never interrupts live scroll or drag tracking.
        let timer = Timer(timeInterval: 3.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.settleWork == nil else { return }
                self.evaluateAsync(allowRestore: true)
            }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .default)
        fallbackTimer = timer
    }

    func stop() {
        evaluationGeneration &+= 1
        settleWork?.cancel()
        settleWork = nil
        clickDebounceWork?.cancel()
        clickDebounceWork = nil
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        presentationObserver?.invalidate()
        presentationObserver = nil
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        observers.forEach { $0.0.removeObserver($0.1) }
        observers.removeAll()
        targetDisplay = nil
        onChange = nil
        fullscreenWindow = nil
    }

    deinit {
        settleWork?.cancel()
        clickDebounceWork?.cancel()
        fallbackTimer?.invalidate()
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        observers.forEach { $0.0.removeObserver($0.1) }
    }

    private func scheduleClickEvaluation() {
        guard targetDisplay != nil else { return }
        clickDebounceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.clickDebounceWork = nil
                self?.scheduleEvaluation()
            }
        }
        clickDebounceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    private func scheduleEvaluation() {
        guard targetDisplay != nil else { return }
        if settleWork == nil { evaluateAsync(allowRestore: false) }
        settleWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.settleWork = nil
                self?.evaluateAsync(allowRestore: true)
            }
        }
        settleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
    }

    private func evaluateAsync(allowRestore: Bool) {
        guard let display = targetDisplay,
              let screen = NSScreen.screens.first(where: { $0.companionDisplayID == display }) else { return }
        let workspace = NSWorkspace.shared
        let frontPID = workspace.frontmostApplication?.processIdentifier
        let myPID = ProcessInfo.processInfo.processIdentifier
        let appPIDs = Set(workspace.runningApplications.compactMap { app -> pid_t? in
            guard app.processIdentifier != myPID, !app.isHidden,
                  app.activationPolicy == .regular || app.processIdentifier == frontPID else { return nil }
            return app.processIdentifier
        })
        let presentation = NSApp.currentSystemPresentationOptions
        let immersivePresentation = presentation.contains(.fullScreen) ||
            (!presentation.intersection([.hideMenuBar, .autoHideMenuBar]).isEmpty &&
             !presentation.intersection([.hideDock, .autoHideDock]).isEmpty)
        let bounds = CGDisplayBounds(display)
        let visible = screen.visibleFrame
        let desktop = CGRect(x: bounds.minX + visible.minX - screen.frame.minX,
                             y: bounds.minY + screen.frame.maxY - visible.maxY,
                             width: visible.width, height: visible.height)
        let safeTop = screen.safeAreaInsets.top
        let previous = fullscreenWindow
        evaluationGeneration &+= 1
        let gen = evaluationGeneration

        Self.detectQueue.async { [weak self] in
            let candidate = Self.detectFullscreenOffMain(
                bounds: bounds,
                desktop: desktop,
                safeTop: safeTop,
                appPIDs: appPIDs,
                frontPID: frontPID,
                immersivePresentation: immersivePresentation,
                previous: previous
            )
            DispatchQueue.main.async { [weak self] in
                guard let self, self.evaluationGeneration == gen, self.targetDisplay == display else { return }
                let wasFullscreen = self.isFullscreen
                guard candidate != nil || allowRestore else { return }
                self.fullscreenWindow = candidate
                if wasFullscreen != self.isFullscreen { self.onChange?(self.isFullscreen) }
            }
        }
    }

    private nonisolated static func detectFullscreenOffMain(
        bounds: CGRect,
        desktop: CGRect,
        safeTop: CGFloat,
        appPIDs: Set<pid_t>,
        frontPID: pid_t?,
        immersivePresentation: Bool,
        previous: WindowSample?
    ) -> WindowSample? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let windows: [WindowSample] = list.compactMap { info in
            guard let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: boundsDict),
                  let layer = info[kCGWindowLayer as String] as? Int,
                  let alpha = info[kCGWindowAlpha as String] as? CGFloat,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t else { return nil }
            return WindowSample(id: id, bounds: rect, layer: layer, alpha: alpha, pid: pid)
        }
        return Self.fullscreenWindow(
            windows: windows, screen: bounds, desktop: desktop, safeTop: safeTop,
            applicationPIDs: appPIDs, frontPID: frontPID,
            systemFullscreen: immersivePresentation, previous: previous
        )
    }

    private func detectFullscreen(on screen: NSScreen) -> Detection? {
        guard let display = screen.companionDisplayID,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let windows: [WindowSample] = list.compactMap { info in
            guard let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  let layer = info[kCGWindowLayer as String] as? Int,
                  let alpha = info[kCGWindowAlpha as String] as? CGFloat,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t else { return nil }
            return WindowSample(id: id, bounds: rect, layer: layer, alpha: alpha, pid: pid)
        }
        let workspace = NSWorkspace.shared
        let frontPID = workspace.frontmostApplication?.processIdentifier
        let appPIDs = Set(workspace.runningApplications.compactMap { app -> pid_t? in
            guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier, !app.isHidden,
                  app.activationPolicy == .regular || app.processIdentifier == frontPID else { return nil }
            return app.processIdentifier
        })
        let presentation = NSApp.currentSystemPresentationOptions
        let immersivePresentation = presentation.contains(.fullScreen) ||
            (!presentation.intersection([.hideMenuBar, .autoHideMenuBar]).isEmpty &&
             !presentation.intersection([.hideDock, .autoHideDock]).isEmpty)
        let bounds = CGDisplayBounds(display)
        let visible = screen.visibleFrame
        let desktop = CGRect(x: bounds.minX + visible.minX - screen.frame.minX,
                             y: bounds.minY + screen.frame.maxY - visible.maxY,
                             width: visible.width, height: visible.height)
        let candidate = Self.fullscreenWindow(
            windows: windows, screen: bounds, desktop: desktop, safeTop: screen.safeAreaInsets.top,
            applicationPIDs: appPIDs, frontPID: frontPID,
            systemFullscreen: immersivePresentation, previous: fullscreenWindow
        )
        return Detection(fullscreenWindow: candidate)
    }

    nonisolated static func fullscreenWindow(
        windows: [WindowSample], screen: CGRect, desktop: CGRect, safeTop: CGFloat,
        applicationPIDs: Set<pid_t>, frontPID: pid_t?, systemFullscreen: Bool, previous: WindowSample? = nil
    ) -> WindowSample? {
        guard !screen.isEmpty else { return nil }
        let menuLayer = Int(CGWindowLevelForKey(.mainMenuWindow))
        let normalLayer = Int(CGWindowLevelForKey(.normalWindow))
        // A background observer can see no presentation options during native fullscreen.
        // AppKit and Chromium can also leave a toolbar ordered in just above the screen.
        let nativeToolbarOwners = Set(windows.compactMap { window -> pid_t? in
            let aboveScreen = abs(window.bounds.maxY - screen.minY) <= 2
            let transparentAtTop = window.alpha == 0 && abs(window.bounds.minY - screen.minY) <= 2
            guard window.layer == normalLayer, aboveScreen || transparentAtTop,
                  abs(window.bounds.minX - screen.minX) <= 2, abs(window.bounds.maxX - screen.maxX) <= 2,
                  (18...80).contains(window.bounds.height) else { return nil }
            return window.pid
        })
        let visibleWindows = windows.filter { $0.alpha > 0 }
        let frontWindow = systemFullscreen ? visibleWindows.first(where: {
            $0.pid == frontPID && $0.layer >= normalLayer && $0.bounds.width > 100 && $0.bounds.height > 100
        }) : nil
        let nativeFullscreenOnScreen = frontWindow.map { screen.contains(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY)) } ?? false
        var menuBarVisible = false
        for window in visibleWindows {
            guard window.bounds.intersects(screen) else { continue }
            let covered = screen.intersection(window.bounds)
            let topGap = covered.minY - screen.minY
            if window.layer == menuLayer, abs(window.bounds.minY - screen.minY) <= 2,
               (18...64).contains(window.bounds.height), covered.width >= screen.width - 2 {
                menuBarVisible = true
                continue
            }
            guard applicationPIDs.contains(window.pid), window.layer >= normalLayer,
                  covered.width >= screen.width - 2, covered.maxY >= screen.maxY - 2 else { continue }
            let nativePresentation = nativeFullscreenOnScreen && window.pid == frontPID
            if (nativePresentation || nativeToolbarOwners.contains(window.pid)) && topGap <= safeTop + 66 {
                return window
            }
            let keptFullscreen = window.pid != frontPID && previous?.pid == window.pid
                && previous?.id == window.id && previous?.bounds == window.bounds
            let coversScreen = topGap <= 2 || ((!menuBarVisible || keptFullscreen) && safeTop > 0 && topGap <= safeTop + 2)
            let matchesDesktop = abs(covered.minX - desktop.minX) <= 2 && abs(covered.maxX - desktop.maxX) <= 2
                && abs(covered.minY - desktop.minY) <= 2 && abs(covered.maxY - desktop.maxY) <= 2
            if coversScreen && (window.layer > normalLayer || !matchesDesktop || keptFullscreen) { return window }
            // A maximized desktop window in front of a borderless window can cover
            // all of its content except the strip occupied by the desktop menu.
            if topGap <= max(safeTop, 64) + 2 { return nil }
        }
        return nil
    }
}

extension NSScreen {
    var companionDisplayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
