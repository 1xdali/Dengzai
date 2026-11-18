import AppKit
import SwiftUI

/// Exercises the original pointer responder and the real edge/drag windows with
/// synthetic AppKit events. This does not test WindowServer pointer assignment.
@main struct HissoryDockProbe {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        guard let screen = NSScreen.main else { fatalError("No screen") }
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:temporary) }
        let tracker = HissoryTracker(directory:temporary.appendingPathComponent("history"),legacyFile:temporary.appendingPathComponent("absent"))
        tracker.finishHistoryLoad()
        let controller = HissorySidebarController(tracker:tracker)
        let state = HissoryDockState.shared
        let bar = ControlFloatingPanel(contentRect:NSRect(x:screen.frame.midX-100,y:screen.frame.maxY-28,width:22,height:20),
            styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        bar.contentView = NotchHostingView(rootView:Color.black.overlay(HissoryPointerSurface(embedded:true)))
        bar.orderFrontRegardless()
        controller.setClockVisible(true,screen:screen,companion:true)
        func pump() { RunLoop.main.run(until:Date().addingTimeInterval(0.12)) }
        func window(_ title:String) -> NSWindow? { NSApp.windows.first { $0.title == title && $0.isVisible } }
        func input(_ type:NSEvent.EventType,_ point:NSPoint,_ source:NSWindow) -> NSEvent {
            NSEvent.mouseEvent(with:type,location:source.convertPoint(fromScreen:point),modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,
                windowNumber:source.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!
        }
        func gesture(_ source:NSWindow,from:NSPoint,through:NSPoint? = nil,to:NSPoint) {
            let target = source.contentView?.hitTest(source.convertPoint(fromScreen:from))
            precondition(target is HissoryPointerView,"Missing native snake pointer at \(from), got \(String(describing:target))")
            if let through { app.postEvent(input(.leftMouseDragged,through,source),atStart:false) }
            app.postEvent(input(.leftMouseUp,to,source),atStart:false)
            source.sendEvent(input(.leftMouseDown,from,source)); pump()
            precondition(window("拖动时间小蛇 · 灯仔") == nil,"Drag proxy leaked after release")
        }
        pump()
        let top = NSPoint(x:bar.frame.midX,y:bar.frame.midY)
        let left = NSPoint(x:screen.frame.minX+35,y:screen.visibleFrame.midY)
        let right = NSPoint(x:screen.frame.maxX-35,y:left.y-55)
        gesture(bar,from:top,to:top)
        precondition(controller.expandedVisible)
        gesture(bar,from:top,to:top)
        precondition(!controller.expandedVisible)
        gesture(bar,from:top,through:NSPoint(x:top.x,y:left.y+40),to:left)
        guard let edge = window("侧边小蛇 · 灯仔") else { fatalError("Missing edge panel") }
        precondition(state.side == .left && edge.frame.minX == screen.frame.minX && !controller.expandedVisible)
        gesture(edge,from:NSPoint(x:edge.frame.midX,y:edge.frame.midY),to:NSPoint(x:edge.frame.midX,y:edge.frame.midY))
        precondition(window("时间小蛇入口 · 灯仔") != nil && edge.frame.height == HissoryDockGeometry.summarySize.height)
        gesture(edge,from:NSPoint(x:edge.frame.midX,y:edge.frame.midY),through:NSPoint(x:top.x,y:right.y),to:right)
        precondition(state.side == .right && edge.frame.maxX == screen.frame.maxX && window("时间小蛇入口 · 灯仔") != nil)
        controller.setClockVisible(true,screen:screen)
        precondition(!edge.isVisible && window("时间小蛇入口 · 灯仔") == nil)
        controller.toggle(); precondition(controller.expandedVisible)
        controller.toggle(); precondition(!controller.expandedVisible)
        controller.setClockVisible(true,screen:screen,companion:true); pump()
        precondition(edge.isVisible && edge.frame.maxX == screen.frame.maxX)
        let menu = NSPoint(x:screen.frame.midX,y:screen.frame.maxY-5)
        gesture(edge,from:NSPoint(x:edge.frame.midX,y:edge.frame.midY),through:menu,to:menu)
        precondition(state.side == .notch && !edge.isVisible && !controller.expandedVisible)
        controller.stop(); bar.orderOut(nil)
        print("PASS: native snake click, left and right dock, summary, clock-only gate and return to the companion bar")
    }
}
