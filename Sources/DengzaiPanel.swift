import AppKit

final class DengzaiPanel: NSPanel, ClockClickFiltering {
    var filtersClockClicks = false
    private var clickGate = ClockClickGate()
    private var pointerMonitor: Any?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    var allowsClockClick: Bool {
        guard filtersClockClicks else { return true }
        // Also catch AppKit's native window-drag loop, which may consume events
        // before they reach this window's sendEvent override.
        if let event = NSApp.currentEvent, event.window === self,
           [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(event.type) {
            clickGate.moved(to: convertPoint(toScreen: event.locationInWindow))
        }
        clickGate.moved(to: NSEvent.mouseLocation)
        clickGate.windowMoved(to: frame.origin)
        return !clickGate.dragged
    }
    override func sendEvent(_ event: NSEvent) {
        if filtersClockClicks {
            switch event.type {
            case .leftMouseDown:
                clickGate.begin(at: convertPoint(toScreen: event.locationInWindow), windowOrigin: frame.origin)
                if pointerMonitor == nil {
                    pointerMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] event in
                        if let self, self.filtersClockClicks, event.window === self {
                            self.clickGate.moved(to: self.convertPoint(toScreen: event.locationInWindow))
                        }
                        return event
                    }
                }
            case .leftMouseDragged, .leftMouseUp:
                clickGate.moved(to: convertPoint(toScreen: event.locationInWindow))
            case .keyDown, .rightMouseDown: clickGate.reset()
            default: break
            }
        }
        super.sendEvent(event)
    }
    func recordClockWindowMove() {
        if filtersClockClicks { clickGate.windowMoved(to: frame.origin) }
    }
    deinit { if let pointerMonitor { NSEvent.removeMonitor(pointerMonitor) } }
}
