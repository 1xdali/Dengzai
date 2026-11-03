import AppKit
import SwiftUI

@MainActor final class ClickTarget: NSObject {
    var calls = 0
    @objc func clicked() { ClockClick.perform { calls += 1 } }
}

@main struct ClockClickProbe {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let mouse = NSEvent.mouseLocation
        let panel = DengzaiPanel(contentRect: NSRect(x: mouse.x - 130, y: mouse.y - 100, width: 260, height: 200),
                                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.filtersClockClicks = true
        panel.isMovableByWindowBackground = false
        panel.isReleasedWhenClosed = false
        let target = ClickTarget()
        let host = NSHostingView(rootView:
            Button { target.clicked() } label: {
                Text("clock action").frame(width: 100, height: 40).contentShape(Rectangle())
            }.buttonStyle(.plain).frame(width: 260, height: 200)
        )
        panel.contentView = host
        panel.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        host.layoutSubtreeIfNeeded()
        func event(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                               windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        func gesture(_ positions: [NSPoint]) {
            var events = [event(.leftMouseDown, positions[0])]
            events += positions.dropFirst().map { event(.leftMouseDragged, $0) }
            events.append(event(.leftMouseUp, positions.last!))
            for e in events { NSApp.postEvent(e, atStart: false) }
            let deadline = Date().addingTimeInterval(0.2)
            while let e = NSApp.nextEvent(matching: .any, until: deadline, inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
        }
        let start = NSPoint(x: 130, y: 100), moved = NSPoint(x: 150, y: 100)
        let originBeforeDrag = panel.frame.origin
        gesture([start]); precondition(target.calls == 1, "Plain click must trigger")
        gesture([start, moved]); precondition(target.calls == 1, "Dragging within a button must not trigger")
        precondition(abs(panel.frame.origin.x - (originBeforeDrag.x + 20)) < 0.5
                     && abs(panel.frame.origin.y - originBeforeDrag.y) < 0.5,
                     "Clock drag must move the window")
        gesture([start, moved, start]); precondition(target.calls == 1, "Returning to start is still a drag")
        gesture([start]); precondition(target.calls == 2, "The next normal click must work")
        panel.filtersClockClicks = false
        gesture([start]); precondition(target.calls == 3, "Text/settings mode keeps native button behavior")
        panel.orderOut(nil)
        print("PASS: native button clicks work; drags move the window and do not activate; next click works; text/settings unaffected")
    }
}
