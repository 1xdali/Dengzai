import AppKit
import SwiftUI

/// A generous inner grip for borderless windows; the middle remains click-through.
struct EditorResizeEdges: NSViewRepresentable {
    func makeNSView(context: Context) -> EditorResizeGrip { EditorResizeGrip() }
    func updateNSView(_ view: EditorResizeGrip, context: Context) {}
}
final class EditorResizeGrip: NSView {
    struct Edges: OptionSet {
        let rawValue: Int
        static let left = Self(rawValue: 1), right = Self(rawValue: 2)
        static let bottom = Self(rawValue: 4), top = Self(rawValue: 8)
    }
    func edges(at p: NSPoint) -> Edges {
        guard bounds.contains(p) else { return [] }
        var edges: Edges = []
        let corner = (p.x < 18 || p.x > bounds.width - 18) && (p.y < 18 || p.y > bounds.height - 18)
        let margin: CGFloat = corner ? 18 : 10
        if p.x < margin { edges.insert(.left) }
        if p.x > bounds.width - margin { edges.insert(.right) }
        if p.y < margin { edges.insert(.bottom) }
        if p.y > bounds.height - margin { edges.insert(.top) }
        return edges
    }
    override func hitTest(_ point: NSPoint) -> NSView? {
        edges(at: convert(point, from: superview)).isEmpty ? nil : self
    }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() {
        let w = bounds.width, h = bounds.height, m: CGFloat = 10
        addCursorRect(NSRect(x: 0, y: 0, width: w, height: m), cursor: .resizeUpDown)
        addCursorRect(NSRect(x: 0, y: h-m, width: w, height: m), cursor: .resizeUpDown)
        addCursorRect(NSRect(x: 0, y: 0, width: m, height: h), cursor: .resizeLeftRight)
        addCursorRect(NSRect(x: w-m, y: 0, width: m, height: h), cursor: .resizeLeftRight)
        for x in [CGFloat(0), w-18] {
            for y in [CGFloat(0), h-18] {
                addCursorRect(NSRect(x:x,y:y,width:18,height:18),cursor:.resizeLeftRight)
            }
        }
    }
    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let grip = edges(at: convert(event.locationInWindow, from: nil))
        guard !grip.isEmpty else { return }
        let start = window.convertPoint(toScreen: event.locationInWindow), original = window.frame
        while let drag = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if drag.type == .leftMouseUp { break }
            let point = window.convertPoint(toScreen: drag.locationInWindow)
            let dx = point.x - start.x, dy = point.y - start.y
            var frame = original
            if grip.contains(.left) { frame.origin.x = min(original.minX + dx, original.maxX - window.minSize.width); frame.size.width = original.maxX - frame.minX }
            if grip.contains(.right) { frame.size.width = max(window.minSize.width, original.width + dx) }
            if grip.contains(.bottom) { frame.origin.y = min(original.minY + dy, original.maxY - window.minSize.height); frame.size.height = original.maxY - frame.minY }
            if grip.contains(.top) { frame.size.height = max(window.minSize.height, original.height + dy) }
            window.setFrame(frame, display: true)
        }
        window.invalidateCursorRects(for: self)
    }
}
