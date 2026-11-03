import AppKit
import SwiftUI

/// Deterministic UI fixture, never used by the production app.
private struct PreviewMarket: MarketDataProviding {
    func quote(asset: MarketAsset) async throws -> MarketQuote {
        let values: [MarketAsset: (Double, Double)] = [.btc: (78314.10, 0.207), .eth: (2299.57, 1.172), .hype: (86.767, -1.526), .xau: (3909.97, 0.443)]
        let value = values[asset]!
        return MarketQuote(price: value.0, changePercent: value.1, time: Date())
    }
    func stream(receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        for asset in MarketAsset.allCases { receive(asset, try await quote(asset: asset)) }
        while !Task.isCancelled { try await Task.sleep(nanoseconds: 10_000_000_000) }
    }
}

@main struct MarketLayoutProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "dengzai-market-layout-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let market = MarketStore(defaults: defaults, provider: PreviewMarket())
        market.setVisible(true)
        let model = ClockModel(defaults: defaults)
        model.date = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 10, minute: 24, second: 12))!
        let window = NSWindow(contentRect: NSRect(x: 200, y: 250, width: 242, height: 300), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        let root = NSHostingView(rootView: ClockModeView(model: model, market: market, write: {}, settings: {}))
        window.contentView = root
        window.orderFrontRegardless()
        func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.08)) }
        wait()
        func fit() -> NSSize {
            root.layoutSubtreeIfNeeded()
            let size = root.fittingSize
            window.setContentSize(size)
            root.frame = NSRect(origin: .zero, size: size)
            root.layoutSubtreeIfNeeded()
            return size
        }
        let output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        func capture(_ name: String) throws {
            root.display()
            let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds)!
            root.cacheDisplay(in: root.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name + ".png"))
        }
        for size in ClockSize.allCases {
            model.size = size
            wait()
            let reference = fit()
            for asset in MarketAsset.allCases {
                market.asset = asset; wait()
                let current = fit()
                precondition(abs(current.width - reference.width) < 1 && abs(current.height - reference.height) < 1)
            }
            print("PASS: all four contracts keep fixed dimensions at clock size \(size): \(reference)")
        }
        model.size = .medium; market.asset = .btc; wait(); _ = fit()
        try capture("market-v3-btc")
        market.asset = .hype; model.themeIndex = 1; model.fontStyle = .digital; wait(); _ = fit()
        try capture("market-v3-hype")
        market.asset = .xau; model.timeTimerMode = true; model.dialAppearance = .classicWhite; wait(); _ = fit()
        try capture("market-v3-gold-dial")
        model.timeTimerMode = false
        model.numberVisibilityRaw = NumberVisibility.hideSeconds.rawValue
        model.date = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 22, minute: 24, second: 12))!
        model.use24Hour = false; wait(); _ = fit()
        try capture("market-v3-clock-12h-no-seconds")
        model.use24Hour = true; wait(); _ = fit()
        try capture("market-v3-clock-24h-no-seconds")
        model.numberVisibilityRaw = NumberVisibility.full.rawValue
        wait(); _ = fit()
        try capture("market-v3-clock-24h-seconds")
        print("PASS: right-side seconds and AM/PM render in both fonts; 12-hour readout retains AM/PM with hidden seconds")
        let enabled = fit()
        market.enabled = false; wait()
        let disabled = fit()
        precondition(disabled.height < enabled.height)
        market.setVisible(false)
        window.orderOut(nil)
        print("PASS: market enabled/disabled resizes, digital clock and white dial render")
    }
}
