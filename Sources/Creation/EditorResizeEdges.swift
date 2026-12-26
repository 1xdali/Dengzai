import AppKit
import SwiftUI
struct EditorResizeEdges: NSViewRepresentable { var minimumSize: NSSize? = nil
    func makeNSView(context: Context) -> EditorResizeGrip { EditorResizeGrip(minimumSize: minimumSize) }
    func updateNSView(_ view: EditorResizeGrip, context: Context) { view.minimumSize = minimumSize } }
final class EditorResizeGrip: NSView {
    static let edgeMargin: CGFloat = 7
    static let cornerZone: CGFloat = 15
    var minimumSize: NSSize?
    private var trackingArea: NSTrackingArea?
    private var activeDrag: (edges: Edges, startMouse: NSPoint, originalFrame: NSRect)?
    init(minimumSize: NSSize?) { self.minimumSize = minimumSize
        super.init(frame: .zero) }
    required init?(coder: NSCoder) { nil }
    struct Edges: OptionSet { let rawValue: Int
        static let left = Self(rawValue: 1), right = Self(rawValue: 2)
        static let bottom = Self(rawValue: 4), top = Self(rawValue: 8) }
    func edges(at p: NSPoint) -> Edges { guard bounds.contains(p) else { return [] }
        var edges: Edges = []
        let corner = (p.x < Self.cornerZone || p.x > bounds.width - Self.cornerZone)
            && (p.y < Self.cornerZone || p.y > bounds.height - Self.cornerZone)
        let margin: CGFloat = corner ? Self.cornerZone : Self.edgeMargin
        if p.x < margin { edges.insert(.left) }
        if p.x > bounds.width - margin { edges.insert(.right) }
        if p.y < margin { edges.insert(.bottom) }
        if p.y > bounds.height - margin { edges.insert(.top) }
        return edges }
    override func hitTest(_ point: NSPoint) -> NSView? { edges(at: convert(point, from: superview)).isEmpty ? nil : self }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil, activeDrag != nil {
            activeDrag = nil
            NSCursor.pop()
        }
        super.viewWillMove(toWindow: newWindow)
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }
    override func layout() {
        super.layout()
        window?.invalidateCursorRects(for: self)
    }
    override func cursorUpdate(with event: NSEvent) {
        guard activeDrag == nil else { return }
        let g = edges(at: convert(event.locationInWindow, from: nil))
        if !g.isEmpty { Self.resizeCursor(for: g).set() }
    }
    override func mouseMoved(with event: NSEvent) {
        guard activeDrag == nil else { return }
        let g = edges(at: convert(event.locationInWindow, from: nil))
        if !g.isEmpty { Self.resizeCursor(for: g).set() }
    }
    static func resizeCursor(for edges: Edges) -> NSCursor {
        let top = edges.contains(.top)
        let bottom = edges.contains(.bottom)
        let left = edges.contains(.left)
        let right = edges.contains(.right)
        if #available(macOS 15.0, *) {
            if top && left { return .frameResize(position: .topLeft, directions: .all) }
            if top && right { return .frameResize(position: .topRight, directions: .all) }
            if bottom && left { return .frameResize(position: .bottomLeft, directions: .all) }
            if bottom && right { return .frameResize(position: .bottomRight, directions: .all) }
            if top { return .frameResize(position: .top, directions: .all) }
            if bottom { return .frameResize(position: .bottom, directions: .all) }
            if left { return .frameResize(position: .left, directions: .all) }
            if right { return .frameResize(position: .right, directions: .all) }
            return .arrow
        }
        if (top && left) || (bottom && right) { return fallbackDoubleArrowCursor(degrees: 135) }
        if (top && right) || (bottom && left) { return fallbackDoubleArrowCursor(degrees: 45) }
        if top || bottom { return fallbackDoubleArrowCursor(degrees: 90) }
        if left || right { return fallbackDoubleArrowCursor(degrees: 0) }
        return .arrow
    }
    private static var fallbackCursors: [Int: NSCursor] = [:]
    private static func fallbackDoubleArrowCursor(degrees: Int) -> NSCursor {
        if let cached = fallbackCursors[degrees] { return cached }
        let size = NSSize(width: 20, height: 20)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.translateBy(x: rect.midX, y: rect.midY)
            ctx.rotate(by: CGFloat(degrees) * .pi / 180)
            let arrow = CGMutablePath()
            arrow.move(to: CGPoint(x: -7.5, y: 0))
            arrow.addLine(to: CGPoint(x: -3.2, y: 3.6))
            arrow.addLine(to: CGPoint(x: -3.2, y: 1.2))
            arrow.addLine(to: CGPoint(x: 3.2, y: 1.2))
            arrow.addLine(to: CGPoint(x: 3.2, y: 3.6))
            arrow.addLine(to: CGPoint(x: 7.5, y: 0))
            arrow.addLine(to: CGPoint(x: 3.2, y: -3.6))
            arrow.addLine(to: CGPoint(x: 3.2, y: -1.2))
            arrow.addLine(to: CGPoint(x: -3.2, y: -1.2))
            arrow.addLine(to: CGPoint(x: -3.2, y: -3.6))
            arrow.closeSubpath()
            ctx.addPath(arrow)
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(2.2)
            ctx.setLineJoin(.round)
            ctx.strokePath()
            ctx.addPath(arrow)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fillPath()
            return true
        }
        let cursor = NSCursor(image: image, hotSpot: NSPoint(x: 10, y: 10))
        fallbackCursors[degrees] = cursor
        return cursor
    }
    override func resetCursorRects() { let w = bounds.width, h = bounds.height, m = Self.edgeMargin, c = Self.cornerZone
        let edgeW = max(0, w - 2 * c)
        let edgeH = max(0, h - 2 * c)
        if edgeW > 0 {
            addCursorRect(NSRect(x: c, y: 0, width: edgeW, height: m), cursor: Self.resizeCursor(for: .bottom))
            addCursorRect(NSRect(x: c, y: h - m, width: edgeW, height: m), cursor: Self.resizeCursor(for: .top))
        }
        if edgeH > 0 {
            addCursorRect(NSRect(x: 0, y: c, width: m, height: edgeH), cursor: Self.resizeCursor(for: .left))
            addCursorRect(NSRect(x: w - m, y: c, width: m, height: edgeH), cursor: Self.resizeCursor(for: .right))
        }
        addCursorRect(NSRect(x: 0, y: 0, width: c, height: c), cursor: Self.resizeCursor(for: [.bottom, .left]))
        addCursorRect(NSRect(x: w - c, y: 0, width: c, height: c), cursor: Self.resizeCursor(for: [.bottom, .right]))
        addCursorRect(NSRect(x: 0, y: h - c, width: c, height: c), cursor: Self.resizeCursor(for: [.top, .left]))
        addCursorRect(NSRect(x: w - c, y: h - c, width: c, height: c), cursor: Self.resizeCursor(for: [.top, .right])) }
    static func computeFrame(
        original: NSRect,
        edges: Edges,
        delta: NSPoint,
        minSize: NSSize,
        maxSize: NSSize,
        symmetric: Bool = false,
        maxTopY: CGFloat? = nil
    ) -> NSRect {
        let minW = max(1, minSize.width.rounded())
        let minH = max(1, minSize.height.rounded())
        let hasMaxW = maxSize.width > 0 && maxSize.width < 100_000
        let hasMaxH = maxSize.height > 0 && maxSize.height < 100_000
        var frame = original
        if symmetric {
            if edges.contains(.left) || edges.contains(.right) {
                let signedDX = edges.contains(.left) ? -delta.x : delta.x
                var newW = max(minW, (original.width + signedDX * 2).rounded())
                if hasMaxW { newW = min(newW, maxSize.width.rounded()) }
                frame.origin.x = (original.midX - newW / 2).rounded()
                frame.size.width = newW
            }
            if edges.contains(.bottom) || edges.contains(.top) {
                let signedDY = edges.contains(.bottom) ? -delta.y : delta.y
                var newH = max(minH, (original.height + signedDY * 2).rounded())
                if hasMaxH { newH = min(newH, maxSize.height.rounded()) }
                var newY = (original.midY - newH / 2).rounded()
                if let maxTopY, newY + newH > maxTopY {
                    let topCap = maxTopY.rounded(.down)
                    let maxSymH = max(minH, ((topCap - original.midY) * 2).rounded(.down))
                    newH = min(newH, maxSymH)
                    newY = min((original.midY - newH / 2).rounded(), topCap - newH)
                }
                frame.origin.y = newY
                frame.size.height = newH
            }
            return frame
        }
        if edges.contains(.left) {
            let anchorMaxX = original.maxX.rounded()
            var newX = min((original.minX + delta.x).rounded(), anchorMaxX - minW)
            if hasMaxW { newX = max(newX, anchorMaxX - maxSize.width.rounded()) }
            frame.origin.x = newX
            frame.size.width = anchorMaxX - newX
        } else if edges.contains(.right) {
            var newW = max(minW, (original.width + delta.x).rounded())
            if hasMaxW { newW = min(newW, maxSize.width.rounded()) }
            frame.origin.x = original.minX.rounded()
            frame.size.width = newW
        }
        if edges.contains(.bottom) {
            let anchorMaxY = original.maxY.rounded()
            var newY = min((original.minY + delta.y).rounded(), anchorMaxY - minH)
            if hasMaxH { newY = max(newY, anchorMaxY - maxSize.height.rounded()) }
            frame.origin.y = newY
            frame.size.height = anchorMaxY - newY
        } else if edges.contains(.top) {
            let anchorMinY = original.minY.rounded()
            var newH = max(minH, (original.height + delta.y).rounded())
            if hasMaxH { newH = min(newH, maxSize.height.rounded()) }
            if let maxTopY {
                let topCap = maxTopY.rounded(.down)
                newH = min(newH, max(minH, topCap - anchorMinY))
            }
            frame.origin.y = anchorMinY
            frame.size.height = newH
        }
        return frame
    }
    private func topEdgeLimit(for window: NSWindow) -> CGFloat? {
        guard let screen = window.screen ?? NSScreen.main else { return nil }
        let hasScreenAbove = NSScreen.screens.contains { other in
            other !== screen
                && other.frame.minY >= screen.frame.maxY - 4
                && other.frame.maxX > window.frame.minX
                && other.frame.minX < window.frame.maxX
        }
        return hasScreenAbove ? nil : screen.visibleFrame.maxY
    }
    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let grip = edges(at: convert(event.locationInWindow, from: nil))
        guard !grip.isEmpty else { return }
        activeDrag = (grip, NSEvent.mouseLocation, window.frame)
        Self.resizeCursor(for: grip).push()
    }
    override func mouseDragged(with event: NSEvent) {
        guard let drag = activeDrag, let window else { return }
        let current = NSEvent.mouseLocation
        let delta = NSPoint(x: current.x - drag.startMouse.x, y: current.y - drag.startMouse.y)
        let minimumSize = self.minimumSize ?? window.minSize
        let symmetric = event.modifierFlags.contains(.option)
        let maxTopY = (drag.edges.contains(.top) || (symmetric && drag.edges.contains(.bottom))) ? topEdgeLimit(for: window) : nil
        let frame = Self.computeFrame(
            original: drag.originalFrame,
            edges: drag.edges,
            delta: delta,
            minSize: minimumSize,
            maxSize: window.maxSize,
            symmetric: symmetric,
            maxTopY: maxTopY
        )
        if frame != window.frame {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0
                window.setFrame(frame, display: true, animate: false)
            }
        }
    }
    override func mouseUp(with event: NSEvent) {
        guard activeDrag != nil else { return }
        activeDrag = nil
        NSCursor.pop()
        window?.invalidateShadow()
        window?.invalidateCursorRects(for: self)
    }
}
