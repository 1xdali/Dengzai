import AppKit
import SwiftUI

@main struct SnakePanelProbe {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory); app.finishLaunching()
        let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews/snake")
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let tracker = HissoryTracker()
        let host = NSHostingView(rootView: HissoryContentView(tracker: tracker))
        host.frame = NSRect(x: 0, y: 0, width: 260, height: 450)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isOpaque = false; window.backgroundColor = .clear
        window.contentView = host
        window.orderFrontRegardless()
        for _ in 0..<10 { RunLoop.main.run(until: Date().addingTimeInterval(0.06)); host.layoutSubtreeIfNeeded() }
        host.displayIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        let url = out.appendingPathComponent("panel.png")
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        print(url.path)
        window.orderOut(nil)
    }
}
