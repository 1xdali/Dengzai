import AppKit
@main struct EditorResizeProbe {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let window = NSWindow(contentRect: NSRect(x: 200,y: 200,width: 360,height: 420),styleMask:[.borderless,.resizable],backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        window.minSize = .zero
        let original = window.frame
        let grip = EditorResizeGrip(minimumSize: NSSize(width: 280, height: 380))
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
        func drag(from start: NSPoint, to end: NSPoint) {
            app.postEvent(event(.leftMouseDragged, end), atStart: false)
            app.postEvent(event(.leftMouseUp, end), atStart: false)
            grip.mouseDown(with: event(.leftMouseDown, start))
        }
        drag(from: NSPoint(x: 354, y: 210), to: NSPoint(x: 414, y: 210))
        precondition((original.width + 60...original.width + 66).contains(window.frame.width))
        precondition(window.frame.minX == original.minX)
        for height: CGFloat in [380, 302] {
            let minimum = NSSize(width: 280, height: height)
            grip.minimumSize = minimum
            for left in [false, true] {
                for bottom in [false, true] {
                    window.setFrame(original, display: true)
                    for _ in 0..<2 {
                        let frame = window.frame
                        let start = NSPoint(x: left ? 6 : frame.width - 6, y: bottom ? 6 : frame.height - 6)
                        drag(from: start, to: NSPoint(x: original.width / 2, y: original.height / 2))
                        let resized = window.frame
                        precondition(resized.size == minimum)
                        precondition(left ? resized.maxX == original.maxX : resized.minX == original.minX)
                        precondition(bottom ? resized.maxY == original.maxY : resized.minY == original.minY)
                    }
                }
            }
        }
        window.orderOut(nil)
        print("PASS: all four corners stop at 280×380 and 280×302 with native minSize cleared")
    }
}
