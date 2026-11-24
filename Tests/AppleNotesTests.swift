import AppKit
import Foundation

final class FakeAppleNotes: AppleNotesSaving {
    var folders: [AppleNotesFolder] = [
        AppleNotesFolder(id: "f-1", name: "备忘录", account: "iCloud"),
        AppleNotesFolder(id: "f-2", name: "工作", account: "iCloud")
    ]
    var createdNotes: [(title: String, body: String, link: String, folderID: String?, imageURLs: [URL])] = []
    var failure: Error?
    var onImport: ((URL?, String, Int, Date, String?) throws -> String)?
    @MainActor func importRichText(file: URL?, marker: String, imageCount: Int, since: Date, folderID: String?) async throws -> String {
        guard let onImport else { throw NoteError(message: "Unexpected Notes import") }
        return try onImport(file, marker, imageCount, since, folderID)
    }
    var attached:[URL]=[]
    var attachmentFailure:Error?
    func appendImage(noteID:String,url:URL) async throws {
        if let attachmentFailure { throw attachmentFailure }
        attached.append(url)
    }

    func availableFolders() async throws -> [AppleNotesFolder] {
        if let failure { throw failure }
        return folders
    }

    func createNote(title: String, body: String, link: String, folderID: String?, imageURLs: [URL]) async throws -> String {
        if let failure { throw failure }
        createdNotes.append((title: title, body: body, link: link, folderID: folderID, imageURLs: imageURLs))
        return "note-\(createdNotes.count)"
    }
}

final class AppleNotesTests: XCTestCase {
    func tempFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("AppleNotesTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    func testTargetAndFolderSerialization() throws {
        let folder = AppleNotesFolder(id: "x-1", name: "随手记", account: "iCloud")
        XCTAssertEqual(folder.displayName, "随手记")
        let nonIcloud = AppleNotesFolder(id: "x-2", name: "工作", account: "我的 Mac")
        XCTAssertEqual(nonIcloud.displayName, "工作 (我的 Mac)")

        let def = AppleNotesTarget.default
        XCTAssertTrue(def.isDefault)
        XCTAssertEqual(def.displayName, "默认备忘录")

        let custom = AppleNotesTarget(folderID: "x-1", folderName: "随手记", accountName: "iCloud")
        XCTAssertFalse(custom.isDefault)
        XCTAssertEqual(custom.displayName, "随手记")

        let defaults = UserDefaults.standard
        let prev = defaults.data(forKey: AppleNotesTarget.preferenceKey)
        defer { defaults.setValue(prev, forKey: AppleNotesTarget.preferenceKey) }

        custom.persist(defaults: defaults)
        let loaded = AppleNotesTarget.load(defaults: defaults)
        XCTAssertEqual(loaded, custom)
    }

    func testDateFormatNormalizationAndPrefix() {
        XCTAssertEqual(Draft.normalizeDateFormat("YYYY-MM-DD · "), "yyyy-MM-dd · ")
        XCTAssertEqual(Draft.normalizeDateFormat("YYYY/MM/DD - "), "yyyy/MM/dd - ")
        XCTAssertEqual(Draft.normalizeDateFormat("YYYY.MM.DD "), "yyyy.MM.dd ")
        XCTAssertEqual(Draft.normalizeDateFormat("YYYY年M月d日 "), "yyyy年M月d日 ")
        XCTAssertEqual(Draft.normalizeDateFormat(""), Draft.defaultDateFormat)

        let testDate = Date(timeIntervalSince1970: 1700000000)
        let formatted = Draft.formatTitleDate(testDate, pattern: "YYYY-MM-DD")
        XCTAssertFalse(formatted.isEmpty)
        let prefix = Draft.datePrefix(testDate, pattern: "YYYY-MM-DD · ")
        XCTAssertTrue(prefix.hasSuffix(" · "))
        XCTAssertEqual(prefix, formatted + " · ")

        // 自定义格式不含圆点时，不再强行加点
        let customNoDot = Draft.datePrefix(testDate, pattern: "YYYY-MM-DD - ")
        XCTAssertTrue(customNoDot.hasSuffix(" - "))
        XCTAssertFalse(customNoDot.contains("·"))
    }

    @MainActor func testStoreServiceAndAppleNotesSaving() async throws {
        let dir = try tempFolder()
        let fake = FakeAppleNotes()

        let defaults = UserDefaults.standard
        let prevService = defaults.string(forKey: NoteService.preferenceKey)
        let prevFolder = defaults.data(forKey: AppleNotesTarget.preferenceKey)
        let prevFormat = defaults.string(forKey: Draft.titleDateFormatKey)
        defer {
            defaults.setValue(prevService, forKey: NoteService.preferenceKey)
            defaults.setValue(prevFolder, forKey: AppleNotesTarget.preferenceKey)
            defaults.setValue(prevFormat, forKey: Draft.titleDateFormatKey)
        }

        let store = NoteStore(
            directory: dir,
            saveDelay: 0,
            makeClient: { _ in FakeNotion() },
            makeAppleNotesClient: { fake }
        )

        // Switch service to Apple Notes
        try store.setService(.appleNotes)
        XCTAssertEqual(store.service, .appleNotes)
        XCTAssertTrue(store.connected)
        XCTAssertTrue(store.showsLink)

        // Set custom date format
        store.setTitleDateFormat("YYYY/MM/DD")
        XCTAssertEqual(store.titleDateFormat, "YYYY/MM/DD")
        XCTAssertTrue(store.draft.title.contains("/"))

        // Set target folder
        try store.setAppleNotesTarget(AppleNotesTarget(folderID: "f-2", folderName: "工作", accountName: "iCloud"))
        XCTAssertEqual(store.appleNotesTarget.folderName, "工作")

        // Edit body & link
        store.edit(\.body, "# 一级标题\n\n测试正文内容与**粗体**")
        store.edit(\.link, "https://example.com")
        store.flush()

        // Save to Apple Notes
        await store.save()

        XCTAssertFalse(store.isError)
        XCTAssertEqual(fake.createdNotes.count, 1)
        let created = fake.createdNotes[0]
        XCTAssertEqual(created.folderID, "f-2")
        XCTAssertEqual(created.link, "https://example.com")
        XCTAssertTrue(created.body.contains("测试正文"))
        XCTAssertTrue(store.message.contains("已保存到 Apple 备忘录"))
        // After save, local draft is fresh
        XCTAssertTrue(store.draft.body.isEmpty)

        // Failure handling
        fake.failure = NoteError(message: "权限不足")
        store.edit(\.body, "新的未保存内容")
        store.flush()
        await store.save()

        XCTAssertTrue(store.isError)
        XCTAssertTrue(store.message.contains("权限不足"))
        XCTAssertEqual(store.draft.body, "新的未保存内容")
    }

    func testHTMLRendering() {
        let html = AppleNotesClient.renderHTML(
            title: "2026-11-13 · 学习",
            body: "# 标题一\n段落带**粗体**与`代码`\n- 列表项 1\n- 列表项 2\n1. 有序 1\n2. 有序 2\n- [ ] 未完成\n- [x] 已完成\n```\n代码块\n```\n---\n> 引用",
            link: "https://example.com"
        )
        XCTAssertTrue(html.contains("<h1>2026-11-13 · 学习</h1>"))
        XCTAssertTrue(html.contains("<a href=\"https://example.com\">https://example.com</a>"))
        XCTAssertTrue(html.contains("<h1>标题一</h1>"))
        XCTAssertTrue(html.contains("<b>粗体</b>"))
        XCTAssertTrue(html.contains("<tt>代码</tt>"))
        XCTAssertTrue(html.contains("<ul><li>列表项 1</li><li>列表项 2</li></ul>"))
        XCTAssertTrue(html.contains("<ol><li>有序 1</li><li>有序 2</li></ol>"))
        XCTAssertTrue(html.contains("☐ 未完成"))
        XCTAssertTrue(html.contains("☑ <s>已完成</s>"))
        XCTAssertTrue(html.contains("<tt>代码块</tt>"))
        XCTAssertTrue(html.contains("<hr>"))
        XCTAssertTrue(html.contains("&gt; 引用"))
        let wrapped = AppleNotesClient.wrapHTMLDocument(html)
        XCTAssertTrue(wrapped.hasPrefix("<html><body style=\"font-family: -apple-system; font-size: 15px\">"))
        XCTAssertTrue(wrapped.hasSuffix("</body></html>"))
    }

    @MainActor func testTitleFollowsDateFormatChanges() throws {
        let dir = try tempFolder()
        let fake = FakeAppleNotes()
        let store = NoteStore(
            directory: dir,
            saveDelay: 0,
            makeClient: { _ in FakeNotion() },
            makeAppleNotesClient: { fake }
        )

        // 验证标题提取逻辑
        XCTAssertEqual(Draft.extractTitleSuffix(from: "2026-11-13 · "), "")
        XCTAssertEqual(Draft.extractTitleSuffix(from: "2026-11-13 · 我的日记"), "我的日记")
        XCTAssertEqual(Draft.extractTitleSuffix(from: "2026/11/13 - 随手记"), "随手记")
        XCTAssertEqual(Draft.extractTitleSuffix(from: "[2026.11.13] 计划"), "计划")
        XCTAssertEqual(Draft.extractTitleSuffix(from: "yyyy-MM-dd · 随手记"), "随手记")
        XCTAssertEqual(Draft.extractTitleSuffix(from: "yyyy-MM-dd2026-11-13 水电费水电费"), "水电费水电费")
        XCTAssertEqual(Draft.extractTitleSuffix(from: "2026-11-13 · 2026-11-13 · 水电费水电费"), "水电费水电费")
        XCTAssertEqual(Draft.extractTitleSuffix(from: "纯文本没有日期"), nil)

        // 验证小写 mm 转大写 MM（避免按分钟格式化）
        XCTAssertEqual(Draft.normalizeDateFormat("yyyy-mm-dd"), "yyyy-MM-dd")
        XCTAssertEqual(Draft.normalizeDateFormat("yyyy/mm/dd · "), "yyyy/MM/dd · ")

        // 初始标题带默认日期格式
        let initialTitle = store.draft.title
        XCTAssertTrue(initialTitle.contains(" · "))

        // 更改为带 - 的格式，即便有正文，标题也跟着变
        store.edit(\.body, "已写了一些正文")
        store.setTitleDateFormat("YYYY-MM-DD - ")
        XCTAssertEqual(store.titleDateFormat, "YYYY-MM-DD - ")
        XCTAssertTrue(store.draft.title.contains(" - "))
        XCTAssertFalse(store.draft.title.contains(" · "))

        // 用户在标题后添加了自定义文字，再修改格式，自定义文字保留，日期部分替换
        store.edit(\.title, store.draft.title + "重要会议")
        store.setTitleDateFormat("YYYY/MM/DD : ")
        XCTAssertTrue(store.draft.title.contains("重要会议"))
        XCTAssertTrue(store.draft.title.contains("/"))
        XCTAssertTrue(store.draft.title.contains(" : "))

        // 关闭标题带日期，日期前缀去掉，保留自定义部分
        store.setTitleIncludesDate(false)
        XCTAssertEqual(store.draft.title, "重要会议")

        // 重新开启标题带日期，前缀恢复
        store.setTitleIncludesDate(true)
        XCTAssertTrue(store.draft.title.hasPrefix(Draft.datePrefix(Date(), pattern: "YYYY/MM/DD : ")))
        XCTAssertTrue(store.draft.title.hasSuffix("重要会议"))

        // 测试用户报告场景：连续键入带自定义字串的格式（如 YYYY-MM-DD 测试），绝不自我累加
        let blankDir = try tempFolder()
        let blankStore = NoteStore(
            directory: blankDir,
            saveDelay: 0,
            makeClient: { _ in FakeNotion() },
            makeAppleNotesClient: { fake }
        )
        // 模拟逐字输入
        blankStore.setTitleDateFormat("YYYY-MM-DD ")
        blankStore.setTitleDateFormat("YYYY-MM-DD 测")
        blankStore.setTitleDateFormat("YYYY-MM-DD 测试")
        let expectedCustom = Draft.datePrefix(Date(), pattern: "YYYY-MM-DD 测试")
        XCTAssertEqual(blankStore.draft.title, expectedCustom)
        // 确保不会出现重复两遍或三遍 "测试"
        XCTAssertFalse(blankStore.draft.title.contains("测试测试"))

        // 验证清理重复前缀尾巴逻辑

        // 验证占位文本空格规整
        let placeholderWithSpace = Draft.titlePlaceholder(date: Date(), pattern: "YYYY-MM-DD 测试")
        XCTAssertTrue(placeholderWithSpace.contains("测试 想给它起个什么标题？"))
    }
    @MainActor func testPendingAppleNotesSurvivesRestartWithoutDuplicateWrites() async throws {
        let dir = try tempFolder()
        let suite = "AppleNotesCheckpoint-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        var draft = Draft(datedTitle:false)
        draft.title = "保留标题"
        draft.body = "保留原文"
        draft.pendingService = .appleNotes
        draft.awaitingConfirmation = true
        try DraftDisk(directory:dir).save(draft)
        let fake = FakeAppleNotes()
        let store = NoteStore(directory:dir,targetDefaults:defaults,readToken:{ "" },makeAppleNotesClient:{ fake })
        XCTAssertEqual(store.service,.appleNotes)
        await store.save()
        XCTAssertEqual(fake.createdNotes.count,0)
        XCTAssertEqual(store.draft.body,"保留原文")
        XCTAssertThrowsError(try store.setService(.notion))
        draft.appleNoteID = "existing-note"
        draft.appleAttachmentPending = true
        try DraftDisk(directory:dir).save(draft)
        let resumed = NoteStore(directory:dir,targetDefaults:defaults,readToken:{ "" },makeAppleNotesClient:{ fake })
        await resumed.save()
        XCTAssertTrue(fake.attached.isEmpty)
        XCTAssertEqual(fake.createdNotes.count,0)
        XCTAssertEqual(resumed.draft.appleNoteID,"existing-note")
        resumed.confirmAppleNotesSaved()
        XCTAssertTrue(resumed.draft.body.isEmpty)
    }

    @MainActor func testInlineImagesImportOnceAndKeepPosition() async throws {
        let dir = try tempFolder()
        let media = dir.appendingPathComponent("media", isDirectory: true)
        try FileManager.default.createDirectory(at: media, withIntermediateDirectories: false)
        let firstPNG = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC"))
        let secondPNG = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNgYPgPAAEDAQAIicLsAAAAAElFTkSuQmCC"))
        try firstPNG.write(to: media.appendingPathComponent("first.png"))
        try secondPNG.write(to: media.appendingPathComponent("second.png"))
        let suite = "AppleNotesRichText-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let fake = FakeAppleNotes()
        var firstAttempt = true
        var ticket: (String, Date)?
        fake.onImport = { file, marker, count, since, folder in
            XCTAssertEqual(count, 2)
            XCTAssertEqual(folder, "f-2")
            if firstAttempt {
                firstAttempt = false
                ticket = (marker, since)
                let url = try XCTUnwrap(file)
                XCTAssertEqual(url.pathExtension, "enex")
                let data = try Data(contentsOf: url)
                let doc = try XMLDocument(data: data, options: [])
                let title = try XCTUnwrap(doc.nodes(forXPath: "/en-export/note/title").first?.stringValue)
                XCTAssertEqual(title, "测试笔记")
                let content = try XCTUnwrap(doc.nodes(forXPath: "/en-export/note/content").first?.stringValue)
                let bodyStyle = "font-family: -apple-system; font-size: \(AppleNotesClient.bodyFontSizePx)px"
                XCTAssertTrue(content.contains("<div style=\"\(bodyStyle)\">Body 开头图片之后"))
                let pieces = content.components(separatedBy: "<en-media ")
                XCTAssertEqual(pieces.count, 3)
                XCTAssertFalse(pieces[0].contains("开头图片之后"))
                XCTAssertTrue(pieces[1].contains("Body 开头图片之后"))
                XCTAssertTrue(pieces[1].contains("<b>重点</b>"))
                XCTAssertTrue(pieces[1].contains("<div style=\"\(bodyStyle)\"><en-todo checked=\"false\"/>待办事项</div>"))
                XCTAssertTrue(pieces[2].contains("中间图片之后"))
                let resourceNodes = try doc.nodes(forXPath: "/en-export/note/resource")
                XCTAssertEqual(resourceNodes.count, 2)
                let names = resourceNodes.compactMap { try? $0.nodes(forXPath: "resource-attributes/file-name").first?.stringValue }
                XCTAssertEqual(names, [marker + "0.png", marker + "1.png"])
                let decoded = resourceNodes.compactMap { node -> Data? in
                    guard let b64 = try? node.nodes(forXPath: "data").first?.stringValue else { return nil }
                    return Data(base64Encoded: b64)
                }
                XCTAssertEqual(decoded, [firstPNG, secondPNG])
                throw NoteError(message: "Simulate lost import confirmation")
            }
            XCTAssertTrue(file == nil)
            XCTAssertEqual(marker, ticket?.0)
            XCTAssertEqual(since, ticket?.1)
            return "test-inline-note"
        }
        let original = NoteStore(directory: dir, targetDefaults: defaults, readToken: { "" }, makeAppleNotesClient: { fake })
        try original.setService(.appleNotes)
        try original.setAppleNotesTarget(AppleNotesTarget(folderID: "f-2", folderName: "工作", accountName: "iCloud"))
        original.edit(\.title, "测试笔记")
        original.edit(\.body, "![](media/first.png)\nBody 开头图片之后 **重点**\n- [ ] 待办事项\n![](media/second.png)\n中间图片之后")
        await original.save()
        XCTAssertTrue(original.draft.awaitingConfirmation)
        XCTAssertTrue(FileManager.default.fileExists(atPath: media.appendingPathComponent("first.png").path))
        let resumed = NoteStore(directory: dir, targetDefaults: defaults, readToken: { "" }, makeAppleNotesClient: { fake })
        await resumed.save()
        XCTAssertFalse(resumed.isError)
        XCTAssertTrue(resumed.draft.body.isEmpty)
        XCTAssertTrue(fake.createdNotes.isEmpty && fake.attached.isEmpty)
        XCTAssertTrue(!FileManager.default.fileExists(atPath: DraftDisk(directory: dir).appleNotesImport.path))
        try DraftDisk(directory: dir).ensureMedia()
        try firstPNG.write(to: media.appendingPathComponent("first.png"))
        resumed.edit(\.body, "正文\n![](media/first.png)")
        await resumed.save()
        XCTAssertFalse(resumed.isError)
        XCTAssertEqual(fake.createdNotes.count, 1)
        XCTAssertEqual(fake.attached.map(\.lastPathComponent), ["first.png"])
    }

    func testSouvenirRastersAreDetailedAndCached() throws {
        var designs = Set<[UInt32]>()
        for city in FlightSouvenir.entries.keys {
            let pixels = SouvenirEmblem.pixels(city:city)
            XCTAssertEqual(pixels.count,1280)
            XCTAssertGreaterThan(pixels.filter { $0 != 0 }.count,30)
            designs.insert(pixels)
            let image = try XCTUnwrap(SouvenirRasterCache.emblem(city))
            XCTAssertEqual(image.width,40)
            XCTAssertEqual(image.height,32)
            XCTAssertTrue(image === SouvenirRasterCache.emblem(city))
            XCTAssertTrue(SouvenirRasterCache.scene(city) != nil)
        }
        XCTAssertGreaterThan(designs.count,28)
    }

}
