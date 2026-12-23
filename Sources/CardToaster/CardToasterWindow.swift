import AppKit
import SwiftUI

enum CardToasterAction: Equatable {
    case open
    case compose(text: String?, style: CardStyle?)
    case tweet(url: String)
    case draw
    case archive
}

@MainActor
final class CardToasterActionBus: ObservableObject {
    static let shared = CardToasterActionBus()
    @Published var pending: CardToasterAction?

    func enqueue(_ action: CardToasterAction) {
        pending = action
    }

    func consume() -> CardToasterAction? {
        defer { pending = nil }
        return pending
    }
}

// The anchor is the bottom centre of the folded window, including its shadow.
// It stays in screen coordinates even when the paper has to open below the machine.
struct ToasterPlacement: Equatable {
    static let folded: CGFloat = 196
    static let width: CGFloat = 456
    let frame: CGRect
    let below: Bool
    var extensionHeight: CGFloat { below ? frame.height - Self.folded : 0 }
    var anchor: CGPoint { CGPoint(x: frame.midX, y: frame.minY + extensionHeight) }

    init(anchor: CGPoint, area: CGRect, expanded: Bool) {
        let x = min(max(area.minX, anchor.x - Self.width / 2), area.maxX - Self.width)
        let y = min(max(area.minY, anchor.y), area.maxY - Self.folded)
        let above = area.maxY - y - Self.folded
        let under = y - area.minY
        // Leave room for the six tool keys and the clearance above the slot.
        below = expanded && above < 280 && under > above
        let extra = expanded ? min(780 - Self.folded, below ? under : above) : 0
        frame = CGRect(x: x, y: below ? y - extra : y, width: Self.width, height: Self.folded + extra)
    }
}

@MainActor
final class ToasterLayout: ObservableObject {
    // Moving without resizing doesn't require a new SwiftUI layout.
    var placement: ToasterPlacement {
        willSet {
            if newValue.frame.size != placement.frame.size || newValue.below != placement.below {
                objectWillChange.send()
            }
        }
    }
    var expand: (Bool) -> Void = { _ in }
    var beginMove: () -> Void = {}
    var move: (CGPoint) -> Void = { _ in }
    var endMove: () -> Void = {}

    init(_ placement: ToasterPlacement) { self.placement = placement }
}

@MainActor
final class CardToasterWindow: NSObject, NSWindowDelegate, AuxiliaryWindowControlling {
    static let shared = CardToasterWindow()

    private var panel: CardToasterPanel?
    private let defaults = UserDefaults.standard
    private let originKey = "cardToaster.window.bottomCenter.v4"
    private var layout: ToasterLayout?
    private var expanded = false
    private var positioning = false
    private var draggingChassis = false

    var isKey: Bool { panel?.isKeyWindow == true }
    var isVisible: Bool { panel?.isVisible == true }

    func perform(_ action: CardToasterAction) {
        show()
        if action != .open {
            CardToasterActionBus.shared.enqueue(action)
        }
    }

    func show() {
        if panel == nil {
            let fallback = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
            let center = defaults.string(forKey: originKey).map(NSPointFromString) ?? NSPoint(x: fallback.midX, y: fallback.minY + 100)
            let area = screenArea(for: center) ?? fallback
            expanded = false
            let layout = ToasterLayout(ToasterPlacement(anchor: center, area: area, expanded: false))
            self.layout = layout
            layout.expand = { [weak self, weak layout] expanded in
                guard let self, let layout, self.layout === layout else { return }
                self.expanded = expanded
                self.position(at: layout.placement.anchor)
            }
            layout.beginMove = { [weak self] in self?.draggingChassis = true }
            layout.move = { [weak self] in self?.moveChassis(to: $0) }
            layout.endMove = { [weak self] in self?.finishChassisMove() }

            let p = CardToasterPanel(contentRect: layout.placement.frame,
                                     styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.title = L("吐卡机 · 灯仔")
            p.isReleasedWhenClosed = false
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.hidesOnDeactivate = false
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.isMovableByWindowBackground = true
            p.delegate = self
            p.cancel = { [weak self] in self?.hide() }

            let host = NSHostingView(rootView: CardToasterView(
                store: .shared,
                layout: layout,
                onClose: { [weak self] in self?.hide() },
                onOpenSettings: { (NSApp.delegate as? AppDelegate)?.showPreferences(.card, level: .floating) }
            ))
            host.sizingOptions = []
            if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
            host.autoresizingMask = [.width, .height]
            host.wantsLayer = true
            host.layer?.backgroundColor = NSColor.clear.cgColor
            p.contentView = host

            p.setFrame(layout.placement.frame, display: false)
            panel = p
        }
        CardToasterSound.shared.prepareIfNeeded()
        panel?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func toggle() { isVisible ? hide() : show() }

    func hide() {
        guard let existing = panel else { return }
        existing.orderOut(nil)
        existing.contentView = nil
        panel = nil
        layout = nil
        draggingChassis = false
        CardToasterSound.shared.suspend()
        CardNoteStore.shared.releasePreviewCache()
        SpecimenTextHighlighter.invalidateCache()
    }

    func closeIfKey() -> Bool {
        guard isKey else { return false }
        hide()
        return true
    }

    private func screenArea(for anchor: CGPoint) -> CGRect? {
        let body = CGPoint(x: anchor.x, y: anchor.y + 110)
        return NSScreen.screens.first { $0.frame.contains(body) }?.visibleFrame
    }

    private func position(at anchor: CGPoint) {
        guard !draggingChassis, !positioning, let panel, let layout,
              let area = screenArea(for: anchor) ?? panel.screen?.visibleFrame ?? NSScreen.main?.visibleFrame else { return }
        positioning = true
        defer { positioning = false }
        let next = ToasterPlacement(anchor: anchor, area: area, expanded: expanded)
        if next.anchor != layout.placement.anchor {
            defaults.set(NSStringFromPoint(next.anchor), forKey: originKey)
        }
        if next != layout.placement { layout.placement = next }
        if panel.frame != next.frame { panel.setFrame(next.frame, display: true) }
    }

    private func moveChassis(to anchor: CGPoint) {
        guard draggingChassis, let panel, let layout else { return }
        // Keep the existing content size and direction until the pointer is released.
        panel.setFrameOrigin(CGPoint(x: anchor.x - panel.frame.width / 2,
                                     y: anchor.y - layout.placement.extensionHeight))
    }

    private func finishChassisMove() {
        guard draggingChassis else { return }
        draggingChassis = false
        guard let panel, let layout else { return }
        position(at: CGPoint(x: panel.frame.midX,
                             y: panel.frame.minY + layout.placement.extensionHeight))
    }

    func windowDidMove(_ notification: Notification) {
        guard !draggingChassis, let panel, let layout, panel.frame != layout.placement.frame else { return }
        position(at: CGPoint(x: panel.frame.midX, y: panel.frame.minY + layout.placement.extensionHeight))
    }

    func windowDidChangeScreen(_ notification: Notification) {
        if !draggingChassis, let layout { position(at: layout.placement.anchor) }
    }
}

final class CardToasterPanel: ControlFloatingPanel {
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 36,
           event.modifierFlags.intersection([.shift, .control, .option, .command]) == .shift,
           let editor = firstResponder as? NSTextView,
           editor.isFieldEditor, editor.isEditable, !editor.hasMarkedText() {
            editor.insertNewlineIgnoringFieldEditor(nil)
            return
        }
        super.sendEvent(event)
    }
}

// Native background dragging stops at the top of the paper. Track the chassis
// in screen coordinates so changing the window height never changes the grab point.
struct ToasterDragSurface: NSViewRepresentable {
    let layout: ToasterLayout
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) { view.layoutModel = layout }

    final class DragView: NSView {
        weak var layoutModel: ToasterLayout?
        private var grab = CGPoint.zero
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            guard let anchor = layoutModel?.placement.anchor else { return }
            let cursor = NSEvent.mouseLocation
            grab = CGPoint(x: cursor.x - anchor.x, y: cursor.y - anchor.y)
            layoutModel?.beginMove()
        }
        override func mouseDragged(with event: NSEvent) {
            let cursor = NSEvent.mouseLocation
            layoutModel?.move(CGPoint(x: cursor.x - grab.x, y: cursor.y - grab.y))
        }
        override func mouseUp(with event: NSEvent) { layoutModel?.endMove() }
    }
}
