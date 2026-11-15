import AppKit
import SwiftUI

enum HissoryDockSide { case notch, left, right }
@MainActor final class HissoryDockState: ObservableObject {
    static let shared = HissoryDockState()
    @Published var side:HissoryDockSide = .notch
    weak var controller:HissorySidebarController?
    var notchFrame:NSRect = .zero
}
enum HissoryDockTarget {
    static func side(point:NSPoint,screen:NSRect,notch:NSRect,menuHeight:CGFloat = 32) -> HissoryDockSide {
        if !notch.isEmpty && point.x >= screen.minX && point.x <= screen.maxX && point.y >= screen.maxY-menuHeight && point.y <= screen.maxY { return .notch }
        return point.x < screen.midX ? .left : .right
    }
    static func edgeFrame(screen:NSRect,visible:NSRect,side:HissoryDockSide,y:CGFloat) -> NSRect {
        let size = HissoryDockGeometry.size
        return NSRect(x:side == .right ? screen.maxX-size.width : screen.minX,
                      y:min(max(visible.minY+8,y-size.height/2),visible.maxY-size.height-8),width:size.width,height:size.height)
    }
}
/// Native pointer tracking keeps dragging stable even when the hosting window moves.
struct HissoryPointerSurface: NSViewRepresentable {
    let embedded:Bool
    func makeNSView(context:Context) -> HissoryPointerView { let view = HissoryPointerView(); view.embedded = embedded; return view }
    func updateNSView(_ view:HissoryPointerView,context:Context) { view.embedded = embedded }
}
final class HissoryPointerView:NSView {
    var embedded = false
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); updateAnchor() }
    override func layout() { super.layout(); updateAnchor() }
    private func updateAnchor() {
        guard embedded, let window else { return }
        HissoryDockState.shared.notchFrame = window.convertToScreen(convert(bounds,to:nil))
    }
    override func mouseDown(with event:NSEvent) {
        let start = NSEvent.mouseLocation
        var dragged = false
        // Retain the original event source: moving/rehosting the snake must not
        // invalidate the gesture after its first drag event.
        guard let trackingWindow = window else { return }
        while let next = trackingWindow.nextEvent(matching:[.leftMouseDragged,.leftMouseUp],until:.distantFuture,inMode:.eventTracking,dequeue:true) {
            let point = NSEvent.mouseLocation
            if hypot(point.x-start.x,point.y-start.y)>4 { dragged = true }
            if dragged { HissoryDockState.shared.controller?.drag(to:point,ended:next.type == .leftMouseUp) }
            if next.type == .leftMouseUp { break }
        }
        if !dragged { HissoryDockState.shared.controller?.toggle() }
    }
}
struct HissoryNotchSnake:View {
    let color:Color
    @ObservedObject private var state = HissoryDockState.shared
    @ObservedObject private var plugins=PluginManager.shared
    var body:some View {
        if plugins.installed.contains("hissory") && state.side == .notch {
            let mascot = HissoryNotchMascot(color:color)
            mascot
                .overlay(HissoryPointerSurface(embedded:true))
                .accessibilityElement(children:.ignore)
                .accessibilityLabel(mascot.accessibilityText)
        }
    }
}
