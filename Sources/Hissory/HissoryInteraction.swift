import AppKit
import SwiftUI

/// Lets the notch snake reach the records panel without owning it.
@MainActor final class HissoryDockState {
    static let shared = HissoryDockState()
    weak var controller:HissorySidebarController?
}
/// Native click target: accepts the first click even while the notch window is inactive.
struct HissoryPointerSurface: NSViewRepresentable {
    func makeNSView(context:Context) -> HissoryPointerView { HissoryPointerView() }
    func updateNSView(_ view:HissoryPointerView,context:Context) {}
}
final class HissoryPointerView:NSView {
    private var clickStart:NSPoint?
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func mouseDown(with event:NSEvent) { clickStart = event.locationInWindow }
    override func mouseDragged(with event:NSEvent) {
        if let start = clickStart, hypot(event.locationInWindow.x-start.x,event.locationInWindow.y-start.y)>4 { clickStart = nil }
    }
    override func mouseUp(with event:NSEvent) {
        defer { clickStart = nil }
        guard clickStart != nil, bounds.contains(convert(event.locationInWindow,from:nil)) else { return }
        HissoryDockState.shared.controller?.toggle()
    }
}
struct HissoryNotchSnake:View {
    let color:Color
    @ObservedObject private var plugins=PluginManager.shared
    var body:some View {
        if plugins.installed.contains("hissory") {
            let mascot = HissoryNotchMascot(color:color)
            mascot
                .overlay(HissoryPointerSurface())
                .accessibilityElement(children:.ignore)
                .accessibilityLabel(mascot.accessibilityText)
        }
    }
}
