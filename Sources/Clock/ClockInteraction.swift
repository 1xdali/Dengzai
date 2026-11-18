import AppKit
import SwiftUI

/// A permanent AppKit container owns the whole cabinet, including SwiftUI
/// layout-only space. The hosting view draws content; it does not define the
/// cabinet's mouse region. Native controls retain their own responder path.
final class ClockPointerHostingView<Content: View>: NSView {
    private let host: NSHostingView<Content>
    private var lever: ClockThemeLeverView?
    private var leadingInset: CGFloat { lever == nil ? 0 : ClockThemeLeverView.leadingInset }
    var cabinetBounds: NSRect {
        let side = ClockCabinet.outerWidth / 2
        return NSRect(x: leadingInset + side, y: 4, width: max(0, bounds.width - leadingInset - ClockCabinet.outerWidth), height: max(0, bounds.height - ClockCabinet.outerHeight))
    }
    private var forwardingPointerEvent = false
    private let cabinetColor: () -> UInt
    init(rootView: Content, leverModel: ClockModel? = nil, cabinetColor: @escaping () -> UInt = { ClockInstrumentStyle.metal.shell[0] }) {
        self.cabinetColor = cabinetColor
        host = NSHostingView(rootView: rootView)
        super.init(frame: .zero)
        addSubview(host)
        updateThemeLever(model: leverModel)
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func updateThemeLever(model: ClockModel?) {
        guard (lever != nil) != (model != nil) else { return }
        lever?.removeFromSuperview()
        lever = model.map(ClockThemeLeverView.init(model:))
        if let lever { addSubview(lever, positioned: .below, relativeTo: host) }
        needsLayout = true
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }
    override var fittingSize: NSSize {
        let size = host.fittingSize
        return NSSize(width: size.width + leadingInset, height: size.height)
    }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        // Draw the cabinet into the native backing store as well as SwiftUI's
        // composited decoration. WindowServer must see a mouse-receiving body,
        // even where the hosted layout contains only a Spacer.
        let rgb = cabinetColor()
        NSColor(calibratedRed: CGFloat((rgb >> 16) & 255) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1).setFill()
        NSBezierPath(roundedRect: cabinetBounds, xRadius: ClockInstrumentLayout.shellRadius,
                     yRadius: ClockInstrumentLayout.shellRadius).fill()
    }
    override func layout() {
        super.layout()
        host.frame = NSRect(x: leadingInset, y: 0, width: max(0, bounds.width - leadingInset), height: bounds.height)
        let leverHeight = ClockThemeLeverView.height
        let leverFrame = NSRect(x: 0, y: floor(bounds.midY - ClockThemeLeverView.centerOffset), width: ClockThemeLeverView.width, height: leverHeight)
        if let lever, lever.frame != leverFrame {
            lever.frame = leverFrame
            window?.invalidateCursorRects(for: self)
        }
        needsDisplay = true
    }
    override func resetCursorRects() {
        super.resetCursorRects()
        guard let lever else { return }
        addCursorRect(lever.convert(ClockThemeLeverView.gripHitRect, to: self), cursor: .openHand)
        addCursorRect(lever.convert(ClockThemeLeverView.shaftHitRect, to: self), cursor: .openHand)
    }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let panel = window as? DengzaiPanel, panel.filtersClockClicks else { return super.hitTest(point) }
        let local = convert(point, from: superview)
        guard bounds.contains(local) else { return nil }
        let windowPoint = convert(local, to: nil)
        if panel.clockPointer.region(at: windowPoint, in: host)?.role == .nativeControl {
            return underlyingView(for: windowPoint)
        }
        return self
    }
    override func mouseDown(with event: NSEvent) {
        guard let panel = window as? DengzaiPanel else { return }
        let grip = lever.flatMap { $0.containsControl(windowPoint: event.locationInWindow) ? $0 : nil }
        _ = panel.clockPointer.handle(event, in: panel, lever: grip)
    }
    override func rightMouseDown(with event: NSEvent) {
        guard !forwardingPointerEvent else { super.rightMouseDown(with: event); return }
        forwardingPointerEvent = true
        defer { forwardingPointerEvent = false }
        underlyingView(for: event.locationInWindow)?.rightMouseDown(with: event)
    }
    override func scrollWheel(with event: NSEvent) {
        guard !forwardingPointerEvent else { super.scrollWheel(with: event); return }
        forwardingPointerEvent = true
        defer { forwardingPointerEvent = false }
        underlyingView(for: event.locationInWindow)?.scrollWheel(with: event)
    }
    private func underlyingView(for windowPoint: NSPoint) -> NSView? {
        host.hitTest(convert(windowPoint, from: nil))
    }
}

/// Geometry describes intent, independently of SwiftUI/AppKit hit-test ordering.
/// A theme can redraw a control without changing who owns its pointer sequence.
enum ClockPointerRole { case action, nativeControl }

final class ClockPointerRegionView: NSView {
    var role: ClockPointerRole = .action
    var enabled = true
    var action: () -> Void = {}
    var pressed: (Bool) -> Void = { _ in }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    func contains(windowPoint: NSPoint) -> Bool {
        !isHiddenOrHasHiddenAncestor && bounds.contains(convert(windowPoint, from: nil))
    }
}

private struct ClockPointerRegion: NSViewRepresentable {
    let role: ClockPointerRole
    let enabled: Bool
    let action: () -> Void
    let pressed: (Bool) -> Void
    func makeNSView(context: Context) -> ClockPointerRegionView { ClockPointerRegionView() }
    func updateNSView(_ view: ClockPointerRegionView, context: Context) {
        view.role = role; view.enabled = enabled; view.action = action; view.pressed = pressed
    }
}

private struct ClockPressedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var clockPointerPressed: Bool {
        get { self[ClockPressedKey.self] }
        set { self[ClockPressedKey.self] = newValue }
    }
}
private struct ClockActionModifier: ViewModifier {
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @State private var pressed = false
    func body(content: Content) -> some View {
        content.environment(\.clockPointerPressed, pressed)
            .background(ClockPointerRegion(role: .action, enabled: enabled, action: action, pressed: { pressed = $0 }))
    }
}
extension View {
    /// The SwiftUI Button remains responsible for keyboard and accessibility activation.
    func clockPointerAction(_ action: @escaping () -> Void) -> some View {
        modifier(ClockActionModifier(action: action))
    }
    /// A face parked outside the screen must own no pointer region, or its native
    /// region would keep capturing clicks on whatever it overlaps.
    @ViewBuilder func clockPointerAction(_ action: @escaping () -> Void, enabled: Bool) -> some View {
        if enabled { clockPointerAction(action) } else { self }
    }
    func clockNativeControl() -> some View {
        background(ClockPointerRegion(role: .nativeControl, enabled: true, action: {}, pressed: { _ in }))
    }
}

/// One event consumer for the whole instrument. No local monitors, per-surface
/// tracking loops, live-pointer polling or control-class checks are needed.
@MainActor final class ClockPointerController {
    private var gate = ClockClickGate()
    private var active = false
    private var cancelled = false
    var allowsClick: Bool { !gate.dragged && !cancelled }
    func cancel() { cancelled = true }
    func windowMoved(to origin: NSPoint) { if active { gate.windowMoved(to: origin) } }

    func region(at point: NSPoint, in root: NSView) -> ClockPointerRegionView? {
        var action: ClockPointerRegionView?
        func visit(_ view: NSView) -> ClockPointerRegionView? {
            guard !view.isHiddenOrHasHiddenAncestor else { return nil }
            if let region = view as? ClockPointerRegionView, region.contains(windowPoint: point) {
                if region.role == .nativeControl { return region }
                action = region
            }
            for child in view.subviews { if let native = visit(child) { return native } }
            return nil
        }
        return visit(root) ?? action
    }

    /// Returns false only for a native control that owns its gesture itself.
    func handle(_ down: NSEvent, in window: NSWindow, lever: ClockThemeLeverView? = nil) -> Bool {
        guard let content = window.contentView else { return false }
        let target = region(at: down.locationInWindow, in: content)
        if target?.role == .nativeControl { gate.reset(); cancelled = false; return false }
        let start = window.convertPoint(toScreen: down.locationInWindow)
        let origin = window.frame.origin
        gate.begin(at: start, windowOrigin: origin)
        active = true; cancelled = false
        target?.pressed(target?.enabled == true)
        if lever != nil { NSCursor.closedHand.push() }
        defer {
            active = false
            target?.pressed(false)
            if let lever { NSCursor.pop(); lever.returnToRest() }
        }
        var activate = false
        var detentReached = false
        // This loop starts inside a real NSView.mouseDown responder. Keep the
        // entire sequence here, including events outside the original window;
        // never forward an unmatched release to the window behind the clock.
        while let next = NSApp.nextEvent(matching: [.leftMouseDragged, .leftMouseUp], until: .distantFuture, inMode: .eventTracking, dequeue: true) {
            let point = next.window?.convertPoint(toScreen: next.locationInWindow) ?? NSEvent.mouseLocation
            if let lever {
                if next.type == .leftMouseUp { break }
                guard !cancelled, window.isVisible, lever.window === window else { continue }
                let atDetent = lever.pull(leftBy: start.x - point.x)
                if atDetent && !detentReached {
                    detentReached = true
                    lever.shuffleTheme()
                }
                continue
            }
            gate.moved(to: point)
            if !cancelled && window.isVisible && gate.dragged && next.type == .leftMouseDragged {
                target?.pressed(false)
                window.setFrameOrigin(NSPoint(x: origin.x + point.x - start.x, y: origin.y + point.y - start.y))
            }
            if next.type == .leftMouseUp {
                activate = !cancelled && !gate.dragged && window.isVisible && target?.enabled == true && target?.window === window && target?.contains(windowPoint: window.convertPoint(fromScreen: point)) == true
                break
            }
        }
        active = false; target?.pressed(false)
        if activate { target?.action() }
        return true
    }
}
