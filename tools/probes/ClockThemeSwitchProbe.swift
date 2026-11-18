import AppKit
import SwiftUI
import QuartzCore

private struct ThemeProbeMarket: MarketDataProviding {
    func quote(asset: MarketAsset) async throws -> MarketQuote { throw CancellationError() }
    func stream(receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        for (index, asset) in MarketAsset.allCases.enumerated() {
            receive(asset, MarketQuote(price: [98_233.1, 3_811.4, 47.23, 4_010.2][index], changePercent: Double(index) - 1.35, time: Date()))
        }
        try await Task.sleep(nanoseconds: 60_000_000_000)
    }
}

@main struct ClockThemeSwitchProbe {
    @MainActor static func main() {
        setbuf(stdout, nil)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()

        let suite = "dengzai.clock-theme-probe.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = ClockModel(defaults: defaults)
        let pixelStart = CommandLine.arguments.contains("--pixel-start")
        if pixelStart { model.themeIndex = clockThemes.firstIndex { $0.id == "pixel" }! }
        model.screenContentRaw = ClockScreenContent.flight.rawValue
        let hasMarket = !CommandLine.arguments.contains("--without-market")
        let market = MarketStore(defaults: defaults, provider: ThemeProbeMarket())
        if hasMarket { market.setVisible(true) }
        defer { market.setVisible(false) }
        let settingsMode = CommandLine.arguments.contains("--settings")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("theme-switch-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let preferences = PreferencesController(store: NoteStore(directory: directory, readToken: { "" }), model: model,
                                                market: hasMarket ? market : nil, frameAutosaveName: nil)
        let host = ClockHostingView(rootView: ClockModeView(model: model, market: hasMarket ? market : nil, write: {}, settings: {}),
                                    cabinetColor: { model.theme.instrument.shell[0] })
        let window = DengzaiPanel(contentRect: NSRect(x: -1600, y: 100, width: 284, height: hasMarket ? 163 : 136), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.backgroundColor = NSColor(calibratedWhite: 0.8, alpha: 0.01)
        window.orderFrontRegardless()
        if settingsMode { preferences.show(page: .clock) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        let quoteDeadline = Date().addingTimeInterval(3)
        while hasMarket && market.quotes.count < MarketAsset.allCases.count && Date() < quoteDeadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        precondition(!hasMarket || market.quotes.count == MarketAsset.allCases.count, "Synthetic ticker quotes did not arrive")
        if settingsMode { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }

        func find<Native: NSView>(_ type: Native.Type, in view: NSView) -> Native? {
            if let match = view as? Native { return match }
            return view.subviews.lazy.compactMap { find(type, in: $0) }.first
        }
        var oldTicker = find(ClockMarketStripView.self, in: host)
        var oldPlane = find(EfficientFlightIconView.self, in: host)
        precondition(!hasMarket || oldTicker != nil)
        precondition(oldPlane != nil)
        let originalFrame = window.frame
        let originalSize = host.fittingSize
        var tickerReplacements = 0
        var planeReplacements = 0

        var samples: [(theme: String, milliseconds: Double)] = []
        let sequence = pixelStart ? [0, 4, 0, 1, 2, 3, 4, 5, 0] : Array(clockThemes.indices.dropFirst()) + [0, 5, 1, 4, 2, 3, 0]
        for index in sequence {
            let start = ProcessInfo.processInfo.systemUptime
            model.themeIndex = index
            let appearance: NSAppearance.Name = ThemePalette.glint(model.theme).isDark ? .darkAqua : .aqua
            if window.appearance?.name != appearance { window.appearance = NSAppearance(named: appearance) }
            host.needsDisplay = true
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            CATransaction.flush()
            if settingsMode {
                RunLoop.current.run(until: Date().addingTimeInterval(0.001))
                for visible in app.windows where visible.isVisible {
                    visible.contentView?.layoutSubtreeIfNeeded()
                    visible.displayIfNeeded()
                }
                CATransaction.flush()
            }
            samples.append((model.theme.id, (ProcessInfo.processInfo.systemUptime - start) * 1000))
            print(String(format: "Switch to %@: %.2f ms", model.theme.id, samples.last!.milliseconds))
            let nextTicker = find(ClockMarketStripView.self, in: host)
            let nextPlane = find(EfficientFlightIconView.self, in: host)
            if oldTicker !== nextTicker { tickerReplacements += 1 }
            if oldPlane !== nextPlane { planeReplacements += 1 }
            oldTicker = nextTicker
            oldPlane = nextPlane
            precondition(window.contentView === host && window.frame == originalFrame && host.fittingSize == originalSize)
            precondition(model.theme.id == clockThemes[index].id)
            precondition(defaults.string(forKey: "instrumentTheme") == clockThemes[index].id)
        }

        let times = samples.sorted { $0.milliseconds < $1.milliseconds }
        let slowest = times.last!
        print(String(format: "Desktop theme switch (ticker %@): median %.2f ms, max %.2f ms (%@); remounts: ticker %d, plane %d",
                     hasMarket ? "on" : "off", times[times.count / 2].milliseconds, slowest.milliseconds, slowest.theme, tickerReplacements, planeReplacements))
        precondition(tickerReplacements == 0 && planeReplacements == 0, "Theme changes must keep the live screen views mounted")
        window.orderOut(nil)
        preferences.dismiss()
    }
}
