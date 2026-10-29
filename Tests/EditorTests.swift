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
                let palette = preset.mono.map(ThemePalette.mono)
                    ?? ThemePalette.derive(colors: preset.resultColors, intensity: preset.intensity, dark: dark)
                XCTAssertTrue(ThemePalette.contrast(palette.nsAccent, NSColor(palette.onAccent)) >= 4.5)
                XCTAssertTrue(ThemePalette.contrast(palette.nsInk, palette.nsPaper) >= 7)
                if preset.mono == nil { XCTAssertEqual(palette.isDark, dark) }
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
        XCTAssertTrue(Draft(datedTitle: true).title.hasSuffix(" · "))
        var draft = plain
        draft.body = "\n# 第一行想法\n第二行"
        XCTAssertEqual(Payload.resolvedTitle(draft), "第一行想法")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Payload.make(draft)) as? [String: Any])
        XCTAssertTrue(object["properties"] != nil)
    }
}
