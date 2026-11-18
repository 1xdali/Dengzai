import AppKit
import SwiftUI

/// Renders the notebook and settings page under each clock theme's palette.
@main struct LampWindowProbe {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory); app.finishLaunching()
        let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews/lamp")
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lamp-probe-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = NoteStore(directory: folder, readToken: { "" })
        store.edit(\.body, "今天把时钟的左侧小屏做成了两块，可以轮动。\n\n灯的窗口底色现在偏黄绿，想换掉。")
        let modes = ModeState()
        let suite = "lamp-probe-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let theme = ThemeStore(defaults: defaults)
        let ids = ["lamp", "terminal", "pixel", "silicone", "blueprint", "metal"]
        for id in ids {
            if let preset = ThemePresets.all.first(where: { $0.id == id }) { theme.applyPreset(preset) }
            for (name, root) in [("editor", AnyView(NotebookView(store: store, modes: modes, theme: theme))) ] {
                let host = NSHostingView(rootView: root)
                host.frame = NSRect(x: 0, y: 0, width: 320, height: 420)
                let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                window.isOpaque = false; window.backgroundColor = .clear
                window.contentView = host
                window.orderFrontRegardless()
                for _ in 0..<8 { RunLoop.main.run(until: Date().addingTimeInterval(0.06)); host.layoutSubtreeIfNeeded() }
                host.displayIfNeeded()
                let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
                host.cacheDisplay(in: host.bounds, to: rep)
                let url = out.appendingPathComponent("\(name)-\(id).png")
                try? rep.representation(using: .png, properties: [:])?.write(to: url)
                print(url.path)
                window.orderOut(nil)
            }
        }
        try? FileManager.default.removeItem(at: folder)
    }
}
