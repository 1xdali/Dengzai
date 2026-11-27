import AppKit
import Combine
import Foundation

private final class AmbientLightPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor final class AmbientLightWindow: NSObject, NSWindowDelegate {
    static let shared = AmbientLightWindow()
    static var accessibilityTitle: String { L("生命微光 · 灯仔") }

    private(set) var panel: NSPanel?
    private var metalView: AmbientLightMetalView?
    private var subscriptions = Set<AnyCancellable>()
    private var screenObserver: NSObjectProtocol?
    private var appHideObserver: NSObjectProtocol?
    private var appUnhideObserver: NSObjectProtocol?
    private var active = false
    private var isInstalled = false

    private let store = AmbientLightStore.shared

    func sync(installed: Bool) {
        isInstalled = installed
        if installed {
            bindObserversIfNeeded()
            store.start()
            updateVisibility()
        } else {
            hideAndPause()
            store.stop()
        }
    }

    func toggleEnabled() {
        guard isInstalled else { return }
        store.enabled.toggle()
        updateVisibility()
    }

    func showIfInstalled() {
        guard isInstalled else { return }
        if !store.enabled { store.enabled = true }
        updateVisibility()
    }

    func unload() async {
        isInstalled = false
        hideAndPause()
        AmbientLightAudio.shared.stopAndTearDown()
        tearDownPanel()
        store.stop()
        subscriptions.removeAll()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver); self.screenObserver = nil }
        if let appHideObserver { NotificationCenter.default.removeObserver(appHideObserver); self.appHideObserver = nil }
        if let appUnhideObserver { NotificationCenter.default.removeObserver(appUnhideObserver); self.appUnhideObserver = nil }
    }

    func shutdown() {
        hideAndPause()
        AmbientLightAudio.shared.stopAndTearDown()
        store.stop()
    }

    private func bindObserversIfNeeded() {
        guard subscriptions.isEmpty else { return }

        store.$enabled.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateVisibility() }
        }.store(in: &subscriptions)

        store.$isSuspended.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateRenderState() }
        }.store(in: &subscriptions)

        store.$anchorNormalized.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.metalView?.isDragging != true else { return }
                self.repositionPanelToSavedAnchor()
            }
        }.store(in: &subscriptions)

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.repositionPanelToSavedAnchor()
                self?.metalView?.screenDidChange()
            }
        }

        appHideObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didHideNotification,
            object: NSApp,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateRenderState() }
        }

        appUnhideObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didUnhideNotification,
            object: NSApp,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateRenderState() }
        }
    }

    private func updateVisibility() {
        let shouldShow = isInstalled && store.enabled
        if shouldShow {
            let panel = self.panel ?? makePanel()
            panel.title = Self.accessibilityTitle
            panel.setAccessibilityLabel(Self.accessibilityTitle)
            repositionPanelToSavedAnchor()
            panel.orderFrontRegardless()
            active = true
            updateRenderState()
        } else {
            hideAndPause()
        }
    }

    private func hideAndPause() {
        active = false
        metalView?.setRenderingActive(false)
        panel?.orderOut(nil)
    }

    private func tearDownPanel() {
        metalView?.setRenderingActive(false)
        panel?.close()
        panel?.contentView = nil
        metalView = nil
        panel = nil
    }

    private func updateRenderState() {
        guard let panel, let metalView else { return }
        let visible = active
            && !store.isSuspended
            && panel.isVisible
            && panel.occlusionState.contains(.visible)
        metalView.setRenderingActive(visible)
    }

    private func makePanel() -> NSPanel {
        let size = AmbientLightMetalView.canvasSize
        let panel = AmbientLightPanel(
            contentRect: NSRect(x: 0, y: 0, width: size, height: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = Self.accessibilityTitle
        panel.setAccessibilityLabel(Self.accessibilityTitle)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.delegate = self

        let view = AmbientLightMetalView(store: store)
        view.onDragPositionChanged = { [weak self] center in
            self?.movePanel(toCenter: center)
        }
        view.onDragFinished = { [weak self] center in
            self?.persistAnchor(forCenter: center)
        }
        view.onHitTestActiveChanged = { [weak panel] interactive in
            guard let panel else { return }
            let ignore = !interactive
            if panel.ignoresMouseEvents != ignore {
                panel.ignoresMouseEvents = ignore
            }
        }

        panel.contentView = view
        self.panel = panel
        self.metalView = view
        return panel
    }

    private func targetScreen(for point: NSPoint? = nil) -> NSScreen? {
        if let point, let match = NSScreen.screens.first(where: { $0.frame.contains(point) }) {
            return match
        }
        return panel?.screen ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func repositionPanelToSavedAnchor() {
        guard panel != nil, let screen = targetScreen() else { return }
        let area = screen.visibleFrame
        let anchor = store.anchorNormalized
        let centerX = area.minX + area.width * anchor.x
        let centerY = area.minY + area.height * anchor.y
        movePanel(toCenter: NSPoint(x: centerX, y: centerY), within: area)
    }

    private func movePanel(toCenter center: NSPoint, within explicitArea: NSRect? = nil) {
        guard let panel else { return }
        let area = explicitArea ?? targetScreen(for: center)?.visibleFrame ?? NSScreen.main?.visibleFrame
        let size = panel.frame.size
        var origin = NSPoint(x: center.x - size.width / 2, y: center.y - size.height / 2)
        if let area {
            let inset: CGFloat = 18
            let minX = area.minX - size.width / 2 + inset
            let maxX = area.maxX - size.width / 2 - inset
            let minY = area.minY - size.height / 2 + inset
            let maxY = area.maxY - size.height / 2 - inset
            origin.x = min(max(origin.x, minX), max(minX, maxX))
            origin.y = min(max(origin.y, minY), max(minY, maxY))
        }
        panel.setFrameOrigin(origin)
    }

    private func persistAnchor(forCenter center: NSPoint) {
        guard let screen = targetScreen(for: center) else { return }
        let area = screen.visibleFrame
        guard area.width > 1, area.height > 1 else { return }
        let nx = min(max((center.x - area.minX) / area.width, 0.02), 0.98)
        let ny = min(max((center.y - area.minY) / area.height, 0.02), 0.98)
        store.anchorNormalized = CGPoint(x: nx, y: ny)
    }

    // MARK: - NSWindowDelegate

    func windowDidChangeOcclusionState(_ notification: Notification) {
        updateRenderState()
    }

    func windowDidChangeScreen(_ notification: Notification) {
        metalView?.screenDidChange()
    }
}
