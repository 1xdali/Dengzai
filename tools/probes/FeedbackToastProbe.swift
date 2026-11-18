import AppKit
import SwiftUI

@main struct FeedbackToastProbe {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let screen = NSScreen.main!.visibleFrame
        let anchor = NSWindow(contentRect: NSRect(x: screen.minX + 40, y: screen.midY, width: 240, height: 150), styleMask: [.borderless], backing: .buffered, defer: false)
        anchor.isReleasedWhenClosed = false
        anchor.orderFrontRegardless()
        let feedback = FeedbackToastPresenter()
        feedback.show("音乐反馈", below:anchor,accent:.mint)
        guard let toast = feedback.panel else { fatalError("Toast must be created") }
        precondition(!toast.frame.intersects(anchor.frame), "Feedback cannot cover the clock")
        precondition(abs(toast.frame.maxY - (anchor.frame.minY - 8)) < 0.5)
        precondition(toast.frame.width < anchor.frame.width && toast.ignoresMouseEvents)
        precondition(toast.parent === anchor)
        anchor.setFrameOrigin(NSPoint(x: screen.minX + 70, y: screen.midY + 20)); feedback.reposition(below:anchor)
        precondition(abs(toast.frame.maxY - (anchor.frame.minY - 8)) < 0.5)
        feedback.hide(); precondition(feedback.panel == nil && !toast.isVisible)

        let suite = "dengzai.feedback-toast-probe.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = ClockModel(defaults: defaults)
        func timeReadout(in view: NSView) -> ClockPointerRegionView? {
            if let region = view as? ClockPointerRegionView,
               abs(region.bounds.width - (ClockInstrumentLayout.mainWidth - 4)) < 0.5,
               abs(region.bounds.height - (ClockInstrumentLayout.screenSide - 4)) < 0.5 { return region }
            return view.subviews.lazy.compactMap { timeReadout(in: $0) }.first
        }
        for showsFlight in [false, true] {
            if model.isStanding { model.togglePosture() }
            model.workIntervalMinutes = 1
            model.sessionStart = Date().addingTimeInterval(-120)
            model.postureEnabled = true
            precondition(model.postureDue)
            let root = ClockModeView(model: model, flightDisplayOverride: showsFlight, write: {}, settings: {})
            let clock = ClockHostingView(rootView: root, leverModel: model)
            anchor.contentView = clock
            anchor.setContentSize(clock.fittingSize)
            clock.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            guard let readout = timeReadout(in: clock), readout.enabled else { fatalError("Time readout action not mounted") }
            readout.action()
            precondition(model.celebrationText == "动一动，松一松")
            let contentWidth = showsFlight ? ClockInstrumentLayout.contentWidth : ClockInstrumentLayout.mainWidth
            let cabinetWidth = contentWidth + 2 * ClockInstrumentLayout.horizontalInset
            func checkClockToast(leverInset: CGFloat) {
                guard let toast = feedback.panel else { fatalError("Clock feedback must be visible") }
                precondition(toast.isVisible && toast.ignoresMouseEvents && toast.parent === anchor)
                precondition(abs(toast.frame.width - cabinetWidth) < 0.5, "Feedback must match the cabinet width")
                precondition(abs(toast.frame.minX - (anchor.frame.minX + leverInset + ClockCabinet.outerWidth / 2)) < 0.5, "Lever cannot shift the toast off the cabinet")
                precondition(abs(toast.frame.maxY - (anchor.frame.minY - 8)) < 0.5 && !toast.frame.intersects(anchor.frame))
            }
            if showsFlight {
                feedback.reposition(below: anchor)
                checkClockToast(leverInset: ClockThemeLeverView.leadingInset)
            }
            for message in [model.celebrationText, "专心工作，加油", "本轮完成，继续加油 ✓"] {
                feedback.show(message, below: anchor, accent: .mint, matchesClockCabinet: true)
                checkClockToast(leverInset: ClockThemeLeverView.leadingInset)
            }
            clock.updateThemeLever(model: nil)
            anchor.setContentSize(clock.fittingSize)
            clock.layoutSubtreeIfNeeded()
            feedback.reposition(below: anchor)
            checkClockToast(leverInset: 0)
            anchor.setFrameOrigin(NSPoint(x: anchor.frame.minX + 10, y: anchor.frame.minY + 10))
            feedback.reposition(below: anchor)
            checkClockToast(leverInset: 0)
        }
        feedback.hide()
        anchor.orderOut(nil)
        print("PASS: all timer feedback matches the narrow and wide clock cabinet, with or without the lever; compact music feedback unchanged")
    }
}
