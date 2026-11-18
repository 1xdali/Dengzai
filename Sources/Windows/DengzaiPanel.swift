import AppKit

final class DengzaiPanel: NSPanel, ClockClickFiltering {
    var filtersClockClicks = false {
        didSet { if !filtersClockClicks { clockPointer.cancel() } }
    }
    let clockPointer = ClockPointerController()
    var allowsClockClick: Bool { !filtersClockClicks || clockPointer.allowsClick }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func performClose(_ sender: Any?) {
        if delegate?.windowShouldClose?(self) == false { return }
        close()
    }
    func recordClockWindowMove() { clockPointer.windowMoved(to: frame.origin) }
}
