import AppKit

@main struct NotchAudioProbe {
    @MainActor static func main() async throws {
        let domain = "notch-audio-" + UUID().uuidString
        let d = UserDefaults(suiteName: domain)!
        defer { d.removePersistentDomain(forName: domain) }
        let clock = ClockModel(defaults: d), executor = AudioExecutor()
        var opened = 0
        let music = AppleMusicStore(executor: executor, openMusic: { opened += 1 })
        music.bindClock(clock)
        clock.muted = false
        music.connect()
        func settle() async throws {
            for _ in 0..<200 { if !music.busy { return }; try await Task.sleep(nanoseconds: 5_000_000) }
            fatalError("Music command did not settle")
        }
        try await settle()
        precondition(music.snapshot.playing && clock.muted, "Existing music silences clock")
        music.openApplication()
        precondition(opened == 2, "Artwork/title jump activates Music through the same opener")
        let previous = music.snapshot
        music.receivePlaybackInfo(["Player State": "Paused"])
        precondition(!music.snapshot.playing && music.snapshot.title == previous.title && music.snapshot.artist == previous.artist, "Partial pause notifications must not clear title/artist")
        music.receivePlaybackInfo(["Player State": "Playing"])

        music.toggleClockSound(clock); try await settle()
        precondition(!music.snapshot.playing && !clock.muted, "Clock activation pauses music first")
        music.toggleClockSound(clock)
        precondition(clock.muted, "Standalone clock can mute")
        music.toggleClockSound(clock); try await settle()
        precondition(!clock.muted, "Standalone clock can unmute")
        music.perform(.playPause); try await settle()
        precondition(music.snapshot.playing && clock.muted, "Music activation silences clock")
        music.perform(.playPause); try await settle()
        precondition(!music.snapshot.playing && clock.muted, "Pausing music does not unexpectedly start clock")
        clock.muted = false; music.perform(.playlist("test")); try await settle()
        precondition(music.snapshot.playing && clock.muted, "Choosing playlist also excludes clock audio")
        music.perform(.playlist("pending"))
        await music.pauseForTermination()
        let playingAfterQuit = await executor.isPlaying()
        let pauseWasLast = await executor.lastCommandWasPause()
        precondition(!playingAfterQuit && pauseWasLast, "Quit must pause after pending playback completes")
        music.perform(.playPause)
        let restarted = await executor.isPlaying()
        precondition(!restarted, "Playback commands cannot restart music during quit")
        precondition(PhosphorShape(name: "skip-forward").path(in: CGRect(x: 0,y: 0,width: 17,height: 17)).isEmpty == false)
        print("PASS: music/clock audio exclusion in both directions, independent clock toggle, playlist playback and Phosphor asset")
    }
}
private actor AudioExecutor: MusicExecuting {
    private var playing = true
    private var commands: [MusicCommand] = []
    func isPlaying() -> Bool { playing }
    func lastCommandWasPause() -> Bool { if case .pause? = commands.last { return true }; return false }
    func execute(_ command: MusicCommand) async throws -> Data {
        commands.append(command)
        switch command {
        case .status: return try JSONEncoder().encode(MusicSnapshot(running: true, playing: playing, title: "Song", artist: "Artist"))
        case .playlists: return Data("[]".utf8)
        case .pause: playing = false
        case .playPause: playing.toggle()
        case .playlist: playing = true
        default: break
        }
        return Data("{}".utf8)
    }
}
