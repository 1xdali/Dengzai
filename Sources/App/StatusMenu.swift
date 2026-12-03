import AppKit
import SwiftUI

@MainActor enum StatusMenuArtwork {
    private static var cache: [PreferencesPage: NSImage] = [:]
    private static var notionFormCached: NSImage?

    static func icon(for page: PreferencesPage) -> NSImage? {
        if let cached = cache[page] { return cached }
        let side: CGFloat = 17
        let view = SettingsSidebarArtwork(page: page)
            .scaleEffect(side / SettingsMetrics.sidebarIcon)
            .frame(width: side, height: side)
        let renderer = ImageRenderer(content: view)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        guard let cgImage = renderer.cgImage else { return nil }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: side, height: side))
        image.isTemplate = false
        cache[page] = image
        return image
    }

    static func notionFormIcon() -> NSImage? {
        if let notionFormCached { return notionFormCached }
        let side: CGFloat = 17
        let view = NotionFormTileArtwork()
            .scaleEffect(side / SettingsMetrics.sidebarIcon)
            .frame(width: side, height: side)
        let renderer = ImageRenderer(content: view)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        guard let cgImage = renderer.cgImage else { return nil }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: side, height: side))
        image.isTemplate = false
        notionFormCached = image
        return image
    }

    static func sectionHeader(_ title: String) -> NSMenuItem {
        if #available(macOS 14.0, *) {
            return NSMenuItem.sectionHeader(title: title)
        }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }
}
