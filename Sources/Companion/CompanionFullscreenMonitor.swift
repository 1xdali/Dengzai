import AppKit
import CoreGraphics

@MainActor final class CompanionFullscreenMonitor: ObservableObject {
    @Published private(set) var isFullscreen = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var settleWork: DispatchWorkItem?
    private var targetScreen: (() -> NSScreen?)?
    private var onChange: ((Bool) -> Void)?
    private var running = false

    func start(screen: @escaping () -> NSScreen?, onChange: @escaping (Bool) -> Void) {
        self.targetScreen = screen
        self.onChange = onChange
        guard !running else {
            evaluate()
            return
        }
        running = true
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            let token = ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleEvaluate(after: name == NSWorkspace.activeSpaceDidChangeNotification ? 0.32 : 0.08) }
            }
            observers.append((ws, token))
        }
        let nc = NotificationCenter.default
        let screenToken = nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleEvaluate(after: 0.1) }
        }
        observers.append((nc, screenToken))
        evaluate()
    }

    func stop() {
        settleWork?.cancel()
        settleWork = nil
        observers.forEach { $0.0.removeObserver($0.1) }
        observers.removeAll()
        targetScreen = nil
        onChange = nil
        running = false
        if isFullscreen { isFullscreen = false }
    }

    deinit {
        settleWork?.cancel()
        observers.forEach { $0.0.removeObserver($0.1) }
    }

    private func scheduleEvaluate(after delay: TimeInterval) {
        evaluate()
        settleWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.evaluate() }
        }
        settleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func evaluate() {
        guard running else { return }
        let next = detectFullscreen(on: targetScreen?() ?? NSScreen.main)
        guard next != isFullscreen else { return }
        isFullscreen = next
        onChange?(next)
    }

    private func detectFullscreen(on screen: NSScreen?) -> Bool {
        guard let screen,
              let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier != Bundle.main.bundleIdentifier,
              front.bundleIdentifier != "com.apple.finder" else {
            return false
        }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let screenCG = Self.cgRect(for: screen.frame, primaryHeight: primaryHeight)
        let safeTop = screen.safeAreaInsets.top
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        let targetPID = front.processIdentifier
        var hasMenuBarOnScreen = false
        var frontWindowRects: [CGRect] = []

        for info in list {
            guard let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { continue }
            let layer = info[kCGWindowLayer as String] as? Int ?? 0
            if layer == 24 && rect.intersects(screenCG) && rect.height >= 18 && rect.height <= 64 {
                hasMenuBarOnScreen = true
            }
            if layer == 0,
               let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
               ownerPID == targetPID,
               rect.width > 100, rect.height > 100 {
                frontWindowRects.append(rect)
            }
        }

        return frontWindowRects.contains { rect in
            Self.isWindowFullscreen(
                windowRect: rect,
                screenRect: screenCG,
                safeTop: safeTop,
                menuBarVisible: hasMenuBarOnScreen
            )
        }
    }

    nonisolated static func cgRect(for appKitFrame: NSRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(
            x: appKitFrame.minX,
            y: primaryHeight - appKitFrame.maxY,
            width: appKitFrame.width,
            height: appKitFrame.height
        )
    }

    nonisolated static func isWindowFullscreen(
        windowRect: CGRect,
        screenRect: CGRect,
        safeTop: CGFloat,
        menuBarVisible: Bool
    ) -> Bool {
        let intersection = windowRect.intersection(screenRect)
        guard !intersection.isNull, intersection.width >= screenRect.width - 2 else { return false }
        let coversEntireScreen = intersection.height >= screenRect.height - 2
        if coversEntireScreen { return true }
        let coversBelowNotch = !menuBarVisible && safeTop > 0 && intersection.height >= screenRect.height - safeTop - 2
        return coversBelowNotch
    }
}
