import Foundation
import CoreGraphics

private final class StaleTickMarketProvider: MarketDataProviding, @unchecked Sendable {
    var emitAndThrow: ((@escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws -> Void)?
    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        if let emitAndThrow { try await emitAndThrow(receive) }
    }
    func contracts() async throws -> [MarketAsset] { [] }
    func price(for asset: MarketAsset) async throws -> MarketQuote {
        MarketQuote(price: 100, changePercent: 1, time: Date())
    }
    func artwork(for asset: MarketAsset) async -> CGImage? { nil }
}

private final class SlowShutdownMusicExecutor: MusicExecuting, @unchecked Sendable {
    let statusJSON = Data("{\"running\":true,\"playing\":true,\"title\":\"Same\",\"artist\":\"Artist\"}".utf8)
    var delayNanoseconds: UInt64 = 50_000_000
    func execute(_ command: MusicCommand) async throws -> Data {
        if delayNanoseconds > 0 { try? await Task.sleep(nanoseconds: delayNanoseconds) }
        switch command {
        case .playlists: return Data("[]".utf8)
        case .status: return statusJSON
        default: return Data()
        }
    }
    func artwork(for snapshot: MusicSnapshot) async throws -> Data { Data() }
}

final class StateMachineTests: XCTestCase {
    func testHTTPRetryAfterBoundsAndNonFiniteWait() async throws {
        XCTAssertEqual(HTTPRetryAfter.delay("  120  ", fallback: 10), 120)
        XCTAssertEqual(HTTPRetryAfter.delay("999999999", fallback: 10), HTTPRetryAfter.maxDelay)
        XCTAssertEqual(HTTPRetryAfter.delay("10000", fallback: 10, maxDelay: 300), 300)
        try await HTTPRetryAfter.wait(.infinity)
        try await HTTPRetryAfter.wait(.nan)
        try await HTTPRetryAfter.wait(-5)
    }

    @MainActor func testPostureToggleOffResetsNotifiedAndAvailabilityStopClearsInactive() {
        let audit = AuditTests()
        let model = ClockModel(defaults: audit.defaults())
        let now = Date()
        model.workIntervalMinutes = 1
        model.sessionStart = now.addingTimeInterval(-120)
        model.postureEnabled = true
        XCTAssertTrue(model.consumePostureReminder(at: now))
        XCTAssertFalse(model.consumePostureReminder(at: now.addingTimeInterval(5)))
        // Disabling posture must reset postureNotified so re-enabling delivers the reminder again
        model.postureEnabled = false
        XCTAssertFalse(model.postureDue)
        model.postureEnabled = true
        XCTAssertTrue(model.consumePostureReminder(at: now.addingTimeInterval(10)))

        // Stopping PostureAvailability must clear inactive reasons
        let avail = PostureAvailability(model: model)
        avail.set(.sleep, inactive: true, at: now.addingTimeInterval(15))
        avail.stop()
        avail.set(.lock, inactive: false, at: now.addingTimeInterval(20))
        // After stop + unrelated clear, model should be active again (not stuck paused by stale .sleep)
        model.sessionStart = now.addingTimeInterval(-120)
        model.activityIntervalMinutes = 1
        model.togglePosture(at: now.addingTimeInterval(20))
        model.sessionStart = now.addingTimeInterval(-120)
        XCTAssertTrue(model.consumePostureReminder(at: now.addingTimeInterval(25)))
    }

    @MainActor func testMarketStoreDropsStaleTickAfterStreamErrorAndAvoidsPrematureDelayed() async throws {
        let suite = "local.dali.dengzai.StateMachineMarket.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let provider = StaleTickMarketProvider()
        let until = Date().addingTimeInterval(120)
        provider.emitAndThrow = { onUpdate in
            // Emit non-focused asset first, then emit focused asset right before throwing 429
            onUpdate(.eth, MarketQuote(price: 3000, changePercent: 1.2, time: Date()))
            onUpdate(.btc, MarketQuote(price: 90000, changePercent: 2.5, time: Date()))
            throw MarketDataError.throttled(status: 429, until: until)
        }
        let store = MarketStore(defaults: defaults, provider: provider)
        store.setClockAssets([.btc, .eth])
        store.asset = .btc
        store.enabled = true
        store.networkAllowed = true
        store.setVisible(true)
        try await Task.sleep(nanoseconds: 120_000_000)
        XCTAssertEqual(store.connection, .limited)
        store.setVisible(false)
    }

    @MainActor func testAppleMusicShutdownAbortsConnectAndMyGoSkipUnblocksArtwork() async throws {
        let executor = SlowShutdownMusicExecutor()
        let store = AppleMusicStore(
            executor: executor,
            openMusic: {},
            defaults: nil,
            mygoExecutor: executor,
            openPlayer: { _, _ in true },
            requestAccessibilityAccess: { true },
            installedURL: { _ in URL(fileURLWithPath: "/Applications/Music.app") }
        )
        store.connect()
        await store.pauseForTermination()
        XCTAssertFalse(store.connected)

        // MyGo skip on same track must clear waitingForMyGoTrack once refresh completes
        let fastExecutor = SlowShutdownMusicExecutor()
        fastExecutor.delayNanoseconds = 0
        let mygoStore = AppleMusicStore(
            executor: fastExecutor,
            openMusic: {},
            defaults: nil,
            mygoExecutor: fastExecutor,
            openPlayer: { _, _ in true },
            requestAccessibilityAccess: { true },
            installedURL: { _ in URL(fileURLWithPath: "/Applications/MyGo.app") }
        )
        mygoStore.selectProvider(.mygoMusic)
        mygoStore.connect()
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(mygoStore.connected)
        mygoStore.perform(.previous)
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertFalse(mygoStore.waitingForMyGoTrack)
    }

    @MainActor func testHydrationToastHideWhenDisabledClearsReminderActive() {
        let prefs = HydrationPreferences.shared
        let prevEnabled = prefs.reminderEnabled
        defer { prefs.reminderEnabled = prevEnabled }
        prefs.reminderEnabled = false
        HydrationReminderToastController.shared.show()
        XCTAssertTrue(HydrationReminderScheduler.shared.reminderActive)
        HydrationReminderToastController.shared.hide()
        XCTAssertFalse(HydrationReminderScheduler.shared.reminderActive)
    }

    @MainActor func testFullscreenDetectionAndPreferenceDefault() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        // Entire screen covered (video/game/Keynote fullscreen)
        XCTAssertTrue(CompanionFullscreenMonitor.isWindowFullscreen(windowRect: screen, screenRect: screen, safeTop: 37, menuBarVisible: true))
        // MacBook notch fullscreen space (menu bar hidden, window fills below notch)
        let belowNotch = CGRect(x: 0, y: 37, width: 1512, height: 945)
        XCTAssertTrue(CompanionFullscreenMonitor.isWindowFullscreen(windowRect: belowNotch, screenRect: screen, safeTop: 37, menuBarVisible: false))
        // Regular maximized window on desktop (menu bar visible) must NOT false-trigger
        XCTAssertFalse(CompanionFullscreenMonitor.isWindowFullscreen(windowRect: belowNotch, screenRect: screen, safeTop: 37, menuBarVisible: true))
        // Partial window
        XCTAssertFalse(CompanionFullscreenMonitor.isWindowFullscreen(windowRect: CGRect(x: 100, y: 100, width: 800, height: 600), screenRect: screen, safeTop: 37, menuBarVisible: false))

        let prefs = NotchPreferences(defaults: AuditTests().defaults())
        XCTAssertTrue(prefs.hideInFullscreen)
        prefs.hideInFullscreen = false
        XCTAssertFalse(prefs.hideInFullscreen)
    }

    @MainActor func testCardNoteStoreUpdatePreservesIdentityAndReplacesTextAndStyle() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dengzai-card-edit-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = CardNoteStore(directory: dir)
        let created = try await store.createCard(text: "初始想法", images: [], style: .specimen)
        let updated = try await store.updateCard(id: created.id, text: "修改后的复盘笔记", images: [], style: .telemetry)
        XCTAssertEqual(updated.id, created.id)
        XCTAssertEqual(updated.serialNumber, created.serialNumber)
        XCTAssertEqual(updated.createdAt, created.createdAt)
        XCTAssertEqual(updated.text, "修改后的复盘笔记")
        XCTAssertEqual(updated.style, .telemetry)
        let reloaded = CardNoteStore(directory: dir)
        XCTAssertEqual(reloaded.cards.count, 1)
        XCTAssertEqual(reloaded.cards.first?.text, "修改后的复盘笔记")
        XCTAssertEqual(reloaded.cards.first?.style, .telemetry)
    }
}
