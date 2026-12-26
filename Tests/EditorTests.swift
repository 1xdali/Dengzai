import AppKit

@MainActor final class EditorTests: XCTestCase {
    func editor(_ text: String, base: URL? = nil) -> PaperTextView {
        let view = PaperTextView.make()
        view.frame = NSRect(x: 0, y: 0, width: 320, height: 400)
        view.baseDirectory = base
        view.string = text
        view.applyBodyTypography(ink: .black)
        view.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
        return view
    }
    func font(_ view: PaperTextView, at index: Int) -> NSFont? {
        view.textStorage?.attribute(.font, at: index, effectiveRange: nil) as? NSFont
    }

    func testEditingInMiddlePreservesInsertionPoint() {
        let view = editor("# 标题前后\n普通 **粗体** 结尾")
        view.setSelectedRange(NSRange(location: 4, length: 0))
        view.insertText("中", replacementRange: view.selectedRange())
        XCTAssertEqual(view.string, "# 标题中前后\n普通 **粗体** 结尾")
        XCTAssertEqual(view.selectedRange(), NSRange(location: 5, length: 0))
        view.deleteBackward(nil)
        XCTAssertEqual(view.string, "# 标题前后\n普通 **粗体** 结尾")
        XCTAssertEqual(view.selectedRange(), NSRange(location: 4, length: 0))
        view.setSelectedRange(NSRange(location: 4, length: 1))
        view.insertText("😀", replacementRange: view.selectedRange())
        XCTAssertEqual(view.selectedRange(), NSRange(location: 6, length: 0))
        view.deleteBackward(nil)
        XCTAssertEqual(view.string, "# 标题后\n普通 **粗体** 结尾")
        XCTAssertEqual(view.selectedRange(), NSRange(location: 4, length: 0))
    }

    func testMarkedTextSurvivesCompositionInMiddle() {
        let view = editor("# 前后")
        view.setSelectedRange(NSRange(location: 3, length: 0))
        view.setMarkedText("zhong", selectedRange: NSRange(location: 5, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(view.hasMarkedText())
        XCTAssertEqual(view.markedRange(), NSRange(location: 3, length: 5))
        view.setMarkedText("zhon", selectedRange: NSRange(location: 4, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertEqual(view.string, "# 前zhon后")
        view.insertText("中", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertFalse(view.hasMarkedText())
        XCTAssertEqual(view.string, "# 前中后")
        XCTAssertEqual(view.selectedRange(), NSRange(location: 4, length: 0))
        XCTAssertEqual(font(view, at: 3)?.pointSize, 22)
    }

    func testListContinuationAndExit() {
        let bullet = editor("- 第一条")
        bullet.insertNewline(nil)
        XCTAssertEqual(bullet.string, "- 第一条\n- ")
        bullet.insertNewline(nil)
        XCTAssertEqual(bullet.string, "- 第一条\n")
        let numbered = editor("1. 编号")
        numbered.insertNewline(nil)
        XCTAssertEqual(numbered.string, "1. 编号\n2. ")
    }

    func testDoubleReturnEndsLists() {
        for marker in ["1.", "1)", "-", "*", "+", "•"] {
            let text = "\(marker) 第一项\n\(marker == "1." ? "4." : marker) 最后一项"
            let view = editor(text)
            view.insertNewline(nil)
            view.insertNewline(nil)
            XCTAssertEqual(view.string, text + "\n")
            XCTAssertEqual(view.selectedRange(), NSRange(location: (view.string as NSString).length, length: 0))
            view.insertText("普通正文", replacementRange: view.selectedRange())
            XCTAssertEqual(view.string, text + "\n普通正文")
        }
        for empty in ["5.", "5. ", "5.   ", "  5.\t", "-", "- ", "• ", "- [ ] "] {
            let view = editor("4. 已完成\n" + empty)
            view.insertNewline(nil)
            XCTAssertEqual(view.string, "4. 已完成\n")
        }
        let middle = editor("5. 保留后面的内容")
        middle.setSelectedRange(NSRange(location: 3, length: 0))
        middle.insertNewline(nil)
        XCTAssertTrue(middle.string.contains("保留后面的内容"))
        XCTAssertTrue(middle.string.hasPrefix("5. "))
        let code = editor("```\n5. ")
        code.insertNewline(nil)
        XCTAssertEqual(code.string, "```\n5. \n")
    }

    func testDividerNormalizedAndSmartDashOff() {
        let view = editor("***")
        view.insertNewline(nil)
        XCTAssertEqual(view.string, "---\n")
        XCTAssertFalse(view.isAutomaticDashSubstitutionEnabled)
        XCTAssertFalse(view.isAutomaticQuoteSubstitutionEnabled)
        XCTAssertTrue(view.textStorage?.attribute(.paperDivider, at: 0, effectiveRange: nil) != nil)
    }

    func testBoldShortcutWrapsSelection() {
        let view = editor("重点")
        view.setSelectedRange(NSRange(location: 0, length: 2))
        view.wrapSelection(open: "**", close: "**")
        XCTAssertEqual(view.string, "**重点**")
        XCTAssertEqual(view.selectedRange(), NSRange(location: 2, length: 2))
    }

    func testMarkdownStyling() {
        let text = "# 标题\n普通 **粗** 和 `code` 与 ~~删~~"
        let view = editor(text)
        let ns = text as NSString
        XCTAssertEqual(font(view, at: 2)?.pointSize, 22)
        let bold = ns.range(of: "粗").location
        XCTAssertTrue(NSFontManager.shared.traits(of: font(view, at: bold)!).contains(.boldFontMask))
        XCTAssertTrue(font(view, at: ns.range(of: "code").location)?.isFixedPitch == true)
        let strike = view.textStorage?.attribute(.strikethroughStyle, at: ns.range(of: "删").location, effectiveRange: nil) as? Int
        XCTAssertEqual(strike, NSUnderlineStyle.single.rawValue)
        // 标记符号被弱化，正文保持墨色
        let marker = view.textStorage?.attribute(.foregroundColor, at: ns.range(of: "**").location, effectiveRange: nil) as? NSColor
        XCTAssertTrue((marker?.alphaComponent ?? 1) < 0.5)
    }

    func testFlomoTagStylingPreservesMarkdownAndComposition() {
        let text = "# 标题\n😀 #读书/笔记 #Apple_seed-2，正文 # `#代码` https://example.com/#section\n```\n#代码块\n```\n"
        let view = editor(text)
        func background(at location: Int) -> NSColor? {
            view.textStorage?.attribute(.backgroundColor, at: location, effectiveRange: nil) as? NSColor
        }
        let ns = text as NSString
        let tag = ns.range(of: "#读书/笔记")
        XCTAssertEqual(background(at: tag.location), nil)
        view.applyColors(ink: .black, highlightsFlomoTags: true)
        XCTAssertTrue(background(at: tag.location) != nil)
        XCTAssertEqual(background(at: NSMaxRange(tag) - 1), background(at: tag.location))
        XCTAssertEqual(background(at: NSMaxRange(tag)), nil)
        XCTAssertEqual(background(at: ns.range(of: "#Apple_seed-2").location), background(at: tag.location))
        for plain in ["# 标题", "，正文", "# `", "#section", "#代码块"] {
            XCTAssertEqual(background(at: ns.range(of: plain).location), nil)
        }
        XCTAssertNotEqual(background(at: ns.range(of: "#代码`").location), background(at: tag.location))
        XCTAssertEqual(font(view, at: 2)?.pointSize, 22)
        XCTAssertEqual(view.string, text)

        view.insertText("#", replacementRange: view.selectedRange())
        let insertion = NSRange(location: NSNotFound, length: 0)
        view.setMarkedText("xiangfa", selectedRange: NSRange(location: 7, length: 0), replacementRange: insertion)
        XCTAssertTrue(view.hasMarkedText())
        view.insertText("想法", replacementRange: insertion)
        XCTAssertFalse(view.hasMarkedText())
        XCTAssertEqual(view.string, text + "#想法")
        XCTAssertEqual(view.selectedRange().location, ns.length + 3)
        XCTAssertEqual(background(at: ns.length), background(at: tag.location))
        view.applyColors(ink: .white, highlightsFlomoTags: true)
        XCTAssertTrue(background(at: tag.location) != nil)
        view.applyColors(ink: .white, highlightsFlomoTags: false)
        XCTAssertEqual(background(at: tag.location), nil)
        XCTAssertEqual(background(at: ns.length), nil)
        XCTAssertTrue(background(at: ns.range(of: "#代码`").location) != nil)
    }

    func testCodeFenceRestylesFollowingLines() {
        let view = editor("```\nlet x = 1")
        XCTAssertTrue(font(view, at: 4)?.isFixedPitch == true)
        // 补上闭合围栏后，后面的普通行回到正文字体
        view.insertText("\n```\n正文", replacementRange: view.selectedRange())
        let index = (view.string as NSString).range(of: "正文").location
        // 中文会被系统回退到苹方，所以比字号与是否等宽，不比字体名
        XCTAssertFalse(font(view, at: index)?.isFixedPitch ?? true)
        XCTAssertEqual(font(view, at: index)?.pointSize, PaperStyle.body.pointSize)
    }

    func testThumbnailCacheRespectsRequestedResolution() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("thumbnail-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 800, pixelsHigh: 600, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
        let cache = ThumbnailCache()
        let small = try XCTUnwrap(cache.image(at: url, maxPixel: 100))
        let large = try XCTUnwrap(cache.image(at: url, maxPixel: 300))
        XCTAssertEqual(small.size.width, 100)
        XCTAssertEqual(large.size.width, 300)
        XCTAssertTrue(cache.image(at: url, maxPixel: 100) === small)
    }

    func testImageLineShowsThumbnailOnlyWhenFileExists() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("EditorTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("media"), withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        try Data([0x89]).write(to: dir.appendingPathComponent("media/a.png"))
        let view = editor("![](media/a.png)\n![](media/missing.png)", base: dir)
        XCTAssertEqual(view.textStorage?.attribute(.paperImage, at: 0, effectiveRange: nil) as? String, "media/a.png")
        let missing = (view.string as NSString).range(of: "![](media/missing").location
        XCTAssertTrue(view.textStorage?.attribute(.paperImage, at: missing, effectiveRange: nil) == nil)
    }

    func testEveryPresetReadableByDayAndNight() {
        // 每个配色的日间、夜间两套都要满足：按钮字 ≥ 4.5:1，正文与纸面 ≥ 7:1
        for preset in ThemePresets.all {
            for dark in [false, true] {
                let palette = preset.palette(dark: dark)
                XCTAssertTrue(ThemePalette.contrast(palette.nsAccent, NSColor(palette.onAccent)) >= 4.5)
                XCTAssertTrue(ThemePalette.contrast(palette.nsInk, palette.nsPaper) >= 7)
                // Blueprint and pixel keep one dark surface in both modes: they
                // shift substrate brightness, not the system control appearance.
                if preset.mono == nil { XCTAssertEqual(palette.isDark, dark || palette.isBlueprint || palette.isPixel) }
            }
        }
    }

    func testPaperGrainTilesAreCachedPerQuantizedKey() throws {
        let a = try XCTUnwrap(PaperGrain.image(.init(material: .denim, amount: 0.51, hue: 3, dark: false)))
        // 20 档量化：0.51 与 0.52 落在同一档，复用同一张贴图
        let b = try XCTUnwrap(PaperGrain.image(.init(material: .denim, amount: 0.52, hue: 3, dark: false)))
        XCTAssertTrue(a === b)
        XCTAssertEqual(a.width, Int(PaperGrain.tile * 2))
        let night = try XCTUnwrap(PaperGrain.image(.init(material: .denim, amount: 0.52, hue: 3, dark: true)))
        XCTAssertFalse(a === night)
    }

    func testNightTextureHighlightsAreDimmer() throws {
        func brightness(_ image: CGImage) throws -> Double {
            let data = try XCTUnwrap(image.dataProvider?.data)
            let bytes = try XCTUnwrap(CFDataGetBytePtr(data))
            var total: Double = 0
            for y in 0..<image.height {
                for x in 0..<image.width {
                    let offset = y * image.bytesPerRow + x * 4
                    // Premultiplied RGB measures the light contributed over black.
                    total += Double(bytes[offset]) + Double(bytes[offset + 1]) + Double(bytes[offset + 2])
                }
            }
            return total
        }
        for material in ThemeMaterial.allCases {
            let day = try XCTUnwrap(PaperGrain.image(.init(material: material, amount: 0.8, hue: 3, dark: false)))
            let night = try XCTUnwrap(PaperGrain.image(.init(material: material, amount: 0.8, hue: 3, dark: true)))
            XCTAssertTrue(try brightness(night) < brightness(day) * 0.8)
        }
    }

    func testTitleDateIsOptionalAndFallsBackToFirstLine() throws {
        let plain = Draft(datedTitle: false)
        XCTAssertEqual(plain.title, "")
        XCTAssertTrue(Draft(datedTitle: true, dateFormat: Draft.defaultDateFormat).title.hasSuffix(" · "))
        var draft = plain
        draft.body = "\n# 第一行想法\n第二行"
        XCTAssertEqual(Payload.resolvedTitle(draft), "第一行想法")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Payload.make(draft)) as? [String: Any])
        XCTAssertTrue(object["properties"] != nil)
    }

    func testMarkdownToggleWrapAndSmartPairs() {
        // Wrap then unwrap bold
        let view = editor("重点")
        view.setSelectedRange(NSRange(location: 0, length: 2))
        view.wrapSelection(open: "**", close: "**")
        XCTAssertEqual(view.string, "**重点**")
        XCTAssertEqual(view.selectedRange(), NSRange(location: 2, length: 2))
        view.wrapSelection(open: "**", close: "**")
        XCTAssertEqual(view.string, "重点")
        XCTAssertEqual(view.selectedRange(), NSRange(location: 0, length: 2))

        // Smart pair wrap on selection (`*`, `` ` ``, `~`, `[`)
        view.insertText("`", replacementRange: view.selectedRange())
        XCTAssertEqual(view.string, "`重点`")
        XCTAssertEqual(view.selectedRange(), NSRange(location: 1, length: 2))

        // Smart URL paste over selection
        let linkEdit = MarkdownEditing.linkPaste(in: "看看文档吧", selection: NSRange(location: 2, length: 2), pasted: "https://raycast.com")
        XCTAssertEqual(linkEdit?.replacement, "[文档](https://raycast.com)")
        XCTAssertTrue(MarkdownEditing.linkPaste(in: "看看文档吧", selection: NSRange(location: 2, length: 2), pasted: "not a url") == nil)
    }

    func testMarkdownListIndentSmartBackspaceQuoteAndCodeFence() {
        // Tab / Shift+Tab list indentation
        let list = editor("- 第一条")
        list.insertTab(nil)
        XCTAssertEqual(list.string, "  - 第一条")
        list.insertBacktab(nil)
        XCTAssertEqual(list.string, "- 第一条")

        // Smart Backspace outdents then clears prefix
        let bs = editor("  - ")
        bs.deleteBackward(nil)
        XCTAssertEqual(bs.string, "- ")
        bs.deleteBackward(nil)
        XCTAssertEqual(bs.string, "")

        let todoBs = editor("- [ ] ")
        todoBs.deleteBackward(nil)
        XCTAssertEqual(todoBs.string, "")

        // Blockquote continuation and empty-line exit
        let quote = editor("> 一段引用")
        quote.insertNewline(nil)
        XCTAssertEqual(quote.string, "> 一段引用\n> ")
        quote.insertNewline(nil)
        XCTAssertEqual(quote.string, "> 一段引用\n")

        // Auto-close code fence
        let fence = editor("```swift")
        fence.insertNewline(nil)
        XCTAssertEqual(fence.string, "```swift\n\n```")
        XCTAssertEqual(fence.selectedRange(), NSRange(location: 9, length: 0))
    }

    func testTodoToggleAndSlashCommands() {
        // Toggle todo checkbox & completed strikethrough styling
        let view = editor("- [ ] 买咖啡")
        view.toggleTodoAtCursor()
        XCTAssertEqual(view.string, "- [x] 买咖啡")
        let strike = view.textStorage?.attribute(.strikethroughStyle, at: 6, effectiveRange: nil) as? Int
        XCTAssertEqual(strike, NSUnderlineStyle.single.rawValue)
        XCTAssertTrue(MarkdownEditing.checkboxRange(in: view.string, at: 3) != nil)
        view.toggleTodoAtCursor()
        XCTAssertEqual(view.string, "- [ ] 买咖啡")

        // Slash command detection, bilingual filtering, and insertion
        let query = MarkdownEditing.slashQuery(in: "/todo", cursor: 5)
        XCTAssertEqual(query?.query, "todo")
        XCTAssertEqual(MarkdownSlashCommand.filter("todo").first?.id, "todo")
        XCTAssertEqual(MarkdownSlashCommand.filter("待办").first?.id, "todo")
        XCTAssertEqual(MarkdownSlashCommand.filter("h2").first?.id, "h2")
        XCTAssertTrue(MarkdownEditing.slashQuery(in: "https://a.com/path", cursor: 18) == nil)

        let slash = editor("/code")
        slash.applySlashCommand(MarkdownSlashCommand.filter("code").first!)
        XCTAssertEqual(slash.string, "```\n\n```")
        XCTAssertEqual(slash.selectedRange(), NSRange(location: 4, length: 0))

        // Block slash command on an empty list line clears the list prefix (`2. /分割线` -> `---\n`)
        let prefixedSlash = editor("1. 第一条\n2. /分割线")
        prefixedSlash.applySlashCommand(MarkdownSlashCommand.filter("分割线").first!)
        XCTAssertEqual(prefixedSlash.string, "1. 第一条\n---\n")

        // Typing `2. ---` + Return normalizes to a clean divider on its own line
        let prefixedDivider = editor("1. 第一条\n2. ---")
        prefixedDivider.insertNewline(nil)
        XCTAssertEqual(prefixedDivider.string, "1. 第一条\n---\n")
    }

    func testOrderedListIndentOutdentAndRenumbering() {
        // 1. Typing `1. A` + Return (`2. `) + Tab turns it into sub-list `  1. `
        let nested = editor("1. 建立隔离区")
        nested.insertNewline(nil)
        XCTAssertEqual(nested.string, "1. 建立隔离区\n2. ")
        nested.insertTab(nil)
        XCTAssertEqual(nested.string, "1. 建立隔离区\n  1. ")
        XCTAssertEqual(nested.selectedRange(), NSRange(location: (nested.string as NSString).length, length: 0))
        nested.insertText("规定时段", replacementRange: nested.selectedRange())
        nested.insertNewline(nil)
        XCTAssertEqual(nested.string, "1. 建立隔离区\n  1. 规定时段\n  2. ")

        // 2. Selecting multiple sibling items and pressing Tab restarts sub-list from 1.
        let batch = editor("1. 父项\n2. 子一\n3. 子二\n4. 子三\n5. 父二")
        let batchNS = batch.string as NSString
        let selStart = batchNS.range(of: "2. 子一").location
        let selEnd = NSMaxRange(batchNS.range(of: "4. 子三"))
        batch.setSelectedRange(NSRange(location: selStart, length: selEnd - selStart))
        batch.insertTab(nil)
        XCTAssertEqual(batch.string, "1. 父项\n  1. 子一\n  2. 子二\n  3. 子三\n2. 父二")

        // 3. Outdenting middle child item splits child list and renumbers parent + remaining children
        let midLoc = (batch.string as NSString).range(of: "2. 子二").location
        batch.setSelectedRange(NSRange(location: midLoc, length: 0))
        batch.insertBacktab(nil)
        XCTAssertEqual(batch.string, "1. 父项\n  1. 子一\n2. 子二\n  1. 子三\n3. 父二")

        // 4. Smart Backspace on indented empty ordered item outdents and renumbers
        let bs = editor("1. 父项\n  1. ")
        bs.deleteBackward(nil)
        XCTAssertEqual(bs.string, "1. 父项\n2. ")
        XCTAssertEqual(bs.selectedRange(), NSRange(location: (bs.string as NSString).length, length: 0))

        // 5. Pressing Return in the middle of an ordered list renumbers following items
        let midEnter = editor("1. 第一\n2. 第二\n3. 第三")
        midEnter.setSelectedRange(NSRange(location: 5, length: 0))
        midEnter.insertNewline(nil)
        XCTAssertEqual(midEnter.string, "1. 第一\n2. \n3. 第二\n4. 第三")
        XCTAssertEqual(midEnter.selectedRange(), NSRange(location: 9, length: 0))

        // 6. Multi-digit marker shrinking preserves cursor at exact end
        let multiDigit = editor("1. A\n10. B")
        multiDigit.insertTab(nil)
        XCTAssertEqual(multiDigit.string, "1. A\n  1. B")
        XCTAssertEqual(multiDigit.selectedRange(), NSRange(location: (multiDigit.string as NSString).length, length: 0))

        // 7. Mixed ordered + unordered list keeps parent numbering when child is unordered,
        // and resets when unordered item is outdented to parent level
        let mixed = editor("1. 父项\n  - 子无序\n2. 父二")
        let bulletLoc = (mixed.string as NSString).range(of: "- 子无序").location
        mixed.setSelectedRange(NSRange(location: bulletLoc, length: 0))
        mixed.insertBacktab(nil)
        XCTAssertEqual(mixed.string, "1. 父项\n- 子无序\n1. 父二")

        // 8. List items (ordered, unordered, bullet, todo) get hanging headIndent
        let styled = editor("1. 有序\n  1. 子有序\n- 无序\n• 圆点\n- [ ] 待办")
        let styledNS = styled.string as NSString
        for sample in ["1. 有序", "  1. 子有序", "- 无序", "• 圆点", "- [ ] 待办"] {
            let loc = styledNS.range(of: sample).location
            let p = styled.textStorage?.attribute(.paragraphStyle, at: loc, effectiveRange: nil) as? NSParagraphStyle
            XCTAssertTrue((p?.headIndent ?? 0) > 0)
        }
    }

    func testEditorResizeCursorsUseWindowResizeNotSplitOrCrosshair() {
        let edgesList: [EditorResizeGrip.Edges] = [
            .top, .bottom, .left, .right,
            [.top, .left], [.top, .right], [.bottom, .left], [.bottom, .right]
        ]
        for edges in edgesList {
            let cursor = EditorResizeGrip.resizeCursor(for: edges)
            XCTAssertNotEqual(cursor, NSCursor.resizeUpDown)
            XCTAssertNotEqual(cursor, NSCursor.resizeLeftRight)
            XCTAssertNotEqual(cursor, NSCursor.crosshair)
            XCTAssertNotEqual(cursor, NSCursor.arrow)
        }

        // Hit zones stay slim along edges (7pt) and comfortable at corners (15pt), leaving interior buttons untouched
        let grip = EditorResizeGrip(minimumSize: NSSize(width: 280, height: 380))
        grip.frame = NSRect(x: 0, y: 0, width: 360, height: 420)
        XCTAssertEqual(grip.edges(at: NSPoint(x: 3, y: 200)), .left)
        XCTAssertEqual(grip.edges(at: NSPoint(x: 10, y: 200)), [])
        XCTAssertEqual(grip.edges(at: NSPoint(x: 180, y: 416)), .top)
        XCTAssertEqual(grip.edges(at: NSPoint(x: 180, y: 410)), [])
        XCTAssertEqual(grip.edges(at: NSPoint(x: 12, y: 12)), [.bottom, .left])
        XCTAssertEqual(grip.edges(at: NSPoint(x: 348, y: 408)), [.top, .right])
        XCTAssertEqual(grip.edges(at: NSPoint(x: 20, y: 20)), [])

        // Frame math: left/bottom keep opposite edge pinned, minSize clamped, Option resizes symmetrically, top respects menu bar
        let original = NSRect(x: 200, y: 200, width: 360, height: 420)
        let minS = NSSize(width: 280, height: 380)
        let unlimited = NSSize(width: 10_000, height: 10_000)

        let leftShrink = EditorResizeGrip.computeFrame(original: original, edges: .left, delta: NSPoint(x: 200, y: 0), minSize: minS, maxSize: unlimited)
        XCTAssertEqual(leftShrink.maxX, original.maxX)
        XCTAssertEqual(leftShrink.width, 280)

        let bottomGrow = EditorResizeGrip.computeFrame(original: original, edges: .bottom, delta: NSPoint(x: 0, y: -50.4), minSize: minS, maxSize: unlimited)
        XCTAssertEqual(bottomGrow.maxY, original.maxY)
        XCTAssertEqual(bottomGrow.height, 470)

        let topClamped = EditorResizeGrip.computeFrame(original: original, edges: .top, delta: NSPoint(x: 0, y: 300), minSize: minS, maxSize: unlimited, maxTopY: 700)
        XCTAssertEqual(topClamped.minY, original.minY)
        XCTAssertEqual(topClamped.maxY, 700)

        let symCorner = EditorResizeGrip.computeFrame(original: original, edges: [.top, .right], delta: NSPoint(x: 30, y: 20), minSize: minS, maxSize: unlimited, symmetric: true)
        XCTAssertEqual(symCorner.width, 420)
        XCTAssertEqual(symCorner.height, 460)
        XCTAssertEqual(symCorner.midX, original.midX)
        XCTAssertEqual(symCorner.midY, original.midY)
    }
}
