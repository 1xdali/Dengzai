import AppKit
import SwiftUI

/// Independent floating compact aquarium window. Shares the live simulation with the full world
/// and the Notch dropdown, remembers its placement, and releases the SpriteKit view when hidden.
@MainActor final class WaterDropPlanetFloatingController: NSObject, NSWindowDelegate, AuxiliaryWindowControlling {
    static let shared = WaterDropPlanetFloatingController()
    static var title: String { L("水滴星球 · 灯仔") }
    static let frameKey = "waterDrop.floating.frame"
    static let size = NSSize(width: 560, height: WaterDropPlanetCompactView.floatingHeight)

    private(set) var panel: ControlFloatingPanel?
    private let defaults: UserDefaults

    var isVisible: Bool { panel?.isVisible == true }
    var isKey: Bool { panel?.isKeyWindow == true }

    init(defaults: UserDefaults = UserDefaults(suiteName: WaterDropPlanetPreferences.defaultSuite) ?? .standard) {
        self.defaults = defaults
        super.init()
    }

    func toggle() {
        if isVisible { hide() } else { show() }
    }

    func show() {
        PlanetStore.shared.prepare()
        let panel = self.panel ?? makePanel()
        if panel.contentView == nil || !(panel.contentView is NSHostingView<WaterDropPlanetFloatingContent>) {
            let host = NSHostingView(rootView: WaterDropPlanetFloatingContent(
                close: { [weak self] in self?.hide() },
                openSettings: { [weak self] in
                    self?.hide()
                    (NSApp.delegate as? AppDelegate)?.showPreferences(.waterDrop)
                },
                openWorld: { [weak self] in
                    self?.hide()
                    WaterDropPlanetWindow.shared.show()
                }
            ))
            host.frame = NSRect(origin: .zero, size: Self.size)
            host.autoresizingMask = [.width, .height]
            host.wantsLayer = true
            host.layer?.cornerRadius = 14
            host.layer?.masksToBounds = true
            panel.contentView = host
        }
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        guard let panel else { return }
        panel.orderOut(nil)
        panel.contentView = nil
    }

    func closeIfKey() -> Bool {
        guard isKey else { return false }
        hide()
        return true
    }

    private func makePanel() -> ControlFloatingPanel {
        let p = ControlFloatingPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                                     styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.title = Self.title
        p.isReleasedWhenClosed = false
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isMovableByWindowBackground = true
        p.appearance = NSAppearance(named: .darkAqua)
        p.delegate = self
        p.cancel = { [weak self] in self?.hide() }
        let saved = defaults.string(forKey: Self.frameKey).map(NSRectFromString)
        let area = NSScreen.screens.first { screen in saved.map { screen.visibleFrame.intersects($0) } ?? false }?.visibleFrame
            ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        p.setFrame(Self.placed(size: Self.size, saved: saved, area: area), display: false)
        panel = p
        return p
    }

    static func placed(size: NSSize, saved: NSRect?, area: NSRect) -> NSRect {
        let defaultOrigin = NSPoint(x: area.midX - size.width / 2, y: area.maxY - size.height - 64)
        let origin = saved.map { NSPoint(x: $0.minX, y: $0.maxY - size.height) } ?? defaultOrigin
        return NSRect(x: max(area.minX, min(origin.x, area.maxX - size.width)),
                      y: max(area.minY, min(origin.y, area.maxY - size.height)),
                      width: size.width, height: size.height)
    }

    func windowDidMove(_ notification: Notification) {
        if let panel { defaults.set(NSStringFromRect(panel.frame), forKey: Self.frameKey) }
    }
}

private struct WaterDropPlanetFloatingContent: View {
    let close: () -> Void
    let openSettings: () -> Void
    let openWorld: () -> Void

    var body: some View {
        WaterDropPlanetCompactView(width: WaterDropPlanetFloatingController.size.width,
                                   surface: .floating,
                                   openSettings: openSettings,
                                   openWorld: openWorld,
                                   close: close)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PlanetPalette.bevelLight.opacity(0.65), lineWidth: 1.2).allowsHitTesting(false))
            .preferredColorScheme(.dark)
    }
}
