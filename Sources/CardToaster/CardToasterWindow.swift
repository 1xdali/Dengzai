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

@MainActor
final class CardToasterWindow: NSObject, NSWindowDelegate, AuxiliaryWindowControlling {
    static let shared = CardToasterWindow()

    private var panel: CardToasterPanel?
    private let defaults = UserDefaults.standard
    private let originKey = "cardToaster.window.bottomCenter.v4"
    private let windowWidth: CGFloat = 456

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
            let area = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
            let height = min(area.height - 24, 780)
            let size = NSSize(width: windowWidth, height: height)

            let p = CardToasterPanel(contentRect: NSRect(origin: .zero, size: size),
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
                fixedStageHeight: height,
                onClose: { [weak self] in self?.hide() },
                onOpenSettings: { (NSApp.delegate as? AppDelegate)?.showPreferences(.card, level: .floating) }
            ))
            host.sizingOptions = []
            if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
            host.autoresizingMask = [.width, .height]
            host.wantsLayer = true
            host.layer?.backgroundColor = NSColor.clear.cgColor
            p.contentView = host

            let center = defaults.string(forKey: originKey).map(NSPointFromString) ?? NSPoint(x: area.midX, y: area.minY + 100)
            let x = max(area.minX, min(center.x - size.width * 0.5, area.maxX - size.width))
            let y = max(area.minY, min(center.y, area.maxY - size.height))
            p.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: false)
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
        CardToasterSound.shared.suspend()
        CardNoteStore.shared.releasePreviewCache()
        SpecimenTextHighlighter.invalidateCache()
    }

    func closeIfKey() -> Bool {
        guard isKey else { return false }
        hide()
        return true
    }

    func windowDidMove(_ notification: Notification) {
        guard let panel else { return }
        defaults.set(NSStringFromPoint(NSPoint(x: panel.frame.midX, y: panel.frame.minY)), forKey: originKey)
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
