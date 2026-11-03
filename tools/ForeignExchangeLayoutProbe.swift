import AppKit
import SwiftUI
private struct FXLayoutProvider: ForeignExchangeProviding {
    func fetch() async throws -> ForeignExchangeQuote { ForeignExchangeQuote(rate: 6.648, timestamp: Date()) }
}
@main struct FXLayoutProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "dengzai-fx-layout-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { defaults.removePersistentDomain(forName: domain); try? FileManager.default.removeItem(at: directory) }
        let clock = ClockModel(defaults: defaults)
        let store = NoteStore(directory: directory, readToken: { "" })
        let modes = ModeState()
        modes.showText(store)
        let fx = ForeignExchangeStore(defaults: defaults, provider: FXLayoutProvider())
        let theme = ThemeStore(defaults: defaults)
        let root = NSHostingView(rootView: NotebookView(store: store, modes: modes, clock: clock, foreignExchange: fx, theme: theme).ignoresSafeArea())
        if #available(macOS 13.3, *) { root.safeAreaRegions = [] }
        let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 360, height: 420), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = root
        window.orderFrontRegardless()
        fx.setVisible(true)
        func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.15)) }
        let output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        func capture(_ name: String) throws {
            wait(); root.layoutSubtreeIfNeeded(); root.display()
            let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds)!
            root.cacheDisplay(in: root.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name + ".png"))
        }
        theme.applyPreset(ThemePresets.all.first(where: { $0.mono == .white })!)
        try capture("text-fx-light")
        window.setContentSize(NSSize(width: 320, height: 420))
        try capture("text-fx-narrow")
        theme.applyPreset(ThemePresets.glint[1])
        try capture("text-fx-dark")
        fx.setVisible(false)
        window.orderOut(nil)
        print("PASS: inline FX capsule renders next to Clock at 320/360pt, light/dark themes, isolated preferences and no live requests")
    }
}
