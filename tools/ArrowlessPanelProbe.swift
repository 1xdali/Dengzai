import AppKit
import SwiftUI

@main struct ArrowlessPanelProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "dengzai-arrowless-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:domain)!
        defer { defaults.removePersistentDomain(forName:domain) }
        let model = ClockModel(defaults:defaults)
        let parent = DengzaiPanel(contentRect:NSRect(x:400,y:400,width:260,height:160),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        parent.isReleasedWhenClosed=false; parent.contentView=NSView(frame:NSRect(x:0,y:0,width:260,height:160))
        let anchor = PanelAnchorView(frame:NSRect(x:0,y:0,width:260,height:40))
        parent.contentView!.addSubview(anchor); parent.makeKeyAndOrderFront(nil)
        let coordinator = ArrowlessControlPanel.Coordinator()
        var dismissed = 0
        coordinator.dismissed = { dismissed += 1 }
        anchor.changedWindow = { [weak coordinator] in coordinator?.anchorChanged($0) }
        let focus = AnyView(FocusTimerPanel(model:model,close:{coordinator.close(notify:true)}))
        coordinator.update(anchor:anchor,selection:.timer,content:focus)
        RunLoop.main.run(until:Date().addingTimeInterval(0.1))
        guard let panel = parent.childWindows?.first as? ControlFloatingPanel else {fatalError("Missing arrowless panel")}
        precondition(panel.styleMask.contains(.borderless))
        precondition(abs(panel.frame.width-228)<1)
        precondition(panel.contentView?.layer?.cornerRadius == 14)
        func snapshot(_ name:String) throws {
            guard let view=panel.contentView, let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds) else {fatalError("Missing screenshot")}
            view.cacheDisplay(in:view.bounds,to:bitmap)
            try bitmap.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:".build/arrowless-\(name).png"))
        }
        try snapshot("focus")
        coordinator.update(anchor:anchor,selection:.sitting,content:AnyView(PosturePanel(model:model,close:{coordinator.close(notify:true)})))
        RunLoop.main.run(until:Date().addingTimeInterval(0.1))
        precondition(parent.childWindows?.first === panel)
        try snapshot("activity")
        func field(_ view:NSView)->NSTextField? {
            if let f=view as? NSTextField, f.isEditable {return f}
            return view.subviews.lazy.compactMap{field($0)}.first
        }
        guard let input=field(panel.contentView!) else {fatalError("Missing minute input")}
        precondition(panel.makeFirstResponder(input) && input.currentEditor() != nil)
        panel.makeFirstResponder(nil)
        parent.setFrameOrigin(NSPoint(x:430,y:450))
        RunLoop.main.run(until:Date().addingTimeInterval(0.05))
        precondition(abs(panel.frame.midX-parent.frame.midX)<1)
        panel.cancelOperation(nil)
        precondition(dismissed==1 && (parent.childWindows ?? []).isEmpty)
        coordinator.update(anchor:anchor,selection:.timer,content:focus)
        for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
            NSApp.postEvent(NSEvent.mouseEvent(with:type,location:NSPoint(x:50,y:120),modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:parent.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!,atStart:false)
        }
        let until=Date().addingTimeInterval(0.2)
        while let event=NSApp.nextEvent(matching:.any,until:until,inMode:.default,dequeue:true) {NSApp.sendEvent(event)}
        precondition(dismissed==2 && (parent.childWindows ?? []).isEmpty)
        coordinator.close(notify:false); parent.orderOut(nil)
        print("PASS: both panels have no arrow; same child window switches content, accepts input, follows parent, closes on Esc/outside click")
    }
}
