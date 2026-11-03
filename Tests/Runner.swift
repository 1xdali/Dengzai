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
        var passedCount = 0
        func passed(_ name: String) { passedCount += 1; print("PASS: \(name)") }
        let tests = NoteTests()
        try tests.testEditingNeverSendsAndRelaunchRestoresSameDraft(); passed("local editing and relaunch")
        try await tests.testSuccessfulSaveStartsFreshOnlyAfterResponse(); passed("successful save clears local draft, history and images")
        try await tests.testRejectedSaveRetainsEditableDraft(); passed("failed write preserves editable draft")
        try await tests.testTimeoutAndRestartCannotDuplicatePage(); passed("timeout, relaunch, confirmation without duplicate")
        try await tests.testNoTokenOpensSettingsWithoutUploading(); passed("missing credentials never uploads")
        try tests.testCorruptedFileIsNeverOverwritten(); passed("damaged draft protection")
        try tests.testLongUnicodeBodyRoundTripsIntoNotionBlocks(); passed("long Unicode payload round trip")
        try tests.testBlankOrNewlineSeparatedParagraphsBecomeSeparateBlocks(); passed("paragraphs become separate Notion blocks")
        try tests.testInvalidLinkRejectedAndLongBodySplitsIntoBatches(); passed("invalid link rejected, long body split into batches")
        try await tests.testLongNoteResumesAfterInterruptedAppendWithoutDuplicates(); passed("long note resumes after interruption without duplicates")
        try await tests.testRateLimitedRequestIsRetried(); passed("429 rate limit retried")
        try tests.testMarkdownAndImageBecomeNotionBlocks(); passed("markdown and image blocks")
        tests.testDividerMarkersParseLikeNotion(); passed("divider markers parse like Notion")
        try await tests.testThousandCharacterNoteStillSaves(); passed("1000-character note saves normally")
        let editor = EditorTests()
        editor.testShortNoteLimitPreservesSelectionAndUnicode(); passed("input limit preserves existing text, selection replacement and emoji")
        editor.testShortNoteLimitAllowsChineseComposition(); passed("input limit allows Chinese composition and blocks further input")
        editor.testListContinuationAndExit(); passed("list continuation and exit")
        editor.testDividerNormalizedAndSmartDashOff(); passed("divider normalized, smart dashes off")
        editor.testBoldShortcutWrapsSelection(); passed("⌘B wraps selection")
        editor.testMarkdownStyling(); passed("markdown styling")
        editor.testCodeFenceRestylesFollowingLines(); passed("code fence restyles following lines")
        try editor.testImageLineShowsThumbnailOnlyWhenFileExists(); passed("image thumbnails only for existing files")
        editor.testEveryPresetReadableByDayAndNight(); passed("every preset readable by day and night")
        try editor.testTitleDateIsOptionalAndFallsBackToFirstLine(); passed("optional dated title with first-line fallback")
        try editor.testPaperGrainTilesAreCachedPerQuantizedKey(); passed("paper grain tiles cached per quantized key")
        try editor.testNightTextureHighlightsAreDimmer(); passed("night texture highlights are dimmer for every material")
        try tests.testDefaultDateRefreshesOnlyUntouchedDrafts(); passed("default date refreshes on launch and wake, preserving existing notes")
        editor.testEditingInMiddlePreservesInsertionPoint(); passed("middle insertion, deletion and emoji preserve caret")
        editor.testMarkedTextSurvivesCompositionInMiddle(); passed("Chinese composition in middle preserves marked text and caret")
        editor.testDoubleReturnEndsLists(); passed("double Return exits ordered and unordered lists")
        try GlintTests().testClockPreferencesAndTimerBoundaries(); passed("Glint preferences, sleep deadline and stopwatch boundaries")
        try GlintTests().testModesPreserveDraftAndSettingsReturnPath(); passed("mode switching preserves draft; Done follows selected tab for all entry modes and tabs")
        try GlintTests().testGlintTextThemesPersistExactColorsAndRemainReadable(); passed("five exact Glint text themes, readable and persistent")
        GlintTests().testHourglassCycleIsContinuousAndReducedMotionIsStill(); passed("hourglass flow, alternating flips, continuous loop and reduced motion")
        GlintTests().testElectronicDigitsAreDistinctAndUseSevenSegments(); passed("seven-segment numeric glyphs")
        try GlintTests().testProgressSemanticsAndLegacyDisplayMigration(); passed("progress contexts, actual dial minutes, explicit off, reminders and legacy migration")
        GlintTests().testSettingsPaletteFollowsTabAndDoesNotChangeTextTheme(); passed("settings palette follows tab independently from text theme")
        try GlintTests().testClosingSettingsFreezesSourceBeforeChangingState(); passed("settings source captured before its visibility or palette changes")
        try GlintTests().testOriginalMinuteHourNudgeAndFocusTriggersRemainWired(); passed("original minute, hour, nudge and focus trigger chain")
        GlintTests().testSettingsTabThumbMovesAndReversesWithoutJumping(); passed("tab thumb moves through intermediate positions, reverses continuously and respects reduced motion")
        await GlintTests().testLaunchAtLoginOnlyChangesAfterUserActionAndHandlesApproval(); passed("login item explicit enable/disable, failure, system approval and refresh without changing real login items")
        GlintTests().testClockTicksDoNotInvalidateTextPaletteOrPublishUnchangedState(); passed("60 clock ticks emit 60 realtime changes and zero text palette changes")
        GlintTests().testCountdownAndStopwatchUseTheSameTickTimestamp(); passed("deterministic countdown, stopwatch and unchanged-value suppression")
        try editor.testThumbnailCacheRespectsRequestedResolution(); passed("thumbnail cache respects requested resolution")
        GlintTests().testSilentClockDoesNotAllocateAudioAndSuspendsExistingPlayer(); passed("silent clock avoids audio allocation and suspends existing audio on mute or hidden surface")
        try MarketTests().testFuturesSymbolsParsingAndFormatting(); passed("four perpetual contracts, public ticker decoding and precise formatting")
        try await MarketTests().testMarketLifecycleIgnoresLateMessagesAndPreservesSelection(); passed("market lifecycle, one multiplexed stream, local symbol switching, stale events rejected, disable and preference persistence")
        try await MarketTests().testRateLimitCooldownCannotBeBypassedByClicksOrRelaunch(); passed("429/418 cooldown, bounded reconnects, repeated clicks and app relaunch cannot bypass cooldown")
        MarketTests().testPriceDirectionUsesConsecutivePricesAndResetsOnContractChange(); passed("price pulse direction, unchanged prices, contract switch and missing quote baselines")
        try ForeignExchangeTests().testIntradayQuoteUsesActualRateAndShanghaiTimestamp(); passed("USD/CNY intraday rate, source timestamp, invalid data and wrong currency rejected")
        await ForeignExchangeTests().testFXVisibilityCacheAndRequestBudgetSurviveRelaunch(); passed("text-only FX lifecycle, cached quote and one-minute budget survive repeated appearances and relaunch")
        await ForeignExchangeTests().testFXLimitPreventsRepeatedRequests(); passed("FX rate-limit cooldown cannot be bypassed by repeated mode switching")
        let audit = AuditTests()
        audit.testCorruptedReminderPreferenceDoesNotOverflow(); passed("corrupted reminder preference cannot overflow the clock")
        try audit.testMediaBoundaryAndSizeLimits(); passed("local media rejects path traversal, escaping symlinks and oversized files")
        try await audit.testUnsafeImageNeverReachesNotion(); passed("unsafe image references never query, create or upload to Notion")
        try await audit.testRetryAfterIsNotShortenedAndBlockedDoesNotRetry(); passed("full Retry-After wait, 529 retries, invalid headers and blocked access")
        try await audit.testMalformedPaginationAndDuplicateIdentityStopRecovery(); passed("malformed pagination and duplicate identity stop without unsafe continuation")
        try await audit.testChangedRemoteNoteDoesNotClearLocalDraft(); passed("changed remote note never clears local original")
        await audit.testNetworkStoresReleaseDuringAwait(); passed("network stores release and cancel while awaiting providers")
        try await audit.testOfflineFXStateSurvivesSurfaceSwitchAndRelaunch(); passed("offline FX state remains honest through mode changes and relaunch")
        editor.testFullNoteDiscardsUncommittableMarkedText(); passed("full note cancels uncommittable IME text without stranding pinyin")
        testCompanionColorModes(); passed("companion colour modes preserve readability and persist independently of presets")
        print("All \(passedCount) tests passed.")
    }
}
