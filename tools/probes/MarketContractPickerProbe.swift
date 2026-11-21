import AppKit
import SwiftUI

/// Screenshot of the pair picker sheet: `[query]`, offline so it shows the shortcut list or manual entry.
@main struct MarketContractPickerProbe {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let suite = "contract-picker-probe-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = MarketStore(defaults: defaults)
        store.networkAllowed = CommandLine.arguments.contains("--online")
        let host = NSHostingView(rootView: MarketContractPicker(store: store, excluding: []) { _ in })
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFront(nil)
        for _ in 0..<30 { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); host.layoutSubtreeIfNeeded(); window.displayIfNeeded() }
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        let url = URL(fileURLWithPath: ".build/previews/settings/contract-picker.png")
        try rep.representation(using: .png, properties: [:])!.write(to: url)
        print(url.path)
    }
}
