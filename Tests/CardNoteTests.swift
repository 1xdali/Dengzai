import AppKit
import Foundation

@MainActor
final class CardNoteTests: XCTestCase {
    private func makeSampleImage(color: NSColor, size: NSSize = NSSize(width: 240, height: 180)) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        color.setFill()
        NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()
        image.unlockFocus()
        return image
    }

    func testMultiPageExportPublishesWholeFolderWithoutReplacingIt() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("dengzai-batch-\(UUID())", isDirectory: true)
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: root) }
        let card = CardNoteRecord(id: UUID(), serialNumber: 1, createdAt: Date(), text: "Test",
                                  imageFilenames: [], exportFilename: "card.png")
        let sources = (1...2).map { root.appendingPathComponent("source-\($0).png") }
        try Data([1]).write(to: sources[0])
        XCTAssertThrowsError(try CardNoteStore.writeExportBatch(from: sources, for: card, in: root))
        XCTAssertEqual(try files.contentsOfDirectory(atPath: root.path), ["source-1.png"])
        try Data([2]).write(to: sources[1])
        try CardNoteStore.writeExportBatch(from: sources, for: card, in: root)

        let folder = "Delight-\(card.formattedSerial)-\(card.formattedDate)"
        let output = root.appendingPathComponent(folder, isDirectory: true)
        let pages = (1...2).map { output.appendingPathComponent("\(folder)-\($0)of2.png") }
        XCTAssertEqual(try pages.map { try Data(contentsOf: $0) }, [Data([1]), Data([2])])
        try Data([3]).write(to: sources[0])
        XCTAssertThrowsError(try CardNoteStore.writeExportBatch(from: sources, for: card, in: root))
        XCTAssertEqual(try pages.map { try Data(contentsOf: $0) }, [Data([1]), Data([2])])
        XCTAssertEqual(Set(try files.contentsOfDirectory(atPath: root.path)), ["source-1.png", "source-2.png", folder])
    }

    func testCreateMultiImageCardsExportPNGAndReload() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("dengzai-card-tests-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }

        let store = CardNoteStore(directory: root)
        XCTAssertTrue(store.cards.isEmpty)

        // 空内容应被拒绝
        do { try await store.createCard(text: "   ", images: []); fatalError("Expected empty content error") }
        catch CardNoteError.emptyContent { }

        // 超过 3 张图片应被拒绝
        let fourImages = [
            makeSampleImage(color: .systemRed),
            makeSampleImage(color: .systemBlue),
            makeSampleImage(color: .systemGreen),
            makeSampleImage(color: .systemOrange)
        ]
        do { try await store.createCard(text: "四张图测试", images: fourImages); fatalError("Expected image limit error") }
        catch CardNoteError.tooManyImages { }

        // 创建 1 图、2 图、3 图三张卡片并验证导出 PNG
        let card1 = try await store.createCard(text: "第一张：单图印刷标本", images: [makeSampleImage(color: .systemIndigo)])
        let card2 = try await store.createCard(text: "第二张：双拼卡片\n第二行正文内容", images: [makeSampleImage(color: .systemTeal), makeSampleImage(color: .systemBrown)])
        let card3 = try await store.createCard(text: "第三张：三图 Bento 拼版", images: Array(fourImages.prefix(3)))

        XCTAssertEqual(card1.serialNumber, 1)
        XCTAssertEqual(card2.serialNumber, 2)
        XCTAssertEqual(card3.serialNumber, 3)
        XCTAssertEqual(card3.imageFilenames.count, 3)
        XCTAssertEqual(store.cards.count, 3)

        // 验证导出的手机 PNG 文件存在且为有效 PNG 魔数
        for card in [card1, card2, card3] {
            XCTAssertFalse(FileManager.default.fileExists(atPath: store.exportURL(for: card).path))
            let exportURL = try await store.ensureExportFile(for: card)
            XCTAssertTrue(FileManager.default.fileExists(atPath: exportURL.path))
            let data = try Data(contentsOf: exportURL)
            XCTAssertGreaterThan(data.count, 1024)
            XCTAssertEqual(Array(data.prefix(4)), [0x89, 0x50, 0x4E, 0x47])
        }

        // 模拟重启重新加载，确认本地卡包完整恢复
        let reloaded = CardNoteStore(directory: root)
        XCTAssertEqual(reloaded.cards.count, 3)
        XCTAssertFalse(reloaded.loadFailed)
        let previews = await reloaded.previewImages(for: card3)
        XCTAssertEqual(previews.count, 3)
        XCTAssertTrue(previews.allSatisfy { max($0.size.width, $0.size.height) <= 660 })

        // 随机吐卡不连续重复当前卡片
        let poppedA = try XCTUnwrap(reloaded.popRandomCard(excluding: card3.id))
        XCTAssertNotEqual(poppedA.id, card3.id)
        let poppedB = try XCTUnwrap(reloaded.popRandomCard(excluding: poppedA.id))
        XCTAssertNotEqual(poppedB.id, poppedA.id)

        // 删除卡片会同步清理本地记录与图片文件
        let deletedExport = reloaded.exportURL(for: card2)
        let deletedOriginals = card2.imageFilenames.map { reloaded.originalURL(for: $0) }
        reloaded.deleteCard(card2.id)
        XCTAssertEqual(reloaded.cards.count, 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: deletedExport.path))
        for url in deletedOriginals {
            XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        }

        // 语义高亮测试：消极红、积极绿、交易词黑
        let segments = SpecimenTextHighlighter.segments(for: "过程非常折磨，一直担心反弹，但没有打到止损位反而打到止盈位，插针后觉得这一单是成功的。")
        XCTAssertTrue(segments.contains { $0.text == "折磨" && $0.kind == .negativeEmotion })
        XCTAssertTrue(segments.contains { $0.text == "担心" && $0.kind == .negativeEmotion })
        XCTAssertTrue(segments.contains { $0.text == "成功" && $0.kind == .positiveEmotion })
        XCTAssertTrue(segments.contains { $0.text == "止损位" && $0.kind == .tradingTerm })
        XCTAssertTrue(segments.contains { $0.text == "止盈位" && $0.kind == .tradingTerm })
        XCTAssertTrue(segments.contains { $0.text == "插针" && $0.kind == .tradingTerm })

        // 自定义情绪词与交易词词库持久化与跨分类唯一性测试
        let suiteName = "dengzai.card.lexicon.test.\(UUID().uuidString)"
        let testDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        addTeardownBlock { testDefaults.removePersistentDomain(forName: suiteName) }

        let lexicon = SpecimenLexiconStore(defaults: testDefaults)
        XCTAssertEqual(lexicon.addTerms(from: "超稳、心流", to: .positiveEmotion), 2)
        XCTAssertEqual(lexicon.addTerms(from: "抓狂, FOMO", to: .negativeEmotion), 2)
        XCTAssertEqual(lexicon.addTerms(from: "二探 流动性扫荡", to: .tradingTerm), 2)

        let customSegments = SpecimenTextHighlighter.segments(for: "二探时很抓狂，但保持心流拿下流动性扫荡。", store: lexicon)
        XCTAssertTrue(customSegments.contains { $0.text == "心流" && $0.kind == .positiveEmotion })
        XCTAssertTrue(customSegments.contains { $0.text == "抓狂" && $0.kind == .negativeEmotion })
        XCTAssertTrue(customSegments.contains { $0.text == "二探" && $0.kind == .tradingTerm })
        XCTAssertTrue(customSegments.contains { $0.text == "流动性扫荡" && $0.kind == .tradingTerm })

        // 重新加载后自定义词库完整保留
        let reloadedLexicon = SpecimenLexiconStore(defaults: testDefaults)
        XCTAssertTrue(reloadedLexicon.positiveTerms.contains("心流"))
        XCTAssertTrue(reloadedLexicon.negativeTerms.contains("抓狂"))
        XCTAssertTrue(reloadedLexicon.tradingTerms.contains("二探"))

        // 移除与恢复默认
        reloadedLexicon.removeTerm("心流", from: .positiveEmotion)
        XCTAssertFalse(reloadedLexicon.positiveTerms.contains("心流"))
        reloadedLexicon.resetToDefaults()
        XCTAssertTrue(reloadedLexicon.isDefault(for: .positiveEmotion))
        XCTAssertTrue(reloadedLexicon.isDefault(for: .negativeEmotion))
        XCTAssertTrue(reloadedLexicon.isDefault(for: .tradingTerm))
    }

    func testDraftDownsamplingPrefetchAndCacheRelease() async throws {
        // 超大图草稿自动降采样到 <= 1600px 原图与 <= 512px 预览图
        let huge = makeSampleImage(color: .systemPurple, size: NSSize(width: 2400, height: 1800))
        let prepared = try XCTUnwrap(CardDraftPhoto.prepare(.image(huge)))
        XCTAssertTrue(max(prepared.original.size.width, prepared.original.size.height) <= 1600)
        XCTAssertTrue(max(prepared.preview.size.width, prepared.preview.size.height) <= 512)

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("dengzai-card-perf-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }

        let store = CardNoteStore(directory: root)
        let cardA = try await store.createCard(text: "A", images: [makeSampleImage(color: .systemRed)])
        let cardB = try await store.createCard(text: "B", images: [makeSampleImage(color: .systemBlue)])

        // 预测性预热：预取下一张后，同步缓存直接命中
        let expectedNext = try XCTUnwrap(store.peekNextRandomCard(excluding: cardA.id))
        XCTAssertEqual(expectedNext.id, cardB.id)
        XCTAssertTrue(store.previewImagesIfCached(for: cardB) == nil)
        store.prefetchNextCard(excluding: cardA.id)

        // 等待后台预取完成
        for _ in 0..<40 {
            if store.previewImagesIfCached(for: cardB) != nil { break }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTAssertEqual(store.previewImagesIfCached(for: cardB)?.count, 1)

        // 释放预览缓存后，同步缓存清空
        store.releasePreviewCache()
        XCTAssertTrue(store.previewImagesIfCached(for: cardB) == nil)
    }

    func testAllFiveCardStylesPersistExportAndLegacyDecode() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("dengzai-card-styles-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }

        let store = CardNoteStore(directory: root)
        var created: [CardNoteRecord] = []
        for style in CardStyle.allCases {
            let record = try await store.createCard(
                text: "风格测试 \(style.badgePrefix)：执行到位，止损位清晰，不担心插针。",
                images: [makeSampleImage(color: .systemIndigo)],
                style: style
            )
            XCTAssertEqual(record.style, style)
            let url = try await store.ensureExportFile(for: record)
            let png = try Data(contentsOf: url)
            XCTAssertGreaterThan(png.count, 1024)
            XCTAssertEqual(Array(png.prefix(4)), [0x89, 0x50, 0x4E, 0x47])
            let rep = try XCTUnwrap(NSBitmapImageRep(data: png))
            switch style {
            case .specimen:
                // 印刷标本导出为满幅直角，四角不透明
                XCTAssertTrue((rep.colorAt(x: 0, y: 0)?.alphaComponent ?? 0) > 0.9)
            case .receipt:
                // 热敏小票顶角在锯齿凹谷处应真正透明抠空
                XCTAssertTrue((rep.colorAt(x: 0, y: 0)?.alphaComponent ?? 1) < 0.05)
            case .telemetry:
                // 暗黑终端四角圆角外缘应真正透明抠空
                XCTAssertTrue((rep.colorAt(x: 0, y: 0)?.alphaComponent ?? 1) < 0.05)
            case .film:
                // 35mm 胶片圆角与左侧首个打孔齿孔中心均应真正透明抠空
                XCTAssertTrue((rep.colorAt(x: 0, y: 0)?.alphaComponent ?? 1) < 0.05)
                XCTAssertTrue((rep.colorAt(x: 49, y: 58)?.alphaComponent ?? 1) < 0.05)
            case .boardingPass:
                // 登机牌圆角与左侧半圆咬口中心均应真正透明抠空
                XCTAssertTrue((rep.colorAt(x: 0, y: 0)?.alphaComponent ?? 1) < 0.05)
                let notchY = max(0, rep.pixelsHigh - Int((64.5 * 3.0).rounded()))
                XCTAssertTrue((rep.colorAt(x: 2, y: notchY)?.alphaComponent ?? 1) < 0.05)
            }
            created.append(record)
        }

        // 重载后 5 种风格全部完整保留
        let reloaded = CardNoteStore(directory: root)
        XCTAssertEqual(reloaded.cards.count, CardStyle.allCases.count)
        for record in created {
            let match = try XCTUnwrap(reloaded.cards.first { $0.id == record.id })
            XCTAssertEqual(match.style, record.style)
        }

        // 随机切换当前卡片主题：必定切换到不同风格并持久化
        let firstCard = try XCTUnwrap(created.first)
        let switchedStyle = try XCTUnwrap(reloaded.randomizeCardStyle(firstCard.id))
        XCTAssertNotEqual(switchedStyle, firstCard.style)
        let afterSwitch = CardNoteStore(directory: root)
        XCTAssertEqual(afterSwitch.cards.first { $0.id == firstCard.id }?.style, switchedStyle)

        let cancelled: Bool
        do {
            _ = try await reloaded.ensureExportFile(for: firstCard)
            cancelled = false
        } catch is CancellationError {
            cancelled = true
        }
        XCTAssertTrue(cancelled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: reloaded.exportURL(for: firstCard).path))
        let updatedCard = try XCTUnwrap(reloaded.cards.first { $0.id == firstCard.id })
        let updatedExport = try await reloaded.ensureExportFile(for: updatedCard)
        XCTAssertTrue(FileManager.default.fileExists(atPath: updatedExport.path))

        // 兼容旧版缺少 style 字段的 JSON，默认回落为 .specimen
        let legacyJSON = """
        {"id":"11111111-1111-1111-1111-111111111111","serialNumber":9,"createdAt":"2026-12-03T10:00:00Z","text":"旧版卡片","imageFilenames":[],"exportFilename":"specimen-009-11111111.png"}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let legacy = try decoder.decode(CardNoteRecord.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(legacy.style, .specimen)
    }
}
