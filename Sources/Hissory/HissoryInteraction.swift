import AppKit
import SwiftUI

enum HissoryDockSide { case notch, left, right }

@MainActor final class HissoryDockState: ObservableObject {
    static let shared = HissoryDockState()
    @Published var side:HissoryDockSide = .notch
    weak var controller:HissorySidebarController?
}
/// Keep the source window alive through a drag, even when the representation changes.
struct HissoryPointerSurface: NSViewRepresentable {
    let embedded:Bool
    func makeNSView(context:Context) -> HissoryPointerView { let view = HissoryPointerView(); view.embedded = embedded; return view }
    func updateNSView(_ view:HissoryPointerView,context:Context) { view.embedded = embedded }
}
final class HissoryPointerView:NSView {
    var embedded = false
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func mouseDown(with event:NSEvent) {
        guard let source = window, let controller = HissoryDockState.shared.controller else { return }
        let embedded = self.embedded
        let start = source.convertPoint(toScreen:event.locationInWindow)
        var dragged = false
        defer { if dragged { controller.cancelDrag() } }
        while let next = source.nextEvent(matching:[.leftMouseDragged,.leftMouseUp],until:.distantFuture,inMode:.eventTracking,dequeue:true) {
            let point = next.window?.convertPoint(toScreen:next.locationInWindow) ?? next.locationInWindow
            let ended = next.type == .leftMouseUp
            if hypot(point.x-start.x,point.y-start.y)>4 { dragged = true }
            if dragged {
                controller.drag(to:point,fromNotch:embedded,ended:ended)
            } else if ended && bounds.contains(convert(source.convertPoint(fromScreen:point),from:nil)) {
                controller.tapSnake(embedded:embedded)
            }
            if ended { return }
        }
    }
}
struct HissoryNotchSnake:View {
    let color:Color
    @ObservedObject private var dock=HissoryDockState.shared
    @ObservedObject private var plugins=PluginManager.shared
    @ObservedObject private var presence=SnakePresenceState.shared
    @ObservedObject private var languageStore=AppLanguageStore.shared
    private var moodLabel:String {
        switch presence.mood {
        case .peeking: return L("探头")
        case .roaming: return L("巡游")
        case .settled: return L("安静陪伴")
        case .sleeping: return L("打盹")
        }
    }
    var body:some View {
        if plugins.installed.contains("hissory") && dock.side == .notch {
            let mascot = HissoryNotchMascot(color:color)
            mascot
                .overlay(HissoryPointerSurface(embedded:true))
                .accessibilityElement(children:.ignore)
                .accessibilityLabel(mascot.accessibilityText)
                .accessibilityValue(moodLabel)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { dock.controller?.tapSnake(embedded:true) }
        }
    }
}
