import AppKit
import SwiftUI

struct PluginLauncherLayout {
    static let bounds = CGRect(x: 0, y: 0, width: 190, height: 290)
    private static let pivot = CGPoint(x: 27, y: bounds.midY)

    struct Card {
        let path: Path
        let iconCenter: CGPoint
        let opacity: Double
    }

    private static let outline = LauncherCard.path(depth: 80, innerWidth: 37, outerWidth: 70, corner: 7)
    private let direction: CGAffineTransform
    private let angles: [Double]
    let center: CGPoint

    init(count: Int, opensRight: Bool) {
        direction = opensRight ? .identity
            : CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: Self.bounds.width, ty: 0)
        center = Self.pivot.applying(direction)
        let step = 22.0 * Double.pi / 180
        angles = (0..<count).map { (Double($0) - Double(count - 1) / 2) * step }
    }

    func cards(at progress: Double) -> [Card] {
        guard let topAngle = angles.first else { return [] }
        return angles.enumerated().map { index, angle in
            // One timeline serves both directions so a second shortcut reverses in place.
            let stagger = 0.065
            let span = 1 - Double(angles.count - 1) * stagger
            let time = min(max((progress - Double(index) * stagger) / span, 0), 1)
            let eased = time * time * (3 - 2 * time)
            let currentAngle = topAngle + (angle - topAngle) * eased
            let origin = CGPoint(x: Self.pivot.x + cos(currentAngle) * 100,
                                 y: Self.pivot.y + sin(currentAngle) * 100)
            let pose = CGAffineTransform(rotationAngle: currentAngle + 0.07)
                .concatenating(CGAffineTransform(translationX: origin.x, y: origin.y))
                .concatenating(direction)
            return Card(path: Self.outline.applying(pose),
                        iconCenter: CGPoint(x: 14, y: index == 0 ? 0 : 8).applying(pose),
                        opacity: min(time * (index == 0 ? 8 : 3), 1))
        }
    }

    // The first card lies on top. Use the same presentation paths for pointer hit testing.
    static func index(at point: CGPoint, in cards: [Card]) -> Int? {
        cards.firstIndex { $0.opacity > 0.01 && $0.path.contains(point) }
    }

    func frame(near pointer: CGPoint, in visible: CGRect) -> CGRect {
        let bounds = Self.bounds
        let margin: CGFloat = 6
        return CGRect(x: min(max(visible.minX + margin, pointer.x - center.x), max(visible.minX, visible.maxX - bounds.width - margin)),
                      y: min(max(visible.minY + margin, pointer.y - center.y), max(visible.minY, visible.maxY - bounds.height - margin)),
                      width: bounds.width, height: bounds.height)
    }
}

enum PluginLaunchTarget: String, CaseIterable {
    case flight, hissory, exchange
    case answerBook = "answer-book"
    case waterDrop = "water-drop"
    case calcPad = "calc-pad"
    case ambientLight = "ambient-light"
    case dispatch = "agent-dispatch"
}

@MainActor final class PluginLauncher: NSObject, NSWindowDelegate {
    struct Item: Identifiable {
        let target: PluginLaunchTarget
        let name: String
        var id: PluginLaunchTarget { target }
    }

    private final class Presentation: ObservableObject {
        @Published var index: Int?
        @Published var cards: [PluginLauncherLayout.Card]

        init(cards: [PluginLauncherLayout.Card]) { self.cards = cards }
    }

    private(set) var panel: NSPanel?
    private var outsideMonitor: Any?
    private var activationObserver: NSObjectProtocol?
    private var frameTimer: Timer?
    private var progress = 0.0
    private var isClosing = false
    private var onClose: (() -> Void)?
    private var render: ((Double) -> Void)?

    private static func glassMask(for cards: [PluginLauncherLayout.Card]) -> NSImage {
        NSImage(size: PluginLauncherLayout.bounds.size, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            for card in cards where card.opacity > 0 {
                context.setFillColor(NSColor(white: 1, alpha: card.opacity).cgColor)
                context.addPath(card.path.cgPath)
                context.fillPath()
            }
            return true
        }
    }

    static func items(catalog: [PluginListing], installed: Set<String>) -> [Item] {
        catalog.compactMap { listing in
            guard installed.contains(listing.id), let target = PluginLaunchTarget(rawValue: listing.id) else { return nil }
            return Item(target: target, name: L(listing.name))
        }
    }

    func toggle(items: [Item], open: @escaping (PluginLaunchTarget) -> Void) {
        if let panel {
            if isClosing && onClose == nil {
                panel.makeKeyAndOrderFront(nil)
                animate(expanding: true)
            } else {
                close()
            }
        } else {
            show(items: items, open: open)
        }
    }

    func show(items: [Item], near pointer: CGPoint = NSEvent.mouseLocation,
              open: @escaping (PluginLaunchTarget) -> Void) {
        dismiss()
        guard !items.isEmpty, let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else { return }
        let layout = PluginLauncherLayout(count: items.count, opensRight: pointer.x <= screen.frame.midX)
        let frame = layout.frame(near: pointer, in: screen.visibleFrame)
        let panel = LauncherPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: false)
        panel.title = L("插件启动器 · 灯仔")
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        // An AppKit backing surface receives first clicks on this borderless panel.
        panel.backgroundColor = NSColor(calibratedWhite: 0.08, alpha: 0.01)
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.acceptsMouseMovedEvents = true
        panel.delegate = self

        progress = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1 : 0
        let presentation = Presentation(cards: layout.cards(at: progress))
        let choose: (Int) -> Void = { [weak self] index in
            guard let self, !isClosing, items.indices.contains(index) else { return }
            onClose = { open(items[index].target) }
            close()
        }
        let face = LauncherFace(items: items, presentation: presentation, choose: choose)
        let host = LauncherHostingView(rootView: face)
        host.sizingOptions = []
        host.onPointer = { [weak self] point in
            guard self?.isClosing == false else { return }
            let index = point.flatMap { PluginLauncherLayout.index(at: $0, in: presentation.cards) }
            if presentation.index != index { presentation.index = index }
        }
        panel.movePointer = { event in host.mouseMoved(with: event) }
        let glass = NSVisualEffectView(frame: CGRect(origin: .zero, size: frame.size))
        glass.appearance = NSAppearance(named: .aqua)
        glass.material = .popover
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.maskImage = Self.glassMask(for: presentation.cards)
        render = { [weak glass] progress in
            let cards = layout.cards(at: progress)
            glass?.maskImage = Self.glassMask(for: cards)
            presentation.cards = cards
        }
        host.frame = glass.bounds
        glass.addSubview(host)
        panel.contentView = glass
        panel.setFrame(frame, display: false)
        panel.cancel = { [weak self] in self?.close() }
        panel.click = { [weak self] point in
            guard let self, !isClosing else { return }
            let flipped = CGPoint(x: point.x, y: PluginLauncherLayout.bounds.height - point.y)
            if let index = PluginLauncherLayout.index(at: flipped, in: presentation.cards) { choose(index) }
            else { close() }
        }
        panel.navigate = { [weak self] event in
            guard self?.isClosing == false else { return true }
            switch event.keyCode {
            case 36, 76:
                if let index = presentation.index { choose(index) }
            case 48, 123, 124, 125, 126:
                guard !items.isEmpty else { return true }
                let reverse = event.keyCode == 123 || event.keyCode == 126
                    || (event.keyCode == 48 && event.modifierFlags.contains(.shift))
                presentation.index = presentation.index.map {
                    ($0 + (reverse ? items.count - 1 : 1)) % items.count
                } ?? (reverse ? items.count - 1 : 0)
            default: return false
            }
            return true
        }
        self.panel = panel
        // Global mouse monitoring observes outside presses without consuming them or requesting keyboard access.
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            self?.close()
        }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                                                object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        panel.makeKeyAndOrderFront(nil)
        animate(expanding: true)
    }

    private func close() {
        guard panel != nil, !isClosing else { return }
        animate(expanding: false)
    }

    private func animate(expanding: Bool) {
        frameTimer?.invalidate()
        frameTimer = nil
        isClosing = !expanding
        let target = expanding ? 1.0 : 0.0
        let initial = progress
        if initial == target || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            progress = target
            if expanding { render?(target) } else { finishClosing() }
            return
        }

        let started = ProcessInfo.processInfo.systemUptime
        let duration = (expanding ? 0.29 : 0.23) * abs(target - initial)
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                let elapsed = ProcessInfo.processInfo.systemUptime - started
                let fraction = min(elapsed / duration, 1)
                self.progress = initial + (target - initial) * fraction
                self.render?(self.progress)
                if fraction == 1 {
                    timer.invalidate()
                    self.frameTimer = nil
                    if !expanding { self.finishClosing() }
                }
            }
        }
        frameTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func finishClosing() {
        let completion = onClose
        dismiss()
        completion?()
    }

    func dismiss() {
        guard let panel else { return }
        self.panel = nil
        frameTimer?.invalidate()
        frameTimer = nil
        render = nil
        isClosing = false
        onClose = nil
        if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor); self.outsideMonitor = nil }
        if let activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
            self.activationObserver = nil
        }
        panel.delegate = nil
        panel.close()
        panel.contentView = nil
    }

    func windowDidResignKey(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === panel { close() }
    }

    private struct LauncherFace: View {
        let items: [Item]
        @ObservedObject var presentation: Presentation
        let choose: (Int) -> Void
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        @Environment(\.colorSchemeContrast) private var contrast

        private var opaque: Bool { reduceTransparency || contrast == .increased }

        var body: some View {
            ZStack {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let selected = index == presentation.index
                    let card = presentation.cards[index]
                    ZStack {
                        card.path.fill(.white.opacity(opaque ? 1 : (selected ? 0.97 : 0.88)))
                            .shadow(color: .black.opacity(selected ? 0.24 : 0.18),
                                    radius: selected ? 7 : 4, x: 1, y: selected ? 3 : 2)
                        card.path.stroke(.black.opacity(selected ? 0.32 : 0.10), lineWidth: selected ? 1 : 0.65)

                        Button { choose(index) } label: {
                            PluginArtwork(id: item.target.rawValue, size: 28)
                                .frame(width: 40, height: 40)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.name)
                        .accessibilityValue(selected ? L("已选中") : "")
                        .position(card.iconCenter)
                    }
                    .opacity(card.opacity)
                    .zIndex(Double(items.count - index))
                }
            }
            .frame(width: PluginLauncherLayout.bounds.width, height: PluginLauncherLayout.bounds.height)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: presentation.index)
        }
    }
}

private enum LauncherCard {
    static func path(depth: CGFloat, innerWidth: CGFloat, outerWidth: CGFloat, corner: CGFloat) -> Path {
        let vertices = [
            CGPoint(x: -depth / 2, y: -innerWidth / 2),
            CGPoint(x: depth / 2, y: -outerWidth / 2),
            CGPoint(x: depth / 2, y: outerWidth / 2),
            CGPoint(x: -depth / 2, y: innerWidth / 2)
        ]
        var outline = Path()
        outline.move(to: CGPoint(x: -depth / 2, y: 0))
        for (index, vertex) in vertices.enumerated() {
            outline.addArc(tangent1End: vertex, tangent2End: vertices[(index + 1) % vertices.count], radius: corner)
        }
        outline.closeSubpath()
        return outline
    }
}

struct PluginLauncherGlyph: View {
    var body: some View {
        Canvas { context, size in
            let outline = LauncherCard.path(depth: 12, innerWidth: 5, outerWidth: 12, corner: 1.1)
            let pivot = CGPoint(x: size.width / 2 - 10, y: size.height / 2)
            for index in [2, 1, 0] {
                let angle = (Double(index) - 1) * .pi / 4.4
                let pose = CGAffineTransform(rotationAngle: angle)
                    .concatenating(CGAffineTransform(translationX: pivot.x + 10 * cos(angle),
                                                     y: pivot.y + 10 * sin(angle)))
                let card = outline.applying(pose)
                context.fill(card, with: .color(Color(white: 0.97)))
                context.stroke(card, with: .color(Color(white: 0.38)), lineWidth: 0.75)
            }
        }
        .frame(width: 36, height: 36)
        .background(Color(white: 0.93), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.black.opacity(0.09), lineWidth: 0.75))
        .accessibilityHidden(true)
    }
}

private final class LauncherPanel: NSPanel {
    var cancel: (() -> Void)?
    var click: ((CGPoint) -> Void)?
    var movePointer: ((NSEvent) -> Void)?
    var navigate: ((NSEvent) -> Bool)?
    private var pressedAt: CGPoint?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            pressedAt = event.locationInWindow
        case .leftMouseUp:
            if let pressedAt, hypot(pressedAt.x - event.locationInWindow.x, pressedAt.y - event.locationInWindow.y) < 8 {
                click?(event.locationInWindow)
            }
            pressedAt = nil
        case .mouseMoved: movePointer?(event)
        case .rightMouseDown, .otherMouseDown: cancel?()
        case .keyDown:
            if event.keyCode == 53 { cancel?() }
            else if navigate?(event) != true { super.sendEvent(event) }
        default: super.sendEvent(event)
        }
    }
}

private final class LauncherHostingView<Content: View>: NSHostingView<Content> {
    var onPointer: ((CGPoint?) -> Void)?
    private var tracking: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        onPointer?(CGPoint(x: point.x, y: isFlipped ? point.y : bounds.height - point.y))
    }

    override func mouseExited(with event: NSEvent) { onPointer?(nil) }
}
