import AppKit
import SwiftUI

@main struct WindowVisibilityCheck {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let state = WindowVisibilityState()
        let host = NSHostingView(rootView: Color.clear.frame(width: 40, height: 40).background(WindowVisibilityReader(state: state)))
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 40, height: 40), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        func wait() {
            let end = Date().addingTimeInterval(0.2)
            while Date() < end {
                if let event = NSApp.nextEvent(matching:.any,until:Date().addingTimeInterval(0.01),inMode:.default,dequeue:true) { NSApp.sendEvent(event) }
                NSApp.updateWindows()
            }
        }
        window.orderFrontRegardless(); wait(); precondition(state.visible)
        window.alphaValue = 0; wait(); precondition(!state.visible)
        window.alphaValue = 1; wait(); precondition(state.visible)
        window.orderOut(nil); wait(); precondition(!state.visible)
        window.orderFrontRegardless(); wait(); precondition(state.visible)
        window.contentView = nil; wait(); precondition(!state.visible)
        print("PASS: visibility pauses transparent, hidden and detached hosts, resumes on reappearance")
    }
}
