import AppKit
import SwiftUI

/// Offscreen renders of the clock at every instrument rhythm, sound switch included.
@main struct SoundSwitchProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApplication.shared.finishLaunching()
        let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews/sound")
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let domain = "sound-switch-probe-" + UUID().uuidString
        let d = UserDefaults(suiteName: domain)!
        defer { d.removePersistentDomain(forName: domain) }
        for (index, theme) in clockThemes.enumerated() {
          for muted in [false, true] {
            let model = ClockModel(defaults: d)
            model.themeIndex = index
            model.muted = muted
            let view = VStack(spacing: 12) {
                ClockModeView(model: model, write: {}, settings: {})
                Text("窗口底色 · 字色 · 对比").font(.system(size: 13))
                    .foregroundStyle(ThemePalette.glint(theme).ink)
                    .frame(width: 276, height: 42)
                    .background(ThemePalette.glint(theme).paper)
            }
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(origin: .zero, size: host.fittingSize)
            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.contentView = host
            window.orderFrontRegardless()
            for _ in 0..<6 { RunLoop.main.run(until: Date().addingTimeInterval(0.05)); host.layoutSubtreeIfNeeded() }
            host.displayIfNeeded()
            let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: rep)
            // 3x upscale for inspection.
            let scaled = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: rep.pixelsWide * 3, pixelsHigh: rep.pixelsHigh * 3,
                                          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                          colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: scaled)
            rep.draw(in: NSRect(x: 0, y: 0, width: scaled.pixelsWide, height: scaled.pixelsHigh))
            NSGraphicsContext.restoreGraphicsState()
            let url = out.appendingPathComponent("\(index)-\(theme.id)-\(muted ? "off" : "on").png")
            try scaled.representation(using: .png, properties: [:])!.write(to: url)
            print(url.path)
            window.orderOut(nil)
          }
        }
    }
}
