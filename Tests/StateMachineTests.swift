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
        typealias Sample = CompanionFullscreenMonitor.WindowSample
        let screen = CGRect(x: -1512, y: -500, width: 1512, height: 982)
        let externalScreen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let belowNotch = CGRect(x: screen.minX, y: screen.minY + 37, width: screen.width, height: screen.height - 37)
        let app = Sample(id: 1, bounds: screen, layer: 0, alpha: 1, pid: 42)
        let otherApp = Sample(id: 2, bounds: externalScreen, layer: 0, alpha: 1, pid: 43)
        let inset = Sample(id: 3, bounds: belowNotch, layer: 0, alpha: 1, pid: 42)
        let menuLayer = Int(CGWindowLevelForKey(.mainMenuWindow))
        let menu = Sample(id: 4, bounds: CGRect(x: screen.minX, y: screen.minY, width: screen.width, height: 37),
                          layer: menuLayer, alpha: 1, pid: 99)
        let otherMenu = Sample(id: 5, bounds: CGRect(x: 0, y: screen.minY, width: screen.width, height: 37),
                               layer: menuLayer, alpha: 1, pid: 99)
        let floatingVideo = Sample(id: 6, bounds: belowNotch, layer: menuLayer + 1, alpha: 1, pid: 42)
        let transparent = Sample(id: 7, bounds: screen, layer: 0, alpha: 0, pid: 42)
        let systemSurface = Sample(id: 8, bounds: screen, layer: 0, alpha: 1, pid: 99)
        let partial = Sample(id: 9, bounds: belowNotch.insetBy(dx: 100, dy: 100), layer: 0, alpha: 1, pid: 42)
        let nativeToolbar = Sample(id: 10, bounds: CGRect(x: screen.minX, y: screen.minY - 32, width: screen.width, height: 32),
                                   layer: 0, alpha: 0, pid: 42)
        let anotherToolbar = Sample(id: 11, bounds: nativeToolbar.bounds, layer: 0, alpha: 0, pid: 43)
        let browserToolbar = Sample(id: 12, bounds: nativeToolbar.bounds, layer: 0, alpha: 1, pid: 42)
        func detects(_ windows: [Sample], desktop: CGRect? = nil, frontPID: pid_t? = 43,
                     native: Bool = false, previous: Sample? = nil) -> Bool {
            CompanionFullscreenMonitor.fullscreenWindow(
                windows: windows, screen: screen, desktop: desktop ?? belowNotch.insetBy(dx: 0, dy: 30),
                safeTop: 37, applicationPIDs: [42, 43], frontPID: frontPID,
                systemFullscreen: native, previous: previous
            ) != nil
        }

        XCTAssertTrue(detects([otherApp, app]))
        XCTAssertFalse(detects([otherApp], native: true))
        XCTAssertTrue(detects([otherMenu, inset]))
        XCTAssertFalse(detects([menu, inset, app]))
        XCTAssertFalse(detects([otherApp, menu, inset], native: true))
        XCTAssertTrue(detects([menu, inset], frontPID: 42, native: true))
        XCTAssertTrue(detects([floatingVideo, menu]))
        XCTAssertFalse(detects([transparent, systemSurface, partial], frontPID: nil))
        // A normal zoomed window can match either the entire display or the area below the notch.
        XCTAssertFalse(detects([app], desktop: screen, frontPID: 42))
        XCTAssertFalse(detects([inset], desktop: belowNotch, frontPID: 42))
        XCTAssertTrue(detects([app], desktop: screen, frontPID: 42, native: true))
        XCTAssertTrue(detects([nativeToolbar, app], desktop: screen))
        XCTAssertTrue(detects([browserToolbar, app], desktop: screen))
        XCTAssertTrue(detects([menu, nativeToolbar, inset], desktop: belowNotch))
        XCTAssertFalse(detects([anotherToolbar, app], desktop: screen))
        XCTAssertTrue(detects([otherApp, app], desktop: screen, previous: app))
        XCTAssertTrue(detects([otherApp, menu, inset], desktop: belowNotch, previous: inset))
        XCTAssertFalse(detects([app], desktop: screen, frontPID: 42, previous: app))
        XCTAssertFalse(detects([otherApp, inset], desktop: belowNotch, previous: app))

        let defaults = AuditTests().defaults()
        let prefs = NotchPreferences(defaults: defaults)
        XCTAssertTrue(prefs.hideInFullscreen)
        prefs.hideInFullscreen = false
        XCTAssertFalse(NotchPreferences(defaults: defaults).hideInFullscreen)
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

    @MainActor func testCardExportAspectRatioSlicingAndWatermarkOptions() async throws {
        let prefs = CardExportPreferences(defaults: AuditTests().defaults())
        XCTAssertEqual(prefs.aspectRatio, .auto)
        XCTAssertTrue(prefs.splitLongCard)
        XCTAssertTrue(prefs.showSerial)
        XCTAssertEqual(prefs.currentOptions.resolvedWatermark, "Delight")
        prefs.watermarkText = "@dali"
        XCTAssertEqual(prefs.currentOptions.resolvedWatermark, "@dali")
        prefs.showWatermark = false
        XCTAssertTrue(prefs.currentOptions.resolvedWatermark == nil)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dengzai-card-export-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = CardNoteStore(directory: dir)

        // Short card in 3:4 Xiaohongshu ratio -> 1 exact 1242x1656 page
        let shortCard = try await store.createCard(text: "今天复盘非常从容，没有追单。", images: [], style: .specimen)
        let opt3x4 = CardExportOptions(aspectRatio: .portrait3x4, splitLongCard: true, showSerial: false, showWatermark: true, watermarkText: "@dali")
        let shortPages = SpecimenCardRenderer.renderPages(card: shortCard, images: [], options: opt3x4)
        XCTAssertEqual(shortPages.count, 1)
        XCTAssertEqual(shortPages[0].width, 1242)
        XCTAssertEqual(shortPages[0].height, 1656)

        // Long card in 1:1 ratio: splitLongCard=true -> multiple 1200x1200 pages; splitLongCard=false -> 1 single tall image
        let longText = (1...32).map { "第 \($0) 段复盘：严格执行止损计划，保持冷静，不因为短线插针而情绪波动。" }.joined(separator: "\n")
        let longCard = try await store.createCard(text: longText, images: [], style: .specimen)
        let splitOpt = CardExportOptions(aspectRatio: .square1x1, splitLongCard: true, showSerial: true, showWatermark: true, watermarkText: "")
        let splitPages = SpecimenCardRenderer.renderPages(card: longCard, images: [], options: splitOpt)
        XCTAssertTrue(splitPages.count >= 2)
        for page in splitPages {
            XCTAssertEqual(page.width, 1200)
            XCTAssertEqual(page.height, 1200)
        }
        let splitURLs = try await store.ensureExportFiles(for: longCard, options: splitOpt)
        XCTAssertEqual(splitURLs.count, splitPages.count)
        XCTAssertTrue(splitURLs.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        let oldFirstPageBytes = try Data(contentsOf: splitURLs[0])

        // Switching card style must update exportFilename, clean up old multi-page PNGs, and re-render with the new style
        let nextStyle = try XCTUnwrap(store.randomizeCardStyle(longCard.id))
        XCTAssertNotEqual(nextStyle, longCard.style)
        let switchedCard = try XCTUnwrap(store.cards.first { $0.id == longCard.id })
        XCTAssertTrue(switchedCard.exportFilename.hasPrefix("\(nextStyle.rawValue)-"))
        XCTAssertTrue(splitURLs.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
        let switchedURLs = try await store.ensureExportFiles(for: switchedCard, options: splitOpt)
        XCTAssertTrue(switchedURLs.count >= 2)
        XCTAssertNotEqual(switchedURLs[0], splitURLs[0])
        let newFirstPageBytes = try Data(contentsOf: switchedURLs[0])
        XCTAssertNotEqual(newFirstPageBytes, oldFirstPageBytes)

        let singleLongOpt = CardExportOptions(aspectRatio: .square1x1, splitLongCard: false, showSerial: true, showWatermark: false, watermarkText: "")
        let singleLongPages = SpecimenCardRenderer.renderPages(card: switchedCard, images: [], options: singleLongOpt)
        XCTAssertEqual(singleLongPages.count, 1)
        XCTAssertEqual(singleLongPages[0].width, 1200)
        XCTAssertTrue(singleLongPages[0].height > 1200)
    }
}
