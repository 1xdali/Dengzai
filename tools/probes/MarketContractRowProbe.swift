import AppKit
import SwiftUI

/// Screenshot of the companion pair row and the clock pair capsules, for checking their spacing.
@main struct MarketContractRowProbe {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let suite = "contract-row-probe-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = MarketStore(defaults: defaults)
        let symbol = CommandLine.arguments.dropFirst().first ?? "XRP"
        NotchPreferences.shared.marketAsset = MarketAsset(rawValue: symbol) ?? .btc
        store.setClockAssets([.btc, .eth, MarketAsset(rawValue: "XRP") ?? .sol])
        let host = NSHostingView(rootView: VStack(alignment: .leading, spacing: 16) {
            CompanionMarketSettings(palette: .mono(.white), store: store)
            SettingsCard { ClockContractSettings(store: store) }
        }.padding(20).frame(width: 640).background(SettingsMetrics.page))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFront(nil)
        for _ in 0..<5 { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); host.layoutSubtreeIfNeeded(); window.displayIfNeeded() }
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        let url = URL(fileURLWithPath: ".build/previews/settings/contract-row.png")
        try rep.representation(using: .png, properties: [:])!.write(to: url)
        print(url.path)
    }
}
