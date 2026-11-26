import AppKit
import QuartzCore
import SwiftUI

enum CreationZenPreferences {
    static let storageKey = "Dengzai.Text.zenMode"
    static let windowFrameKey = "Dengzai.Text.unfoldedWindowFrame"
}

struct CreationChrome: OptionSet {
    let rawValue: Int
    static let top = Self(rawValue: 1)
    static let bottom = Self(rawValue: 2)
    static let all: Self = [.top, .bottom]
    static let footerHeight: CGFloat = 46
    static let minimumWidth: CGFloat = 280
    static let minimumFullHeight: CGFloat = 380
    static let foldedEdgeHeight: CGFloat = 4

    var insets: CreationChromeInsets {
        .init(top: contains(.top) ? titlebarHeight : Self.foldedEdgeHeight,
              bottom: contains(.bottom) ? Self.footerHeight : Self.foldedEdgeHeight)
    }

    func frame(from fullFrame: NSRect) -> NSRect {
        insets.frame(from: fullFrame)
    }

    func hoveredEdge(at point: CGPoint, in size: CGSize) -> Self {
        guard size.width > 0, size.height > 0, point.x >= 0, point.x <= size.width,
              point.y >= 0, point.y <= size.height else { return [] }
        let seam: CGFloat = 8
        let top = seam + (contains(.top) ? titlebarHeight : 0)
        let bottom = seam + (contains(.bottom) ? Self.footerHeight : 0)
        if point.y <= min(top, size.height * 0.45) { return .top }
        if point.y >= max(size.height - bottom, size.height * 0.55) { return .bottom }
        return []
    }
}

struct CreationChromeInsets: Equatable {
    let top: CGFloat
    let bottom: CGFloat

    private var hiddenTop: CGFloat { titlebarHeight - top }
    private var hiddenBottom: CGFloat { CreationChrome.footerHeight - bottom }
    var minimumHeight: CGFloat { CreationChrome.minimumFullHeight - hiddenTop - hiddenBottom }
    var minimumSize: NSSize { NSSize(width: CreationChrome.minimumWidth, height: minimumHeight) }

    func frame(from full: NSRect) -> NSRect {
        NSRect(x: full.minX, y: full.minY + hiddenBottom,
               width: full.width, height: full.height - hiddenTop - hiddenBottom)
    }

    func fullFrame(from frame: NSRect) -> NSRect {
        NSRect(x: frame.minX, y: frame.minY - hiddenBottom,
               width: frame.width, height: frame.height + hiddenTop + hiddenBottom)
    }

    func interpolated(to target: Self, progress: CGFloat) -> Self {
        .init(top: (top + (target.top - top) * progress).rounded(),
              bottom: (bottom + (target.bottom - bottom) * progress).rounded())
    }

    func animationDuration(to target: Self) -> CFTimeInterval {
        let edge = CreationChrome.foldedEdgeHeight
        let travel = max(abs(target.top - top) / (titlebarHeight - edge),
                         abs(target.bottom - bottom) / (CreationChrome.footerHeight - edge))
        return max(0.08, 0.20 * Double(travel))
    }
}

@MainActor final class CreationChromeState: ObservableObject {
    var visible: CreationChrome = .all
    @Published var insets = CreationChrome.all.insets

    func snap(to chrome: CreationChrome) {
        visible = chrome
        insets = chrome.insets
    }
}

@MainActor final class CreationChromeAnimation: NSObject {
    private let duration: CFTimeInterval
    private let update: (CGFloat, Bool) -> Void
    private var timer: Timer?
    private var startTime: CFTimeInterval = 0

    init(duration: CFTimeInterval, update: @escaping (CGFloat, Bool) -> Void) {
        self.duration = duration
        self.update = update
    }

    func start(in window: NSWindow) {
        startTime = CACurrentMediaTime()
        let fps = min(120, max(60, window.screen?.maximumFramesPerSecond ?? 60))
        let timer = Timer(timeInterval: 1.0 / Double(fps), repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        let progress = min(1, CGFloat((CACurrentMediaTime() - startTime) / duration))
        let finished = progress >= 1
        if finished { stop() }
        update(progress * progress * (3 - 2 * progress), finished)
    }
}

struct ZenHoverSensor: NSViewRepresentable {
    let enabled: Bool
    let insets: CreationChromeInsets
    let onZoneChange: (CreationChrome) -> Void

    func makeNSView(context: Context) -> ZenHoverSensorView {
        ZenHoverSensorView()
    }

    func updateNSView(_ view: ZenHoverSensorView, context: Context) {
        view.onZoneChange = onZoneChange
        view.insets = insets
        view.setEnabled(enabled)
    }
}

final class ZenHoverSensorView: NSView {
    var onZoneChange: ((CreationChrome) -> Void)?
    var insets = CreationChrome(rawValue: 0).insets
    private var enabled = false
    private var trackingArea: NSTrackingArea?

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var acceptsFirstResponder: Bool { false }

    func setEnabled(_ newValue: Bool) {
        guard enabled != newValue else { return }
        enabled = newValue
        if let trackingArea {
            removeTrackingArea(trackingArea)
            self.trackingArea = nil
        }
        guard enabled else { return }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        updatePointer()
    }

    override func mouseMoved(with event: NSEvent) {
        updatePointer()
    }

    override func mouseExited(with event: NSEvent) {
        updatePointer()
    }

    private func updatePointer() {
        guard enabled, let window, !window.inLiveResize, NSEvent.pressedMouseButtons == 0 else { return }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let folded = CreationChrome.foldedEdgeHeight
        let edge: CreationChrome = [insets.top > folded ? .top : [], insets.bottom > folded ? .bottom : []]
        let topMissing = edge.contains(.top) ? titlebarHeight - insets.top : 0
        let bottomMissing = edge.contains(.bottom) ? CreationChrome.footerHeight - insets.bottom : 0
        onZoneChange?(edge.hoveredEdge(at: CGPoint(x: point.x, y: point.y + topMissing),
                                       in: CGSize(width: bounds.width, height: bounds.height + topMissing + bottomMissing)))
    }
}
