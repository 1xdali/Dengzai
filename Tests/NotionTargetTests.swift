import Foundation
import Combine

private final class TargetHTTP: URLProtocol {
    nonisolated(unsafe) static var replies: [(Int, String)] = []
    nonisolated(unsafe) static var paths: [String] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.paths.append(request.url!.path)
        guard !Self.replies.isEmpty else { fatalError("Unexpected request") }
        let reply = Self.replies.removeFirst()
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: reply.0, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.1.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
private final class TargetNotion: NotionSaving {
    var target: NotionTarget
    let api = FakeNotion()
    var refreshed: NotionTarget?
    init(_ target: NotionTarget) { self.target = target }
    func destination() async throws -> NotionTarget { refreshed ?? target }
    func targeting(_ target: NotionTarget) -> any NotionSaving { self.target = target; return self }
    func find(_ id: String) async throws -> NotionPage? { nil }
    func create(_ payload: Data) async throws -> NotionPage { try await api.create(payload) }
    func childCount(_ id: String) async throws -> Int { try await api.childCount(id) }
    func append(_ id: String, children: Data) async throws { try await api.append(id, children: children) }
    func uploadFile(name: String, mime: String, data: Data) async throws -> String { try await api.uploadFile(name: name, mime: mime, data: data) }
}
final class NotionTargetTests: XCTestCase {
    let schema = #"{"id":"4080e43c-7bb0-8090-886b-000be261c45e","title":[{"plain_text":"我的资料"}],"properties":{"名称":{"id":"title","type":"title"},"状态":{"type":"status"}}}"#
    func target() throws -> NotionTarget { try NotionTarget.schema(JSONSerialization.jsonObject(with: Data(schema.utf8)) as! [String: Any]) }
    func testSchemaAndPayload() throws {
        var target = try target()
        XCTAssertEqual(target.titleProperty, "title"); XCTAssertEqual(target.linkProperty, nil)
        var draft = Draft(); draft.body = "笔记"; draft.link = "不是链接"
        var props = try Payload.properties(draft, target: target)
        XCTAssertEqual(Set(props.keys), Set(["title"]))
        var object = try JSONSerialization.jsonObject(with: Data(schema.utf8)) as! [String: Any]
        var fields = object["properties"] as! [String: [String: Any]]
        fields["官网"] = ["id": "z-site", "type": "url"]
        fields["链接"] = ["type": "rich_text"]
        object["properties"] = fields
        XCTAssertEqual(try NotionTarget.schema(object).linkProperty, "z-site")
        fields["参考资料"] = ["id": "link-id", "type": "url"]; object["properties"] = fields
        target = try NotionTarget.schema(object)
        XCTAssertEqual(target.linkProperty, "link-id")
        XCTAssertThrowsError(try Payload.properties(draft, target: target))
        draft.link = "https://example.com"
        props = try Payload.properties(draft, target: target)
        XCTAssertEqual(Set(props.keys), Set(["title", "link-id"]))
        let page = try JSONSerialization.jsonObject(with: Payload.page(draft, children: [], target: target)) as! [String: Any]
        XCTAssertEqual((page["parent"] as? [String: String])?["data_source_id"], target.dataSource)
    }
    func testResolveTarget() async throws {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [TargetHTTP.self]
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        let client = NotionClient(token: "test", session: session)
        let id = Notebook.dataSource
        TargetHTTP.paths = []; TargetHTTP.replies = [(200, "{\"data_sources\":[{\"id\":\"\(id)\"}]}"), (200, schema)]
        let resolved = try await client.resolveTarget(Notebook.databaseURL + "?v=abcdef")
        XCTAssertEqual(resolved.name, "我的资料")
        XCTAssertEqual(TargetHTTP.paths, ["/v1/databases/4080e43c-7bb0-8058-9571-e6031802abdd", "/v1/data_sources/" + id])
        TargetHTTP.replies = [(404, "{}"), (200, schema)]
        XCTAssertEqual(try await client.resolveTarget(id), resolved)
        TargetHTTP.replies = [(200, "{\"data_sources\":[{\"id\":\"a\"},{\"id\":\"b\"}]}")]
        do { _ = try await client.resolveTarget(id); XCTAssertTrue(false) } catch {}
        XCTAssertThrowsError(try NotionTarget.identifier("https://evil.example/" + id))
        XCTAssertThrowsError(try NotionTarget.identifier("not-a-database"))
    }
    func testNamedTargetList() async throws {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [TargetHTTP.self]
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        let client = NotionClient(token: "test", session: session)
        TargetHTTP.paths = []
        TargetHTTP.replies = [
            (200, #"{"results":[{"object":"data_source","id":"a","title":[{"plain_text":"学习笔记"}],"parent":{"database_id":"parent"}},{"object":"data_source","id":"trash","in_trash":true}],"has_more":true,"next_cursor":"next"}"#),
            (200, #"{"results":[{"object":"data_source","id":"b","title":[{"text":{"content":"学习笔记"}}]},{"object":"data_source","id":"a","title":[]},{"object":"page","id":"page"},{"object":"data_source","id":"c","title":[]}],"has_more":false}"#)
        ]
        let choices = try await client.availableTargets()
        XCTAssertEqual(choices.count, 3)
        XCTAssertEqual(choices.filter { $0.name == "学习笔记" }.count, 2)
        XCTAssertEqual(choices.first { $0.id == "a" }?.url, "https://www.notion.so/parent")
        XCTAssertEqual(choices.first { $0.id == "c" }?.name, "未命名数据库")
        XCTAssertEqual(TargetHTTP.paths, ["/v1/search", "/v1/search"])
        TargetHTTP.replies = [(200, #"{"results":[],"has_more":false}"#)]
        XCTAssertEqual(try await client.availableTargets(), [])
        TargetHTTP.replies = [(200, #"{"results":[],"has_more":true,"next_cursor":"same"}"#), (200, #"{"results":[],"has_more":true,"next_cursor":"same"}"#)]
        do { _ = try await client.availableTargets(); XCTAssertTrue(false) } catch {}
        TargetHTTP.replies = [(401, "{}")]
        do { _ = try await client.availableTargets(); XCTAssertTrue(false) } catch { XCTAssertEqual((error as? APIError)?.status, 401) }
    }

    @MainActor func testSwitchAndRecovery() async throws {
        let audit = AuditTests(); let defaults = audit.defaults(); let directory = try audit.folder()
        let target = try target(); let client = TargetNotion(target)
        let store = NoteStore(directory: directory, targetDefaults: defaults, readToken: { "test" }, makeClient: { _ in client })
        store.edit(\.body, "保留正文"); store.edit(\.link, "保留原链接")
        try store.setTarget(target)
        XCTAssertFalse(store.showsLink); XCTAssertEqual(store.draft.link, "保留原链接")
        XCTAssertEqual(NotionTarget.load(defaults: defaults), target)
        client.api.failure = URLError(.timedOut)
        await store.save()
        XCTAssertTrue(store.draft.awaitingConfirmation)
        XCTAssertThrowsError(try store.setTarget(.legacy))
        let restarted = NoteStore(directory: directory, targetDefaults: defaults, readToken: { "test" }, makeClient: { _ in client })
        await restarted.save()
        XCTAssertEqual(client.api.calls, 1); XCTAssertEqual(restarted.draft.body, "保留正文")
        restarted.clearPendingAfterVerification()
        var linked = target; linked.linkProperty = "链接"
        try restarted.setTarget(linked); XCTAssertTrue(restarted.showsLink)
        XCTAssertEqual(restarted.draft.link, "保留原链接")
    }
    @MainActor func testCapabilitiesRefresh() async throws {
        let audit = AuditTests(), initial = try target()
        let defaults = audit.defaults(), directory = try audit.folder()
        let client = TargetNotion(initial)
        let store = NoteStore(directory: directory, targetDefaults: defaults, readToken: { "test" }, makeClient: { _ in client })
        try store.setTarget(initial)
        XCTAssertFalse(store.showsLink)
        var notifications = 0
        let observation = store.$target.dropFirst().sink { _ in notifications += 1 }
        defer { observation.cancel() }
        await store.refreshTargetCapabilities()
        XCTAssertEqual(notifications, 0)
        var refreshed = initial; refreshed.linkProperty = "source-link-id"
        client.refreshed = refreshed
        await store.refreshTargetCapabilities()
        XCTAssertTrue(store.showsLink)
        XCTAssertEqual(notifications, 1)
        await store.refreshTargetCapabilities()
        XCTAssertEqual(notifications, 1)
        XCTAssertEqual(NotionTarget.load(defaults: defaults).linkProperty, "source-link-id")
        store.edit(\.body, "保留正文")
        store.edit(\.link, "https://example.com")
        client.refreshed = initial
        await store.refreshTargetCapabilities()
        XCTAssertFalse(store.showsLink)
        XCTAssertEqual(store.draft.link, "https://example.com")
        store.draft.awaitingConfirmation = true
        client.refreshed = refreshed
        await store.refreshTargetCapabilities()
        XCTAssertFalse(store.showsLink)
    }

    @MainActor func testResumeWithoutMetadata() async throws {
        let audit = AuditTests(); let defaults = audit.defaults(); let target = try target()
        let directory = try audit.folder(); let client = TargetNotion(target)
        client.api.appendFailure = URLError(.timedOut)
        let store = NoteStore(directory: directory, targetDefaults: defaults, readToken: { "test" }, makeClient: { _ in client })
        try store.setTarget(target)
        store.edit(\.body, (0..<130).map { "段落 \($0)" }.joined(separator: "\n\n"))
        await store.save()
        XCTAssertEqual(store.draft.remotePageID, "page-1")
        let restarted = NoteStore(directory: directory, targetDefaults: defaults, readToken: { "test" }, makeClient: { _ in client })
        await restarted.save()
        XCTAssertEqual(client.api.calls, 1); XCTAssertEqual(client.api.children, 130)
        XCTAssertEqual(restarted.draft.body, "")
    }
}
