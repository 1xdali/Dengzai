import AppKit
import SwiftUI
@MainActor final class CompanionAutoHide: ObservableObject {
    @Published private(set) var retracted = false
    private(set) var hidden = false
    private(set) var isTemporarilyHidden = false
    private weak var window: NSWindow?
    private var acceptedMouseMoves = false
    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var menuObservers: [NSObjectProtocol] = []
    private var trackingMenu = false
    private var transition: Timer?
    private var temporaryHideTimer: Timer?
    private var didHide: (() -> Void)?
    private var visibilityChanged: (() -> Void)?
    static func triggersReveal(_ point: NSPoint, in frame: NSRect) -> Bool { point.x >= frame.minX && point.x < frame.maxX && point.y >= frame.maxY - 5 && point.y <= frame.maxY }
    func start(window: NSWindow, didHide: @escaping () -> Void, visibilityChanged: @escaping () -> Void) { guard self.window !== window else { updatePointer(at: NSEvent.mouseLocation); return }
        stop()
        self.didHide = didHide
        self.visibilityChanged = visibilityChanged
        self.window = window
        acceptedMouseMoves = window.acceptsMouseMovedEvents
        window.acceptsMouseMovedEvents = true
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseUp, .rightMouseUp, .otherMouseUp]
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
            MainActor.assumeIsolated { self?.updatePointer(at: NSEvent.mouseLocation) }
            return event }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] _ in
            MainActor.assumeIsolated { self?.updatePointer(at: NSEvent.mouseLocation) } }
        for name in [NSMenu.didBeginTrackingNotification, NSMenu.didEndTrackingNotification] { menuObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated { guard let self else { return }
                    self.trackingMenu = note.name == NSMenu.didBeginTrackingNotification
                    self.updatePointer(at: NSEvent.mouseLocation) }}) }
        if !window.isVisible && !Self.triggersReveal(NSEvent.mouseLocation, in: window.frame) { hidden = true
            retracted = true
        } else { updatePointer(at: NSEvent.mouseLocation) } }
    func stop() { transition?.invalidate()
        transition = nil
        temporaryHideTimer?.invalidate()
        temporaryHideTimer = nil
        isTemporarilyHidden = false
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil
        globalMonitor = nil
        menuObservers.forEach { NotificationCenter.default.removeObserver($0) }
        menuObservers.removeAll()
        window?.acceptsMouseMovedEvents = acceptedMouseMoves
        window = nil
        didHide = nil
        visibilityChanged = nil
        trackingMenu = false
        hidden = false
        if retracted { retracted = false } }
    func temporarilyHide(
        window targetWindow: NSWindow,
        duration: TimeInterval,
        shouldRestore: @escaping @MainActor () -> Bool,
        visibilityChanged: @escaping @MainActor () -> Void
    ) {
        transition?.invalidate()
        transition = nil
        temporaryHideTimer?.invalidate()
        temporaryHideTimer = nil
        isTemporarilyHidden = true
        setRetracted(true)

        let finishTempHide: @MainActor () -> Void = { [weak self, weak targetWindow] in
            guard let self, self.isTemporarilyHidden, let targetWindow else { return }
            self.hidden = true
            targetWindow.orderOut(nil)
            visibilityChanged()
        }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            finishTempHide()
        } else {
            schedule(after: 0.17, finishTempHide)
        }

        let restoreDelay = max(1, duration)
        let timer = Timer(timeInterval: restoreDelay, repeats: false) { [weak self, weak targetWindow] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.temporaryHideTimer = nil
                self.isTemporarilyHidden = false
                guard shouldRestore(), let targetWindow else { return }
                self.hidden = false
                targetWindow.orderFrontRegardless()
                self.setRetracted(false)
                visibilityChanged()
            }
        }
        temporaryHideTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func updatePointer(at point: NSPoint) { guard let window, !NSApp.isHidden, !isTemporarilyHidden else { return }
        let inside = Self.triggersReveal(point, in: window.frame) || (!hidden && window.frame.insetBy(dx: -3, dy: -3).contains(point))
        let interacting = trackingMenu || NSEvent.pressedMouseButtons != 0
        if inside || (interacting && !retracted && !hidden) { transition?.invalidate()
            transition = nil
            if hidden && !inside { return }
            if hidden { hidden = false
                window.orderFrontRegardless()
                visibilityChanged?() }
            setRetracted(false)
        } else if !hidden && !retracted && transition == nil { schedule(after: 0.22) { [weak self] in self?.beginHiding() } } }
    private func beginHiding() { transition = nil
        guard let window, !NSApp.isHidden, !trackingMenu, NSEvent.pressedMouseButtons == 0, !window.frame.insetBy(dx: -3, dy: -3).contains(NSEvent.mouseLocation) else { return }
        setRetracted(true)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { finishHiding() } else { schedule(after: 0.17) { [weak self] in self?.finishHiding() } } }
    private func finishHiding() { transition = nil
        guard let window else { return }
        if window.frame.insetBy(dx: -3, dy: -3).contains(NSEvent.mouseLocation) { setRetracted(false)
            return }
        hidden = true
        window.orderOut(nil)
        didHide?()
        visibilityChanged?() }
    private func schedule(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) { let timer = Timer(timeInterval: delay, repeats: false) { _ in MainActor.assumeIsolated { action() } }
        transition = timer
        RunLoop.main.add(timer, forMode: .common) }
    private func setRetracted(_ next: Bool) { guard retracted != next else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { retracted = next } else { withAnimation(.easeInOut(duration: 0.16)) { retracted = next } } } }
