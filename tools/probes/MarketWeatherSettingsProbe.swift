import AppKit
import ApplicationServices
import SwiftUI

private struct ProbeMarket: MarketDataProviding {
    static let sol = MarketAsset.sol
    static let nvda = MarketAsset(symbol: "NVDAUSDT")!
    static let qqq = MarketAsset(symbol: "QQQUSDT")!
    static let lobster = MarketAsset(symbol: "龙虾USDT")!
    func contracts() async throws -> [MarketAsset] {
        MarketAsset.catalogShortcuts + (0..<40).map { MarketAsset(rawValue: "FIXTURE\($0)")! } + [Self.nvda, Self.qqq, Self.lobster]
    }
    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        for asset in assets { receive(asset, MarketQuote(price: 139.12, changePercent: 2.4, time: Date())) }
        try await Task.sleep(nanoseconds: 60_000_000_000)
    }
}

private actor ProbeWeather: WeatherProviding {
    let city = WeatherCity(id: 1796236, name: "上海", latitude: 31.22, longitude: 121.46, admin1: "上海市", country: "中国")
    private(set) var currentCalls = 0
    func search(_ name: String) async throws -> [WeatherCity] { name == "Shanghai" ? [city] : [] }
    func current(_ city: WeatherCity) async throws -> WeatherReading {
        currentCalls += 1
        return WeatherReading(temperature: 18.4, code: 2, isDay: 1)
    }
}

private final class ProbeWindow: NSWindow {
    // Headless/locked user sessions may not expose a physically visible window.
    // Keep the existing native visibility reader and supply that one input only.
    var testOcclusion: OcclusionState?
    override var occlusionState: OcclusionState { testOcclusion ?? super.occlusionState }
}

@main struct MarketWeatherSettingsProbe {
    @MainActor static func main() async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let domain = "market-weather-ui-\(UUID())"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let market = MarketStore(defaults: defaults, provider: ProbeMarket())
        let preferences = NotchPreferences(defaults: defaults)
        let provider = ProbeWeather()
        let weather = WeatherStore(defaults: defaults, provider: provider)
        let model = ClockModel(defaults: defaults)
        model.showsFlightDisplay = true
        let palette = ThemePalette.mono(.white)
        let window = ProbeWindow(contentRect: CGRect(x: 90, y: 130, width: 540, height: 630), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.center()
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        let output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/custom-market-weather")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        func wait() async { try? await Task.sleep(nanoseconds: 360_000_000) }
        func show<V: View>(_ view: V) async {
            let host = NSHostingView(rootView: view)
            host.sizingOptions = []
            window.contentView = host
            window.setContentSize(NSSize(width: 540, height: 630))
            await wait()
        }
        func value(_ node: NSObject, _ key: String) -> Any? {
            node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil
        }
        func nodes(_ node: NSObject) -> [NSObject] {
            [node] + ((value(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap(nodes)
        }
        func label(_ node: NSObject) -> String {
            let fields = ["accessibilityTitle", "accessibilityLabel", "accessibilityValue", "accessibilityPlaceholderValue"]
            return fields.compactMap { value(node, $0) as? String }.joined(separator: " | ")
        }
        func surface() -> NSWindow { window.attachedSheet ?? window }
        func press(_ name: String) async {
            let selector = NSSelectorFromString("accessibilityPerformPress")
            let all = nodes(surface())
            guard let node = all.first(where: { value($0, "accessibilityRole") as? String == "AXButton" && label($0).contains(name) && $0.responds(to: selector) }) else {
                fatalError("Missing button \(name): \(all.map(label))")
            }
            typealias Press = @convention(c) (AnyObject, Selector) -> Bool
            precondition(unsafeBitCast(node.method(for: selector), to: Press.self)(node, selector), "Could not activate \(name)")
            await wait()
        }
        func type(_ text: String) async {
            let all = nodes(surface())
            guard let field = all.first(where: { value($0, "accessibilityRole") as? String == "AXTextField" && $0.responds(to: NSSelectorFromString("setAccessibilityValue:")) }) else {
                fatalError("No search field: \(all.map(label))")
            }
            if let editor = surface().firstResponder as? NSTextView, editor.isFieldEditor {
                editor.insertText(text, replacementRange: NSRange(location: 0, length: (editor.string as NSString).length))
            } else {
                field.setValue(text, forKey: "accessibilityValue")
            }
            await wait()
        }
        func capture(_ name: String) throws {
            guard let view = surface().contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fatalError("No screenshot surface for \(name)") }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name + ".png"))
        }

        await show(CompanionMarketSettings(palette: palette, store: market, preferences: preferences).padding(20))
        await press("更换")
        let initial = nodes(surface()).map(label)
        precondition(initial.contains { $0.contains("热门交易对") })
        precondition(!initial.contains { $0.contains("FIXTURE") || $0.contains("个可选交易对") })
        try capture("contract-picker-popular")
        await type("USDT")
        let broadSearch = nodes(surface()).map(label)
        precondition(broadSearch.contains { $0.contains("47 个匹配结果") }, "Broad search must include the whole catalog: \(broadSearch.prefix(18))")
        await type("英伟达")
        try capture("contract-picker-nvda")
        await press("NVDAUSDT")
        precondition(preferences.marketAsset == ProbeMarket.nvda)
        try capture("companion-nvda-selected")
        let marks = ImageRenderer(content: HStack(spacing: 8) {
            ForEach([ProbeMarket.nvda, MarketAsset(rawValue: "BNB")!, MarketAsset(rawValue: "XRP")!,
                     MarketAsset(rawValue: "DOGE")!, ProbeMarket.qqq]) { asset in
                NotchPixelAssetIcon(asset: asset, size: 17)
            }
        }.padding(8).background(.black))
        marks.scale = 4
        let markPixels = NSBitmapImageRep(cgImage: marks.cgImage!)
        try markPixels.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("selected-market-marks.png"))
        // The first rendered mark should contain both the NVIDIA green face and white logo pixels.
        var green = 0, white = 0
        for y in 32..<100 {
            for x in 32..<100 {
                guard let color = markPixels.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                if color.greenComponent > color.redComponent + 0.08 && color.blueComponent < 0.25 { green += 1 }
                if min(color.redComponent, color.greenComponent, color.blueComponent) > 0.85 { white += 1 }
            }
        }
        precondition(green > 200 && white > 100, "NVDA selected without readable logo pixels: \(green), \(white)")
        await press("更换")
        await type("SOL")
        try capture("contract-picker")
        await press("SOLUSDT")
        precondition(preferences.marketAsset == ProbeMarket.sol)
        await show(CompanionMarketLabel(asset: ProbeMarket.sol, price: 139.12)
            .foregroundStyle(.white).padding(12).background(.black))
        let companionText = nodes(window).map(label)
        precondition(companionText.contains { $0.contains("139.12") } && !companionText.contains { $0.contains("SOL") })
        let companion = ImageRenderer(content: CompanionMarketLabel(asset: ProbeMarket.sol, price: 139.12)
            .foregroundStyle(.white).padding(.horizontal, 10).background(.black))
        companion.scale = 3
        let bitmap = NSBitmapImageRep(cgImage: companion.cgImage!)
        try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("companion-sol.png"))
        print("PASS: SOL selected; companion has a pixel mark and price without the symbol's name")

        await show(SettingsSection(title: "合约行情", palette: palette) { ClockContractSettings(store: market) }
            .padding(20).frame(maxHeight: .infinity, alignment: .top).background(SettingsMetrics.page))
        await press("添加")
        await type("纳指100")
        await press("QQQUSDT")
        precondition(market.clockAssets.last == ProbeMarket.qqq)
        let qqqRenderer = ImageRenderer(content: NotchPixelAssetIcon(asset: ProbeMarket.qqq, size: 17))
        qqqRenderer.scale = 4
        let qqqPixels = NSBitmapImageRep(cgImage: qqqRenderer.cgImage!)
        var blue = 0, mountain = 0
        for y in 0..<qqqPixels.pixelsHigh {
            for x in 0..<qqqPixels.pixelsWide {
                guard let color = qqqPixels.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                if color.blueComponent > 0.55 && max(color.redComponent, color.greenComponent) < 0.35 { blue += 1 }
                if color.alphaComponent > 0.8 && min(color.redComponent, color.greenComponent, color.blueComponent) > 0.8 { mountain += 1 }
            }
        }
        precondition(blue > 500 && mountain > 200, "QQQ must render the blue and white Invesco artwork")
        await press("移除 QQQUSDT")
        await press("添加")
        await type("龙虾")
        await press("龙虾USDT")
        precondition(market.clockAssets.last == ProbeMarket.lobster)
        let lobsterURL = BinanceMarketArtwork.url(for: ProbeMarket.lobster)
        precondition(lobsterURL?.host == "bin.bnbstatic.com" && lobsterURL?.lastPathComponent == "9435A410DC80F6E32878F88BBA73330B.png")
        await press("移除 龙虾USDT")
        print("PASS: selected QQQ renders the blue Invesco mark; 龙虾 is searchable and resolves to its Binance CDN artwork")
        await press("添加")
        await type("sol/usdt")
        await press("SOLUSDT")
        precondition(market.clockAssets == MarketAsset.presets + [ProbeMarket.sol])
        try capture("clock-contract-capsules")
        let removeButtons = nodes(window).filter { label($0).contains("移除 ") }
        let rows = removeButtons.compactMap { (value($0, "accessibilityFrame") as? NSValue)?.rectValue.midY }
        precondition(!rows.isEmpty && rows.contains { y in rows.filter { abs($0 - y) < 2 }.count > 1 }, "Contracts must share capsule rows: \(rows), \(removeButtons.map(label))")
        for asset in MarketAsset.presets { await press("移除 " + asset.symbol) }
        precondition(market.clockAssets == [ProbeMarket.sol])
        market.setVisible(true)
        print("PASS: clock added custom contract and removed presets while retaining one configured symbol")

        let installed: Set<String> = ["flight", "hissory"]
        await show(ClockSettingsView(model: model, market: market, weather: weather, installedPluginsOverride: installed, palette: palette))
        await press("天气 | 显示所选城市")
        precondition(model.screenContent == .weather)
        await press("选择")
        await type("Shanghai")
        await press("搜索")
        await press("上海")
        precondition(weather.city?.name == "上海" && weather.reading == nil)
        let settingsOpened = Counter()
        let tracker = HissoryTracker()
        let now = Date()
        let session = HissorySession(app: "Safari", bundle: "com.apple.Safari", start: now, end: now.addingTimeInterval(3900))
        tracker.apply(HissoryPluginState(history: nil, today: [session], date: now, current: "Safari",
            bundle: session.bundle, idle: false, mood: .roaming, currentSession: session,
            previousSession: nil, loading: false, error: nil))
        let root = ClockModeView(model: model, market: market, weather: weather, installedPluginsOverride: installed, hissory: tracker, write: {}, settings: { settingsOpened.count += 1 })
        await show(root)
        window.setContentSize(NSSize(width: 284, height: 171))
        window.center()
        window.orderFrontRegardless()
        await wait()
        if !window.occlusionState.contains(.visible) {
            precondition(weather.reading == nil)
            print("INFO: WindowServer reports the probe occluded; simulating a visible occlusion event.")
            window.testOcclusion = .visible
            NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: window)
        }
        for _ in 0..<10 {
            if weather.reading != nil { break }
            await wait()
        }
        let text = nodes(window).map(label)
        precondition(text.contains { $0.contains("天气") && $0.contains("18") && $0.contains("上海") }, "Weather screen not populated (frame: \(window.frame), visible: \(window.isVisible), occlusion: \(window.occlusionState.rawValue), hidden: \(app.isHidden)): \(text)")
        precondition(text.contains { $0.contains("SOL") && $0.contains("139.12") }, "Custom contract did not reach clock ticker: \(text)")
        await press("天气")
        precondition(settingsOpened.count == 1)
        let readingCalls = await provider.currentCalls
        precondition(readingCalls == 1)
        await wait()
        try capture("clock-weather")
        model.themeIndex = clockThemes.firstIndex { $0.instrument.isPixel }!
        await wait()
        try capture("clock-weather-pixel")
        await show(ClockSettingsView(model: model, weather: weather, installedPluginsOverride: installed, palette: palette))
        await press("轮动")
        precondition(model.screenContent == .alternate)
        await show(root)
        let hour = Calendar.current.dateInterval(of: .hour, for: Date())!.start
        for (minute, face) in ["专注航程", "时间小蛇", "天气"].enumerated() {
            model.date = hour.addingTimeInterval(Double(minute * 60))
            try await Task.sleep(nanoseconds: 520_000_000)
            let visible = nodes(window).map(label)
            precondition(visible.contains { $0.hasPrefix(face) }, "Rotation omitted \(face)")
            if face == "时间小蛇" {
                precondition(visible.contains { $0.hasPrefix(face) && $0.contains("1h 5m") && $0.contains("Safari") })
                try capture("clock-snake-pixel")
            }
        }
        let callsAfterRotation = await provider.currentCalls
        precondition(callsAfterRotation == 1)
        print("PASS: weather can be selected with both plugins installed; themes switch and each of the three faces rotates in order")
    }

    private final class Counter { var count = 0 }
}
