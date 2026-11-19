import Foundation
import UniformTypeIdentifiers

final class FakeNotion: NotionSaving {
    var found: String?
    var failure: Error?
    /// 下一次追加失败（模拟写到一半超时）
    var appendFailure: Error?
    var calls = 0
    var queryCalls = 0
    var uploads = 0
    var appendCalls = 0
    /// 页面上已写入的顶层块数
    var children = 0
    private func count(_ payload: Data) -> Int {
        ((try? JSONSerialization.jsonObject(with: payload)) as? [String: Any])?["children"].flatMap { $0 as? [Any] }?.count ?? 0
    }
    func find(_ id: String) async throws -> NotionPage? { queryCalls += 1; return found.map { NotionPage(id: "page-1", url: $0) } }
    func create(_ payload: Data) async throws -> NotionPage {
        calls += 1
        if let failure { throw failure }
        children = count(payload)
        found = "https://www.notion.so/test-page"
        return NotionPage(id: "page-1", url: "https://www.notion.so/test-page")
    }
    func childCount(_ pageID: String) async throws -> Int { children }
    func append(_ pageID: String, children payload: Data) async throws {
        appendCalls += 1
        if let error = appendFailure { appendFailure = nil; throw error }
        children += count(payload)
    }
    func uploadFile(name: String, mime: String, data: Data) async throws -> String {
        uploads += 1
        if let failure { throw failure }
        return "upload-" + name
    }
}

/// 拦截 URLSession：先回 429，再回 200，验证限流重试。
final class StubProtocol: URLProtocol {
    nonisolated(unsafe) static var statuses: [Int] = []
    nonisolated(unsafe) static var requests = 0
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requests += 1
        let status = Self.statuses.isEmpty ? 200 : Self.statuses.removeFirst()
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Retry-After": "0"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"id":"p","url":"https://www.notion.so/p"}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private final class FlomoStubProtocol: URLProtocol {
    nonisolated(unsafe) static var reply = (200, #"{"code":0,"message":"success"}"#)
    nonisolated(unsafe) static var requests: [URLRequest] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var snapshot = request
        if let stream = request.httpBodyStream {
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1024)
            stream.open()
            defer { stream.close() }
            while case let length = stream.read(&buffer, maxLength: buffer.count), length > 0 {
                data.append(contentsOf: buffer.prefix(length))
            }
            snapshot.httpBody = data
        }
        Self.requests.append(snapshot)
        let (status, body) = Self.reply
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class NoteTests: XCTestCase {
    @MainActor func testFlomoSaveAndRecovery() async throws {
        let directory = try folder()
        let suite = "dengzai-flomo-tests-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite); FlomoStubProtocol.requests = [] }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FlomoStubProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let endpoint = "https://flomoapp.com/iwh/Mg/test-secret/"
        var formatted = Draft(datedTitle: false)
        formatted.title = "不发送这个标题"
        formatted.body = "**粗体** *斜体*\n- 无序\n1. 有序"
        XCTAssertEqual(try FlomoClient.content(for: formatted), formatted.body)
        var credential = ""
        func makeStore() -> NoteStore {
            NoteStore(directory: directory, targetDefaults: defaults, readToken: { fatalError("flomo must not read Notion credentials") },
                      readFlomoURL: { credential }, writeFlomoURL: { credential = $0 }, flomoClient: FlomoClient(session: session))
        }
        let store = makeStore()
        try store.setService(.flomo)
        XCTAssertTrue(!store.showsTitle && !store.showsLink && !store.connected)
        store.edit(\.title, "今日想法")
        store.edit(\.body, "Hello, #flomo\n再写一行")
        store.edit(\.link, "https://example.com/")
        var openedSettings = false
        store.onMissingCredentials = { openedSettings = true }
        await store.save()
        XCTAssertTrue(openedSettings && FlomoStubProtocol.requests.isEmpty)
        XCTAssertThrowsError(try store.setFlomoURL("https://flomoapp.com.evil.test/iwh/Mg/token/"))
        XCTAssertThrowsError(try store.setFlomoURL("http://flomoapp.com/iwh/Mg/token/"))
        try store.setFlomoURL(" \(endpoint)\n")
        XCTAssertEqual(credential, endpoint)
        XCTAssertEqual(NoteService.load(defaults: defaults), .flomo)
        XCTAssertTrue(FlomoStubProtocol.requests.isEmpty)

        store.edit(\.body, "![](media/example.png)")
        await store.save()
        XCTAssertTrue(store.isError && !store.locked && FlomoStubProtocol.requests.isEmpty)
        XCTAssertEqual(store.draft.body, "![](media/example.png)")
        store.edit(\.body, "Hello, #flomo\n再写一行")
        FlomoStubProtocol.reply = (200, #"{"code":1}"#)
        await store.save()
        XCTAssertTrue(store.isError && !store.locked && !store.draft.body.isEmpty)
        XCTAssertFalse(try store.disk.load().awaitingConfirmation)
        let request = try XCTUnwrap(FlomoStubProtocol.requests.last)
        XCTAssertEqual(request.url?.absoluteString, endpoint)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try XCTUnwrap(request.httpBody)
        XCTAssertEqual(try JSONDecoder().decode([String:String].self, from: body), ["content":"Hello, #flomo\n再写一行"])
        XCTAssertEqual(store.draft.title, "今日想法")
        XCTAssertEqual(store.draft.link, "https://example.com/")

        FlomoStubProtocol.reply = (502, "")
        await store.save()
        let persisted = try store.disk.load()
        XCTAssertTrue(persisted.awaitingConfirmation)
        XCTAssertEqual(persisted.pendingService, .flomo)
        NoteService.appleNotes.persist(defaults: defaults)
        let restored = makeStore()
        XCTAssertEqual(restored.service, .flomo)
        await restored.save()
        XCTAssertEqual(FlomoStubProtocol.requests.count, 2)
        XCTAssertThrowsError(try restored.setService(.appleNotes))
        restored.confirmFlomoSaved()
        XCTAssertTrue(restored.draft.body.isEmpty)
        XCTAssertEqual(FlomoStubProtocol.requests.count, 2)

        restored.edit(\.body, "第二条")
        FlomoStubProtocol.reply = (200, #"{"code":0}"#)
        await restored.save()
        XCTAssertEqual(FlomoStubProtocol.requests.count, 3)
        XCTAssertTrue(try restored.disk.load().body.isEmpty)
    }
    @MainActor func testObsidianSaveAndRecovery() async throws {
        let directory = try folder()
        let vault = try folder()
        let suite = "dengzai-obsidian-tests-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        func makeStore() -> NoteStore {
            NoteStore(directory: directory, targetDefaults: defaults, readToken: { fatalError("Obsidian must not read a network credential") })
        }
        let store = makeStore()
        try store.setService(.obsidian)
        XCTAssertThrowsError(try store.setObsidianDirectory(directory))
        try store.setObsidianDirectory(vault)
        store.edit(\.title, "读书/摘录")
        store.edit(\.link, "https://example.com/source")
        store.edit(\.body, "#读书/摘录\n\n**正文**\n\n![](media/missing.png)")
        await store.save()
        XCTAssertTrue(store.isError)
        XCTAssertFalse(store.draft.awaitingConfirmation)
        XCTAssertTrue(store.draft.body.contains("missing.png"))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: vault.path), [])

        let image = Data([1, 2, 3, 4])
        let path = try store.disk.saveImage(image, type: .png)
        let body = "#读书/摘录\n\n**正文**\n\n![](\(path))"
        store.edit(\.body, body)
        var pending = store.draft
        pending.pendingService = .obsidian
        pending.awaitingConfirmation = true
        pending.obsidianPendingDirectory = vault
        try store.disk.save(pending)
        let file = try ObsidianExport.write(pending, to: vault, from: directory)
        XCTAssertTrue(file.lastPathComponent.hasPrefix("读书-摘录"))
        let markdown = body + "\n\n来源：<https://example.com/source>\n"
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), markdown)
        XCTAssertEqual(try Data(contentsOf: file.deletingLastPathComponent().appendingPathComponent(path)), image)

        let reloaded = makeStore()
        XCTAssertEqual(reloaded.service, .obsidian)
        XCTAssertEqual(reloaded.obsidianDirectory?.resolvingSymlinksInPath().path, vault.resolvingSymlinksInPath().path)
        XCTAssertThrowsError(try reloaded.setService(.flomo))
        try Data("来自 Obsidian 的改动".utf8).write(to: file)
        await reloaded.save()
        XCTAssertTrue(reloaded.isError && reloaded.draft.awaitingConfirmation)
        XCTAssertEqual(reloaded.draft.body, body)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "来自 Obsidian 的改动")
        try Data(markdown.utf8).write(to: file)
        await reloaded.save()
        XCTAssertEqual(reloaded.lastSavedURL, file.resolvingSymlinksInPath().absoluteString)
        XCTAssertTrue(reloaded.draft.body.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: reloaded.disk.media.path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: vault.path).count, 1)

        reloaded.edit(\.body, "纯文本 #保留标签")
        await reloaded.save()
        let textURL = try XCTUnwrap(reloaded.lastSavedURL.flatMap { URL(string: $0) })
        XCTAssertEqual(textURL.deletingLastPathComponent().path, vault.resolvingSymlinksInPath().path)
        XCTAssertEqual(try String(contentsOf: textURL, encoding: .utf8), "纯文本 #保留标签")
    }

    func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("LearningNotesTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }
    @MainActor func testDefaultDateRefreshesOnlyUntouchedDrafts() throws {
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: Draft.titleDateKey)
        let previousFormat = defaults.object(forKey: Draft.titleDateFormatKey)
        defaults.set(true, forKey: Draft.titleDateKey)
        defaults.set("YYYY-MM-DD 测试", forKey: Draft.titleDateFormatKey)
        defer {
            defaults.set(previous, forKey: Draft.titleDateKey)
            defaults.set(previousFormat, forKey: Draft.titleDateFormatKey)
        }
        let today = Date()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today)!
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today)!
        let dir = try folder()
        let disk = DraftDisk(directory: dir)
        let original = Draft(now: yesterday, datedTitle: true)
        try disk.save(original)
        let store = NoteStore(directory: dir, readToken: { "" })
        XCTAssertEqual(store.draft.title, Draft.datePrefix(today))
        XCTAssertEqual(store.draft.id, original.id)
        XCTAssertEqual(try disk.load(), store.draft)
        store.refreshDefaultDate(now: tomorrow)
        XCTAssertEqual(store.draft.title, Draft.datePrefix(tomorrow))
        XCTAssertEqual(try disk.load(), store.draft)
        for kind in 0..<5 {
            var draft = original
            switch kind {
            case 0: draft.body = "昨天写下的想法"
            case 1: draft.title += "自定义标题"
            case 2: draft.link = "https://example.com"
            case 3: draft.awaitingConfirmation = true
            default: defaults.set(false, forKey: Draft.titleDateKey)
            }
            try disk.save(draft)
            let restored = NoteStore(directory: dir, readToken: { "" })
            restored.refreshDefaultDate(now: tomorrow)
            XCTAssertEqual(restored.draft, draft)
            XCTAssertEqual(try disk.load(), draft)
        }
    }

    @MainActor func testEditingNeverSendsAndRelaunchRestoresSameDraft() throws {
        let api = FakeNotion(), url = try folder()
        let store = NoteStore(directory: url, readToken: { "test" }, makeClient: { _ in api })
        store.edit(\.body, "从这篇推文想到的\n第二段")
        store.edit(\.link, "https://x.com/example/status/123")
        store.edit(\.title, "2026-10-29 · 新的理解")
        let restarted = NoteStore(directory: url, readToken: { "test" }, makeClient: { _ in api })
        XCTAssertEqual(store.draft, restarted.draft)
        XCTAssertEqual(api.calls, 0)
        XCTAssertEqual(api.queryCalls, 0)
    }
    @MainActor func testSuccessfulSaveStartsFreshOnlyAfterResponse() async throws {
        let api = FakeNotion(), url = try folder()
        let store = NoteStore(directory: url, readToken: { "test" }, makeClient: { _ in api })
        let image = try store.disk.saveImage(Data([0x89, 0x50]), type: .png)
        try FileManager.default.createDirectory(at: url.appendingPathComponent("Saved"), withIntermediateDirectories: true)
        store.edit(\.body, "我的感想\n![](\(image))")
        let id = store.draft.id
        await store.save()
        XCTAssertEqual(api.calls, 1)
        XCTAssertEqual(api.uploads, 1)
        XCTAssertNotEqual(id, store.draft.id)
        XCTAssertEqual(store.draft.body, "")
        XCTAssertEqual(try store.disk.load(), store.draft)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.appendingPathComponent("Saved").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.disk.media.path))
    }
    @MainActor func testRejectedSaveRetainsEditableDraft() async throws {
        let api = FakeNotion(); api.failure = APIError(status: 403)
        let store = NoteStore(directory: try folder(), readToken: { "test" }, makeClient: { _ in api })
        store.edit(\.body, "不能丢失")
        let id = store.draft.id
        await store.save()
        XCTAssertEqual(id, store.draft.id)
        XCTAssertEqual(store.draft.body, "不能丢失")
        XCTAssertFalse(store.draft.awaitingConfirmation)
        XCTAssertFalse(store.locked)
    }
    @MainActor func testTimeoutAndRestartCannotDuplicatePage() async throws {
        let api = FakeNotion(); api.failure = URLError(.timedOut)
        let url = try folder()
        let store = NoteStore(directory: url, readToken: { "test" }, makeClient: { _ in api })
        store.edit(\.body, "超时也不能丢")
        await store.save()
        XCTAssertTrue(store.draft.awaitingConfirmation)
        let restarted = NoteStore(directory: url, readToken: { "test" }, makeClient: { _ in api })
        restarted.edit(\.body, "不应覆盖正在核对的原文")
        XCTAssertEqual(restarted.draft.body, "超时也不能丢")
        await restarted.save()
        XCTAssertEqual(api.calls, 1)
        XCTAssertEqual(restarted.draft.body, "超时也不能丢")
        api.found = "https://www.notion.so/confirmed"
        await restarted.save()
        XCTAssertEqual(api.calls, 1)
        XCTAssertEqual(restarted.draft.body, "")
        XCTAssertEqual(restarted.lastSavedURL, api.found)
    }
    @MainActor func testNoTokenOpensSettingsWithoutUploading() async throws {
        let api = FakeNotion()
        let store = NoteStore(directory: try folder(), readToken: { "" }, makeClient: { _ in api })
        var requestedCredentials = false
        store.onMissingCredentials = { requestedCredentials = true }
        store.edit(\.body, "仅本地")
        await store.save()
        XCTAssertTrue(requestedCredentials)
        XCTAssertEqual(api.calls, 0)
        XCTAssertEqual(store.draft.body, "仅本地")
    }
    @MainActor func testCorruptedFileIsNeverOverwritten() throws {
        let url = try folder(), contents = Data("broken draft".utf8)
        try contents.write(to: url.appendingPathComponent("draft.json"))
        let store = NoteStore(directory: url, readToken: { "" })
        store.edit(\.body, "不能覆盖")
        XCTAssertTrue(store.loadFailed)
        XCTAssertEqual(try Data(contentsOf: store.disk.file), contents)
    }
    func testLongUnicodeBodyRoundTripsIntoNotionBlocks() throws {
        var draft = Draft()
        // 单段超长正文：同一段落内按 rich_text 1600 上限切成多个片段，不拆断字形簇
        draft.body = String(repeating: "学习👩🏽‍💻", count: 2000)
        draft.link = "https://example.com/article"
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Payload.make(draft)) as? [String: Any])
        let blocks = try XCTUnwrap(object["children"] as? [[String: Any]])
        let contents = blocks.flatMap { block -> [String] in
            let paragraph = block["paragraph"] as? [String: Any]
            let rich = paragraph?["rich_text"] as? [[String: Any]] ?? []
            return rich.compactMap { ($0["text"] as? [String: Any])?["content"] as? String }
        }
        XCTAssertGreaterThan(contents.count, 1)
        XCTAssertEqual(contents.joined(), draft.body)
        XCTAssertTrue(contents.allSatisfy { $0.utf16.count <= 1600 })
    }

    func testBlankOrNewlineSeparatedParagraphsBecomeSeparateBlocks() throws {
        var draft = Draft()
        draft.body = "第一段想法\n第二段补充\n\n第三段小结"
        draft.title = "分段"
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: try Payload.make(draft)) as? [String: Any])
        let blocks = try XCTUnwrap(object["children"] as? [[String: Any]])
        let types = blocks.map { $0["type"] as? String }
        XCTAssertEqual(types, ["paragraph", "paragraph", "paragraph"])
        let texts = blocks.compactMap { block -> String? in
            let paragraph = block["paragraph"] as? [String: Any]
            let rich = paragraph?["rich_text"] as? [[String: Any]]
            return (rich?.first?["text"] as? [String: Any])?["content"] as? String
        }
        XCTAssertEqual(texts, ["第一段想法", "第二段补充", "第三段小结"])
    }
    func testInvalidLinkRejectedAndLongBodySplitsIntoBatches() throws {
        var draft = Draft(); draft.body = "记录"; draft.link = "javascript:alert(1)"
        XCTAssertThrowsError(try Payload.make(draft))
        draft.link = ""; draft.body = String(repeating: "a", count: 400_001)
        let children = try NoteMarkup.children(NoteMarkup.parse(draft.body))
        var start = 0, batches = 0, total = ""
        while start < children.count {
            let batch = Payload.nextBatch(children, from: start)
            XCTAssertTrue(batch.count <= Payload.maxBlocksPerRequest)
            XCTAssertTrue(try Payload.append(Array(children[batch])).count < 490_000)
            start = batch.upperBound; batches += 1
        }
        XCTAssertGreaterThan(batches, 1)
        for block in children {
            let rich = ((block["paragraph"] as? [String: Any])?["rich_text"] as? [[String: Any]]) ?? []
            total += rich.compactMap { ($0["text"] as? [String: Any])?["content"] as? String }.joined()
        }
        XCTAssertEqual(total, draft.body)
    }
    @MainActor func testLongNoteResumesAfterInterruptedAppendWithoutDuplicates() async throws {
        let api = FakeNotion(); api.appendFailure = URLError(.timedOut)
        let store = NoteStore(directory: try folder(), readToken: { "test" }, makeClient: { _ in api })
        store.edit(\.body, (1...250).map { "第 \($0) 行" }.joined(separator: "\n"))
        await store.save()
        XCTAssertTrue(store.draft.awaitingConfirmation)
        XCTAssertEqual(api.children, 100)
        await store.save()
        XCTAssertEqual(api.calls, 1)
        XCTAssertEqual(api.children, 250)
        XCTAssertEqual(store.draft.body, "")
        XCTAssertEqual(store.lastSavedURL, "https://www.notion.so/test-page")
    }
    func testRateLimitedRequestIsRetried() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        StubProtocol.statuses = [429, 200]; StubProtocol.requests = 0
        let client = NotionClient(token: "t", session: URLSession(configuration: config))
        let page = try await client.create(Data("{}".utf8))
        XCTAssertEqual(page.url, "https://www.notion.so/p")
        XCTAssertEqual(StubProtocol.requests, 2)
        StubProtocol.statuses = [429, 429, 429]; StubProtocol.requests = 0
        do { _ = try await client.create(Data("{}".utf8)); fatalError("expected 429") }
        catch let error as APIError { XCTAssertEqual(error.status, 429) }
        XCTAssertEqual(StubProtocol.requests, 3)
    }
    func testMarkdownAndImageBecomeNotionBlocks() throws {
        var draft = Draft()
        draft.body = """
        # 标题
        普通 **加粗** 和 *斜体* 与 `代码`
        - 第一条
        1. 第二条
        > 引用一句
        ---
        ![](media/demo.png)
        ![外链](https://example.com/a.png)
        ```
        code line
        ```
        """
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: try Payload.make(draft, uploads: ["media/demo.png": "file-1"])) as? [String: Any])
        let blocks = try XCTUnwrap(object["children"] as? [[String: Any]])
        let types = blocks.map { $0["type"] as? String }
        XCTAssertEqual(types, [
            "heading_1", "paragraph", "bulleted_list_item", "numbered_list_item",
            "quote", "divider", "image", "image", "code"
        ])
        let local = try XCTUnwrap(blocks[6]["image"] as? [String: Any])
        XCTAssertEqual(local["type"] as? String, "file_upload")
        let remote = try XCTUnwrap(blocks[7]["image"] as? [String: Any])
        XCTAssertEqual(remote["type"] as? String, "external")
        let paragraph = try XCTUnwrap(blocks[1]["paragraph"] as? [String: Any])
        let rich = try XCTUnwrap(paragraph["rich_text"] as? [[String: Any]])
        XCTAssertTrue(rich.contains { ($0["annotations"] as? [String: Any])?["bold"] as? Bool == true })
        XCTAssertTrue(rich.contains { ($0["annotations"] as? [String: Any])?["italic"] as? Bool == true })
        XCTAssertTrue(rich.contains { ($0["annotations"] as? [String: Any])?["code"] as? Bool == true })
    }
    func testDividerMarkersParseLikeNotion() {
        XCTAssertTrue(NoteMarkup.isDividerMarker("---"))
        XCTAssertTrue(NoteMarkup.isDividerMarker("****"))
        XCTAssertTrue(NoteMarkup.isDividerMarker("_____"))
        XCTAssertTrue(NoteMarkup.isDividerMarker("  ----  "))
        XCTAssertFalse(NoteMarkup.isDividerMarker("--"))
        XCTAssertFalse(NoteMarkup.isDividerMarker("- - -"))
        XCTAssertFalse(NoteMarkup.isDividerMarker("- 列表"))
        let blocks = NoteMarkup.parse("上一段\n----\n***\n下一段")
        XCTAssertEqual(blocks.count, 4)
        if case .paragraph = blocks[0] {} else { fatalError("expected paragraph") }
        if case .divider = blocks[1] {} else { fatalError("expected divider") }
        if case .divider = blocks[2] {} else { fatalError("expected divider") }
        if case .paragraph = blocks[3] {} else { fatalError("expected paragraph") }
    }
}
