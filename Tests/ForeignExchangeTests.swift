import Foundation

private actor FakeForeignExchange: ForeignExchangeProviding {
    var requests = 0
    var limited = false
    func fetch() async throws -> ForeignExchangeQuote {
        requests += 1
        if limited { throw ForeignExchangeError.throttled(Date().addingTimeInterval(300)) }
        return ForeignExchangeQuote(rate: 6.648, timestamp: Date(timeIntervalSince1970: 1793622120))
    }
    func count() -> Int { requests }
    func limit() { limited = true }
}

final class ForeignExchangeTests: XCTestCase {
    func testIntradayQuoteUsesActualRateAndShanghaiTimestamp() throws {
        let data = Data(#"var hq_str_fx_susdcny="20:22:00,6.6480,6.6485,6.6558,111,6.6560,6.6560,6.6449,6.6480,USDCNY,-0.1172,-0.0078,0.0111,Sina,0,0,,2026-11-02";"#.utf8)
        let now = Date(timeIntervalSince1970: 1793622300)
        let quote = try SinaForeignExchange.decode(data, now: now)
        XCTAssertEqual(quote.rate, 6.648)
        XCTAssertEqual(quote.formattedRate, "6.6480")
        XCTAssertEqual(quote.timestamp, Date(timeIntervalSince1970: 1793622120))
        XCTAssertThrowsError(try SinaForeignExchange.decode(Data(#"var hq_str_fx_susdcny="";"#.utf8)))
        XCTAssertThrowsError(try SinaForeignExchange.decode(data, now: Date(timeIntervalSince1970: 1000)))
        XCTAssertThrowsError(try SinaForeignExchange.decode(Data(String(decoding: data, as: UTF8.self).replacingOccurrences(of: "6.6480,USDCNY", with: "NaN,USDCNY").utf8), now: now))
        XCTAssertThrowsError(try SinaForeignExchange.decode(Data(String(decoding: data, as: UTF8.self).replacingOccurrences(of: "fx_susdcny", with: "fx_susdcnh").utf8), now: now))
        XCTAssertThrowsError(try SinaForeignExchange.decode(Data(String(decoding: data, as: UTF8.self).replacingOccurrences(of: ",USDCNY,", with: ",USDCNH,").utf8), now: now))
    }

    @MainActor func testFXVisibilityCacheAndRequestBudgetSurviveRelaunch() async {
        let domain = "fx-lifecycle-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let provider = FakeForeignExchange()
        let store = ForeignExchangeStore(defaults: defaults, provider: provider)
        XCTAssertEqual(await provider.count(), 0)
        store.setVisible(true)
        for _ in 0..<100 { if store.quote != nil { break }; await Task.yield() }
        XCTAssertEqual(store.quote?.rate, 6.648)
        XCTAssertEqual(await provider.count(), 1)
        for _ in 0..<30 { store.setVisible(false); store.setVisible(true) }
        for _ in 0..<30 { await Task.yield() }
        XCTAssertEqual(await provider.count(), 1)
        store.setVisible(false)
        let restored = ForeignExchangeStore(defaults: defaults, provider: provider)
        XCTAssertEqual(restored.quote, store.quote)
        XCTAssertTrue(abs(restored.nextRequestAt.timeIntervalSince(store.nextRequestAt)) < 0.001)
        restored.setVisible(true)
        for _ in 0..<30 { await Task.yield() }
        XCTAssertEqual(await provider.count(), 1)
        restored.setVisible(false)
    }

    @MainActor func testFXLimitPreventsRepeatedRequests() async {
        let domain = "fx-limits-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let provider = FakeForeignExchange()
        await provider.limit()
        let store = ForeignExchangeStore(defaults: defaults, provider: provider)
        store.setVisible(true)
        for _ in 0..<100 { if store.status == .limited { break }; await Task.yield() }
        XCTAssertEqual(store.status, .limited)
        let now = Date(timeIntervalSince1970: 1793622300)
        XCTAssertEqual(SinaForeignExchange.cooldown(status: 429, retryAfter: "3600", now: now), now.addingTimeInterval(3600))
        XCTAssertEqual(SinaForeignExchange.cooldown(status: 429, retryAfter: "Mon, 02 Nov 2026 13:25:00 GMT", now: now), now.addingTimeInterval(3600))
        XCTAssertTrue(store.nextRequestAt.timeIntervalSinceNow > 290)
        for _ in 0..<20 { store.setVisible(false); store.setVisible(true) }
        for _ in 0..<30 { await Task.yield() }
        XCTAssertEqual(await provider.count(), 1)
        store.setVisible(false)
    }
}
