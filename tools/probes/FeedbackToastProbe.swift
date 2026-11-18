import AppKit
import SwiftUI

@main struct FeedbackToastProbe {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let anchor = NSWindow(contentRect: NSRect(x:350,y:350,width:240,height:150), styleMask:[.borderless], backing:.buffered,defer:false)
        anchor.isReleasedWhenClosed = false
        anchor.orderFrontRegardless()
        let feedback = FeedbackToastPresenter()
        feedback.show("起来动一动，放松肩颈和身体", below:anchor,accent:.mint)
        guard let toast = feedback.panel else { fatalError("Toast must be created") }
        precondition(!toast.frame.intersects(anchor.frame), "Feedback cannot cover the clock")
        precondition(abs(toast.frame.maxY - (anchor.frame.minY - 8)) < 0.5)
        precondition(toast.frame.width < anchor.frame.width && toast.ignoresMouseEvents)
        precondition(toast.parent === anchor)
        anchor.setFrameOrigin(NSPoint(x:380,y:400)); feedback.reposition(below:anchor)
        precondition(abs(toast.frame.maxY - (anchor.frame.minY - 8)) < 0.5)
        feedback.hide(); precondition(feedback.panel == nil && !toast.isVisible)
        anchor.orderOut(nil)
        precondition(StandingSports.symbol(at: 0) != StandingSports.symbol(at: 0.91))
        print("PASS: compact toast below app, no overlap, click-through, follows window, dismisses; faster sports rotation")
    }
}
