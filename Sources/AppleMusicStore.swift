import AppKit
import Combine
import ImageIO
import Carbon

struct MusicPlaylist: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    var kind: String? = nil
    var selectable: Bool {
        guard let kind else { return true }
        return ["none", "genius"].contains(kind.lowercased())
    }
    static func decodeSelectable(_ data: Data) throws -> [Self] {
        try JSONDecoder().decode([Self].self, from: data).filter(\.selectable).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
struct MusicSnapshot: Codable, Equatable {
    var running = false
    var playing = false
    var title = ""
    var artist = ""
    var shuffle: Bool? = nil
    var repeatMode: String? = nil
}

struct MusicOptionsState: Decodable { let shuffle: Bool; let repeatMode: String }

enum MusicRepeatMode: String, Sendable { case off, all, one }

enum MusicCommand: Sendable {
    case artwork, status, playlists, options, playPause, pause, previous, next, playlist(String)
    case shuffle(Bool), repeatMode(MusicRepeatMode)
    var playbackOption: Bool {
        switch self { case .shuffle, .repeatMode: return true; default: return false }
    }
    func applyOption(to snapshot: inout MusicSnapshot) {
        switch self {
        case .shuffle(let value): snapshot.shuffle = value
        case .repeatMode(let value): snapshot.repeatMode = value.rawValue
        default: break
        }
    }
    private static let optionStatusScript = "JSON.stringify({shuffle:m.shuffleEnabled(),repeatMode:String(m.songRepeat())})"
    var script: String {
        let prefix = "var m=Application('com.apple.Music');\n"
        switch self {
        case .artwork:
            return """
            with timeout of 10 seconds
                tell application id "com.apple.Music"
                    if not running then return ""
                    try
                        set coverData to raw data of artwork 1 of current track
                    on error
                        return ""
                    end try
                end tell
                set targetFile to POSIX file "__DENGZAI_ARTWORK__"
                set targetHandle to open for access targetFile with write permission
                try
                    set eof targetHandle to 0
                    write coverData to targetHandle
                    close access targetHandle
                on error errorMessage number errorNumber
                    close access targetHandle
                    error errorMessage number errorNumber
                end try
            end timeout
            """
        case .options: return prefix + Self.optionStatusScript
        case .status:
            return prefix + "if(!m.running()){JSON.stringify({running:false,playing:false,title:'',artist:''})}else{var r={running:true,playing:m.playerState()==='playing',title:'',artist:'',shuffle:m.shuffleEnabled(),repeatMode:String(m.songRepeat())};try{r.title=m.currentTrack.name();r.artist=m.currentTrack.artist()}catch(e){};JSON.stringify(r)}"
        case .playlists:
            return prefix + "JSON.stringify(m.userPlaylists().map(function(p){return {id:p.persistentID(),name:p.name(),kind:String(p.specialKind())}}))"
        case .shuffle(let enabled): return prefix + "m.shuffleEnabled=\(enabled ? "true" : "false");" + Self.optionStatusScript
        case .repeatMode(let mode): return prefix + "m.songRepeat='\(mode.rawValue)';" + Self.optionStatusScript
        case .pause: return prefix + "if(m.running())m.pause();'{}'"
        case .playPause: return prefix + "m.playpause();'{}'"
        case .previous: return prefix + "m.previousTrack();'{}'"
        case .next: return prefix + "m.nextTrack();'{}'"
        case .playlist(let id):
            // JSON string encoding prevents playlist names/IDs becoming executable code.
            let literal = String(data: try! JSONEncoder().encode(id), encoding: .utf8)!
            return prefix + "var p=m.userPlaylists.whose({persistentID:\(literal)})();if(!p.length)throw Error('播放列表已不存在');m.play(p[0]);'{}'"
        }
    }
}

protocol MusicExecuting: Sendable { func execute(_ command: MusicCommand) async throws -> Data }
struct SystemMusicExecutor: MusicExecuting {
    private static let optionsQueue = DispatchQueue(label: "dengzai.music.options", qos: .userInitiated)
    private static func nativeOptions(_ command: MusicCommand) throws -> Data {
        var mutation = ""
        switch command {
        case .shuffle(let enabled): mutation = "set shuffle enabled to \(enabled ? "true" : "false")"
        case .repeatMode(let mode): mutation = "set song repeat to \(mode.rawValue)"
        default: break
        }
        let source = """
        with timeout of 3 seconds
            tell application id "com.apple.Music"
                if not running then error "Music is not running"
                \(mutation)
                set shuffled to shuffle enabled
                set repeated to song repeat
                if repeated is all then
                    set repeatName to "all"
                else if repeated is one then
                    set repeatName to "one"
                else
                    set repeatName to "off"
                end if
                return {shuffled, repeatName}
            end tell
        end timeout
        """
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { throw NSError(domain:"AppleMusic",code:1) }
        let result = script.executeAndReturnError(&error)
        if let error { throw NSError(domain:"AppleMusic",code:(error[NSAppleScript.errorNumber] as? Int) ?? 1,userInfo:[NSLocalizedDescriptionKey:(error[NSAppleScript.errorMessage] as? String) ?? "音乐控制失败"]) }
        guard result.numberOfItems == 2, let shuffle = result.atIndex(1), let mode = result.atIndex(2)?.stringValue else { throw NSError(domain:"AppleMusic",code:2) }
        return try JSONSerialization.data(withJSONObject:["shuffle":shuffle.booleanValue,"repeatMode":mode])
    }

    @MainActor static func canPauseWithoutPrompt() -> Bool {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty else { return false }
        let target = NSAppleEventDescriptor(bundleIdentifier: "com.apple.Music")
        return AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false) == noErr
    }
    func execute(_ command: MusicCommand) async throws -> Data {
        if command.playbackOption || { if case .options = command { return true }; return false }() {
            return try await withCheckedThrowingContinuation { continuation in
                Self.optionsQueue.async {
                    do { continuation.resume(returning: try Self.nativeOptions(command)) }
                    catch { continuation.resume(throwing: error) }
                }
            }
        }
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process(), output = Pipe(), errors = Pipe()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                let artworkURL = FileManager.default.temporaryDirectory.appendingPathComponent("dengzai-artwork-" + UUID().uuidString)
                let isArtwork: Bool = { if case .artwork = command { return true }; return false }()
                defer { if isArtwork { try? FileManager.default.removeItem(at: artworkURL) } }
                if isArtwork { FileManager.default.createFile(atPath: artworkURL.path, contents: nil, attributes: [.posixPermissions: 0o600]) }
                let escapedPath = artworkURL.path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
                process.arguments = ["-l", isArtwork ? "AppleScript" : "JavaScript", "-e", command.script.replacingOccurrences(of: "__DENGZAI_ARTWORK__", with: escapedPath)]
                process.standardOutput = output; process.standardError = errors
                do {
                    try process.run()
                    let deadline = DispatchWorkItem { if process.isRunning { process.terminate() } }
                    DispatchQueue.global().asyncAfter(deadline: .now() + 15, execute: deadline)
                    let data = output.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit(); deadline.cancel()
                    let detail = errors.fileHandleForReading.readDataToEndOfFile()
                    guard process.terminationStatus == 0 else {
                        throw NSError(domain: "AppleMusic", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: String(data: detail, encoding: .utf8) ?? "音乐控制失败"])
                    }
                    if isArtwork {
                        let size = (try? FileManager.default.attributesOfItem(atPath: artworkURL.path)[.size] as? NSNumber)?.intValue ?? 0
                        continuation.resume(returning: size <= 16 * 1024 * 1024 ? (try Data(contentsOf: artworkURL)) : Data())
                    } else { continuation.resume(returning: data) }
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
}

@MainActor final class AppleMusicStore: ObservableObject {
    static let shared = AppleMusicStore()
    @Published private(set) var snapshot = MusicSnapshot()
    @Published private(set) var artwork: NSImage?
    @Published private(set) var playlists: [MusicPlaylist] = []
    @Published private(set) var busy = false
    @Published private(set) var connected = false
    @Published private(set) var message: String?
    private let executor: any MusicExecuting
    private weak var clock: ClockModel?
    func bindClock(_ clock: ClockModel) { self.clock = clock }
    private let openMusic: () -> Void
    private var polling: Task<Void, Never>?
    private var commandTask: Task<Void, Never>?
    private var pendingOptions: [MusicCommand] = []
    private var activeOption: MusicCommand?
    private var confirmedShuffle: Bool?
    private var confirmedRepeat: String?
    private var shuttingDown = false
    private var visible = false
    private var artworkTask: Task<Void, Never>?
    private var artworkKey: String?
    private var artworkGeneration = UUID()
    private var statusGeneration = UUID()
    private var playbackObserver: NSObjectProtocol?
    private var optionsQuery: Task<Void, Never>?
    init(executor: any MusicExecuting = SystemMusicExecutor(), openMusic: @escaping () -> Void = { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Music.app")) }) { self.executor = executor; self.openMusic = openMusic }
    deinit { optionsQuery?.cancel(); polling?.cancel(); artworkTask?.cancel(); if let playbackObserver { DistributedNotificationCenter.default().removeObserver(playbackObserver) } }
    func setVisible(_ value: Bool) {
        guard visible != value else { return }; visible = value
        if value || connected { observePlayback() }
        else if let observer = playbackObserver { DistributedNotificationCenter.default().removeObserver(observer); playbackObserver = nil }
        if value { refreshArtwork() } else { artworkTask?.cancel(); artworkTask = nil; artworkKey = nil; artworkGeneration = UUID() }
        schedulePolling()
    }
    private func observePlayback() {
        guard playbackObserver == nil else { return }
        playbackObserver = DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.Music.playerInfo"), object: nil, queue: .main) { [weak self] notification in
            MainActor.assumeIsolated {
                guard let self, self.connected, let info = notification.userInfo else { return }
                self.receivePlaybackInfo(info)
            }
        }
    }
    func receivePlaybackInfo(_ info: [AnyHashable: Any]) {
        guard connected else { return }
        statusGeneration = UUID()
        let next = MusicSnapshot(running: true,
            playing: (info["Player State"] as? String).map { $0 == "Playing" } ?? snapshot.playing,
            title: info["Name"] as? String ?? snapshot.title,
            artist: info["Artist"] as? String ?? snapshot.artist,
            shuffle: snapshot.shuffle, repeatMode: snapshot.repeatMode)
        if snapshot != next { snapshot = next }
        enforceAudioPriority()
        refreshArtwork()
    }
    func openApplication() { openMusic() }
    func connect() {
        guard !busy, !shuttingDown else { return }
        statusGeneration = UUID()
        busy = true
        commandTask = Task {
            defer { finishCommand() }
            do {
                // Explicit user action is the only path that may open Music/request Automation.
                openMusic()
                let data = try await executor.execute(.playlists)
                playlists = try MusicPlaylist.decodeSelectable(data)
                connected = true; message = nil; observePlayback()
                await refresh(); schedulePolling()
            } catch { fail(error) }
        }
    }
    func refreshPlaylists() {
        guard connected, !busy else { if !connected { connect() }; return }
        perform(.playlists)
    }
    func perform(_ command: MusicCommand) {
        guard connected, !shuttingDown else { return }
        if busy {
            guard command.playbackOption else { return }
            pendingOptions.removeAll {
                switch ($0, command) { case (.shuffle, .shuffle), (.repeatMode, .repeatMode): return true; default: return false }
            }
            pendingOptions.append(command)
            statusGeneration = UUID()
            command.applyOption(to: &snapshot)
            return
        }
        if command.playbackOption { activeOption = command; command.applyOption(to: &snapshot) }
        switch command {
        case .playlist: clock?.muted = true
        case .playPause: if !snapshot.playing { clock?.muted = true }
        case .next, .previous: if snapshot.playing { clock?.muted = true }
        default: break
        }
        statusGeneration = UUID()
        busy = true
        commandTask = Task {
            defer {
                activeOption = nil
                finishCommand()
            }
            do {
                let data = try await executor.execute(command)
                if case .playlists = command { playlists = try MusicPlaylist.decodeSelectable(data) }
                if command.playbackOption {
                    let options = try JSONDecoder().decode(MusicOptionsState.self, from: data)
                    statusGeneration = UUID()
                    confirmedShuffle = options.shuffle; confirmedRepeat = options.repeatMode
                    var updated = snapshot
                    updated.shuffle = options.shuffle; updated.repeatMode = options.repeatMode
                    pendingOptions.forEach { $0.applyOption(to: &updated) }
                    if snapshot != updated { snapshot = updated }
                    message = nil
                } else { message = nil; await refresh() }
            } catch {
                if command.playbackOption {
                    statusGeneration = UUID()
                    var updated = snapshot
                    updated.shuffle = confirmedShuffle; updated.repeatMode = confirmedRepeat
                    pendingOptions.forEach { $0.applyOption(to: &updated) }
                    if snapshot != updated { snapshot = updated }
                }
                let detail = error.localizedDescription
                if command.playbackOption && !detail.contains("1743") && !detail.localizedCaseInsensitiveContains("not authorized") {
                    message = "播放模式未更改，请重试。"
                } else { fail(error) }
            }
        }
    }
    /// Refresh just playback options when opening/tracking the menu, independent of the 10s metadata poll.
    func refreshPlaybackOptions() {
        guard connected, !busy, !shuttingDown, optionsQuery == nil else { return }
        let generation = statusGeneration
        optionsQuery = Task {
            defer { optionsQuery = nil }
            do {
                let options = try JSONDecoder().decode(MusicOptionsState.self, from: await executor.execute(.options))
                guard generation == statusGeneration, !busy, !shuttingDown else { return }
                confirmedShuffle = options.shuffle; confirmedRepeat = options.repeatMode
                var updated = snapshot
                updated.shuffle = options.shuffle; updated.repeatMode = options.repeatMode
                if snapshot != updated { snapshot = updated }
            } catch { /* A menu refresh must not discard a usable connection or cached state. */ }
        }
    }
    private func finishCommand() {
        busy = false
        if !pendingOptions.isEmpty, !shuttingDown { perform(pendingOptions.removeFirst()) }
    }
    private func refresh() async {
        let generation = statusGeneration
        do {
            let next = try JSONDecoder().decode(MusicSnapshot.self, from: await executor.execute(.status))
            guard generation == statusGeneration, !shuttingDown else { return }
            confirmedShuffle = next.shuffle; confirmedRepeat = next.repeatMode
            var resolved = next
            activeOption?.applyOption(to: &resolved)
            pendingOptions.forEach { $0.applyOption(to: &resolved) }
            if snapshot != resolved { snapshot = resolved }
            enforceAudioPriority()
            refreshArtwork()
        } catch { if generation == statusGeneration && !shuttingDown { fail(error) } }
    }
    private func enforceAudioPriority() { if snapshot.playing { clock?.muted = true } }
    func toggleClockSound(_ clock: ClockModel) {
        guard !busy, !shuttingDown else { return }
        guard connected && (clock.muted || snapshot.playing) else { clock.muted.toggle(); return }
        statusGeneration = UUID()
        busy = true
        commandTask = Task {
            defer { finishCommand() }
            do {
                _ = try await executor.execute(.pause)
                await refresh()
                if connected && !snapshot.playing { clock.muted = false }
            } catch { fail(error) }
        }
    }
    /// Ordered after any pending play/playlist action so pause is the final command.
    func pauseForTermination() async {
        guard !shuttingDown else { return }
        shuttingDown = true
        statusGeneration = UUID(); pendingOptions.removeAll()
        polling?.cancel(); artworkTask?.cancel(); optionsQuery?.cancel()
        await commandTask?.value
        guard connected || SystemMusicExecutor.canPauseWithoutPrompt() else { return }
        _ = try? await executor.execute(.pause)
    }
    private func refreshArtwork() {
        guard visible, !shuttingDown else { return }
        let key = snapshot.title + "\u{0}" + snapshot.artist
        guard connected, !snapshot.title.isEmpty else { artwork = nil; artworkKey = nil; artworkGeneration = UUID(); return }
        guard artworkKey != key else { return }
        artworkTask?.cancel(); artworkKey = key; artwork = nil
        let generation = UUID(); artworkGeneration = generation
        artworkTask = Task { [weak self, executor] in
            do {
                let data = try await executor.execute(.artwork)
                guard let self, !Task.isCancelled, self.artworkGeneration == generation else { return }
                self.artwork = MusicArtwork.decode(data)
            } catch {
                // Missing artwork never disconnects playback controls.
                guard let self, self.artworkGeneration == generation else { return }
                self.artwork = nil
            }
        }
    }
    private func fail(_ error: Error) {
        let text = error.localizedDescription
        message = text.contains("1743") || text.localizedCaseInsensitiveContains("not authorized") ? "请在系统设置 → 隐私与安全性 → 自动化中允许灯仔控制音乐。" : "无法读取音乐，请确认 Music 已打开，再重试连接。"
        pendingOptions.removeAll()
        connected = false; polling?.cancel(); polling = nil
    }
    private func schedulePolling() {
        polling?.cancel(); polling = nil
        guard visible, connected, !shuttingDown else { return }
        polling = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 10_000_000_000) } catch { return }
                guard let self, !Task.isCancelled else { return }
                if !self.busy { await self.refresh() }
            }
        }
    }
}

enum MusicArtwork {
    static func decode(_ data: Data) -> NSImage? {
        guard !data.isEmpty, data.count <= 16 * 1024 * 1024,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 64,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary) else { return nil }
        return NSImage(cgImage: thumbnail, size: NSSize(width: thumbnail.width, height: thumbnail.height))
    }
}
