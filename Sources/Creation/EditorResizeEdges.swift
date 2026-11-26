import AppKit
import SwiftUI

/// A generous inner grip for borderless windows; the middle remains click-through.
struct EditorResizeEdges: NSViewRepresentable {
    var minimumSize: NSSize? = nil

    func makeNSView(context: Context) -> EditorResizeGrip { EditorResizeGrip(minimumSize: minimumSize) }
    func updateNSView(_ view: EditorResizeGrip, context: Context) { view.minimumSize = minimumSize }
}
final class EditorResizeGrip: NSView {
    var minimumSize: NSSize?

    init(minimumSize: NSSize?) {
        self.minimumSize = minimumSize
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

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
            let minimumSize = self.minimumSize ?? window.minSize
            var frame = original
            if grip.contains(.left) {
                var newX = min(original.minX + dx, original.maxX - minimumSize.width)
                if window.maxSize.width > 0 && window.maxSize.width < 100_000 {
                    newX = max(newX, original.maxX - window.maxSize.width)
                }
                frame.origin.x = newX
                frame.size.width = original.maxX - frame.minX
            }
            if grip.contains(.right) {
                var newW = max(minimumSize.width, original.width + dx)
                if window.maxSize.width > 0 && window.maxSize.width < 100_000 {
                    newW = min(newW, window.maxSize.width)
                }
                frame.size.width = newW
            }
            if grip.contains(.bottom) {
                var newY = min(original.minY + dy, original.maxY - minimumSize.height)
                if window.maxSize.height > 0 && window.maxSize.height < 100_000 {
                    newY = max(newY, original.maxY - window.maxSize.height)
                }
                frame.origin.y = newY
                frame.size.height = original.maxY - frame.minY
            }
            if grip.contains(.top) {
                var newH = max(minimumSize.height, original.height + dy)
                if window.maxSize.height > 0 && window.maxSize.height < 100_000 {
                    newH = min(newH, window.maxSize.height)
                }
                frame.size.height = newH
            }
            if frame != window.frame { window.setFrame(frame, display: true) }
        }
        window.invalidateCursorRects(for: self)
    }
}
