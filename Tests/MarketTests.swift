import Foundation

private actor FakeMarketProvider: MarketDataProviding {
    var requests = 0
    var activeStreams = 0
    var listeners: [@Sendable (MarketAsset, MarketQuote) -> Void] = []
    var fail = false
    func stream(receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        requests += 1
        if fail { throw MarketDataError.throttled(status: 429, until: Date().addingTimeInterval(120)) }
        activeStreams += 1
        defer { activeStreams -= 1 }
        listeners.append(receive)
        for asset in MarketAsset.allCases {
            receive(asset, MarketQuote(price: asset == .btc ? 78000 : 2000, changePercent: 1.2, time: Date(timeIntervalSince1970: 1000)))
        }
        while !Task.isCancelled { try await Task.sleep(nanoseconds: 10_000_000_000) }
    }
    func emit(_ asset: MarketAsset, price: Double, time: Double) {
        for receive in listeners { receive(asset, MarketQuote(price: price, changePercent: -0.2, time: Date(timeIntervalSince1970: time))) }
    }
    func requestCount() -> Int { requests }
    func hasListener(_ asset: MarketAsset) -> Bool { !listeners.isEmpty }
    func activeCount() -> Int { activeStreams }
    func setFailure() { fail = true }
}

final class MarketTests: XCTestCase {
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
        XCTAssertEqual(MarketAsset.btc.shifted(by: -1), .xau)
        XCTAssertEqual(MarketAsset.xau.shifted(by: 1), .btc)
        XCTAssertEqual(MarketAsset.hype.shifted(by: 8), .hype)
        for asset in MarketAsset.allCases {
            let raw = Data("{\"e\":\"24hrTicker\",\"s\":\"\(asset.symbol)\",\"c\":\"1234.50\",\"P\":\"-1.25\",\"E\":1000000}".utf8)
            let quote = try XCTUnwrap(BinanceMarketData.decodeEvent(raw, asset: asset))
            XCTAssertEqual(quote.price, 1234.5)
            XCTAssertEqual(quote.changePercent, -1.25)
            XCTAssertEqual(quote.time, Date(timeIntervalSince1970: 1000))
            XCTAssertTrue(BinanceMarketData.streamURL.absoluteString.contains(asset.symbol.lowercased() + "@ticker"))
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
        XCTAssertEqual(store.staleAssets, Set(MarketAsset.allCases))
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
        XCTAssertEqual(store.staleAssets, Set(MarketAsset.allCases))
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
