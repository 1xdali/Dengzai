import AppKit
import SwiftUI

@MainActor final class NotionFormWindow: NSObject, NSWindowDelegate, AuxiliaryWindowControlling {
    static let shared = NotionFormWindow()
    private var panel: ControlFloatingPanel?
    private let defaults = UserDefaults.standard
    private let frameKey = "notionForm.window.frame.v3"
    var isKey: Bool { panel?.isKeyWindow == true }

    func show(openNotionSettings: @escaping () -> Void = {}) {
        if panel == nil {
            let p = ControlFloatingPanel(
                contentRect: NSRect(x: 0, y: 0, width: 380, height: 468),
                styleMask: [.borderless, .resizable, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.minSize = NSSize(width: 360, height: 420)
            p.maxSize = NSSize(width: 720, height: 920)
            p.title = L("表格速记 · 灯仔")
            p.isReleasedWhenClosed = false
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.hidesOnDeactivate = false
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.isMovableByWindowBackground = true
            p.delegate = self
            p.cancel = { [weak self] in self?.hide() }
            let host = NSHostingView(rootView: NotionFormView(
                store: .shared,
                openNotionSettings: { [weak self] in self?.hide(); openNotionSettings() },
                close: { [weak self] in self?.hide() }
            ))
            host.autoresizingMask = [.width, .height]
            host.wantsLayer = true
            host.layer?.cornerRadius = 18
            host.layer?.cornerCurve = .continuous
            host.layer?.masksToBounds = true
            p.contentView = host
            let saved = defaults.string(forKey: frameKey).map(NSRectFromString)
            let area = NSScreen.screens.first { s in saved.map { s.visibleFrame.intersects($0) } ?? false }?.visibleFrame
                ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
            let size: NSSize = if let saved, saved.height >= 420 { NSSize(width: max(saved.width, 360), height: saved.height) } else { NSSize(width: 380, height: 468) }
            let origin = saved?.origin ?? NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2)
            let frame = NSRect(
                x: max(area.minX, min(origin.x, area.maxX - size.width)),
                y: max(area.minY, min(origin.y, area.maxY - size.height)),
                width: min(size.width, area.width),
                height: min(size.height, area.height)
            )
            p.setFrame(frame, display: false)
            panel = p
        }
        NotionFormStore.shared.refreshTokenState()
        panel?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func toggle(openNotionSettings: @escaping () -> Void = {}) {
        if panel?.isVisible == true { hide() } else { show(openNotionSettings: openNotionSettings) }
    }

    func hide() { panel?.orderOut(nil) }

    func closeIfKey() -> Bool {
        guard isKey else { return false }
        hide()
        return true
    }

    func unload() async {
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
    }

    func windowDidMove(_ notification: Notification) {
        if let panel { defaults.set(NSStringFromRect(panel.frame), forKey: frameKey) }
    }

    func windowDidResize(_ notification: Notification) {
        if let panel { defaults.set(NSStringFromRect(panel.frame), forKey: frameKey) }
    }
}
