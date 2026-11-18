import AppKit
import SwiftUI

@MainActor enum WindowVisibility {
    static func isActive(_ view: NSView) -> Bool {
        !NSApp.isHidden && !view.isHiddenOrHasHiddenAncestor
            && (view.window.map { $0.isVisible && $0.alphaValue > 0.01 && !$0.isMiniaturized && $0.occlusionState.contains(.visible) } ?? false)
    }
}

@MainActor final class WindowVisibilityState: ObservableObject {
    @Published private(set) var visible = false
    func setVisible(_ value: Bool) { if visible != value { visible = value } }
}

/// SwiftUI hosts are retained across modes. Appearance alone does not prove
/// that a TimelineView is still attached to a visible window.
struct WindowVisibilityReader: NSViewRepresentable {
    let state: WindowVisibilityState
    func makeNSView(context: Context) -> WindowVisibilityProbe { WindowVisibilityProbe() }
    func updateNSView(_ view: WindowVisibilityProbe, context: Context) {
        view.onVisibilityChange = { [weak state] in state?.setVisible($0) }
        view.refresh()
    }
}

final class WindowVisibilityProbe: NSView {
    var onVisibilityChange: ((Bool) -> Void)?
    private var observers: [NSObjectProtocol] = []
    private var visibleObservation: NSKeyValueObservation?
    private var alphaObservation: NSKeyValueObservation?
    private var refreshScheduled = false
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidHide() { super.viewDidHide(); refresh() }
    override func viewDidUnhide() { super.viewDidUnhide(); refresh() }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        visibleObservation = nil
        alphaObservation = nil
        if let window {
            visibleObservation = window.observe(\.isVisible, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.refresh() }
            }
            alphaObservation = window.observe(\.alphaValue, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.refresh() }
            }
            for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification,
                         NSWindow.didDeminiaturizeNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) {
                    [weak self] _ in self?.refresh()
                })
            }
            for name in [NSApplication.didHideNotification, NSApplication.didUnhideNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: NSApp, queue: .main) {
                    [weak self] _ in self?.refresh()
                })
            }
        }
        refresh()
    }
    func refresh() {
        guard !refreshScheduled else { return }
        refreshScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.refreshScheduled = false
            self.onVisibilityChange?(WindowVisibility.isActive(self))
        }
    }
    deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }
}
