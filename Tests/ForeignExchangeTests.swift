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
    func testDailyReferenceDecoding() throws {
        let now = Date(timeIntervalSince1970: 1793622300)
        let json = Data(#"{"date":"2026-11-02","base":"USD","quote":"CNY","rate":7.12}"#.utf8)
        let quote = try ReferenceForeignExchange.decode(json, now: now)
        XCTAssertEqual(quote.rate, 7.12); XCTAssertTrue(quote.isReference)
        XCTAssertThrowsError(try ReferenceForeignExchange.decode(json, now: Date(timeIntervalSince1970: 1000)))
        XCTAssertThrowsError(try ReferenceForeignExchange.decode(Data(#"{"date":"2026-11-02","base":"CNY","quote":"USD","rate":7.12}"#.utf8), now: now))
        let xml = Data(#"<Envelope><Cube><Cube time="2026-11-02"><Cube currency="USD" rate="1.25"/><Cube currency="CNY" rate="8.9"/></Cube></Cube></Envelope>"#.utf8)
        XCTAssertEqual(try ECBForeignExchange.decode(xml, now: now).rate, 7.12)
        XCTAssertThrowsError(try ECBForeignExchange.decode(Data("<Envelope/>".utf8), now: now))
        XCTAssertThrowsError(try ECBForeignExchange.decode(Data(String(decoding: xml, as: UTF8.self).replacingOccurrences(of: "1.25", with: "0").utf8), now: now))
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
        XCTAssertEqual(ForeignExchangeRetry.cooldown(status: 429, retryAfter: "3600", now: now), now.addingTimeInterval(3600))
        XCTAssertEqual(ForeignExchangeRetry.cooldown(status: 429, retryAfter: "Mon, 02 Nov 2026 13:25:00 GMT", now: now), now.addingTimeInterval(3600))
        XCTAssertTrue(store.nextRequestAt.timeIntervalSinceNow > 290)
        for _ in 0..<20 { store.setVisible(false); store.setVisible(true) }
        for _ in 0..<30 { await Task.yield() }
        XCTAssertEqual(await provider.count(), 1)
        store.setVisible(false)
    }
}
