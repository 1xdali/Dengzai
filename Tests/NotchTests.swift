import AppKit
import Combine
import SQLite3
import SwiftUI

final class NotchTests: XCTestCase {
    @MainActor func testRefreshingUnchangedPlayerInstallationsDoesNotPublish() {
        var installed: Set<MusicProvider> = [.spotify]
        let music = AppleMusicStore(installedURL: { provider in
            installed.contains(provider) ? URL(fileURLWithPath: "/Applications/\(provider.name).app") : nil
        })
        XCTAssertEqual(music.provider, .spotify)
        var changes = 0
        let observation = music.objectWillChange.sink { changes += 1 }
        withExtendedLifetime(observation) {
            music.refreshInstalledApplications()
            XCTAssertEqual(changes, 0)
            installed.removeAll()
            music.refreshInstalledApplications()
            XCTAssertEqual(music.provider, .appleMusic)
            XCTAssertFalse(music.connected)
            XCTAssertTrue(music.installedApplications.isEmpty)
            XCTAssertTrue(changes > 0)
            changes = 0
            for _ in 0..<5 { music.refreshInstalledApplications() }
            XCTAssertEqual(changes, 0)
        }
    }

    @MainActor func testPreferencesAndGeometry() {
        for text in ["起来活动", "继续工作", "回到工作", "OK"] {
            for character in text {
                XCTAssertFalse(PixelClockGlyph(character:character).path(in:CGRect(x:0,y:0,width:12,height:12)).isEmpty)
            }
        }
        let d = AuditTests().defaults(), prefs = NotchPreferences(defaults: d)
        XCTAssertFalse(prefs.enabled); XCTAssertTrue(prefs.showsMarket); XCTAssertTrue(prefs.showsMusic)
        prefs.enabled = true; prefs.showsMusic = false; prefs.showsMarket = false
        let restored = NotchPreferences(defaults: d)
        XCTAssertTrue(restored.enabled); XCTAssertFalse(restored.showsMarket); XCTAssertFalse(restored.showsMusic)
        prefs.allowsExpansion = true
        XCTAssertTrue(prefs.displaysMusic); XCTAssertTrue(prefs.displaysMarket)
        prefs.allowsExpansion = false
        XCTAssertTrue(prefs.showsMusic); XCTAssertTrue(prefs.showsMarket)
        let geometry = NotchGeometry(gap: 180, height: 40, wing: 330)
        let frame = geometry.frame(on: NSRect(x: -1920, y: 200, width: 1920, height: 1080))
        XCTAssertEqual(frame.maxY, 1280); XCTAssertEqual(frame.midX, -960)
        XCTAssertEqual(frame.width, 840)
    }
    @MainActor func testMusicScriptsAndLifecycle() async throws {
        let id = "a\";danger()//中文"
        let script = MusicCommand.playlist(id).script
        XCTAssertTrue(script.contains("persistentID:")); XCTAssertTrue(script.contains("\\\""))
        let executor = FakeMusicExecutor()
        let music = AppleMusicStore(executor: executor, openMusic: {}, defaults: AuditTests().defaults(), installedURL: { URL(fileURLWithPath: "/Applications/\($0.name).app") })
        music.setVisible(true)
        XCTAssertFalse(music.connected)
        XCTAssertEqual(await executor.count(), 0)
        music.connect()
        for _ in 0..<100 { if music.connected && !music.busy { break }; try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertTrue(music.connected); XCTAssertEqual(music.snapshot.title, "Test song")
        XCTAssertEqual(music.playlists.map(\.name), ["Alpha", "Beta"])
        music.perform(.playlist("A"))
        for _ in 0..<100 { if !music.busy { break }; try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertTrue(await executor.played())
        for command in [MusicCommand.repeatMode(.all), .shuffle(true), .repeatMode(.one), .repeatMode(.off), .shuffle(false)] {
            music.perform(command)
            for _ in 0..<100 { if !music.busy { break }; try await Task.sleep(nanoseconds: 5_000_000) }
        }
        XCTAssertEqual(music.snapshot.shuffle, false)
        XCTAssertEqual(music.snapshot.repeatMode, "off")
        let countBefore = await executor.count()
        music.perform(.repeatMode(.all))
        XCTAssertEqual(music.snapshot.repeatMode, "all")
        music.perform(.shuffle(true))
        music.perform(.repeatMode(.one))
        music.perform(.repeatMode(.off))
        XCTAssertEqual(music.snapshot.shuffle, true)
        XCTAssertEqual(music.snapshot.repeatMode, "off")
        for _ in 0..<200 { if !music.busy { break }; try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertEqual(music.snapshot.shuffle, true)
        XCTAssertEqual(music.snapshot.repeatMode, "off")
        XCTAssertEqual(await executor.count() - countBefore, 3)
        await executor.failNextOption()
        music.perform(.repeatMode(.one))
        XCTAssertEqual(music.snapshot.repeatMode, "one")
        for _ in 0..<100 { if !music.busy { break }; try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertEqual(music.snapshot.repeatMode, "off")
        await executor.failOnSingleRepeat()
        music.perform(.repeatMode(.all))
        music.perform(.repeatMode(.one))
        for _ in 0..<200 { if !music.busy { break }; try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertEqual(music.snapshot.repeatMode, "all")
        await executor.failAuthorization()
        music.perform(.shuffle(false))
        music.perform(.repeatMode(.one))
        for _ in 0..<200 { if !music.busy { break }; try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertFalse(music.connected)
        let repeatCount = await executor.singleRepeatCount()
        music.connect()
        for _ in 0..<200 { if !music.busy { break }; try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertTrue(music.connected)
        XCTAssertEqual(await executor.singleRepeatCount(), repeatCount)
        XCTAssertTrue(MusicCommand.shuffle(true).script.contains("m.shuffleEnabled=true"))
        XCTAssertTrue(MusicCommand.repeatMode(.one).script.contains("m.songRepeat='one'"))
        music.setVisible(false)
    }

    @MainActor func testPlaybackFailureRecovery() async throws {
        for provider in MusicProvider.allCases {
            let player = FakeSpotifyExecutor()
            let store = AppleMusicStore(executor: player, openMusic: {}, spotifyExecutor: player,
                                        neteaseExecutor: player, podcastsExecutor: player, mygoExecutor: player,
                                        openPlayer: { _, _ in true }, requestAccessibilityAccess: { true },
                                        installedURL: { _ in URL(fileURLWithPath: "/Applications/Test.app") })
            func settle() async throws {
                for _ in 0..<100 where store.busy { try await Task.sleep(for: .milliseconds(5)) }
                XCTAssertFalse(store.busy)
            }
            store.selectProvider(provider)
            store.connect()
            try await settle()
            XCTAssertTrue(store.connected && store.snapshot.playing)

            // Simulate a player that handled the toggle but lost its reply.
            await player.failToggle(NSError(domain: NSOSStatusErrorDomain, code: -1712))
            store.perform(.playPause)
            try await settle()
            XCTAssertTrue(store.connected && !store.snapshot.playing)
            XCTAssertEqual(await player.history().filter { $0 == .playPause }.count, 1)

            await player.failToggle(MusicAccessibilityError.controlsUnavailable)
            await player.queueStatusError(MusicAccessibilityError.controlsUnavailable)
            store.perform(.playPause)
            try await settle()
            XCTAssertTrue(store.connected && !store.snapshot.title.isEmpty)
            await store.pollStatusOnceForTesting()
            XCTAssertTrue(store.connected && store.snapshot.playing)

            if provider.playbackNotification == nil {
                await player.failToggle(MusicAccessibilityError.permission)
            } else {
                await player.failToggle(NSError(domain: NSOSStatusErrorDomain, code: -1743))
            }
            store.perform(.playPause)
            try await settle()
            XCTAssertFalse(store.connected)
            XCTAssertTrue(store.message != nil)
        }
    }

    @MainActor func testSpotifyPassiveAttachment() async throws {
        let spotify = FakeSpotifyExecutor()
        var authorized = false
        let music = AppleMusicStore(spotifyExecutor: spotify, openPlayer: { _, _ in
            fatalError("A passive status check must not launch the player")
        }, installedURL: { _ in URL(fileURLWithPath: "/Applications/Player.app") },
           spotifyCanAttach: { authorized })
        func waitForTrack() async throws {
            for _ in 0..<100 {
                if !music.snapshot.title.isEmpty { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertTrue(music.connected && !music.busy)
            XCTAssertEqual(music.snapshot.title, "Spotify song")
        }

        music.selectProvider(.spotify)
        music.setVisible(true)
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertTrue(await spotify.history().isEmpty)
        authorized = true
        music.setVisible(false)
        await spotify.configure(coldStartNotRunning: 0, coldStartTransientErrors: 1)
        music.setVisible(true)
        try await Task.sleep(for: .milliseconds(30))
        music.selectProvider(.appleMusic)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertTrue(!music.connected && music.snapshot.title.isEmpty)

        await spotify.queueEmptyTrack()
        music.selectProvider(.spotify)
        try await waitForTrack()
        await spotify.quit()
        await music.pollStatusOnceForTesting()
        XCTAssertFalse(music.connected)
        music.setVisible(false)
        await spotify.relaunch()
        music.setVisible(true)
        try await waitForTrack()
        await music.pauseForTermination()
        XCTAssertFalse(await spotify.history().contains(.pause))
    }

    @MainActor func testSpotifyProvider() async throws {
        let domain = ["dengzai", "spotify", "logic", UUID().uuidString].joined(separator: ".")
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let apple = FakeMusicExecutor(), spotify = FakeSpotifyExecutor()
        var appleOpened = 0
        var spotifyOpened: [Bool] = []
        var spotifyInstalled = false
        let installedURL: (MusicProvider) -> URL? = { URL(fileURLWithPath: "/Applications/\($0.name).app") }
        let music = AppleMusicStore(executor: apple, openMusic: { appleOpened += 1 }, defaults: defaults,
                                    spotifyExecutor: spotify, openPlayer: { provider, activate in
            XCTAssertEqual(provider, .spotify)
            spotifyOpened.append(activate); return spotifyInstalled
        }, installedURL: installedURL)
        func settle() async throws {
            for _ in 0..<200 {
                if !music.busy { return }
                try await Task.sleep(nanoseconds: 5_000_000)
            }
            fatalError("Music command did not settle")
        }
        XCTAssertEqual(music.provider, .appleMusic)
        music.setVisible(true)
        music.connect(); try await settle()
        XCTAssertEqual(music.playlists.count, 2)

        music.selectProvider(.spotify)
        XCTAssertFalse(music.connected)
        XCTAssertTrue(music.playlists.isEmpty && music.snapshot.title.isEmpty && music.artwork == nil)
        XCTAssertEqual(AppleMusicStore(defaults: defaults, installedURL: installedURL).provider, .spotify)
        XCTAssertTrue(spotifyOpened.isEmpty)
        XCTAssertEqual(await spotify.history(), [])

        music.connect(); try await settle()
        XCTAssertFalse(music.connected)
        XCTAssertTrue(music.message?.contains("安装 Spotify") == true)
        XCTAssertEqual(await spotify.history(), [])

        spotifyInstalled = true
        let clock = ClockModel(defaults: defaults)
        clock.muted = false
        music.bindClock(clock)
        music.connect(); try await settle()
        XCTAssertTrue(music.connected && music.snapshot.playing && clock.muted)
        XCTAssertEqual(music.snapshot.title, "Spotify song")
        XCTAssertEqual(music.snapshot.artist, "Spotify artist")
        for _ in 0..<100 {
            if music.artwork != nil { break }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        let cover = try XCTUnwrap(music.artwork)
        let originalArtworkRequests = await spotify.history().filter { $0 == .artwork }.count
        var mutePublications = 0
        let muteObserver = clock.$muted.dropFirst().sink { _ in mutePublications += 1 }
        defer { muteObserver.cancel() }
        music.receivePlaybackInfo(["Player State": "Playing"])
        XCTAssertEqual(mutePublications, 0)
        music.setVisible(false)
        music.setVisible(true)
        XCTAssertTrue(music.artwork === cover)
        music.perform(.playlist("unsupported"))
        music.perform(.shuffle(true))
        music.refreshPlaylists()
        for command in [MusicCommand.previous, .next, .playPause] {
            music.perform(command); try await settle()
        }
        XCTAssertFalse(music.snapshot.playing)
        XCTAssertEqual(await spotify.history().filter { $0 != .artwork }, [.status, .previous, .status, .next, .status, .playPause, .status])
        XCTAssertEqual(await spotify.history().filter { $0 == .artwork }.count, originalArtworkRequests)
        XCTAssertEqual(mutePublications, 0)
        music.setVisible(false)
        music.receivePlaybackInfo(["Player State": "PLAYING", "Name": "Another song"])
        XCTAssertTrue(music.snapshot.playing)
        XCTAssertEqual(music.snapshot.artist, "Spotify artist")
        XCTAssertEqual(spotifyOpened, [false, false])
        XCTAssertTrue(music.artwork == nil)
        XCTAssertEqual(await spotify.history().filter { $0 == .artwork }.count, originalArtworkRequests)
        music.setVisible(true)
        for _ in 0..<100 {
            if music.artwork != nil { break }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertTrue(music.artwork != nil && music.artwork !== cover)
        XCTAssertEqual(await spotify.history().filter { $0 == .artwork }.count, originalArtworkRequests + 1)

        await spotify.quit()
        music.perform(.next); try await settle()
        XCTAssertFalse(music.connected)
        XCTAssertEqual(music.snapshot, MusicSnapshot())
        music.selectProvider(.appleMusic)
        music.connect(); try await settle()
        XCTAssertEqual(appleOpened, 2)
        XCTAssertEqual(music.snapshot.title, "Test song")
        music.setVisible(false)

        XCTAssertEqual(SpotifyMusicExecutor.eventID(for: .playPause), "PlPs")
        XCTAssertEqual(SpotifyMusicExecutor.eventID(for: .pause), "Paus")
        XCTAssertEqual(SpotifyMusicExecutor.eventID(for: .next), "Next")
        XCTAssertEqual(SpotifyMusicExecutor.eventID(for: .previous), "Prev")
        XCTAssertTrue(SpotifyMusicExecutor.eventID(for: .playlists) == nil)
        XCTAssertTrue(SpotifyMusicExecutor.eventID(for: .status) == nil)
        XCTAssertTrue(SpotifyMusicExecutor.eventID(for: .artwork) == nil)
        XCTAssertTrue(SpotifyMusicExecutor.isArtworkURL(URL(string: "https://i.scdn.co/image/cover")!))
        XCTAssertFalse(SpotifyMusicExecutor.isArtworkURL(URL(string: "https://i.scdn.co.example.com/cover")!))

        // Cold-start retry & transient polling resilience for Spotify
        let flakySpotify = FakeSpotifyExecutor()
        await flakySpotify.configure(coldStartNotRunning: 1, coldStartTransientErrors: 1)
        let resilientMusic = AppleMusicStore(executor: apple, openMusic: {}, defaults: nil,
                                             spotifyExecutor: flakySpotify, openPlayer: { _, _ in true },
                                             installedURL: installedURL)
        resilientMusic.selectProvider(.spotify)
        resilientMusic.connect()
        for _ in 0..<250 {
            if !resilientMusic.busy { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(resilientMusic.connected)
        XCTAssertEqual(resilientMusic.snapshot.title, "Spotify song")

        await flakySpotify.queueStatusError(NSError(domain: "MusicAutomation", code: 1, userInfo: [NSLocalizedDescriptionKey: "temporary timeout"]))
        await resilientMusic.pollStatusOnceForTesting()
        XCTAssertTrue(resilientMusic.connected)
        await flakySpotify.queueStatusError(NSError(domain: "MusicAutomation", code: 1, userInfo: [NSLocalizedDescriptionKey: "temporary timeout"]))
        await resilientMusic.pollStatusOnceForTesting()
        XCTAssertTrue(resilientMusic.connected)
        await resilientMusic.pollStatusOnceForTesting()
        XCTAssertTrue(resilientMusic.connected)
        await flakySpotify.queueStatusError(NSError(domain: "MusicAutomation", code: -1743, userInfo: [NSLocalizedDescriptionKey: "1743 not authorized"]))
        await resilientMusic.pollStatusOnceForTesting()
        XCTAssertFalse(resilientMusic.connected)
        XCTAssertTrue(resilientMusic.message?.contains("自动化") == true)

        // Explicit connect relaunches once when Spotify exits right as Connect is pressed, and surfaces -1743 immediately.
        let relaunchSpotify = FakeSpotifyExecutor()
        await relaunchSpotify.configure(coldStartNotRunning: 3, coldStartTransientErrors: 0)
        var relaunchCount = 0
        var permissionAttempts = 0
        let relaunchMusic = AppleMusicStore(executor: apple, openMusic: {}, defaults: nil,
                                            spotifyExecutor: relaunchSpotify, openPlayer: { _, _ in
            relaunchCount += 1; return true
        }, installedURL: installedURL, spotifyRequestPermission: {
            permissionAttempts += 1
            return permissionAttempts == 1 ? OSStatus(-600) : noErr
        })
        relaunchMusic.selectProvider(.spotify)
        relaunchMusic.connect()
        for _ in 0..<250 {
            if !relaunchMusic.busy { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(relaunchMusic.connected)
        XCTAssertEqual(relaunchCount, 2)
        XCTAssertEqual(permissionAttempts, 2)

        let deniedSpotify = FakeSpotifyExecutor()
        let deniedMusic = AppleMusicStore(executor: apple, openMusic: {}, defaults: nil,
                                          spotifyExecutor: deniedSpotify, openPlayer: { _, _ in true },
                                          installedURL: installedURL, spotifyRequestPermission: { OSStatus(-1743) })
        deniedMusic.selectProvider(.spotify)
        deniedMusic.connect()
        for _ in 0..<100 {
            if !deniedMusic.busy { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertFalse(deniedMusic.connected)
        XCTAssertTrue(deniedMusic.message?.contains("自动化") == true)
        XCTAssertTrue(await deniedSpotify.history().isEmpty)
    }
}

private actor FakeSpotifyExecutor: MusicExecuting {
    private var commands: [MusicCommand] = []
    private var playing = true
    private var running = true
    private var emptyTrack = false
    func queueEmptyTrack() { emptyTrack = true }
    func relaunch() { running = true }
    private var coldStartNotRunning = 0
    private var coldStartTransientErrors = 0
    private var queuedStatusErrors: [Error] = []
    private var toggleError: Error?
    func failToggle(_ error: Error) { toggleError = error }
    func history() -> [MusicCommand] { commands }
    func quit() { running = false; playing = false }
    func configure(coldStartNotRunning: Int, coldStartTransientErrors: Int) {
        self.coldStartNotRunning = coldStartNotRunning
        self.coldStartTransientErrors = coldStartTransientErrors
    }
    func queueStatusError(_ error: Error) { queuedStatusErrors.append(error) }
    func execute(_ command: MusicCommand) async throws -> Data {
        commands.append(command)
        if command == .status {
            if !queuedStatusErrors.isEmpty { throw queuedStatusErrors.removeFirst() }
            if coldStartTransientErrors > 0 {
                coldStartTransientErrors -= 1
                throw NSError(domain: "MusicAutomation", code: -600, userInfo: [NSLocalizedDescriptionKey: "Application isn't running"])
            }
            if coldStartNotRunning > 0 {
                coldStartNotRunning -= 1
                return try JSONEncoder().encode(MusicSnapshot(running: false, playing: false, title: "", artist: ""))
            }
            if emptyTrack {
                emptyTrack = false
                return try JSONEncoder().encode(MusicSnapshot(running: true))
            }
            return try JSONEncoder().encode(MusicSnapshot(running: running, playing: playing, title: "Spotify song", artist: "Spotify artist"))
        }
        if command == .playlists { return Data("[]".utf8) }
        if command == .playPause {
            playing.toggle()
            if let error = toggleError { toggleError = nil; throw error }
        }
        if command == .artwork {
            return Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGO4GlP9HwAGYgKsCcIPNAAAAABJRU5ErkJggg==")!
        }
        return Data()
    }
}
private actor FakeMusicExecutor: MusicExecuting {
    var commands: [MusicCommand] = []
    var shuffle = false
    var repeatMode = "off"
    var shouldFail = false
    var authorizationFailure = false
    func failAuthorization() { authorizationFailure = true }
    func singleRepeatCount() -> Int { commands.filter { if case .repeatMode(.one) = $0 { return true }; return false }.count }
    func failNextOption() { shouldFail = true }
    var failSingle = false
    func failOnSingleRepeat() { failSingle = true }
    func count() -> Int { commands.count }
    func played() -> Bool { commands.contains { if case .playlist("A") = $0 { return true }; return false } }
    func execute(_ command: MusicCommand) async throws -> Data {
        commands.append(command)
        if command.playbackOption {
            try await Task.sleep(nanoseconds: 30_000_000)
            if authorizationFailure { authorizationFailure = false; throw NSError(domain:"MusicTest",code:-1743,userInfo:[NSLocalizedDescriptionKey:"1743 not authorized"]) }
            if case .repeatMode(.one) = command, failSingle { failSingle = false; throw NSError(domain:"MusicTest",code:2) }
            if shouldFail { shouldFail = false; throw NSError(domain:"MusicTest",code:1) }
        }
        let text: String
        switch command {
        case .status: return try JSONEncoder().encode(MusicSnapshot(running:true, playing:true,title:"Test song",artist:"Artist",shuffle:shuffle,repeatMode:repeatMode))
        case .shuffle(let enabled): shuffle = enabled; return try JSONEncoder().encode(MusicSnapshot(shuffle:shuffle,repeatMode:repeatMode))
        case .repeatMode(let mode): repeatMode = mode.rawValue; return try JSONEncoder().encode(MusicSnapshot(shuffle:shuffle,repeatMode:repeatMode))
        case .playlists: text = #"[{"id":"B","name":"Beta"},{"id":"A","name":"Alpha"}]"#
        default: text = "{}"
        }
        return Data(text.utf8)
    }
}

@MainActor
func testCompanionLayoutPresetsMigrationAndEditing() throws {
    let standard = NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 24, layout: .standard())
    XCTAssertEqual(standard.wing, 308); XCTAssertEqual(standard.rightWing, 272)
    let standard12h = NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 24, layout: .standard(), use24Hour: false)
    XCTAssertEqual(standard12h.wing, 336); XCTAssertEqual(standard12h.rightWing, 272)
    let noMusic = CompanionLayout.standard(music: false).wingWidths()
    XCTAssertEqual(noMusic.left, 200); XCTAssertEqual(noMusic.right, 178)
    XCTAssertEqual(CompanionLayout.standard(music: false, market: false).wingWidths().left, 80)
    XCTAssertEqual(CompanionLayout.compact.wingWidths().left, 142); XCTAssertEqual(CompanionLayout.compact.wingWidths().right, 80)
    XCTAssertEqual(CompanionLayout.compact.wingWidths(use24Hour: false).left, 142); XCTAssertEqual(CompanionLayout.compact.wingWidths(use24Hour: false).right, 108)
    XCTAssertEqual(CompanionLayout.compact.wingWidths(style: .braunCharcoal).left, 152); XCTAssertEqual(CompanionLayout.compact.wingWidths(style: .braunCharcoal).right, 94)
    XCTAssertEqual(CompanionLayout.compact.wingWidths(style: .obsidianGlass).left, 122); XCTAssertEqual(CompanionLayout.compact.wingWidths(style: .obsidianGlass).right, 72)
    XCTAssertEqual(CompanionLayout.compact.wingWidths(use24Hour: false, style: .obsidianGlass).left, 122); XCTAssertEqual(CompanionLayout.compact.wingWidths(use24Hour: false, style: .obsidianGlass).right, 92)
    XCTAssertEqual(CompanionLayout.compact.wingWidths(use24Hour: false, style: .obsidianGlass, hasCameraGap: true).left, 124)
    XCTAssertEqual(CompanionLayout.compact.wingWidths(use24Hour: false, style: .obsidianGlass, hasCameraGap: true).right, 94)
    let measuredTray = [CompanionZone.trayLeft: TrayWingMeasure(content: 30, edgeInset: 0), .trayRight: TrayWingMeasure(content: 40, edgeInset: 0)]
    for style in CompanionAppearanceStyle.allCases {
        let inset = CompanionLayout.outerPadding(for: style)
        let layout = CompanionLayout(left: [.hydration], right: [.weather])
        XCTAssertEqual(layout.trayDividerRange(width: 560, measured: measuredTray, style: style), (inset + 38)...(560 - inset - 48))
        // Drag-and-drop must use the same capacity as the live bar in the selected theme and time format.
        let width = inset + CompanionLayout.innerPadding(hasCameraGap: true) + CompanionItem.time.slotWidth(use24Hour: false, style: style)
        let timeOnly = CompanionLayout(left: [.time], right: [.weather])
        let exactFit = try timeOnly.placing(.time, in: .left, maxWing: width, style: style, hasCameraGap: true, use24Hour: false)
        XCTAssertEqual(exactFit, timeOnly)
        XCTAssertThrowsError(try timeOnly.placing(.time, in: .left, maxWing: width - 1, style: style, hasCameraGap: true, use24Hour: false))
        try verifyCompanionBarAlignment(layout: layout, style: style)
        try verifyCompanionComponentWidths(style: style)
    }
    XCTAssertTrue(CompanionAppearanceStyle.allCases.contains(.obsidianGlass))
    XCTAssertEqual(NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 24, showsMusic: true, showsMarket: true, expandable: true),
                   NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 24, layout: .compact))
    func defaults(_ values: [String: Any]) -> UserDefaults {
        let suite = "companion-layout-" + UUID().uuidString
        let d = UserDefaults(suiteName: suite)!
        values.forEach { d.set($0.value, forKey: $0.key) }
        return d
    }
    XCTAssertEqual(NotchPreferences(defaults: defaults(["allowsExpansion": true])).layout, .compact)
    XCTAssertEqual(NotchPreferences(defaults: defaults(["music": false])).layout, .standard(music: false))
    XCTAssertEqual(NotchPreferences(defaults: defaults(["music": false, "market": false])).layout, .standard(music: false, market: false))
    let d = defaults([:])
    let prefs = NotchPreferences(defaults: d)
    var custom = try prefs.layout.placing(.write, in: .left, at: 0, maxWing: 440)
    custom = try custom.placing(.settings, in: .trayRight, maxWing: 440)
    prefs.setLayout(custom)
    prefs.appearanceStyle = .obsidianGlass
    XCTAssertEqual(NotchPreferences(defaults: d).appearanceStyle, .obsidianGlass)
    XCTAssertEqual(NotchPreferences(defaults: d).layout, custom)
    XCTAssertEqual(custom.left.first, .write)
    XCTAssertTrue(custom.expandable && custom.right == [.musicControls, .sound, .notionForm, .cardToaster, .clock])
    d.set(try JSONEncoder().encode(["left": ["planet", "lamp", "time"], "right": ["sound", "sound"], "trayRight": ["lamp", "settings"]]), forKey: NotchPreferences.layoutKey)
    XCTAssertEqual(NotchPreferences(defaults: d).layout, CompanionLayout(left: [.time], right: [.sound], trayRight: [.settings]))
    let old = defaults([NotchPreferences.legacyLayoutKey: try JSONEncoder().encode(["left": ["market"], "right": ["time"], "tray": ["nowPlaying", "flight", "settings"]])])
    let migrated = NotchPreferences(defaults: old)
    XCTAssertEqual(migrated.layout, CompanionLayout(left: [.market], right: [.time], trayLeft: [.nowPlaying], trayRight: [.settings]))
    let single = CompanionLayout(left: [.time], right: [])
    XCTAssertThrowsError(try single.removing(.time))
    XCTAssertEqual(try single.placing(.time, in: .trayLeft, maxWing: 440).trayLeft, [.time])
    XCTAssertThrowsError(try CompanionLayout.standard().placing(.write, in: .left, maxWing: 300))
    let moved = try CompanionLayout.standard().placing(.time, in: .left, at: 0, maxWing: 440)
    XCTAssertEqual(moved.left, [.time, .market, .nowPlaying])
    XCTAssertEqual(moved.all.count, Set(moved.all).count)
    prefs.setLayout(.standard()); prefs.showsMusic = false
    XCTAssertEqual(prefs.layout, .standard(music: false))
    prefs.showsMusic = true
    XCTAssertEqual(prefs.layout, .standard())
    prefs.allowsExpansion = true
    XCTAssertEqual(prefs.layout, .compact)
    try verifyDisconnectedSpotifyTray()
}

@MainActor
private func verifyCompanionComponentWidths(style: CompanionAppearanceStyle) throws {
    let stock = CompanionStockLabel(label: "AAPL", price: 123.3, changePercent: 3.4, style: style)
    let weather = CompanionWeatherLabel(symbol: "cloud.sun.fill", temperature: "设城市", style: style)
    let market = CompanionMarketLabel(asset: .btc, price: 123_456.78, style: style)
    let aiUsage = CompanionAIUsageLabel(provider: .codex, readout: "100%", displayPercent: 100, style: style)
    let longCountdown = CompanionCountdownLabel(title: "Next week's project deadline", value: "23h59m", style: style)
    let nowPlaying = CompanionNowPlaying(image: nil, title: "Hi", artist: "", context: .bar, scrollsOnHover: false)
        .companionMusicSlot(.bar)
    let controls = CompanionSampleItem(item: .musicControls, context: .bar, asset: .btc, provider: .appleMusic, style: style)
    let trayControls = CompanionSampleItem(item: .musicControls, context: .tray, asset: .btc, provider: .appleMusic, style: style)

    func renderedWidth<V: View>(_ view: V) throws -> CGFloat {
        let renderer = ImageRenderer(content: view.fixedSize())
        return CGFloat(try XCTUnwrap(renderer.cgImage).width)
    }

    XCTAssertTrue(try renderedWidth(stock) <= CompanionItem.stock.slotWidth(style: style))
    XCTAssertTrue(try renderedWidth(weather) <= CompanionItem.weather.slotWidth(style: style))
    XCTAssertTrue(try renderedWidth(market) <= CompanionItem.market.slotWidth(style: style))
    XCTAssertTrue(try renderedWidth(aiUsage) <= CompanionItem.aiUsage.slotWidth(style: style))
    XCTAssertTrue(try renderedWidth(longCountdown) <= CompanionItem.countdown.slotWidth(style: style))
    XCTAssertTrue(try renderedWidth(nowPlaying) < CompanionItem.nowPlaying.slotWidth(style: style))
    XCTAssertTrue(try renderedWidth(controls) <= CompanionItem.musicControls.slotWidth(style: style))
    XCTAssertTrue(try renderedWidth(trayControls) <= CompanionItem.musicControls.traySlotWidth(style: style))
}

@MainActor
private func verifyCompanionBarAlignment(layout: CompanionLayout, style: CompanionAppearanceStyle) throws {
    for cameraGap: CGFloat in [0, 180] {
        let hasCameraGap = cameraGap > 0
        for expanded in [false, true] {
            let fitted = hasCameraGap && !expanded
            let contentWidths: [CompanionZone: CGFloat] = fitted ? [.left: 32, .right: 54] : [:]
            let leftMarker = contentWidths[.left] ?? 14
            let rightMarker = contentWidths[.right] ?? 32
            let geometry = NotchGeometry.metrics(width: 1440, cameraGap: cameraGap, safeTop: hasCameraGap ? 32 : 0,
                                                menuHeight: 32, layout: layout, style: style, contentWidths: contentWidths)
                .expanded(expanded, layout: layout, style: style)
            let markers = HStack(spacing: 0) {
                CompanionWing(layout: layout, side: .left, width: geometry.wing, style: style, hasCameraGap: hasCameraGap, isExpanded: expanded) { _, _, _ in
                    Color.white.frame(width: leftMarker, height: 10)
                }
                Color.clear.frame(width: cameraGap)
                CompanionWing(layout: layout, side: .right, width: geometry.rightWing ?? geometry.wing, style: style, hasCameraGap: hasCameraGap, isExpanded: expanded) { _, _, _ in
                    Color.white.frame(width: rightMarker, height: 10)
                }
            }
            .frame(height: 20)
            .background(Color.black)
            let image = NSBitmapImageRep(cgImage: try XCTUnwrap(ImageRenderer(content: markers).cgImage))
            let ink = (0..<image.pixelsWide).filter { (image.colorAt(x: $0, y: 10)?.redComponent ?? 0) > 0.9 }
            let outer = Int(CompanionLayout.outerPadding(for: style))
            if fitted {
                let leftEdge = Int(geometry.wing)
                let rightEdge = leftEdge + Int(cameraGap)
                let inset = Int(CompanionLayout.innerPadding(hasCameraGap: true))
                XCTAssertEqual(ink.last(where: { $0 < leftEdge }), leftEdge - 1 - inset)
                XCTAssertEqual(ink.first(where: { $0 >= rightEdge }), rightEdge + inset)
                XCTAssertFalse(ink.contains(where: { (leftEdge..<rightEdge).contains($0) }))
            }
            XCTAssertEqual(ink.first, outer)
            XCTAssertEqual(ink.last, image.pixelsWide - 1 - outer)
        }
    }
}

@MainActor
private func verifyDisconnectedSpotifyTray() throws {
    let domain = "companion-spotify-tray-\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    defaults.set(MusicProvider.spotify.rawValue, forKey: "musicProvider")
    let music = AppleMusicStore(defaults: defaults, installedURL: { provider in
        provider == .spotify ? URL(fileURLWithPath: "/Applications/Spotify.app") : nil
    })
    XCTAssertFalse(music.connected)
    XCTAssertEqual(music.provider, .spotify)
    let preferences = NotchPreferences(defaults: defaults)
    preferences.appearanceStyle = .obsidianGlass
    let model = ClockModel(defaults: defaults)
    let wing = CompanionTrayWing(items: [.nowPlaying, .musicControls], zone: .trayLeft, width: 380, style: .obsidianGlass) { item, index in
        CompanionItemView(item: item, context: .tray, model: model, preferences: preferences,
                          music: music, market: nil, write: {}, settings: {}, close: {}, followsNowPlaying: index == 1)
    }
    let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(ImageRenderer(content: wing.background(Color.black)).cgImage))
    let ink = (0..<bitmap.pixelsWide).filter { x in
        (8..<24).contains { y in (bitmap.colorAt(x: x, y: y)?.redComponent ?? 0) > 0.45 }
    }
    let last = try XCTUnwrap(ink.last)
    XCTAssertTrue((95..<170).contains(last))
}

@MainActor
func testCompanionInfoControlGroupsAndLiveMetricParsers() throws {
    let infoItems = CompanionItem.items(in: .info)
    let controlItems = CompanionItem.items(in: .control)
    XCTAssertEqual(infoItems.count + controlItems.count, CompanionItem.allCases.count)
    XCTAssertTrue(infoItems.contains(.weather))
    XCTAssertTrue(infoItems.contains(.stock))
    XCTAssertTrue(infoItems.contains(.fx))
    XCTAssertTrue(infoItems.contains(.countdown))
    XCTAssertTrue(infoItems.contains(.hydration))
    XCTAssertTrue(controlItems.contains(.keepAwake))
    XCTAssertTrue(controlItems.contains(.musicControls))

    let fxJSON = Data(#"{"base":"USD","rates":{"CNY":7.2,"HKD":7.8,"EUR":0.9,"GBP":0.8,"JPY":150.0}}"#.utf8)
    let rates = try XCTUnwrap(CompanionFXStore.parseFrankfurterJSON(fxJSON))
    XCTAssertTrue(abs((rates[.usdCny] ?? 0) - 7.2) < 0.0001)
    XCTAssertTrue(abs((rates[.eurCny] ?? 0) - 8.0) < 0.0001)
    XCTAssertTrue(abs((rates[.jpy100Cny] ?? 0) - 4.8) < 0.0001)

    let yahooJSON = Data(#"{"chart":{"result":[{"meta":{"regularMarketPrice":123.28,"regularMarketChangePercent":3.405}}]}}"#.utf8)
    let quote = try XCTUnwrap(CompanionStockStore.parseYahooChartJSON(yahooJSON))
    XCTAssertTrue(abs(quote.price - 123.28) < 0.0001)
    XCTAssertTrue(abs(quote.changePercent - 3.405) < 0.0001)

    let suite = UserDefaults(suiteName: "test.dengzai.countdown.\(UUID().uuidString)")!
    let countdown = CompanionCountdownStore(defaults: suite)
    countdown.mode = .dailyTime
    countdown.label = "下班"
    countdown.dailyMinutes = 18 * 60
    var comps = DateComponents()
    comps.year = 2026; comps.month = 12; comps.day = 17; comps.hour = 15; comps.minute = 45
    let cal = Calendar(identifier: .gregorian)
    let now = try XCTUnwrap(cal.date(from: comps))
    let readout = countdown.readout(at: now, calendar: cal)
    XCTAssertEqual(readout.title, "下班")
    XCTAssertEqual(readout.value, "2h15m")
    XCTAssertFalse(readout.reached)

    countdown.direction = .countup
    countdown.label = "上班"
    countdown.dailyMinutes = 9 * 60
    let countupTime = countdown.readout(at: now, calendar: cal)
    XCTAssertEqual(countupTime.title, "上班")
    XCTAssertEqual(countupTime.value, "6h45m")
    XCTAssertTrue(countupTime.reached)

    countdown.mode = .targetDate
    countdown.targetDate = cal.date(byAdding: .day, value: -10, to: now)!
    let countupDate = countdown.readout(at: now, calendar: cal)
    XCTAssertEqual(countupDate.value, "10d")

    XCTAssertEqual(CompanionCountdownStore.parseTimeInput("18:30"), 18 * 60 + 30)
    XCTAssertEqual(CompanionCountdownStore.parseTimeInput("18：05"), 18 * 60 + 5)
    XCTAssertEqual(CompanionCountdownStore.parseTimeInput("0930"), 9 * 60 + 30)
    XCTAssertEqual(CompanionCountdownStore.parseTimeInput("9"), 9 * 60)
    XCTAssertTrue(CompanionCountdownStore.parseTimeInput("25:00") == nil)
    let parsedDate = try XCTUnwrap(CompanionCountdownStore.parseDateInput("2026/12/31", reference: now, calendar: cal))
    XCTAssertEqual(cal.component(.year, from: parsedDate), 2026)
    XCTAssertEqual(cal.component(.month, from: parsedDate), 12)
    XCTAssertEqual(cal.component(.day, from: parsedDate), 31)
    let shortDate = try XCTUnwrap(CompanionCountdownStore.parseDateInput("12-25", reference: now, calendar: cal))
    XCTAssertEqual(cal.component(.month, from: shortDate), 12)
    XCTAssertEqual(cal.component(.day, from: shortDate), 25)
    XCTAssertTrue(CompanionCountdownStore.parseDateInput("2026-02-30", reference: now, calendar: cal) == nil)
}

@MainActor func testNeteaseMusicTrackParserAndProviderLifecycle() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("netease-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let dbURL = dir.appendingPathComponent("sqlite_storage.sqlite3")
    var db: OpaquePointer?
    XCTAssertEqual(sqlite3_open(dbURL.path, &db), SQLITE_OK)
    defer { sqlite3_close(db) }
    let createSQL = "CREATE TABLE historyTracks (playtime BIGINT, id VARCHAR(40) PRIMARY KEY, jsonStr TEXT);"
    XCTAssertEqual(sqlite3_exec(db, createSQL, nil, nil, nil), SQLITE_OK)
    let olderJSON = #"{"id":"100","name":"旧歌","artists":[{"name":"歌手A"}],"album":{"picUrl":"http://p1.music.126.net/old.jpg"}}"#
    let newerJSON = #"{"id":3330638807,"name":"相语","artists":[{"name":"项亚蕻"}],"album":{"picUrl":"http://p3.music.126.net/abc==/123.jpg"}}"#
    let insertSQL = """
    INSERT INTO historyTracks (playtime, id, jsonStr) VALUES
      (1000, '100', '\(olderJSON)'),
      (2000, '3330638807', '\(newerJSON)');
    """
    XCTAssertEqual(sqlite3_exec(db, insertSQL, nil, nil, nil), SQLITE_OK)

    let track = try XCTUnwrap(NeteaseTrack.current(in: dbURL))
    XCTAssertEqual(track.id, "3330638807")
    XCTAssertEqual(track.name, "相语")
    XCTAssertEqual(track.artist, "项亚蕻")
    XCTAssertEqual(track.cover?.absoluteString, "https://p3.music.126.net/abc==/123.jpg?param=120y120")
    XCTAssertEqual(NeteaseTrack.coverURL(from: "https://evil.example.com/cover.jpg"), nil)

    let fakeNetease = FakeSpotifyExecutor()
    let domain = "dengzai.netease.test.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defaults.removePersistentDomain(forName: domain)
    defer { defaults.removePersistentDomain(forName: domain) }
    let installedURL: (MusicProvider) -> URL? = { URL(fileURLWithPath: "/Applications/\($0.rawValue).app") }
    let store = AppleMusicStore(
        defaults: defaults,
        neteaseExecutor: fakeNetease,
        openPlayer: { provider, _ in provider == .neteaseMusic },
        requestAccessibilityAccess: { true },
        installedURL: installedURL
    )
    func waitFor(_ predicate: () -> Bool) async throws {
        for _ in 0..<80 {
            if predicate() { return }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTAssertTrue(predicate())
    }
    store.selectProvider(.neteaseMusic)
    XCTAssertEqual(store.provider, .neteaseMusic)
    store.connect()
    try await waitFor { store.connected && !store.busy }
    XCTAssertEqual(store.snapshot.title, "Spotify song")
    store.perform(.next)
    try await waitFor { !store.busy }
    XCTAssertTrue(await fakeNetease.history().contains(.next))
    store.perform(.playPause)
    try await waitFor { !store.busy && !store.snapshot.playing }
}
