import Foundation
class XCTestCase {
    var cleanup: [() -> Void] = []
    func addTeardownBlock(_ block: @escaping () -> Void) { cleanup.append(block) }
    deinit { cleanup.forEach { $0() } }
}
func XCTAssertEqual<T: Equatable>(_ a: T, _ b: T, file: StaticString = #filePath, line: UInt = #line) { if a != b { fatalError("Expected equality at \(file):\(line)") } }
func XCTAssertNotEqual<T: Equatable>(_ a: T, _ b: T, file: StaticString = #filePath, line: UInt = #line) { if a == b { fatalError("Expected difference at \(file):\(line)") } }
func XCTAssertTrue(_ value: Bool, file: StaticString = #filePath, line: UInt = #line) { if !value { fatalError("Expected true at \(file):\(line)") } }
func XCTAssertFalse(_ value: Bool, file: StaticString = #filePath, line: UInt = #line) { if value { fatalError("Expected false at \(file):\(line)") } }
func XCTAssertGreaterThan<T: Comparable>(_ a: T, _ b: T) { if !(a > b) { fatalError("Expected greater than") } }
func XCTUnwrap<T>(_ value: T?) throws -> T { guard let value else { throw NoteError(message: "Unexpected nil in test") }; return value }
func XCTAssertThrowsError<T>(_ expression: @autoclosure () throws -> T) { do { _ = try expression() } catch { return }; fatalError("Expected error") }
@main struct TestRunner {
    @MainActor static func main() async throws {
        let tests = NoteTests()
        try tests.testEditingNeverSendsAndRelaunchRestoresSameDraft(); print("PASS: local editing and relaunch")
        try await tests.testSuccessfulSaveStartsFreshOnlyAfterResponse(); print("PASS: successful save clears local draft, history and images")
        try await tests.testRejectedSaveRetainsEditableDraft(); print("PASS: failed write preserves editable draft")
        try await tests.testTimeoutAndRestartCannotDuplicatePage(); print("PASS: timeout, relaunch, confirmation without duplicate")
        try await tests.testNoTokenOpensSettingsWithoutUploading(); print("PASS: missing credentials never uploads")
        try tests.testCorruptedFileIsNeverOverwritten(); print("PASS: damaged draft protection")
        try tests.testLongUnicodeBodyRoundTripsIntoNotionBlocks(); print("PASS: long Unicode payload round trip")
        try tests.testBlankOrNewlineSeparatedParagraphsBecomeSeparateBlocks(); print("PASS: paragraphs become separate Notion blocks")
        try tests.testInvalidLinkRejectedAndLongBodySplitsIntoBatches(); print("PASS: invalid link rejected, long body split into batches")
        try await tests.testLongNoteResumesAfterInterruptedAppendWithoutDuplicates(); print("PASS: long note resumes after interruption without duplicates")
        try await tests.testRateLimitedRequestIsRetried(); print("PASS: 429 rate limit retried")
        try tests.testMarkdownAndImageBecomeNotionBlocks(); print("PASS: markdown and image blocks")
        tests.testDividerMarkersParseLikeNotion(); print("PASS: divider markers parse like Notion")
        let editor = EditorTests()
        editor.testListContinuationAndExit(); print("PASS: list continuation and exit")
        editor.testDividerNormalizedAndSmartDashOff(); print("PASS: divider normalized, smart dashes off")
        editor.testBoldShortcutWrapsSelection(); print("PASS: ⌘B wraps selection")
        editor.testMarkdownStyling(); print("PASS: markdown styling")
        editor.testCodeFenceRestylesFollowingLines(); print("PASS: code fence restyles following lines")
        try editor.testImageLineShowsThumbnailOnlyWhenFileExists(); print("PASS: image thumbnails only for existing files")
        editor.testEveryPresetReadableByDayAndNight(); print("PASS: every preset readable by day and night")
        try editor.testTitleDateIsOptionalAndFallsBackToFirstLine(); print("PASS: optional dated title with first-line fallback")
        try editor.testPaperGrainTilesAreCachedPerQuantizedKey(); print("PASS: paper grain tiles cached per quantized key")
        try editor.testNightTextureHighlightsAreDimmer(); print("PASS: night texture highlights are dimmer for every material")
        try tests.testDefaultDateRefreshesOnlyUntouchedDrafts(); print("PASS: default date refreshes on launch and wake, preserving existing notes")
        editor.testEditingInMiddlePreservesInsertionPoint(); print("PASS: middle insertion, deletion and emoji preserve caret")
        editor.testMarkedTextSurvivesCompositionInMiddle(); print("PASS: Chinese composition in middle preserves marked text and caret")
        editor.testDoubleReturnEndsLists(); print("PASS: double Return exits ordered and unordered lists")
        print("All 27 tests passed.")
    }
}
