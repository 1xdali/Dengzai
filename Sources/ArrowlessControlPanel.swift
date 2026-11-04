import AppKit
import SwiftUI

/// A real rounded child panel, without NSPopover's arrow or private view hacks.
struct ArrowlessControlPanel: NSViewRepresentable {
    @Binding var selection: ClockControlPanel?
    let content: AnyView
    enum Placement { case windowCenter, anchor }
    var placement: Placement = .windowCenter
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> PanelAnchorView {
        let view = PanelAnchorView()
        view.changedWindow = { [weak coordinator = context.coordinator] view in coordinator?.anchorChanged(view) }
        return view
    }
    func updateNSView(_ view: PanelAnchorView, context: Context) {
        context.coordinator.dismissed = { selection = nil }
        context.coordinator.update(anchor: view, selection: selection, content: content, placement: placement)
    }
    static func dismantleNSView(_ view: PanelAnchorView, coordinator: Coordinator) { coordinator.close(notify: false) }

    @MainActor final class Coordinator {
        var dismissed: (() -> Void)?
        private weak var anchor: PanelAnchorView?
        private var panel: ControlFloatingPanel?
        private var host: NSHostingView<AnyView>?
        private var current: ClockControlPanel?
        private var pendingContent: AnyView?
        private var placement: Placement = .windowCenter
        private var monitor: Any?
        private var menuTracking = false
        private var observers: [NSObjectProtocol] = []
        func update(anchor: PanelAnchorView, selection: ClockControlPanel?, content: AnyView, placement: Placement = .windowCenter) {
            self.placement = placement
            self.anchor = anchor
            guard let selection else { close(notify: false); return }
            pendingContent = content
            guard let parent = anchor.window, parent.isVisible else { current = selection; return }
            if let panel, let host {
                if current != selection { host.rootView = content; current = selection }
                resizeAndPosition(panel, host: host, parent: parent)
                return
            }
            current = selection
            let host = NSHostingView(rootView: content)
            host.wantsLayer = true; host.layer?.cornerRadius = 14; host.layer?.masksToBounds = true
            let panel = ControlFloatingPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false; panel.isOpaque = false; panel.backgroundColor = .clear
            panel.hasShadow = true; panel.contentView = host; panel.level = parent.level
            panel.cancel = { [weak self] in self?.close(notify: true) }
            self.panel = panel; self.host = host
            resizeAndPosition(panel, host: host, parent: parent)
            parent.addChildWindow(panel, ordered: .above)
            panel.alphaValue = 1
            panel.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                MainActor.assumeIsolated {
                    guard let self, !self.menuTracking, let panel = self.panel, event.window !== panel else { return }
                    if let anchor = self.anchor, event.window === anchor.window,
                       anchor.bounds.contains(anchor.convert(event.locationInWindow, from: nil)) { return }
                    self.close(notify: true)
                }
                return event
            }
            let center = NotificationCenter.default
            for name in [NSMenu.didBeginTrackingNotification, NSMenu.didEndTrackingNotification] {
                observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                    MainActor.assumeIsolated { self?.menuTracking = note.name == NSMenu.didBeginTrackingNotification }
                })
            }

            for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
                observers.append(center.addObserver(forName: name, object: parent, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.reposition() }
                })
            }
            for name in [NSApplication.didResignActiveNotification, NSApplication.didHideNotification, NSWindow.didMiniaturizeNotification] {
                observers.append(center.addObserver(forName: name, object: name == NSWindow.didMiniaturizeNotification ? parent : nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.close(notify: true) }
                })
            }
        }
        func anchorChanged(_ anchor: PanelAnchorView) {
            if anchor.window == nil, panel != nil { close(notify: true) }
            else if let current, let pendingContent { update(anchor: anchor, selection: current, content: pendingContent, placement: placement) }
        }
        private func resizeAndPosition(_ panel: NSPanel, host: NSHostingView<AnyView>, parent: NSWindow) {
            let size = host.fittingSize
            var origin = NSPoint(x: parent.frame.midX - size.width / 2, y: parent.frame.minY - size.height - 8)
            if placement == .anchor, let anchor {
                let rect = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
                origin = NSPoint(x: rect.midX - size.width / 2, y: parent.frame.minY - size.height - 8)
            }
            if let area = parent.screen?.visibleFrame {
                origin.x = min(max(area.minX + 6, origin.x), area.maxX - size.width - 6)
                if origin.y < area.minY + 6 { origin.y = min(parent.frame.maxY + 8, area.maxY - size.height - 6) }
            }
            let target = NSRect(origin: origin, size: size)
            if panel.frame != target { panel.setFrame(target, display: true) }
            if host.frame.size != size { host.frame = NSRect(origin: .zero, size: size) }
            host.layoutSubtreeIfNeeded()
        }
        private func reposition() {
            if let panel, let host, let parent = anchor?.window { resizeAndPosition(panel, host: host, parent: parent) }
        }
        func close(notify: Bool) {
            if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil
            observers.forEach(NotificationCenter.default.removeObserver); observers = []
            if let panel { panel.parent?.removeChildWindow(panel); panel.orderOut(nil) }
            panel = nil; host = nil; current = nil; pendingContent = nil; menuTracking = false
            if notify { dismissed?() }
        }
    }
}

final class PanelAnchorView: NSView {
    var changedWindow: ((PanelAnchorView) -> Void)?
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); changedWindow?(self) }
}
final class ControlFloatingPanel: NSPanel {
    var cancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { cancel?() }
}
