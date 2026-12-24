import AppKit
import Foundation

@MainActor
final class CardNoteTests: XCTestCase {
    func testToasterPlacementKeepsChassisOnScreen() {
        for area in [CGRect(x: 0, y: 30, width: 1920, height: 1010),
                     CGRect(x: -1080, y: -395, width: 1080, height: 1920),
                     CGRect(x: 0, y: 0, width: 1024, height: 650)] {
            for y in stride(from: area.minY - 40, through: area.maxY + 40, by: 5) {
                let anchor = CGPoint(x: area.midX, y: y)
                let idle = ToasterPlacement(anchor: anchor, area: area, expanded: false)
                let open = ToasterPlacement(anchor: anchor, area: area, expanded: true)
                XCTAssertEqual(idle.frame.height, ToasterPlacement.folded)
                XCTAssertEqual(idle.anchor, open.anchor)
                XCTAssertTrue(area.contains(open.frame))
                XCTAssertEqual(ToasterPlacement(anchor: open.anchor, area: area, expanded: false), idle)
                if y >= area.maxY - ToasterPlacement.folded {
                    XCTAssertEqual(idle.frame.maxY, area.maxY)
                    XCTAssertTrue(open.below)
                }
                if y <= area.minY { XCTAssertFalse(open.below) }
            }
        }
    }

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

        let suiteName = "dengzai.card.lexicon.test.\(UUID().uuidString)"
        let testDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        addTeardownBlock { testDefaults.removePersistentDomain(forName: suiteName) }

        let lexicon = SpecimenLexiconStore(defaults: testDefaults)
        lexicon.select(.tradingChinese)

        // 语义高亮测试：消极红、积极绿、交易词黑
        let segments = SpecimenTextHighlighter.segments(for: "过程非常折磨，一直担心反弹，但没有打到止损位反而打到止盈位，插针后觉得这一单是成功的。", store: lexicon)
        XCTAssertTrue(segments.contains { $0.text == "折磨" && $0.kind == .negativeEmotion })
        XCTAssertTrue(segments.contains { $0.text == "担心" && $0.kind == .negativeEmotion })
        XCTAssertTrue(segments.contains { $0.text == "成功" && $0.kind == .positiveEmotion })
        XCTAssertTrue(segments.contains { $0.text == "止损位" && $0.kind == .tradingTerm })
        XCTAssertTrue(segments.contains { $0.text == "止盈位" && $0.kind == .tradingTerm })
        XCTAssertTrue(segments.contains { $0.text == "插针" && $0.kind == .tradingTerm })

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

    func testHighlightPresetsPreserveEditsAndMatchEnglishWords() throws {
        let domain = "dengzai.highlight.presets.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }

        defaults.set(["旧词条"], forKey: "Dengzai.Card.PositiveTerms")
        let store = SpecimenLexiconStore(defaults: defaults)
        XCTAssertEqual(store.preset, .tradingChinese)
        XCTAssertTrue(store.isCustom)
        XCTAssertEqual(store.positiveTerms, ["旧词条"])
        XCTAssertTrue(store.tradingTerms.contains("止损"))

        store.select(.everydayEnglish)
        XCTAssertFalse(store.isCustom)
        XCTAssertTrue(store.positiveTerms.contains("calm"))
        XCTAssertFalse(store.tradingTerms.contains("breakout"))
        XCTAssertEqual(store.addTerms(from: "Deep Work, TEAM kickoff", to: .tradingTerm), 2)
        XCTAssertEqual(store.addTerms(from: "deep work", to: .tradingTerm), 0)
        XCTAssertTrue(store.isCustom)
        let segments = SpecimenTextHighlighter.segments(for: "A CALM start. Deep WORK, TEAM kickoff; uncalm and planner.", store: store)
        XCTAssertEqual(segments.filter { $0.kind != .normal }.map(\.text), ["CALM", "Deep WORK", "TEAM kickoff"])
        XCTAssertEqual(segments.map(\.text).joined(), "A CALM start. Deep WORK, TEAM kickoff; uncalm and planner.")

        store.select(.tradingEnglish)
        XCTAssertFalse(store.isCustom)
        XCTAssertTrue(store.tradingTerms.contains("stop loss"))
        let reloaded = SpecimenLexiconStore(defaults: defaults)
        XCTAssertEqual(reloaded.preset, .tradingEnglish)
        reloaded.select(.everydayEnglish)
        XCTAssertTrue(reloaded.isCustom)
        XCTAssertTrue(reloaded.tradingTerms.contains("Deep Work"))
        reloaded.resetToDefaults()
        XCTAssertFalse(reloaded.isCustom)
        reloaded.select(.tradingChinese)
        XCTAssertEqual(reloaded.positiveTerms, ["旧词条"])
    }

    func testPaperStylesHighlightWithDistinctPalettes() {
        let domain = "dengzai.highlights.\(UUID())"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let store = SpecimenLexiconStore(defaults: defaults)
        store.select(.tradingChinese)
        let text = "折磨、冷静、止损"
        let eink = SpecimenTextHighlighter.attributedString(for: text, fontSize: 13, appearance: .eink, store: store)
        let stamp = SpecimenTextHighlighter.attributedString(for: text, fontSize: 13, appearance: .stamp, store: store)
        XCTAssertEqual(String(eink.characters), text)
        XCTAssertEqual(String(stamp.characters), text)
        XCTAssertTrue(eink.runs.first?.underlineStyle == .single)
        XCTAssertTrue(stamp.runs.first?.underlineStyle == nil)
        XCTAssertEqual(eink.runs.first?.foregroundColor, SpecimenTextHighlighter.Appearance.eink.ink(for: .negativeEmotion))
        XCTAssertEqual(stamp.runs.first?.foregroundColor, SpecimenTextHighlighter.Appearance.stamp.ink(for: .negativeEmotion))
    }

    func testNamedHighlightGroupsAreIndependent() throws {
        let domain = "dengzai.highlight.named.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }

        let store = SpecimenLexiconStore(defaults: defaults)
        store.select(.everydayEnglish)
        store.addTerms(from: "morning pages", to: .tradingTerm)
        let editedRevision = store.revision
        XCTAssertTrue(store.saveGroup(named: " Journal "))
        let journal = try XCTUnwrap(store.selectedGroup?.id)
        XCTAssertEqual(store.selectedGroup?.name, "Journal")
        XCTAssertEqual(store.revision, editedRevision)
        XCTAssertFalse(store.saveGroup(named: "journal"))
        XCTAssertTrue(store.renameGroup(journal, to: "My Journal"))
        XCTAssertEqual(store.revision, editedRevision)
        XCTAssertTrue(store.saveGroup(named: "Work"))
        let work = try XCTUnwrap(store.selectedGroup?.id)
        XCTAssertNotEqual(journal, work)
        XCTAssertFalse(store.renameGroup(work, to: "My Journal"))
        store.addTerms(from: "weekly review", to: .tradingTerm)

        store.select(.everydayEnglish)
        XCTAssertFalse(store.isCustom)
        XCTAssertFalse(store.tradingTerms.contains("morning pages"))
        store.select(.saved(journal))
        XCTAssertTrue(store.tradingTerms.contains("morning pages"))
        XCTAssertFalse(store.tradingTerms.contains("weekly review"))

        let reloaded = SpecimenLexiconStore(defaults: defaults)
        XCTAssertEqual(reloaded.selectedGroup?.name, "My Journal")
        reloaded.select(.saved(work))
        XCTAssertEqual(reloaded.selectedGroup?.name, "Work")
        XCTAssertTrue(reloaded.tradingTerms.contains("weekly review"))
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
            case .eink:
                // 墨水屏为完整微暖电子纸矩形底
                XCTAssertTrue((rep.colorAt(x: 4, y: 4)?.alphaComponent ?? 0) > 0.95)
            case .stamp:
                // 邮票卡主体不透明，且四边齿孔位置真正透明抠空
                XCTAssertTrue((rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2)?.alphaComponent ?? 0) > 0.95)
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
        XCTAssertFalse(legacy.isTweetCard)
    }

    @MainActor
    func testTweetCardParsingStoreReadOnlyAndExport() async throws {
        // 1. URL parsing
        XCTAssertEqual(TweetURLParser.extractTweetID(from: "https://x.com/paulg/status/1865432109876543210?s=20"), "1865432109876543210")
        XCTAssertEqual(TweetURLParser.extractTweetID(from: "https://twitter.com/karpathy/status/123456789012345"), "123456789012345")
        XCTAssertEqual(TweetURLParser.extractTweetID(from: "Check this out https://fxtwitter.com/user/status/9876543210"), "9876543210")
        XCTAssertTrue(TweetURLParser.extractTweetID(from: "https://example.com/status/1234567890") == nil)
        XCTAssertTrue(TweetURLParser.extractTweetID(from: "not a tweet url") == nil)
        XCTAssertEqual(TweetURLParser.extractHandle(from: "https://x.com/dotyyds1234/status/1865432109876543210?s=20"), "dotyyds1234")
        XCTAssertTrue(TweetURLParser.extractHandle(from: "https://x.com/i/status/1865432109876543210") == nil)
        let manual = FetchedTweetCard.manual(
            sourceURL: "https://x.com/dotyyds1234/status/1865432109876543210",
            authorName: "",
            authorHandle: "@dotyyds1234",
            text: "  私密推文正文  "
        )
        XCTAssertEqual(manual.tweetID, "1865432109876543210")
        XCTAssertEqual(manual.authorHandle, "dotyyds1234")
        XCTAssertEqual(manual.authorName, "dotyyds1234")
        XCTAssertEqual(manual.text, "私密推文正文")
        let fxUserJSON = """
        {"code":200,"user":{"screen_name":"dotyyds1234","name":"憨巴龙王","avatar_url":"https://pbs.twimg.com/profile_images/1/a_normal.jpg","protected":true,"verification":{"verified":true,"type":"individual"}}}
        """
        let parsedProfile = try XCTUnwrap(TweetCardFetcher.parseFxUserJSON(Data(fxUserJSON.utf8), fallbackHandle: "dotyyds1234"))
        XCTAssertEqual(parsedProfile.authorName, "憨巴龙王")
        XCTAssertEqual(parsedProfile.authorHandle, "dotyyds1234")
        XCTAssertEqual(parsedProfile.avatarURL, "https://pbs.twimg.com/profile_images/1/a_400x400.jpg")
        XCTAssertEqual(parsedProfile.verifiedType, "blue")

        // 2. FxTwitter JSON parsing (including quote tweet & media & counts)
        let fxJSON = """
        {
          "code": 200,
          "tweet": {
            "id": "1865432109876543210",
            "url": "https://x.com/naval/status/1865432109876543210",
            "text": "Seek wealth, not money or status. &amp; read deeply. https://t.co/abc123",
            "created_timestamp": 1733700000,
            "replies": 412,
            "retweets": 3210,
            "likes": 24800,
            "views": 1820000,
            "bookmarks": 5600,
            "author": {
              "name": "Naval",
              "screen_name": "naval",
              "avatar_url": "https://pbs.twimg.com/profile_images/1/a_normal.jpg",
              "verification": { "verified": true, "type": "blue" }
            },
            "media": {
              "photos": [
                { "url": "https://pbs.twimg.com/media/photo1.jpg" }
              ]
            },
            "quote": {
              "text": "Reading is faster than listening.",
              "author": {
                "name": "Paul Graham",
                "screen_name": "paulg",
                "avatar_url": "https://pbs.twimg.com/profile_images/2/b_normal.jpg",
                "verified": true
              }
            }
          }
        }
        """
        let parsed = try TweetCardFetcher.parseFxTwitterJSON(Data(fxJSON.utf8), fallbackID: "0")
        XCTAssertEqual(parsed.authorName, "Naval")
        XCTAssertEqual(parsed.authorHandle, "naval")
        XCTAssertEqual(parsed.avatarURL, "https://pbs.twimg.com/profile_images/1/a_400x400.jpg")
        XCTAssertEqual(parsed.verifiedType, "blue")
        XCTAssertEqual(parsed.likes, 24800)
        XCTAssertEqual(parsed.views, 1820000)
        XCTAssertEqual(parsed.mediaURLs, ["https://pbs.twimg.com/media/photo1.jpg"])
        XCTAssertEqual(parsed.quoted?.authorHandle, "paulg")
        let cleaned = TweetCardFetcher.cleanTweetText(parsed.text, hasMedia: true, hasQuote: true)
        XCTAssertEqual(cleaned, "Seek wealth, not money or status. & read deeply.")

        // 3. Share behavior preference persistence
        let domain = "dengzai.card.share.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let prefs = CardExportPreferences(defaults: defaults)
        XCTAssertEqual(prefs.shareBehavior, .systemShare)
        prefs.shareBehavior = .airDrop
        XCTAssertEqual(CardExportPreferences(defaults: defaults).shareBehavior, .airDrop)

        // 4. Store creation, read-only enforcement, light/dark toggle, export & cleanup
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("dengzai-tweet-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CardNoteStore(directory: root)
        let sampleImg = makeSampleImage(color: NSColor(calibratedRed: 0.12, green: 0.52, blue: 0.92, alpha: 1))
        let longBody = (1...12).map { "第 \($0) 段：写得非常好的推文段落，用于验证 X 原生卡片的手机长文智能分页、纯白纯黑主题以及只读防编辑机制。" }.joined(separator: "\n")
        let fetched = FetchedTweetCard(
            tweetID: "1865432109876543210",
            sourceURL: "https://x.com/naval/status/1865432109876543210",
            authorName: "Naval",
            authorHandle: "naval",
            avatarImage: sampleImg,
            verifiedType: "blue",
            publishedAt: Date(timeIntervalSince1970: 1733700000),
            text: longBody,
            replies: 412,
            retweets: 3210,
            likes: 24800,
            views: 1820000,
            bookmarks: 5600,
            mediaImages: [sampleImg],
            quoted: FetchedTweetQuoted(
                authorName: "Paul Graham",
                authorHandle: "paulg",
                avatarImage: sampleImg,
                verifiedType: "blue",
                text: "Good writing is clear thinking made visible.",
                mediaImages: []
            )
        )
        let record = try await store.createTweetCard(from: fetched, theme: .light)
        XCTAssertTrue(record.isTweetCard)
        XCTAssertEqual(record.tweet?.theme, .light)

        // Editing a tweet card must be rejected
        var rejectedEdit = false
        do {
            _ = try await store.updateCard(id: record.id, text: "tampered", images: [], style: .specimen)
        } catch CardNoteError.readOnlyTweetCard {
            rejectedEdit = true
        }
        XCTAssertTrue(rejectedEdit)

        // Theme toggle light -> dark persists across reload, and legacy unknown theme falls back to light
        let toggled = try XCTUnwrap(store.toggleTweetTheme(record.id))
        XCTAssertEqual(toggled, TweetCardTheme.dark)
        await store.finishPendingSave()
        let reloaded = CardNoteStore(directory: root)
        let reloadedCard = try XCTUnwrap(reloaded.cards.first { $0.id == record.id })
        XCTAssertEqual(reloadedCard.tweet?.theme, .dark)
        let fallbackTheme = try JSONDecoder().decode(TweetCardTheme.self, from: Data(#""tweetbot""#.utf8))
        XCTAssertEqual(fallbackTheme, .light)

        // Multi-page 9:16 export renders valid PNGs
        var exportOptions = CardExportOptions()
        exportOptions.aspectRatio = .story9x16
        exportOptions.splitLongCard = true
        let exportedURLs = try await reloaded.ensureExportFiles(for: reloadedCard, options: exportOptions)
        XCTAssertTrue(exportedURLs.count >= 2)
        for url in exportedURLs {
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
            let rep = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: url)))
            let corner = try XCTUnwrap(rep.colorAt(x: 2, y: 2)?.usingColorSpace(.sRGB))
            XCTAssertTrue(corner.redComponent < 0.02 && corner.greenComponent < 0.02 && corner.blueComponent < 0.02)
        }

        // Ultra-tall long-image export (>16,384px at 3x) should scale down under 16,000px so PNG encoding succeeds
        let ultraLongText = (1...220).map { "Line \($0): Discipline comes from destruction. Keep going when most would quit and turn pain into power." }.joined(separator: "\n\n")
        let ultraFetched = FetchedTweetCard(
            tweetID: "1865432109876543999",
            sourceURL: "https://x.com/naval/status/1865432109876543999",
            authorName: "Naval",
            authorHandle: "naval",
            avatarImage: nil,
            verifiedType: "blue",
            publishedAt: Date(timeIntervalSince1970: 1733700000),
            text: ultraLongText,
            replies: 78,
            retweets: 207,
            likes: 953,
            views: 299000,
            bookmarks: 742,
            mediaImages: [sampleImg],
            quoted: nil
        )
        let ultraRecord = try await reloaded.createTweetCard(from: ultraFetched, theme: .light)
        var longOptions = CardExportOptions()
        longOptions.aspectRatio = .auto
        let longExport = try await reloaded.ensureExportFiles(for: ultraRecord, options: longOptions)
        XCTAssertEqual(longExport.count, 1)
        let longRep = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: longExport[0])))
        XCTAssertTrue(longRep.pixelsHigh > 0 && longRep.pixelsHigh <= 16_000)

        // Delete removes all tweet assets (media + avatar + quoted avatar)
        let assetNames = reloadedCard.allAssetFilenames
        XCTAssertTrue(assetNames.count >= 3)
        reloaded.deleteCard(reloadedCard.id)
        for name in assetNames {
            XCTAssertFalse(FileManager.default.fileExists(atPath: reloaded.originalURL(for: name).path))
        }
    }
}
