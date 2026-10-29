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
        try tests.testInvalidLinkAndOversizedPayloadRejectedWithoutTruncation(); print("PASS: invalid link and oversized payload")
        try tests.testMarkdownAndImageBecomeNotionBlocks(); print("PASS: markdown and image blocks")
        tests.testDividerMarkersParseLikeNotion(); print("PASS: divider markers parse like Notion")
        print("All 11 tests passed.")
    }
}
