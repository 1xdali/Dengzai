import AppKit
@main struct EditorResizeProbe {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let window = NSWindow(contentRect: NSRect(x: 200,y: 200,width: 360,height: 420),styleMask:[.borderless,.resizable],backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width:280,height:380)
        let grip = EditorResizeGrip(frame:NSRect(x:0,y:0,width:360,height:420))
        grip.autoresizingMask = [.width,.height];window.contentView=grip
        window.orderFrontRegardless()
        precondition(grip.edges(at:NSPoint(x:8,y:200)) == .left)
        precondition(grip.edges(at:NSPoint(x:352,y:200)) == .right)
        precondition(grip.edges(at:NSPoint(x:16,y:16)) == [.left,.bottom])
        precondition(grip.edges(at:NSPoint(x:180,y:210)).isEmpty)
        precondition(grip.hitTest(NSPoint(x:180,y:210)) == nil)
        func event(_ type:NSEvent.EventType,_ point:NSPoint)->NSEvent {
            NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!
        }
        let originalWidth = window.frame.width
        let startX = grip.bounds.width - 6
        app.postEvent(event(.leftMouseDragged,NSPoint(x:startX + 60,y:210)),atStart:false)
        app.postEvent(event(.leftMouseUp,NSPoint(x:startX + 60,y:210)),atStart:false)
        grip.mouseDown(with:event(.leftMouseDown,NSPoint(x:startX,y:210)))
        precondition(window.frame.width >= originalWidth + 60 && window.frame.width <= originalWidth + 66)
        precondition(window.frame.minX == 200)
        window.orderOut(nil)
        print("PASS: 10pt edge grips, 18pt corners, click-through center and native drag resize")
    }
}
