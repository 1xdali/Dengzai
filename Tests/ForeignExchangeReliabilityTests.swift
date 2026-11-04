import Foundation

private actor ReliabilityFX: ForeignExchangeProviding {
    enum Response { case quote, fail, limited }
    let response: Response
    let now: Date
    var calls = 0
    init(_ response: Response, now: Date) { self.response = response; self.now = now }
    func fetch() async throws -> ForeignExchangeQuote {
        calls += 1
        switch response {
        case .quote: return ForeignExchangeQuote(rate: 7.12, timestamp: now.addingTimeInterval(-86400), reference: true)
        case .fail: throw ForeignExchangeError.unavailable(503)
        case .limited: throw ForeignExchangeError.throttled(now.addingTimeInterval(3600))
        }
    }
    func count() -> Int { calls }
}
final class ForeignExchangeReliabilityTests: XCTestCase {
    func testFallbackCacheAndCooldownSurviveRestart() async throws {
        let d = AuditTests().defaults(), now = Date()
        let primary = ReliabilityFX(.limited, now: now), fallback = ReliabilityFX(.quote, now: now)
        let provider = ResilientForeignExchange(defaults: d, primary: primary, reference: fallback, now: { now })
        let q = try await provider.fetch()
        XCTAssertTrue(q.isReference); XCTAssertEqual(q.rate, 7.12)
        _ = try await provider.fetch()
        let relaunched = ResilientForeignExchange(defaults: d, primary: primary, reference: fallback, now: { now })
        XCTAssertEqual(try await relaunched.fetch(), q)
        XCTAssertEqual(await primary.count(), 1); XCTAssertEqual(await fallback.count(), 1)
        XCTAssertTrue(d.double(forKey: "primaryAfter") >= now.addingTimeInterval(3599).timeIntervalSince1970)
    }
    func testBothFailuresRemainBounded() async {
        let d = AuditTests().defaults(), now = Date()
        let primary = ReliabilityFX(.fail, now: now), fallback = ReliabilityFX(.limited, now: now)
        let provider = ResilientForeignExchange(defaults: d, primary: primary, reference: fallback, now: { now })
        for _ in 0..<10 { do { _ = try await provider.fetch(); fatalError("Expected unavailable reference") } catch {} }
        XCTAssertEqual(await primary.count(), 1); XCTAssertEqual(await fallback.count(), 1)
    }
}

private actor CompletingReferenceFX: ForeignExchangeProviding {
    private var continuation: CheckedContinuation<ForeignExchangeQuote, Never>?
    private var calls = 0
    func fetch() async throws -> ForeignExchangeQuote {
        calls += 1
        return await withCheckedContinuation { continuation = $0 }
    }
    func ready() -> Bool { continuation != nil }
    func count() -> Int { calls }
    func finish() {
        continuation?.resume(returning: ForeignExchangeQuote(rate: 7.12, timestamp: Date().addingTimeInterval(-86400), reference: true))
        continuation = nil
    }
}
extension ForeignExchangeReliabilityTests {
    @MainActor func testHiddenInflightCompletesAndDailyBudgetPersists() async {
        let d = AuditTests().defaults(), provider = CompletingReferenceFX()
        let store = ForeignExchangeStore(defaults: d, provider: provider)
        store.setVisible(true)
        for _ in 0..<200 { if await provider.ready() { break }; await Task.yield() }
        XCTAssertTrue(await provider.ready())
        store.setVisible(false)
        await provider.finish()
        for _ in 0..<200 { if store.quote != nil { break }; await Task.yield() }
        XCTAssertTrue(store.quote?.isReference == true); XCTAssertEqual(store.status, .paused)
        XCTAssertTrue(store.nextRequestAt.timeIntervalSinceNow > 5 * 3600)
        let restored = ForeignExchangeStore(defaults: d, provider: provider)
        restored.setVisible(true)
        for _ in 0..<50 { await Task.yield() }
        XCTAssertEqual(await provider.count(), 1)
        XCTAssertEqual(restored.quote, store.quote)
        restored.setVisible(false)
    }
}
