import Foundation
import CoreGraphics

private actor SlowMarketCatalog: MarketDataProviding {
    private var response: CheckedContinuation<[MarketAsset], Never>?
    private(set) var requests = 0

    func contracts() async throws -> [MarketAsset] {
        requests += 1
        return await withCheckedContinuation { response = $0 }
    }

    func complete() {
        response?.resume(returning: [.btc, .sol])
        response = nil
    }

    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {}
}

private actor FakeMarketProvider: MarketDataProviding {
    var requests = 0
    var activeStreams = 0
    var listeners: [@Sendable (MarketAsset, MarketQuote) -> Void] = []
    var fail = false
    var catalogLimitedUntil: Date?
    var requestedAssets: [MarketAsset] = []
    var artworkRequests: [MarketAsset] = []
    var cancelledArtwork: [MarketAsset] = []
    func artwork(for asset: MarketAsset) async -> CGImage? {
        artworkRequests.append(asset)
        do { try await Task.sleep(nanoseconds: 40_000_000) }
        catch { cancelledArtwork.append(asset); return nil }
        // One opaque orange pixel: a fully transparent logo has nothing to pixelate and yields no artwork.
        let data = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGM4pM8AAAKoAPIuTf5YAAAAAElFTkSuQmCC")!
        return BinanceMarketArtwork.pixelImage(data)
    }
    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        requests += 1
        requestedAssets = assets
        if fail { throw MarketDataError.throttled(status: 429, until: Date().addingTimeInterval(120)) }
        activeStreams += 1
        defer { activeStreams -= 1 }
        listeners.append(receive)
        for asset in assets {
            receive(asset, MarketQuote(price: asset == .btc ? 78000 : 2000, changePercent: 1.2, time: Date(timeIntervalSince1970: 1000)))
        }
        while !Task.isCancelled { try await Task.sleep(nanoseconds: 10_000_000_000) }
    }
    func contracts() async throws -> [MarketAsset] {
        if let catalogLimitedUntil { throw MarketDataError.throttled(status: 429, until: catalogLimitedUntil) }
        return MarketAsset.presets
    }
    func limitCatalog(until: Date) { catalogLimitedUntil = until }
    func emit(_ asset: MarketAsset, price: Double, time: Double) {
        for receive in listeners { receive(asset, MarketQuote(price: price, changePercent: -0.2, time: Date(timeIntervalSince1970: time))) }
    }
    func requestCount() -> Int { requests }
    func hasListener(_ asset: MarketAsset) -> Bool { !listeners.isEmpty }
    func activeCount() -> Int { activeStreams }
    func setFailure() { fail = true }
}

final class MarketTests: XCTestCase {
    @MainActor func testCatalogCooldownCancelsStreamAndResumesQuotes() async throws {
        let domain = "market-catalog-cooldown-\(UUID())"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let provider = FakeMarketProvider()
        let store = MarketStore(defaults: defaults, provider: provider)
        store.setVisible(true)
        defer { store.setVisible(false) }

        for _ in 0..<60 where store.connection != .live { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertEqual(store.quote?.price, 78_000)
        let until = Date().addingTimeInterval(0.5)
        await provider.limitCatalog(until: until)
        do {
            _ = try await store.loadContracts()
            fatalError("Expected catalog rate limit")
        } catch MarketDataError.throttled(let status, let deadline) {
            XCTAssertEqual(status, 429)
            XCTAssertEqual(deadline, until)
        }
        var activeStreams = await provider.activeCount()
        for _ in 0..<60 where activeStreams != 0 {
            try await Task.sleep(for: .milliseconds(25))
            activeStreams = await provider.activeCount()
        }
        XCTAssertEqual(activeStreams, 0)
        XCTAssertEqual(store.connection, .limited)
        XCTAssertEqual(defaults.double(forKey: "limitedUntil"), until.timeIntervalSince1970)
        await provider.emit(.btc, price: 99_000, time: 1_001)
        let nextConnection = store.nextConnectionAt
        XCTAssertTrue(nextConnection >= until)
        XCTAssertEqual(store.quote?.price, 78_000)

        while Date() < nextConnection.addingTimeInterval(2), store.connection != .live {
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTAssertEqual(store.connection, .live)
        let requests = await provider.requestCount()
        XCTAssertEqual(requests, 2)
        await provider.emit(.btc, price: 80_000, time: 1_002)
        for _ in 0..<60 where store.quote?.price != 80_000 { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertEqual(store.quote?.price, 80_000)
    }
    @MainActor func testReopeningPickerSharesInFlightCatalog() async throws {
        let domain = "market-catalog-\(UUID())"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let provider = SlowMarketCatalog()
        let store = MarketStore(defaults: defaults, provider: provider)

        let firstPicker = Task { try await store.loadContracts() }
        while await provider.requests == 0 { await Task.yield() }
        firstPicker.cancel()
        let secondPicker = Task { try await store.loadContracts() }
        await Task.yield()
        await provider.complete()
        XCTAssertEqual(try await secondPicker.value, [.btc, .sol])
        do {
            _ = try await firstPicker.value
            fatalError("Closed picker must discard the result")
        } catch is CancellationError {}
        XCTAssertEqual(try await store.loadContracts(), [.btc, .sol])
        XCTAssertEqual(await provider.requests, 1)
    }

    func testPriceDirectionUsesConsecutivePricesAndResetsOnContractChange() {
        var tracker = MarketPriceTracker()
        XCTAssertEqual(tracker.update(.init(asset: .btc, price: 78000)), .unchanged)
        XCTAssertEqual(tracker.update(.init(asset: .btc, price: 78001)), .up)
        XCTAssertEqual(tracker.update(.init(asset: .btc, price: 78001)), .unchanged)
        XCTAssertEqual(tracker.update(.init(asset: .btc, price: 77999)), .down)
        XCTAssertEqual(tracker.update(.init(asset: .eth, price: 2300)), .unchanged)
        XCTAssertEqual(tracker.update(.init(asset: .eth, price: 2301)), .up)
        XCTAssertEqual(tracker.update(.init(asset: .hype, price: nil)), .unchanged)
        XCTAssertEqual(tracker.update(.init(asset: .hype, price: 86.7)), .unchanged)
        XCTAssertEqual(tracker.update(.init(asset: .hype, price: 86.69)), .down)
    }

    func testFuturesSymbolsParsingAndFormatting() throws {
        for asset in MarketAsset.presets {
            let raw = Data("{\"e\":\"24hrTicker\",\"s\":\"\(asset.symbol)\",\"c\":\"1234.50\",\"P\":\"-1.25\",\"E\":1000000}".utf8)
            let quote = try XCTUnwrap(BinanceMarketData.decodeEvent(raw, asset: asset))
            XCTAssertEqual(quote.price, 1234.5)
            XCTAssertEqual(quote.changePercent, -1.25)
            XCTAssertEqual(quote.time, Date(timeIntervalSince1970: 1000))
            XCTAssertTrue(BinanceMarketData.streamURL(assets: MarketAsset.presets).absoluteString.contains(asset.symbol.lowercased() + "@ticker"))
        }
        XCTAssertTrue(try BinanceMarketData.decodeEvent(Data(#"{"e":"24hrTicker","s":"BTCUSDT","c":"NaN","P":"1","E":1000}"#.utf8), asset: .btc) == nil)
        XCTAssertTrue(try BinanceMarketData.decodeEvent(Data(#"{"e":"24hrTicker","s":"BTCUSDT","c":"-1","P":"1","E":1000}"#.utf8), asset: .btc) == nil)
        let event = Data(#"{"stream":"btcusdt@ticker","data":{"e":"24hrTicker","s":"BTCUSDT","c":"78500.25","P":"0.26","E":1001000}}"#.utf8)
        XCTAssertEqual(try BinanceMarketData.decodeEvent(event, asset: .btc)?.price, 78500.25)
        XCTAssertTrue(try BinanceMarketData.decodeEvent(event, asset: .eth) == nil)
        XCTAssertEqual(MarketFormat.price(78265.2, asset: .btc), "78,265.20")
        XCTAssertEqual(MarketFormat.price(86.954, asset: .hype), "86.954")
        XCTAssertEqual(MarketFormat.change(1.04), "+1.04%")
        XCTAssertEqual(MarketFormat.change(-0.06), "-0.06%")
        XCTAssertEqual(MarketFormat.change(0), "0.00%")
    }

    func testTradingViewLogoLookupMatchesChineseNamedContracts() throws {
        let response = Data(#"{"symbols":[{"symbol":"<em>WOTAMA</em>LAILIAOUSDT","type":"spot","description":"我踏马来了 (WOTAMALAILIAO) / TetherUS","logoid":"crypto/WRONG"},{"symbol":"WOTAMALAILIAOUSDT.P","type":"swap","description":"<em>我踏马来了</em> (WOTAMALAILIAO) / TetherUS PERPETUAL CONTRACT","logo":{"logoid":"crypto/XTVCWOTAMALAILIAO"}},{"symbol":"<em>1000PEPE</em>USDT.P","type":"swap","logoid":"crypto/XTVCPEPE"}]}"#.utf8)
        let chinese = try XCTUnwrap(MarketAsset(symbol: "我踏马来了USDT"))
        XCTAssertEqual(TradingViewMarketArtwork.searchText(for: chinese), "我踏马来了")
        XCTAssertEqual(TradingViewMarketArtwork.decodeLogoID(response, for: chinese), "crypto/XTVCWOTAMALAILIAO")
        let pepe = try XCTUnwrap(MarketAsset(symbol: "1000PEPEUSDT"))
        XCTAssertEqual(TradingViewMarketArtwork.searchText(for: pepe), "1000PEPEUSDT.P")
        XCTAssertEqual(TradingViewMarketArtwork.decodeLogoID(response, for: pepe), "crypto/XTVCPEPE")
        XCTAssertTrue(TradingViewMarketArtwork.decodeLogoID(response, for: try XCTUnwrap(MarketAsset(symbol: "龙虾USDT"))) == nil)
    }

    @MainActor func testCustomContractsAndVisibleSubscriptions() async throws {
        let sol = try XCTUnwrap(MarketAsset(symbol: "SOLUSDT"))
        let shib = try XCTUnwrap(MarketAsset(symbol: "1000SHIBUSDT"))
        let nvda = try XCTUnwrap(MarketAsset(symbol: "NVDAUSDT"))
        let qqq = try XCTUnwrap(MarketAsset(symbol: "QQQUSDT"))
        let json = Data(#"""
        {"symbols":[
          {"symbol":"SOLUSDT","status":"TRADING","contractType":"PERPETUAL","quoteAsset":"USDT"},
          {"symbol":"1000SHIBUSDT","status":"TRADING","contractType":"PERPETUAL","quoteAsset":"USDT"},
          {"symbol":"NVDAUSDT","status":"TRADING","contractType":"TRADIFI_PERPETUAL","quoteAsset":"USDT"},
          {"symbol":"QQQUSDT","status":"TRADING","contractType":"TRADIFI_PERPETUAL","quoteAsset":"USDT"},
          {"symbol":"SOLUSDC","status":"TRADING","contractType":"PERPETUAL","quoteAsset":"USDC"},
          {"symbol":"ETHUSDT_261225","status":"TRADING","contractType":"CURRENT_QUARTER","quoteAsset":"USDT"},
          {"symbol":"ABCUSDT","status":"SETTLING","contractType":"TRADIFI_PERPETUAL","quoteAsset":"USDT"}
        ]}
        """#.utf8)
        XCTAssertEqual(try BinanceMarketData.decodeContracts(json), [shib, nvda, qqq, sol])
        XCTAssertEqual(BinanceMarketData.streamURL(assets: [sol]).query, "streams=solusdt@ticker")
        XCTAssertEqual(MarketFormat.price(0.00000416, asset: shib), "0.00000416")
        let event = Data(#"{"e":"24hrTicker","s":"SOLUSDT","c":"139.12","P":"2.4","E":1000000}"#.utf8)
        XCTAssertEqual(try BinanceMarketData.decodeEvent(event, asset: sol)?.price, 139.12)

        let domain = "market-custom-\(UUID())"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let companion = NotchPreferences(defaults: defaults)
        companion.marketAsset = shib
        XCTAssertEqual(NotchPreferences(defaults: defaults).marketAsset, shib)
        let provider = FakeMarketProvider()
        let store = MarketStore(defaults: defaults, provider: provider)
        store.setClockAssets([sol, sol, .btc])
        store.setClockAssets([])
        XCTAssertEqual(store.clockAssets, [sol, .btc])
        XCTAssertEqual(MarketStore(defaults: defaults, provider: provider).clockAssets, [sol, .btc])
        store.companionAsset = companion.marketAsset
        store.setVisible(true, overrideEnabled: true)
        for _ in 0..<100 { if store.quotes[shib] != nil { break }; await Task.yield() }
        XCTAssertEqual(await provider.requestedAssets, [shib])
        await provider.emit(sol, price: 1, time: 1005)
        for _ in 0..<10 { await Task.yield() }
        XCTAssertEqual(Set(store.quotes.keys), [shib])
        let nextConnectionAt = store.nextConnectionAt
        store.companionAsset = sol
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(await provider.requestCount(), 1)
        XCTAssertEqual(store.nextConnectionAt, nextConnectionAt)
        store.setVisible(false)

        defaults.removeObject(forKey: "nextConnectAfter")
        let clock = MarketStore(defaults: defaults, provider: provider)
        clock.setVisible(true)
        for _ in 0..<100 { if clock.quotes[sol] != nil { break }; await Task.yield() }
        XCTAssertEqual(await provider.requestedAssets, [sol, .btc])
        clock.setVisible(false)
    }

    @MainActor func testSelectedArtworkRespectsNetworkPreference() async throws {
        let domain = "market-artwork-\(UUID())"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let provider = FakeMarketProvider()
        let store = MarketStore(defaults: defaults, provider: provider)
        _ = try await store.loadContracts()
        XCTAssertEqual(await provider.artworkRequests, [])
        let doge = try XCTUnwrap(MarketAsset(rawValue: "DOGE"))
        store.companionAsset = doge
        for _ in 0..<100 { if !(await provider.artworkRequests).isEmpty { break }; await Task.yield() }
        XCTAssertEqual(await provider.artworkRequests, [doge])
        store.networkAllowed = false
        for _ in 0..<100 { if !(await provider.cancelledArtwork).isEmpty { break }; await Task.yield() }
        XCTAssertEqual(await provider.cancelledArtwork, [doge])
        store.setClockAssets([.btc, doge])
        XCTAssertEqual(await provider.artworkRequests, [doge])
        store.networkAllowed = true
        for _ in 0..<20 { if store.artworks[doge] != nil { break }; try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertEqual(store.artworks[doge]?.width, MarketPixelArt.side)
        XCTAssertEqual(await provider.artworkRequests, [doge, doge])
        store.companionAsset = .btc
        store.setClockAssets([.btc])
        XCTAssertTrue(store.artworks.isEmpty)
    }

    @MainActor func testMarketLifecycleIgnoresLateMessagesAndPreservesSelection() async throws {
        let domain = "market-lifecycle-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let provider = FakeMarketProvider()
        let store = MarketStore(defaults: defaults, provider: provider)
        XCTAssertEqual(await provider.requestCount(), 0)
        store.setVisible(true)
        for _ in 0..<100 {
            if await provider.hasListener(.btc) { break }
            await Task.yield()
        }
        XCTAssertTrue(await provider.hasListener(.btc))
        for _ in 0..<20 { await Task.yield() }
        await provider.emit(.btc, price: 79000, time: 1001)
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(store.quote?.price, 79000)
        XCTAssertEqual(store.connection, .live)
        store.refreshFreshness(at: Date().addingTimeInterval(21))
        XCTAssertEqual(store.connection, .delayed)
        XCTAssertEqual(store.staleAssets, Set(MarketAsset.presets))
        await provider.emit(.btc, price: 79000, time: 1002)
        for _ in 0..<100 {
            if store.connection == .live { break }
            await Task.yield()
        }
        XCTAssertEqual(store.connection, .live)
        XCTAssertEqual(store.staleAssets, [.eth, .hype, .xau])
        await provider.emit(.xau, price: 2001, time: 1002)
        for _ in 0..<100 {
            if store.quotes[.xau]?.price == 2001 { break }
            await Task.yield()
        }
        XCTAssertEqual(store.staleAssets, [.eth, .hype])
        store.asset = .btc
        XCTAssertEqual(store.connection, .live)
        await provider.emit(.btc, price: 1, time: 999)
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(store.quote?.price, 79000)
        store.step(1)
        for _ in 0..<100 {
            if await provider.hasListener(.eth) { break }
            await Task.yield()
        }
        XCTAssertEqual(store.asset, .eth)
        await provider.emit(.btc, price: 999999, time: 1002)
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(store.quote?.price, 2000)
        XCTAssertEqual(await provider.requestCount(), 1)
        store.asset = .btc
        XCTAssertEqual(store.quote?.price, 999999)
        store.asset = .eth
        store.setVisible(false)
        let previous = store.quote
        await provider.emit(.eth, price: 1, time: 1003)
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(store.quote, previous)
        XCTAssertEqual(store.connection, .paused)
        XCTAssertEqual(store.staleAssets, Set(MarketAsset.presets))
        let count = await provider.requestCount()
        store.enabled = false
        store.setVisible(true)
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(await provider.requestCount(), count)
        let restored = MarketStore(defaults: defaults, provider: provider)
        XCTAssertEqual(restored.asset, .eth)
        XCTAssertFalse(restored.enabled)
        store.setVisible(false)
    }
    @MainActor func testRateLimitCooldownCannotBeBypassedByClicksOrRelaunch() async throws {
        let domain = "market-limits-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let provider = FakeMarketProvider()
        await provider.setFailure()
        let store = MarketStore(defaults: defaults, provider: provider)
        let before = Date()
        store.setVisible(true)
        for _ in 0..<100 {
            if store.connection == .limited { break }
            await Task.yield()
        }
        XCTAssertEqual(store.connection, .limited)
        XCTAssertTrue(store.nextConnectionAt.timeIntervalSince(before) >= 120)
        for _ in 0..<40 { store.retry(); store.step(1) }
        for _ in 0..<40 { await Task.yield() }
        XCTAssertEqual(await provider.requestCount(), 1)
        store.setVisible(false)
        let restored = MarketStore(defaults: defaults, provider: provider)
        restored.setVisible(true)
        XCTAssertEqual(restored.connection, .limited)
        for _ in 0..<40 { await Task.yield() }
        XCTAssertEqual(await provider.requestCount(), 1)
        XCTAssertTrue(abs(restored.nextConnectionAt.timeIntervalSince(store.nextConnectionAt)) < 0.001)
        restored.setVisible(false)
        let now = Date(timeIntervalSince1970: 1000)
        XCTAssertEqual(MarketRetryPolicy.cooldown(status: 429, retryAfter: "3600", now: now), now.addingTimeInterval(3600))
        XCTAssertEqual(MarketRetryPolicy.cooldown(status: 418, retryAfter: "259200", now: now), now.addingTimeInterval(259200))
        XCTAssertEqual(MarketRetryPolicy.cooldown(status: 418, retryAfter: "Thu, 01 Jan 1970 02:00:00 GMT",
                                                   now: Date(timeIntervalSince1970: 0)), Date(timeIntervalSince1970: 7200))
        XCTAssertEqual(MarketRetryPolicy.cooldown(status: 418, retryAfter: nil, now: now), now.addingTimeInterval(1800))
        XCTAssertEqual(MarketRetryPolicy.cooldown(status: 429, retryAfter: "NaN", now: now), now.addingTimeInterval(120))
        XCTAssertEqual(MarketRetryPolicy.delay(attempt: 0), 10)
        XCTAssertEqual(MarketRetryPolicy.delay(attempt: 2), 40)
        XCTAssertEqual(MarketRetryPolicy.delay(attempt: 100), 300)
    }

    @MainActor func testNetworkPrivacyStopsCompanionAndPersistsAcrossRelaunch() async {
        let domain = "market-privacy-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let provider = FakeMarketProvider()
        let store = MarketStore(defaults: defaults, provider: provider)
        store.enabled = false // The clock switch must not disable companion by itself.
        store.setVisible(true, overrideEnabled: true)
        for _ in 0..<100 { if await provider.activeCount() == 1 { break }; await Task.yield() }
        XCTAssertEqual(await provider.activeCount(), 1)

        store.networkAllowed = false
        XCTAssertEqual(store.connection, .paused)
        for _ in 0..<100 { if await provider.activeCount() == 0 { break }; await Task.yield() }
        XCTAssertEqual(await provider.activeCount(), 0)

        let restored = MarketStore(defaults: defaults, provider: provider)
        XCTAssertFalse(restored.networkAllowed)
        restored.setVisible(true, overrideEnabled: true)
        restored.retry()
        XCTAssertEqual(restored.connection, .paused)
        XCTAssertEqual(await provider.requestCount(), 1)
    }

}
