import Foundation
import AppKit

private final class AuditHTTP: URLProtocol {
    nonisolated(unsafe) static var replies: [(Int, [String: String], String)] = []
    nonisolated(unsafe) static var requests = 0
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requests += 1
        let reply = Self.replies.removeFirst()
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: reply.0, httpVersion: nil, headerFields: reply.1)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.2.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
private actor RetryWaits {
    private var values: [Double] = []
    func record(_ value: Double) { values.append(value) }
    func all() -> [Double] { values }
}
private actor SleepingMarket: MarketDataProviding {
    private var started = false
    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        started = true
        try await Task.sleep(nanoseconds: 60_000_000_000)
    }
    func ready() -> Bool { started }
}
private actor SleepingFX: ForeignExchangeProviding {
    private var started = false
    func fetch() async throws -> ForeignExchangeQuote {
        started = true
        try await Task.sleep(nanoseconds: 60_000_000_000)
        return ForeignExchangeQuote(rate: 7, timestamp: Date())
    }
    func ready() -> Bool { started }
}
private struct FailedFX: ForeignExchangeProviding {
    func fetch() async throws -> ForeignExchangeQuote { throw ForeignExchangeError.unavailable(503) }
}

final class AuditTests: XCTestCase {
    func folder() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("dengzai-audit-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }
    func defaults() -> UserDefaults {
        let domain = "dengzai-audit-" + UUID().uuidString
        let values = UserDefaults(suiteName: domain)!
        addTeardownBlock { values.removePersistentDomain(forName: domain) }
        return values
    }
    func client(_ replies: [(Int, [String: String], String)]) -> NotionClient {
        AuditHTTP.replies = replies; AuditHTTP.requests = 0
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuditHTTP.self]
        let session = URLSession(configuration: configuration)
        addTeardownBlock { session.invalidateAndCancel() }
        return NotionClient(token: "isolated-test", session: session)
    }

    func testCorruptedReminderPreferenceDoesNotOverflow() {
        let prefs = defaults()
        prefs.set(Int.max, forKey: "nudgeInterval")
        let model = ClockModel(defaults: prefs)
        XCTAssertEqual(model.nudgeInterval, 0)
        XCTAssertTrue(model.nextNudgeDate == nil)
    }

    func testMediaBoundaryAndSizeLimits() throws {
        let disk = DraftDisk(directory: try folder())
        let relative = try disk.saveImage(Data([1, 2]), type: .png)
        XCTAssertEqual(try MediaFiles.readImage(relative, directory: disk.directory), Data([1, 2]))
        for path in ["../secret.png", "/tmp/secret.png", "media/../draft.json", "media/fake.txt", "file:///tmp/a.png"] {
            XCTAssertThrowsError(try MediaFiles.imageURL(path, directory: disk.directory))
        }
        let outside = try folder().appendingPathComponent("private.png")
        try Data([3, 4]).write(to: outside)
        let link = disk.media.appendingPathComponent("linked.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
        XCTAssertThrowsError(try MediaFiles.imageURL("media/linked.png", directory: disk.directory))
        let second = DraftDisk(directory: try folder())
        try FileManager.default.createSymbolicLink(at: second.media, withDestinationURL: outside.deletingLastPathComponent())
        XCTAssertThrowsError(try MediaFiles.imageURL("media/private.png", directory: second.directory))
        let large = try folder().appendingPathComponent("large.png")
        FileManager.default.createFile(atPath: large.path, contents: Data())
        let file = try FileHandle(forWritingTo: large)
        try file.truncate(atOffset: UInt64(MediaFiles.maximumBytes + 1)); try file.close()
        XCTAssertThrowsError(try MediaFiles.importImage(large))
        XCTAssertThrowsError(try disk.saveImage(Data(), type: .png))
    }

    @MainActor func testUnsafeImageNeverReachesNotion() async throws {
        let api = FakeNotion()
        let store = NoteStore(directory: try folder(), readToken: { "test" }, makeClient: { _ in api })
        store.edit(\.body, "不能读外部文件\n![](../../private.png)")
        let original = store.draft
        await store.save()
        XCTAssertEqual(api.queryCalls, 0); XCTAssertEqual(api.calls, 0); XCTAssertEqual(api.uploads, 0)
        XCTAssertEqual(store.draft, original); XCTAssertTrue(store.isError); XCTAssertFalse(store.locked)
    }

    @MainActor func testRetryAfterIsNotShortenedAndBlockedDoesNotRetry() async throws {
        let waits = RetryWaits()
        var c = client([(429, ["Retry-After": "120"], "{}"), (529, ["Retry-After": "30"], "{}"), (200, [:], "{}")])
        c.waitForRetry = { await waits.record($0) }
        _ = try await c.request("test")
        XCTAssertEqual(await waits.all(), [120, 30]); XCTAssertEqual(AuditHTTP.requests, 3)
        XCTAssertEqual(HTTPRetryAfter.delay("NaN", fallback: 2), 2)
        XCTAssertEqual(HTTPRetryAfter.delay("inf", fallback: 2), 2)
        XCTAssertEqual(HTTPRetryAfter.delay("-1", fallback: 2), 2)
        let now = Date(timeIntervalSince1970: 1793622300)
        XCTAssertEqual(HTTPRetryAfter.delay("Mon, 02 Nov 2026 13:25:00 GMT", fallback: 2, now: now), 3600)
        c = client([(429, ["Retry-After": "1"], #"{"additional_data":{"rate_limit_reason":"public_api_request_blocked"}}"#)])
        do { _ = try await c.request("test"); XCTAssertTrue(false) }
        catch { XCTAssertTrue((error as? APIError)?.retryBlocked == true) }
        XCTAssertEqual(AuditHTTP.requests, 1)
    }

    func testMalformedPaginationAndDuplicateIdentityStopRecovery() async throws {
        let malformed = client([(200, [:], #"{"results":[]}"#)])
        do { _ = try await malformed.childCount("p"); XCTAssertTrue(false) } catch {}
        let repeated = client([(200, [:], #"{"results":[],"has_more":true,"next_cursor":"x"}"#),
                               (200, [:], #"{"results":[],"has_more":true,"next_cursor":"x"}"#)])
        do { _ = try await repeated.childCount("p"); XCTAssertTrue(false) } catch {}
        XCTAssertEqual(AuditHTTP.requests, 2)
        let duplicate = client([(200, [:], #"{"results":[{"id":"1","url":"https://notion.so/1"},{"id":"2","url":"https://notion.so/2"}]}"#)])
        do { _ = try await duplicate.find("draft"); XCTAssertTrue(false) } catch {}
        XCTAssertEqual(AuditHTTP.requests, 1)
    }

    @MainActor func testChangedRemoteNoteDoesNotClearLocalDraft() async throws {
        let api = FakeNotion(); api.found = "https://notion.so/existing"; api.children = 10
        let store = NoteStore(directory: try folder(), readToken: { "test" }, makeClient: { _ in api })
        store.edit(\.body, "仍须保留的原文")
        await store.save()
        XCTAssertEqual(store.draft.body, "仍须保留的原文")
        XCTAssertTrue(store.isError); XCTAssertEqual(api.appendCalls, 0); XCTAssertEqual(api.calls, 0)
    }

    @MainActor func testNetworkStoresReleaseDuringAwait() async {
        let market = SleepingMarket(), fx = SleepingFX()
        var m: MarketStore? = MarketStore(defaults: defaults(), provider: market)
        weak var weakM = m
        m?.setVisible(true)
        for _ in 0..<100 { if await market.ready() { break }; await Task.yield() }
        XCTAssertTrue(await market.ready()); m = nil
        for _ in 0..<100 { if weakM == nil { break }; await Task.yield() }
        XCTAssertTrue(weakM == nil)
        weakM = nil
        var f: ForeignExchangeStore? = ForeignExchangeStore(defaults: defaults(), provider: fx)
        weak var weakF = f
        f?.setVisible(true)
        for _ in 0..<100 { if await fx.ready() { break }; await Task.yield() }
        XCTAssertTrue(await fx.ready()); f = nil
        for _ in 0..<100 { if weakF == nil { break }; await Task.yield() }
        XCTAssertTrue(weakF == nil)
        weakF = nil
    }

    @MainActor func testOfflineFXStateSurvivesSurfaceSwitchAndRelaunch() async throws {
        let prefs = defaults()
        let quote = ForeignExchangeQuote(rate: 7, timestamp: Date())
        prefs.set(try JSONEncoder().encode(quote), forKey: "quote")
        let fx = ForeignExchangeStore(defaults: prefs, provider: FailedFX())
        fx.setVisible(true)
        for _ in 0..<100 { if fx.status == .offline { break }; await Task.yield() }
        XCTAssertEqual(fx.status, .offline)
        fx.setVisible(false); fx.setVisible(true)
        XCTAssertEqual(fx.status, .offline); XCTAssertEqual(fx.quote, quote)
        fx.setVisible(false)
        let restored = ForeignExchangeStore(defaults: prefs, provider: FailedFX())
        restored.setVisible(true); XCTAssertEqual(restored.status, .offline); restored.setVisible(false)
    }
}

extension EditorTests {
    func testFullNoteDiscardsUncommittableMarkedText() {
        let view = editor("满")
        view.maximumLength = 1
        view.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(view.hasMarkedText())
        view.insertText("你", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertFalse(view.hasMarkedText()); XCTAssertEqual(view.string, "满")
    }
}
