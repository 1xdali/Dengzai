import AppKit

final class NotchTests: XCTestCase {
    @MainActor func testPreferencesAndGeometry() {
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
        let indicator = SettingsTabIndicator(); indicator.snap(to: .clock)
        XCTAssertEqual(indicator.position, 1)
        indicator.move(to: .text, animated: true); indicator.advance(by: 1)
        XCTAssertEqual(indicator.position, 0)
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
        let menu = MusicPlaylistButton.Coordinator(music:music)
        menu.menuWillOpen(menu.menu)
        for _ in 0..<100 { if music.connected && !music.busy { break }; try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertTrue(music.connected); XCTAssertEqual(music.snapshot.title, "Test song")
        XCTAssertEqual(music.playlists.map(\.name), ["Alpha", "Beta"])
        for _ in 0..<100 {
            if menu.menu.items.contains(where: { $0.title == "Alpha" }) { break }
            try await Task.sleep(nanoseconds:5_000_000)
        }
        XCTAssertTrue(menu.menu.items.contains { $0.title == "Alpha" })
        menu.menuDidClose(menu.menu)
        menu.stop()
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
