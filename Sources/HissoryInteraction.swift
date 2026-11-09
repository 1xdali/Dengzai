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
        let size = NSSize(width:26,height:72)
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
    var body:some View {
        if state.side == .notch {
            HissoryNotchPet(color:color)
                .frame(width:16,height:16)
                .padding(2)
                .frame(width:20,height:20).background(.black)
                .overlay(HissoryPointerSurface(embedded:true))
                .accessibilityLabel("Hissory 小蛇，点击撑开，可拖到屏幕左右侧")
        }
    }
}

/// A short pet with a readable face, rather than a miniature maze of body turns.
struct HissoryNotchPet:View {
 let color:Color
 @StateObject private var visibility = WindowVisibilityState()
 @Environment(\.accessibilityReduceMotion) private var reduceMotion
 var body:some View {
  TimelineView(.animation(minimumInterval:1.0/24,paused:reduceMotion || !visibility.visible)) { timeline in
   let phase = reduceMotion ? 0.4 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:5.5)/5.5
   Canvas { context,size in
    func point(_ phase:Double) -> CGPoint {
     let angle = phase*2*Double.pi
     return CGPoint(x:size.width/2+cos(angle)*5.3,y:size.height/2+sin(angle)*4.4)
    }
    var body = Path()
    for i in 0...20 {
     let p = point(phase-0.24+Double(i)*0.24/20)
     if i == 0 { body.move(to:p) } else { body.addLine(to:p) }
    }
    context.stroke(body,with:.color(color),style:StrokeStyle(lineWidth:1.8,lineCap:.round,lineJoin:.round))
    let target = phase < 0.3 ? 0.3 : phase < 0.72 ? 0.72 : 1.0
    let bean = point(target)
    context.fill(Path(ellipseIn:CGRect(x:bean.x-0.9,y:bean.y-0.9,width:1.8,height:1.8)),with:.color(.white))
    let head = point(phase)
    let next = point(phase+0.005)
    let angle = atan2(next.y-head.y,next.x-head.x)
    var face = context
    face.translateBy(x:head.x,y:head.y)
    face.rotate(by:.radians(angle))
    face.fill(Path(roundedRect:CGRect(x:-2.1,y:-2.0,width:4.2,height:4.0),cornerRadius:1.5),with:.color(color))
    for y in [-1.0,1.0] {
     face.fill(Path(ellipseIn:CGRect(x:0.3,y:y-0.4,width:0.8,height:0.8)),with:.color(.black))
    }
   }
  }.background(WindowVisibilityReader(state:visibility)).accessibilityHidden(true)
 }
}
