import AppKit
import SwiftUI

/// Offscreen screenshots of the independent settings window, one PNG per page.
/// Scroll content is cached separately because the window frame cache skips it.
@main struct SettingsPreviewProbe {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews/settings")
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dz-settings-probe-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = NoteStore(directory: folder, readToken: { "" })
        if ProcessInfo.processInfo.environment["PROBE_SERVICE"] == "apple" { try? store.setService(.appleNotes) }
        let controller = PreferencesController(store: store, model: ClockModel(), market: nil)
        if CommandLine.arguments.contains("theme") {
            let model = ThemeOrbModel()
            model.availableHeight = 2000
            let host = NSHostingView(rootView: ThemePickerPopover(theme: ThemeStore.shared, model: model))
            host.frame = NSRect(x: 0, y: 0, width: 372, height: 900)
            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            for _ in 0..<10 { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); host.layoutSubtreeIfNeeded() }
            host.setFrameSize(NSSize(width: 372, height: min(model.contentHeight, 900)))
            window.setContentSize(host.frame.size)
            for _ in 0..<10 { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); window.displayIfNeeded() }
            let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: rep)
            let url = out.appendingPathComponent(ProcessInfo.processInfo.environment["PROBE_NAME"] ?? "theme.png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print(url.path)
            return
        }
        let pages = CommandLine.arguments.count > 1 ? CommandLine.arguments.dropFirst().compactMap { a in PreferencesPage.allCases.first { "\($0)" == a } } : PreferencesPage.allCases
        let width = Double(ProcessInfo.processInfo.environment["PROBE_W"] ?? "") ?? 900
        let height = Double(ProcessInfo.processInfo.environment["PROBE_H"] ?? "") ?? 660
        for page in pages {
            controller.show(page: page)
            guard let window = NSApp.windows.first(where: { $0.title == "灯仔设置" }) else { fatalError("no window") }
            window.setFrame(NSRect(x: 80, y: 80, width: width, height: height), display: true)
            for _ in 0..<15 { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); window.displayIfNeeded() }
            guard let frameView = window.contentView?.superview else { fatalError("no frame view") }
            frameView.layoutSubtreeIfNeeded()
            let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds)!
            frameView.cacheDisplay(in: frameView.bounds, to: rep)
            var scrolls: [NSScrollView] = []
            func collect(_ v: NSView) { if let s = v as? NSScrollView { scrolls.append(s) }; v.subviews.forEach(collect) }
            collect(frameView)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            for s in scrolls {
                guard let doc = s.documentView else { continue }
                let visible = doc.visibleRect
                guard visible.width > 0, visible.height > 0, let docRep = doc.bitmapImageRepForCachingDisplay(in: visible) else { continue }
                doc.cacheDisplay(in: visible, to: docRep)
                let image = NSImage(size: visible.size); image.addRepresentation(docRep)
                let dest = s.contentView.convert(s.contentView.bounds, to: frameView)
                image.draw(in: dest)
            }
            NSGraphicsContext.restoreGraphicsState()
            let url = out.appendingPathComponent("\(page).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print(url.path)
        }
        try? FileManager.default.removeItem(at: folder)
    }
}
