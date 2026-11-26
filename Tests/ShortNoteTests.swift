import AppKit

extension EditorTests {
    func testShortNoteLimitPreservesSelectionAndUnicode() {
        let view = editor("甲乙丙丁")
        view.maximumLength = 4
        view.insertText("戊", replacementRange: view.selectedRange())
        XCTAssertEqual(view.string, "甲乙丙丁")
        view.insertText("😀👨‍👩‍👧‍👦多余", replacementRange: NSRange(location: 1, length: 2))
        XCTAssertEqual(view.string, "甲😀👨‍👩‍👧‍👦丁")
        XCTAssertEqual(view.string.count, 4)
        view.setSelectedRange(NSRange(location: (view.string as NSString).length, length: 0))
        view.deleteBackward(nil)
        XCTAssertEqual(view.string.count, 3)
        view.insertText("末尾", replacementRange: view.selectedRange())
        XCTAssertEqual(view.string, "甲😀👨‍👩‍👧‍👦末")
        XCTAssertEqual(ShortNotePolicy.constrain("aXYZd", current: "abcd", maximum: 4), "aXYd")
    }

    func testShortNoteLimitAllowsChineseComposition() {
        let view = editor("前")
        view.maximumLength = 2
        view.setMarkedText("zhong", selectedRange: NSRange(location: 5, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(view.hasMarkedText())
        view.insertText("中", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertFalse(view.hasMarkedText())
        XCTAssertEqual(view.string, "前中")
        view.insertText("再", replacementRange: view.selectedRange())
        XCTAssertEqual(view.string, "前中")
    }
}

extension NoteTests {
    @MainActor func testThousandCharacterNoteStillSaves() async throws {
        let api = FakeNotion()
        let store = NoteStore(directory: try folder(), readToken: { "test" }, makeClient: { _ in api })
        store.edit(\.title, "标题和日期都不占正文的字数额度")
        store.edit(\.link, "https://example.com/reference")
        store.edit(\.body, String(repeating: "字", count: 1000))
        XCTAssertEqual(store.draft.textCount, 1000)
        await store.save()
        XCTAssertEqual(api.calls, 1)
        XCTAssertEqual(store.draft.body, "")
    }
}

func testCreationZenModePolicy() {
    let fullFrame = CGRect(x: 100, y: 200, width: 320, height: 420)
    let hidden: CreationChrome = []
    XCTAssertEqual(CreationChrome.all.insets.minimumSize, CGSize(width: 280, height: 380))
    XCTAssertEqual(hidden.insets.minimumSize, CGSize(width: 280, height: 302))
    let paper = hidden.frame(from: fullFrame)
    let top = CreationChrome.top.frame(from: fullFrame)
    let bottom = CreationChrome.bottom.frame(from: fullFrame)
    XCTAssertEqual(paper.minX, fullFrame.minX)
    XCTAssertEqual(paper.minY, fullFrame.minY + CreationChrome.footerHeight - 4)
    XCTAssertEqual(paper.maxY, fullFrame.maxY - titlebarHeight + 4)
    XCTAssertEqual(top.minY, paper.minY)
    XCTAssertEqual(top.maxY, fullFrame.maxY)
    XCTAssertEqual(bottom.minY, fullFrame.minY)
    XCTAssertEqual(bottom.maxY, paper.maxY)
    for chrome: CreationChrome in [hidden, .top, .bottom, .all] {
        XCTAssertEqual(chrome.insets.fullFrame(from: chrome.frame(from: fullFrame)), fullFrame)
    }
    let halfway = hidden.insets.interpolated(to: CreationChrome.all.insets, progress: 0.5)
    XCTAssertEqual(halfway.fullFrame(from: halfway.frame(from: fullFrame)), fullFrame)
    XCTAssertEqual(halfway.frame(from: fullFrame).minY + halfway.bottom, fullFrame.minY + CreationChrome.footerHeight)
    XCTAssertEqual(halfway.frame(from: fullFrame).maxY - halfway.top, fullFrame.maxY - titlebarHeight)
    XCTAssertEqual(hidden.insets.animationDuration(to: CreationChrome.all.insets), 0.20)
    XCTAssertTrue(halfway.animationDuration(to: hidden.insets) < 0.20)
    XCTAssertEqual(hidden.hoveredEdge(at: CGPoint(x: 160, y: 4), in: paper.size), .top)
    XCTAssertEqual(hidden.hoveredEdge(at: CGPoint(x: 160, y: paper.height - 4), in: paper.size), .bottom)
    XCTAssertEqual(hidden.hoveredEdge(at: CGPoint(x: 160, y: 24), in: paper.size), [])
    XCTAssertEqual(hidden.hoveredEdge(at: CGPoint(x: 160, y: paper.height - 24), in: paper.size), [])
    XCTAssertEqual(CreationChrome.top.hoveredEdge(at: CGPoint(x: 160, y: titlebarHeight + 4), in: top.size), .top)
    XCTAssertEqual(CreationChrome.bottom.hoveredEdge(at: CGPoint(x: 160, y: paper.height - 4), in: bottom.size), .bottom)
    XCTAssertEqual(CreationChrome.top.hoveredEdge(at: CGPoint(x: -1, y: 4), in: top.size), [])
}
