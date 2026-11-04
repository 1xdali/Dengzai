import AppKit

final class DengzaiPanel: NSPanel, ClockClickFiltering {
    var filtersClockClicks = false
    private var clickGate = ClockClickGate()
    private var pointerMonitor: Any?
    private var dragMouseStart: NSPoint?
    private var dragOriginStart: NSPoint?
    override func performClose(_ sender: Any?) {
        // A borderless panel has no close button for AppKit's default action.
        // Preserve the delegate's close-to-clock behavior for Cmd-W/native close.
        if delegate?.windowShouldClose?(self) == false { return }
        close()
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    var allowsClockClick: Bool {
        guard filtersClockClicks else { return true }
        // Prefer the current left-mouse event. Falling back to the live pointer is
        // only for AppKit's native drag loop, which may not expose that event here.
        if let event = NSApp.currentEvent, event.window === self,
           [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(event.type) {
            clickGate.moved(to: convertPoint(toScreen: event.locationInWindow))
        } else {
            clickGate.moved(to: NSEvent.mouseLocation)
        }
        clickGate.windowMoved(to: frame.origin)
        return !clickGate.dragged
    }
    override func sendEvent(_ event: NSEvent) {
        if filtersClockClicks {
            switch event.type {
            case .leftMouseDown:
                let screenPoint = convertPoint(toScreen: event.locationInWindow)
                clickGate.begin(at: screenPoint, windowOrigin: frame.origin)
                dragMouseStart = screenPoint
                dragOriginStart = frame.origin
                if pointerMonitor == nil {
                    // Gate-only: moving the window here would double-apply with sendEvent.
                    pointerMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] event in
                        if let self, self.filtersClockClicks, event.window === self {
                            self.clickGate.moved(to: self.convertPoint(toScreen: event.locationInWindow))
                        }
                        return event
                    }
                }
            case .leftMouseDragged:
                trackClockPointer(event, moveWindow: true)
            case .leftMouseUp:
                trackClockPointer(event, moveWindow: false)
                endClockPointerTracking()
            case .keyDown, .rightMouseDown:
                endClockPointerTracking()
                clickGate.reset()
            default: break
            }
        }
        super.sendEvent(event)
    }
    private func trackClockPointer(_ event: NSEvent, moveWindow: Bool) {
        let screenPoint = convertPoint(toScreen: event.locationInWindow)
        clickGate.moved(to: screenPoint)
        guard moveWindow else { return }
        moveClockWindowIfNeeded(to: screenPoint)
    }
    /// SwiftUI hosting views often swallow background hits, so `isMovableByWindowBackground`
    /// alone is unreliable across Macs. Once the click gate marks a drag, move the panel ourselves.
    private func moveClockWindowIfNeeded(to screenPoint: NSPoint) {
        guard clickGate.dragged,
              let dragMouseStart,
              let dragOriginStart else { return }
        let origin = NSPoint(
            x: dragOriginStart.x + (screenPoint.x - dragMouseStart.x),
            y: dragOriginStart.y + (screenPoint.y - dragMouseStart.y)
        )
        if origin != frame.origin {
            setFrameOrigin(origin)
            clickGate.windowMoved(to: origin)
        }
    }
    private func endClockPointerTracking() {
        dragMouseStart = nil
        dragOriginStart = nil
    }
    func recordClockWindowMove() {
        if filtersClockClicks { clickGate.windowMoved(to: frame.origin) }
    }
    deinit { if let pointerMonitor { NSEvent.removeMonitor(pointerMonitor) } }
}
