import AppKit
import Combine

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
        for text in ["起来活动","继续工作","回到工作"] {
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
        let music = AppleMusicStore(executor: executor, openMusic: {})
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

        for command in [MusicCommand.status, .artwork, .playPause, .pause, .previous, .next] {
            let script = try XCTUnwrap(SpotifyMusicExecutor.script(for: command))
            XCTAssertTrue(script.contains("Application('com.spotify.client')"))
            XCTAssertFalse(script.contains("com.apple.Music"))
        }
        XCTAssertTrue(SpotifyMusicExecutor.script(for: .playlists) == nil)
        XCTAssertTrue(SpotifyMusicExecutor.isArtworkURL(URL(string: "https://i.scdn.co/image/cover")!))
        XCTAssertFalse(SpotifyMusicExecutor.isArtworkURL(URL(string: "https://i.scdn.co.example.com/cover")!))
    }
}

private actor FakeSpotifyExecutor: MusicExecuting {
    private var commands: [MusicCommand] = []
    private var playing = true
    private var running = true
    func history() -> [MusicCommand] { commands }
    func quit() { running = false; playing = false }
    func execute(_ command: MusicCommand) async throws -> Data {
        commands.append(command)
        if command == .status {
            return try JSONEncoder().encode(MusicSnapshot(running: running, playing: playing, title: "Spotify song", artist: "Spotify artist"))
        }
        if command == .playPause { playing.toggle() }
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

func testCompanionLayoutPresetsMigrationAndEditing() throws {
    // Symmetric insets and tight item widths keep both presets balanced and adapt cleanly to 12/24h time.
    let standard = NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 24, layout: .standard())
    XCTAssertEqual(standard.wing, 318); XCTAssertEqual(standard.rightWing, 310)
    let standard12h = NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 24, layout: .standard(), use24Hour: false)
    XCTAssertEqual(standard12h.wing, 346); XCTAssertEqual(standard12h.rightWing, 310)
    let noMusic = CompanionLayout.standard(music: false).wingWidths()
    XCTAssertEqual(noMusic.left, 212); XCTAssertEqual(noMusic.right, 218)
    XCTAssertEqual(CompanionLayout.standard(music: false, market: false).wingWidths().left, 112)
    XCTAssertEqual(CompanionLayout.compact.wingWidths().left, 128); XCTAssertEqual(CompanionLayout.compact.wingWidths().right, 128)
    XCTAssertEqual(CompanionLayout.compact.wingWidths(use24Hour: false).left, 140)
    XCTAssertEqual(NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 24, showsMusic: true, showsMarket: true, expandable: true),
                   NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 24, layout: .compact))
    // Former switches migrate to the matching preset.
    func defaults(_ values: [String: Any]) -> UserDefaults {
        let suite = "companion-layout-" + UUID().uuidString
        let d = UserDefaults(suiteName: suite)!
        values.forEach { d.set($0.value, forKey: $0.key) }
        return d
    }
    XCTAssertEqual(NotchPreferences(defaults: defaults(["allowsExpansion": true])).layout, .compact)
    XCTAssertEqual(NotchPreferences(defaults: defaults(["music": false])).layout, .standard(music: false))
    XCTAssertEqual(NotchPreferences(defaults: defaults(["music": false, "market": false])).layout, .standard(music: false, market: false))
    // Custom layouts persist; unknown future items are skipped, not fatal.
    let d = defaults([:])
    let prefs = NotchPreferences(defaults: d)
    var custom = try prefs.layout.placing(.write, in: .left, at: 0, maxWing: 440)
    custom = try custom.placing(.settings, in: .trayRight, maxWing: 440)
    prefs.setLayout(custom)
    XCTAssertEqual(NotchPreferences(defaults: d).layout, custom)
    XCTAssertEqual(custom.left.first, .write)
    XCTAssertTrue(custom.expandable && custom.right == [.musicControls, .sound, .flight, .clock])
    d.set(try JSONEncoder().encode(["left": ["planet", "lamp", "time"], "right": ["sound", "sound"], "trayRight": ["lamp", "settings"]]), forKey: NotchPreferences.layoutKey)
    XCTAssertEqual(NotchPreferences(defaults: d).layout, CompanionLayout(left: [.time], right: [.sound], trayRight: [.settings]))
    let old = defaults([NotchPreferences.legacyLayoutKey: try JSONEncoder().encode(["left": ["market"], "right": ["time"], "tray": ["nowPlaying", "flight"]])])
    let migrated = NotchPreferences(defaults: old)
    XCTAssertEqual(migrated.layout, CompanionLayout(left: [.market], right: [.time, .hissory], trayLeft: [.nowPlaying], trayRight: [.flight]))
    migrated.setLayout(try migrated.layout.removing(.hissory))
    XCTAssertEqual(NotchPreferences(defaults: old).layout.right, [.time])
    let snakeOnly = try CompanionLayout.compact.removing(.time).placing(.hissory, in: .trayRight, maxWing: 440)
    XCTAssertEqual(snakeOnly.zone(of: .hissory), .trayRight)
    XCTAssertFalse(snakeOnly.contains(.time))
    XCTAssertFalse(snakeOnly.visible(installed: []).contains(.hissory))
    // Validation: no empty bar, no overflowing wing; reordering keeps one copy.
    let single = CompanionLayout(left: [.time], right: [])
    XCTAssertThrowsError(try single.removing(.time))
    XCTAssertEqual(try single.placing(.time, in: .trayLeft, maxWing: 440).trayLeft, [.time])
    XCTAssertThrowsError(try CompanionLayout.standard().placing(.write, in: .left, maxWing: 320))
    let moved = try CompanionLayout.standard().placing(.time, in: .left, at: 0, maxWing: 440)
    XCTAssertEqual(moved.left, [.time, .market, .nowPlaying, .hissory])
    XCTAssertEqual(moved.all.count, Set(moved.all).count)
    // Legacy setters operate on the layout.
    prefs.setLayout(.standard()); prefs.showsMusic = false
    XCTAssertEqual(prefs.layout, .standard(music: false))
    prefs.showsMusic = true
    XCTAssertEqual(prefs.layout, .standard())
    prefs.allowsExpansion = true
    XCTAssertEqual(prefs.layout, .compact)
}
