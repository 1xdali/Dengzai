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
