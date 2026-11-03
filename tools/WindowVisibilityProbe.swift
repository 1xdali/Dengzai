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
        func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.15)) }
        window.orderFrontRegardless(); wait(); precondition(state.visible)
        window.orderOut(nil); wait(); precondition(!state.visible)
        window.orderFrontRegardless(); wait(); precondition(state.visible)
        window.contentView = nil; wait(); precondition(!state.visible)
        print("PASS: visibility pauses hidden and detached hosts, resumes on reappearance")
    }
}
