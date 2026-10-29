import Foundation
import UniformTypeIdentifiers

final class FakeNotion: NotionSaving {
    var found: String?
    var failure: Error?
    var calls = 0
    var queryCalls = 0
    var uploads = 0
    func find(_ id: String) async throws -> String? { queryCalls += 1; return found }
    func create(_ payload: Data) async throws -> String {
        calls += 1
        if let failure { throw failure }
        return "https://www.notion.so/test-page"
    }
    func uploadFile(name: String, mime: String, data: Data) async throws -> String {
        uploads += 1
        if let failure { throw failure }
        return "upload-" + name
    }
}

final class NoteTests: XCTestCase {
    func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("LearningNotesTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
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
        store.edit(\.body, "仅本地")
        await store.save()
        XCTAssertTrue(store.showSettings)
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
        // 单段超长正文：按 rich_text 1600 上限切块，而不是每行一块
        draft.body = String(repeating: "学习👩🏽‍💻", count: 2000)
        draft.link = "https://example.com/article"
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Payload.make(draft)) as? [String: Any])
        let blocks = try XCTUnwrap(object["children"] as? [[String: Any]])
        let contents = blocks.compactMap { block -> String? in
            let paragraph = block["paragraph"] as? [String: Any]
            let rich = paragraph?["rich_text"] as? [[String: Any]]
            return (rich?.first?["text"] as? [String: Any])?["content"] as? String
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
    func testInvalidLinkAndOversizedPayloadRejectedWithoutTruncation() throws {
        var draft = Draft(); draft.body = "记录"; draft.link = "javascript:alert(1)"
        XCTAssertThrowsError(try Payload.make(draft))
        draft.link = ""; draft.body = String(repeating: "a", count: 160001)
        XCTAssertThrowsError(try Payload.make(draft))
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
