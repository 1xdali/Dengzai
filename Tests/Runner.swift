import CoreGraphics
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
        UserDefaults.standard.removeObject(forKey: Draft.titleDateFormatKey)
        var passedCount = 0
        func passed(_ name: String) { passedCount += 1; print("PASS: \(name)") }

        let tests = NoteTests()
        try tests.testEditingNeverSendsAndRelaunchRestoresSameDraft(); passed("local editing and relaunch")
        try await tests.testSuccessfulSaveStartsFreshOnlyAfterResponse(); passed("successful save clears local draft, history and images")
        try await tests.testFlomoSaveAndRecovery(); passed("flomo request, credential setup, local images, rejection, restart recovery and success")
        try await tests.testObsidianSaveAndRecovery(); passed("Obsidian Markdown, attachments, non-overwrite and restart recovery")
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
        editor.testFlomoTagStylingPreservesMarkdownAndComposition(); passed("flomo tag styling, Markdown and Chinese composition")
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
        editor.testMarkdownToggleWrapAndSmartPairs(); passed("Markdown toggle wrap, smart pair wrap and URL paste")
        editor.testMarkdownListIndentSmartBackspaceQuoteAndCodeFence(); passed("Markdown list indent, smart backspace, quote continuation and code fence auto-close")
        editor.testTodoToggleAndSlashCommands(); passed("Markdown todo checkbox toggle and / slash commands")

        try GlintTests().testClockPreferencesAndTimerBoundaries(); passed("Glint preferences, sleep deadline and stopwatch boundaries")
        try GlintTests().testModesPreserveDraft(); passed("mode switching preserves the draft")
        try GlintTests().testSaveShortcutIgnoredInClockModeAndShortcutCatalog(); passed("⌘S ignored in clock mode and unified shortcut catalog")
        try GlintTests().testAppLocalizationEnglishAndTraditionalChinese(); passed("multi-language engine, English (Delight) and Traditional Chinese catalogs")
        try ArchitectureTests().testArchitectureContracts(); passed("architecture contracts: ClockThemeID, HexColor, AuxiliaryWindowControlling")
        try GlintTests().testGlintTextThemesPersistExactColorsAndRemainReadable(); passed("five exact Glint text themes, readable and persistent")
        GlintTests().testElectronicDigitsAreDistinctAndUseSevenSegments(); passed("seven-segment numeric glyphs")
        try GlintTests().testReminderScheduleAndLegacyCompanionDisplayMigration(); passed("reminder deadlines and legacy companion number visibility migration")
        GlintTests().testClockPaletteMatchesInstrument(); passed("clock palette matches the instrument")
        try GlintTests().testOriginalMinuteHourNudgeAndFocusTriggersRemainWired(); passed("original minute, hour and nudge trigger chain")
        await GlintTests().testLaunchAtLoginOnlyChangesAfterUserActionAndHandlesApproval(); passed("login item explicit enable/disable, failure, system approval and refresh without changing real login items")
        GlintTests().testClockTicksDoNotPublishUnchangedState(); passed("clock readouts publish at minute boundaries and preserve the ten-step glow")
        try editor.testThumbnailCacheRespectsRequestedResolution(); passed("thumbnail cache respects requested resolution")
        GlintTests().testSilentClockDoesNotAllocateAudioAndSuspendsExistingPlayer(); passed("silent clock avoids audio allocation and suspends existing audio on mute or hidden surface")

        try MarketTests().testFuturesSymbolsParsingAndFormatting(); passed("four perpetual contracts, public ticker decoding and precise formatting")
        try MarketTests().testTradingViewLogoLookupMatchesChineseNamedContracts(); passed("TradingView logo lookup: ticker and Chinese-named perpetuals")
        try await MarketTests().testCustomContractsAndVisibleSubscriptions(); passed("custom perpetual catalog, local selections and surface-specific subscriptions")
        try await MarketTests().testReopeningPickerSharesInFlightCatalog(); passed("reopening the contract picker reuses the in-flight directory request")
        try await MarketTests().testSelectedArtworkRespectsNetworkPreference(); passed("market artwork loads only for selected assets and stops when networking is disabled")
        try await MarketTests().testMarketLifecycleIgnoresLateMessagesAndPreservesSelection(); passed("market lifecycle, one multiplexed stream, local symbol switching, stale events rejected, disable and preference persistence")
        try await MarketTests().testRateLimitCooldownCannotBeBypassedByClicksOrRelaunch(); passed("429/418 cooldown, bounded reconnects, repeated clicks and app relaunch cannot bypass cooldown")
        await MarketTests().testNetworkPrivacyStopsCompanionAndPersistsAcrossRelaunch(); passed("market network preference stops companion and blocks retries after relaunch")
        MarketTests().testPriceDirectionUsesConsecutivePricesAndResetsOnContractChange(); passed("price pulse direction, unchanged prices, contract switch and missing quote baselines")

        let audit = AuditTests()
        audit.testCorruptedReminderPreferenceDoesNotOverflow(); passed("corrupted reminder preference cannot overflow the clock")
        try audit.testMediaBoundaryAndSizeLimits(); passed("local media rejects path traversal, escaping symlinks and oversized files")
        try await audit.testUnsafeImageNeverReachesNotion(); passed("unsafe image references never query, create or upload to Notion")
        try await audit.testRetryAfterIsNotShortenedAndBlockedDoesNotRetry(); passed("full Retry-After wait, 529 retries, invalid headers and blocked access")
        try await audit.testMalformedPaginationAndDuplicateIdentityStopRecovery(); passed("malformed pagination and duplicate identity stop without unsafe continuation")
        try await audit.testChangedRemoteNoteDoesNotClearLocalDraft(); passed("changed remote note never clears local original")
        await audit.testNetworkStoresReleaseDuringAwait(); passed("network stores release and cancel while awaiting providers")
        editor.testFullNoteDiscardsUncommittableMarkedText(); passed("full note cancels uncommittable IME text without stranding pinyin")
        testCompanionColorModes(); passed("companion colour modes preserve readability and persist independently of presets")

        let targets = NotionTargetTests()
        try targets.testSchemaAndPayload(); passed("Notion target title discovery and URL field detection independent of names")
        try await targets.testNamedTargetList(); passed("named target list pagination, duplicates, empty list and invalid credentials")
        try await targets.testResolveTarget(); passed("Notion database URL and data source resolution, ambiguous source rejection")
        try await targets.testSwitchAndRecovery(); passed("target persistence, hidden link preservation and uncertain save protection")
        try await targets.testCapabilitiesRefresh(); passed("editor entry refreshes link capability without clearing input or changing pending saves")
        try await targets.testResumeWithoutMetadata(); passed("interrupted append resumes by persisted page without metadata columns")

        let posture = PostureTests()
        posture.testHourReminderAlternationAndPersistence(); passed("hourly posture reminder, one-shot delivery, sitting/standing alternation and persistent rewards")
        posture.testDisabledAndDailyRewards(); passed("disabled posture, daily reset and focus completion rewards without duplicates")
        posture.testFlexibleCycleThresholds(); passed("flexible seated-plus-standing cycle thresholds without accidental-click rewards")
        posture.testIndependentReminderAndTakeover(); passed("independent reminders, configurable two-state deadlines, latched takeover and persistence")

        NotchTests().testPreferencesAndGeometry(); passed("Notch preferences and secondary-screen geometry")
        try await testClockWeatherPreferencesAndRefresh(); passed("clock weather city persistence, refresh and privacy gating")
        try await NotchTests().testMusicScriptsAndLifecycle(); passed("Music explicit connection, playlist IDs, safe scripts and playback commands with fake executor")
        try await NotchTests().testPlaybackFailureRecovery(); passed("Music controls recover from lost replies without toggling twice across all providers")
        try await NotchTests().testSpotifyPassiveAttachment(); passed("Spotify passive attachment, delayed metadata, provider change and relaunch")
        try await NotchTests().testSpotifyProvider(); passed("Spotify opt-in, missing desktop app, provider switching, track data, command routing and audio priority")
        NotchTests().testRefreshingUnchangedPlayerInstallationsDoesNotPublish(); passed("Refreshing unchanged player installations does not invalidate SwiftUI, even with no players installed")

        let appleNotes = AppleNotesTests()
        try appleNotes.testTargetAndFolderSerialization(); passed("Apple Notes target, folder serialization and defaults")
        appleNotes.testDateFormatNormalizationAndPrefix(); passed("custom date format normalization, presets and title prefix")
        try await appleNotes.testStoreServiceAndAppleNotesSaving(); passed("Apple Notes service switching, custom format title, folder selection and save")
        appleNotes.testHTMLRendering(); passed("Apple Notes HTML rendering with markdown blocks and inline styles")
        try appleNotes.testTitleFollowsDateFormatChanges(); passed("title immediately follows date format changes and preserves user text")
        try await appleNotes.testPendingAppleNotesSurvivesRestartWithoutDuplicateWrites(); passed("Apple Notes checkpoints survive restart without duplicate writes")
        try await appleNotes.testMarkdownImportRecoveryAndRejectsLocalImages(); passed("Apple Notes reuses the pre-import baseline after restart and rejects local images")

        try testDengzaiDataMigration(); passed("local data migration keeps legacy files and does not overwrite current stores")
        try testDengzaiPreferenceMigration(); passed("legacy settings and window positions migrate to Dengzai without overwriting current settings")
        try testLocalCredentialVaultEncryptionPermissionsAndRecovery(); passed("CredentialVault: AES-256-GCM local encryption, 0700/0600 permissions, machine binding and corrupted-vault recovery")
        try testCompanionLayoutPresetsMigrationAndEditing(); passed("Companion layout: preset sizes, legacy migration, persistence, validation and legacy switches")
        HydrationTests().testHydrationReminderPlan(); passed("Hydration reminder plan: interval window, lunch break, pause and invalid interval")
        testCreationZenModePolicy(); passed("Creation Zen mode: cropped window and independent edge reveals")
        try testNotionFormSchemaAndPayload(); passed("NotionForm: schema parsing, option extraction, validation and page payload building")
        try await testNotionFormSubmissionRecovery(); passed("NotionForm locks drafts, restores pending writes and safely handles rejection")
        try CardNoteTests().testNamedHighlightGroupsAreIndependent(); passed("Named highlight groups save, rename, and reload independently")
        try CardNoteTests().testHighlightPresetsPreserveEditsAndMatchEnglishWords(); passed("Highlight presets migrate legacy words, preserve custom groups, and match English phrases")
        try await CardNoteTests().testCreateMultiImageCardsExportPNGAndReload(); passed("CardToaster: 1-3 image Specimen cards, mobile PNG export, persistence, random pop and delete")
        try await CardNoteTests().testDraftDownsamplingPrefetchAndCacheRelease(); passed("CardToaster: draft downsampling, predictive next-card prefetch and cache release")
        try await CardNoteTests().testAllFiveCardStylesPersistExportAndLegacyDecode(); passed("CardToaster: all 5 card styles persist, export PNG and decode legacy records")

        let sm = StateMachineTests()
        try await MarketTests().testCatalogCooldownCancelsStreamAndResumesQuotes(); passed("market catalog cooldown closes the active stream and resumes quotes after the connection budget")
        try CardNoteTests().testMultiPageExportPublishesWholeFolderWithoutReplacingIt(); passed("multi-page export publishes a complete folder without replacing an existing batch")
        try await sm.testHTTPRetryAfterBoundsAndNonFiniteWait(); passed("HTTPRetryAfter bounds, trimming and non-finite wait guard")
        sm.testPostureToggleOffResetsNotifiedAndAvailabilityStopClearsInactive(); passed("Posture toggle off resets notified latch and availability stop clears inactive reasons")
        try await sm.testMarketStoreDropsStaleTickAfterStreamErrorAndAvoidsPrematureDelayed(); passed("MarketStore drops stale ticks after stream error and preserves limited state")
        try await sm.testAppleMusicShutdownAbortsConnectAndMyGoSkipUnblocksArtwork(); passed("AppleMusicStore shutdown aborts in-flight connect and MyGo same-track skip clears artwork gate")
        sm.testHydrationToastHideWhenDisabledClearsReminderActive(); passed("Hydration toast hide clears reminderActive when reminders are disabled")
        sm.testFullscreenDetectionAndPreferenceDefault(); passed("CompanionFullscreenMonitor geometry detection and hideInFullscreen preference")
        try await sm.testCardNoteStoreUpdatePreservesIdentityAndReplacesTextAndStyle(); passed("CardToaster updateCard preserves identity and persists edited text and style")
        try await sm.testCardExportAspectRatioSlicingAndWatermarkOptions(); passed("CardToaster export aspect ratios (3:4/9:16/1:1), smart multi-page slicing, single long image and watermark/serial options")
        EdgeLightTests().testPreferencesPersistenceEnvelopeAndHydrationLink(); passed("EdgeLight preferences, 4-3-5 breath envelope, fullscreen guard and hydration link")
        EdgeLightTests().testRhythmSentenceLogic(); passed("HealthRhythmSentenceLogic time clamping, interval toggles and one-click pact activation")
        EdgeLightTests().testAdaptiveRhythmEngineCoalescingCooldownAndBehavior(); passed("HealthRhythmEngine adaptive timing, typing pause, merging, away reset, quiet periods and backoff")
        try await EdgeLightTests().testAwaySleepAndCardToasterSaveTarget(); passed("Away auto-sleep suspension and CardToaster plain-text Creation save target")
        EdgeLightTests().testKeepAwakeControllerLifecycle(); passed("KeepAwakeController IOKit assertion lifecycle, persistence and failure rollback")
        try AIUsageTests().testLocalParsersFormattingAndStorePersistence(); passed("AIUsage local Codex/Claude parsers, formatting, Clock top ticker mode and Companion slot")
        CardNoteTests().testToasterPlacementKeepsChassisOnScreen(); passed("Card toaster expands and folds around a stable chassis across screens")
        try await CardNoteTests().testTweetCardParsingStoreReadOnlyAndExport(); passed("TweetCard URL/JSON parsing, read-only enforcement, light/dark toggle, multi-page export and AirDrop share preference")
        URLRouterTests().testURLSchemeRouting(); passed("URL Scheme routing for Note, NotionForm, Clock, Companion, Settings, CardToaster, Tweet and Health")
        let fuzz = PropertyFuzzTests()
        fuzz.testHealthRhythmEngineFuzzInvariants(); passed("Fuzz swarm: 2,500 random HealthRhythmEngine steps across 50 seeds")
        fuzz.testHealthRhythmEngineRecoversFromBackwardClockSkew(); passed("HealthRhythmEngine recovers cleanly from backward clock skew without softlock")
        for spacing: CGFloat in [12, 16] {
            let bounds = CGRect(x: 3, y: 5, width: spacing * 20, height: spacing * 28)
            let stamp = PostageStampShape(perforationRadius: spacing == 12 ? 4 : 5.5, spacing: spacing).path(in: bounds)
            XCTAssertTrue(bounds.insetBy(dx: -0.001, dy: -0.001).contains(stamp.boundingRect))
            let width = Int(bounds.width), height = Int(bounds.height)
            let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                   bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
            bitmap.translateBy(x: -bounds.minX, y: -bounds.minY)
            bitmap.setFillColor(gray: 1, alpha: 1)
            bitmap.addPath(stamp.cgPath)
            bitmap.fillPath(using: .evenOdd)
            let pixels = bitmap.data!.assumingMemoryBound(to: UInt8.self)
            XCTAssertEqual(pixels[width + width / 2], 0)
            XCTAssertEqual(pixels[width * (height / 2) + width / 2], 255)
        }
        passed("Stamp perforations stay inside preview and export bounds")
        fuzz.testCardPaginatorAndHighlighterFuzzInvariants(); passed("Fuzz swarm: 500 extreme Unicode CardPaginator & Highlighter round-trips")
        fuzz.testAppURLRouterFuzzSafety(); passed("Fuzz swarm: 1,000 mutated AppURLRouter inputs with zero crashes")
        fuzz.testMarketDataAndFormatFuzzInvariants(); passed("Fuzz swarm: 600 adversarial MarketData frames & MarketFormat non-finite guards")
        try await fuzz.testMarketStoreConcurrentDisconnectAndPoisonQuoteInvariants(); passed("MarketStore concurrent disconnects, clean EOF, poisoned quotes & corrupted defaults")
        fuzz.testNotionFormSchemaAndPayloadFuzzInvariants(); passed("Fuzz swarm: 500 adversarial NotionForm schemas, ordering & payload serialization")
        try fuzz.testNotionFormStoreTypeSafetyAndTemplateMigration(); passed("NotionFormStore type safety across setValue, template migration & layout guards")
        try testCompanionInfoControlGroupsAndLiveMetricParsers(); passed("Companion info/control groups and live metric parsers (FX, Yahoo stocks, Countdown)")
        try await testNeteaseMusicTrackParserAndProviderLifecycle(); passed("NetEase Cloud Music track SQLite parser, cover HTTPS upgrade and provider lifecycle")

        print("All \(passedCount) tests passed.")
    }
}
