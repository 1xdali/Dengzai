import AppKit

/// A drag stays a drag even if the pointer returns to its starting point.
struct ClockClickGate {
    private var start: CGPoint?
    private var origin: CGPoint?
    private(set) var dragged = false
    mutating func begin(at point: CGPoint, windowOrigin: CGPoint) {
        start = point; origin = windowOrigin; dragged = false
    }
    mutating func moved(to point: CGPoint) {
        guard let start else { return }
        if hypot(point.x - start.x, point.y - start.y) >= 4 { dragged = true }
    }
    mutating func windowMoved(to point: CGPoint) {
        guard start != nil, let origin else { return }
        if hypot(point.x - origin.x, point.y - origin.y) >= 1 { dragged = true }
    }
    mutating func reset() { start = nil; origin = nil; dragged = false }
}

@MainActor protocol ClockClickFiltering: AnyObject {
    var allowsClockClick: Bool { get }
}

@MainActor enum ClockClick {
    static func perform(_ action: () -> Void) {
        if let event = NSApp.currentEvent,
           [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(event.type),
           let window = event.window as? ClockClickFiltering, !window.allowsClockClick { return }
        action()
    }
}
