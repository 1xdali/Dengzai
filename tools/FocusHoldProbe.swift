import AppKit
import SwiftUI

@main struct FocusHoldProbe {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let panel = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 230, height: 80), styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        var ended = 0
        panel.contentView = NSHostingView(rootView: HoldToEndFocus(accent: .mint, finish: { ended += 1 }).padding(10).frame(width: 230, height: 80))
        panel.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: NSPoint(x:115,y:40), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        func hold(_ seconds: Double) {
            NSApp.postEvent(event(.leftMouseDown), atStart: false)
            let up = event(.leftMouseUp)
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { NSApp.postEvent(up, atStart: false) }
            let until = Date().addingTimeInterval(seconds + 0.2)
            while let e = NSApp.nextEvent(matching: .any, until: until, inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
        }
        hold(0.1); precondition(ended == 0, "Click cannot end focus")
        hold(1.0); precondition(ended == 0, "Releasing before two seconds must cancel")
        hold(2.2); precondition(ended == 1, "Holding for two seconds ends focus once")
        panel.orderOut(nil)
        print("PASS: native tap and one-second hold do not end focus; two-second hold ends once")
    }
}
