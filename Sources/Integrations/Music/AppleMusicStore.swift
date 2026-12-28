import AppKit
import Combine
import ImageIO
import Carbon
struct MusicPlaylist: Identifiable, Codable, Equatable { let id: String
    let name: String; var kind: String? = nil
    var selectable: Bool { guard let kind else { return true }
        return ["none", "genius"].contains(kind.lowercased()) }
    static func decodeSelectable(_ data: Data) throws -> [Self] { try JSONDecoder().decode([Self].self, from: data).filter(\.selectable).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } } }
struct MusicSnapshot: Codable, Equatable { var running = false
    var playing = false; var title = ""; var artist = ""; var shuffle: Bool? = nil; var repeatMode: String? = nil
    var trackID: String? = nil }
struct MusicOptionsState: Decodable { let shuffle: Bool; let repeatMode: String }
enum MusicRepeatMode: String, Sendable { case off, all, one }
enum MusicCommand: Sendable, Equatable {
    case artwork, status, playlists, options, playPause, pause, previous, next, playlist(String)
    case shuffle(Bool), repeatMode(MusicRepeatMode)
    var requiresAppleMusic: Bool { switch self { case .options, .playlists, .playlist, .shuffle, .repeatMode: return true; default: return false } }
    var playbackOption: Bool { switch self { case .shuffle, .repeatMode: return true; default: return false } }
    func applyOption(to snapshot: inout MusicSnapshot) { switch self {
        case .shuffle(let value): snapshot.shuffle = value
        case .repeatMode(let value): snapshot.repeatMode = value.rawValue
        default: break } }
    private static let optionStatusScript = "JSON.stringify({shuffle:m.shuffleEnabled(),repeatMode:String(m.songRepeat())})"
    var script: String { let prefix = "var m=Application('com.apple.Music');\n"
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
        case .playlists: return prefix + "JSON.stringify(m.userPlaylists().map(function(p){return {id:p.persistentID(),name:p.name(),kind:String(p.specialKind())}}))"
        case .shuffle(let enabled): return prefix + "m.shuffleEnabled=\(enabled ? "true" : "false");" + Self.optionStatusScript
        case .repeatMode(let mode): return prefix + "m.songRepeat='\(mode.rawValue)';" + Self.optionStatusScript
        case .pause: return prefix + "if(m.running())m.pause();'{}'"
        case .playPause: return prefix + "m.playpause();'{}'"
        case .previous: return prefix + "m.previousTrack();'{}'"
        case .next: return prefix + "m.nextTrack();'{}'"
        case .playlist(let id): let literal = String(data: try! JSONEncoder().encode(id), encoding: .utf8)!
            return prefix + "var p=m.userPlaylists.whose({persistentID:\(literal)})();if(!p.length)throw Error('播放列表已不存在');m.play(p[0]);'{}'" } } }
protocol MusicExecuting: Sendable { func execute(_ command: MusicCommand) async throws -> Data
    func artwork(for snapshot: MusicSnapshot) async throws -> Data }
extension MusicExecuting { func artwork(for snapshot: MusicSnapshot) async throws -> Data { try await execute(.artwork) } }
struct SystemMusicExecutor: MusicExecuting { private static let optionsQueue = DispatchQueue(label: "dengzai.music.options", qos: .userInitiated)
    private static func nativeOptions(_ command: MusicCommand) throws -> Data { var mutation = ""
        switch command {
        case .shuffle(let enabled): mutation = "set shuffle enabled to \(enabled ? "true" : "false")"
        case .repeatMode(let mode): mutation = "set song repeat to \(mode.rawValue)"
        default: break }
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
        var error: NSDictionary?; guard let script = NSAppleScript(source: source) else { throw NSError(domain:"AppleMusic",code:1) }; let result = script.executeAndReturnError(&error)
        if let error { throw NSError(domain:"AppleMusic",code:(error[NSAppleScript.errorNumber] as? Int) ?? 1,userInfo:[NSLocalizedDescriptionKey:(error[NSAppleScript.errorMessage] as? String) ?? L("音乐控制失败")]) }
        guard result.numberOfItems == 2, let shuffle = result.atIndex(1), let mode = result.atIndex(2)?.stringValue else { throw NSError(domain:"AppleMusic",code:2) }
        return try JSONSerialization.data(withJSONObject:["shuffle":shuffle.booleanValue,"repeatMode":mode]) }
    @MainActor static func canAutomateWithoutPrompt(_ provider: MusicProvider) -> Bool { guard !NSRunningApplication.runningApplications(withBundleIdentifier: provider.bundleID).isEmpty else { return false }
        let target = NSAppleEventDescriptor(bundleIdentifier: provider.bundleID)
        return AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false) == noErr }
    func execute(_ command: MusicCommand) async throws -> Data { if command.playbackOption || { if case .options = command { return true }; return false }() { return try await withCheckedThrowingContinuation { continuation in
                Self.optionsQueue.async { do { continuation.resume(returning: try Self.nativeOptions(command)) } catch { continuation.resume(throwing: error) } } } }
        let isArtwork: Bool = { if case .artwork = command { return true }; return false }()
        return try await Self.runScript(command.script, language: isArtwork ? "AppleScript" : "JavaScript", writesArtwork: isArtwork) }
    static func runScript(_ source: String, language: String, writesArtwork: Bool = false) async throws -> Data { return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async { let process = Process(), output = Pipe(), errors = Pipe()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript"); let artworkURL = FileManager.default.temporaryDirectory.appendingPathComponent("dengzai-artwork-" + UUID().uuidString)
                defer { if writesArtwork { try? FileManager.default.removeItem(at: artworkURL) } }
                if writesArtwork { FileManager.default.createFile(atPath: artworkURL.path, contents: nil, attributes: [.posixPermissions: 0o600]) }
                let escapedPath = artworkURL.path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
                process.arguments = ["-l", language, "-e", source.replacingOccurrences(of: "__DENGZAI_ARTWORK__", with: escapedPath)]; process.standardOutput = output; process.standardError = errors
                do { try process.run()
                    let deadline = DispatchWorkItem { if process.isRunning { process.terminate() } }
                    DispatchQueue.global().asyncAfter(deadline: .now() + 15, execute: deadline)
                    var data = Data(), detail = Data()
                    let group = DispatchGroup()
                    group.enter(); DispatchQueue.global(qos: .utility).async { data = output.fileHandleForReading.readDataToEndOfFile(); group.leave() }
                    group.enter(); DispatchQueue.global(qos: .utility).async { detail = errors.fileHandleForReading.readDataToEndOfFile(); group.leave() }
                    process.waitUntilExit(); deadline.cancel(); group.wait()
                    guard process.terminationStatus == 0 else { throw NSError(domain: "MusicAutomation", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: String(data: detail, encoding: .utf8) ?? L("音乐控制失败")]) }
                    if writesArtwork { let size = (try? FileManager.default.attributesOfItem(atPath: artworkURL.path)[.size] as? NSNumber)?.intValue ?? 0
                        continuation.resume(returning: size <= 16 * 1024 * 1024 ? (try Data(contentsOf: artworkURL)) : Data())
                    } else { continuation.resume(returning: data) }
                } catch { continuation.resume(throwing: error) } } } } }
@MainActor final class AppleMusicStore: ObservableObject { static let shared = AppleMusicStore(defaults: .standard, spotifyCanAttach: SpotifyMusicExecutor.canAttach, spotifyRequestPermission: SpotifyMusicExecutor.requestPermission)
    @Published private(set) var provider: MusicProvider
    @Published private(set) var installedApplications: [MusicProvider: URL]
    @Published private(set) var snapshot = MusicSnapshot()
    @Published private(set) var artwork: NSImage?
    @Published private(set) var playlists: [MusicPlaylist] = []
    @Published private(set) var busy = false
    @Published private(set) var connected = false
    @Published private(set) var message: String?
    @Published private var myGoTrackBeforeSkip: ArtworkKey?
    var waitingForMyGoTrack: Bool { myGoTrackBeforeSkip != nil }
    private let defaults: UserDefaults?
    private let installedURL: @MainActor (MusicProvider) -> URL?
    private let appleMusicExecutor: any MusicExecuting
    private let spotifyExecutor: any MusicExecuting
    private let neteaseExecutor: any MusicExecuting
    private let podcastsExecutor: any MusicExecuting
    private let mygoExecutor: any MusicExecuting
    private var executor: any MusicExecuting { switch provider {
        case .appleMusic: return appleMusicExecutor
        case .spotify: return spotifyExecutor
        case .neteaseMusic: return neteaseExecutor
        case .podcasts: return podcastsExecutor
        case .mygoMusic: return mygoExecutor } }
    private weak var clock: ClockModel?
    func bindClock(_ clock: ClockModel) { self.clock = clock }
    private let openMusic: () -> Void
    private let openPlayer: (MusicProvider, Bool) async -> Bool
    private let requestAccessibilityAccess: @MainActor () -> Bool
    private let spotifyCanAttach: (() async -> Bool)?
    private let spotifyRequestPermission: (() async -> OSStatus)?
    private var spotifyLifecycle: AnyCancellable?
    private var spotifyAttachment: Task<Void, Never>?
    private var spotifyAttachedAutomatically = false
    private var spotifySyncPending = false
    private var polling: Task<Void, Never>?
    private var myGoSessionWatcher: MyGoSessionWatcher?
    private var myGoRefreshPending = false
    private var myGoRefreshInFlight = false
    private var commandTask: Task<Void, Never>?
    private var pendingOptions: [MusicCommand] = []
    private var activeOption: MusicCommand?
    private var confirmedShuffle: Bool?
    private var confirmedRepeat: String?
    private var shuttingDown = false
    private var visible = false
    private var artworkTask: Task<Void, Never>?
    private var artworkKey: ArtworkKey?
    private var artworkGeneration = UUID()
    private var artworkRetryAfter: TimeInterval?
    private var statusGeneration = UUID()
    private var playbackObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var consecutivePollFailures = 0
    init(executor: any MusicExecuting = SystemMusicExecutor(), openMusic: @escaping () -> Void = { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Music.app")) },
         defaults: UserDefaults? = nil, spotifyExecutor: any MusicExecuting = SpotifyMusicExecutor(),
         neteaseExecutor: any MusicExecuting = AccessibilityMusicExecutor(provider: .neteaseMusic),
         podcastsExecutor: any MusicExecuting = AccessibilityMusicExecutor(provider: .podcasts),
         mygoExecutor: any MusicExecuting = AccessibilityMusicExecutor(provider: .mygoMusic),
         openPlayer: @escaping (MusicProvider, Bool) async -> Bool = { await $0.open(activate: $1) }, requestAccessibilityAccess: @escaping @MainActor () -> Bool = { AccessibilityMusicExecutor.requestAccess() },
         installedURL: @escaping @MainActor (MusicProvider) -> URL? = { $0.installedURL() },
         spotifyCanAttach: (() async -> Bool)? = nil,
         spotifyRequestPermission: (() async -> OSStatus)? = nil) { appleMusicExecutor = executor
        self.podcastsExecutor = podcastsExecutor
        self.spotifyCanAttach = spotifyCanAttach
        self.spotifyRequestPermission = spotifyRequestPermission
        self.spotifyExecutor = spotifyExecutor; self.neteaseExecutor = neteaseExecutor; self.openMusic = openMusic; self.mygoExecutor = mygoExecutor; self.openPlayer = openPlayer; self.requestAccessibilityAccess = requestAccessibilityAccess; self.defaults = defaults
        self.installedURL = installedURL; let applications = Self.installedApplications(using: installedURL); installedApplications = applications
        let preferred = defaults?.string(forKey: "musicProvider").flatMap(MusicProvider.init(rawValue:)) ?? .appleMusic
        provider = applications[preferred] == nil ? Self.fallbackProvider(in: applications) : preferred
        if spotifyCanAttach != nil {
            let center = NSWorkspace.shared.notificationCenter
            spotifyLifecycle = center.publisher(for: NSWorkspace.didLaunchApplicationNotification)
                .merge(with: center.publisher(for: NSWorkspace.didTerminateApplicationNotification))
                .receive(on: DispatchQueue.main)
                .sink { [weak self] notification in
                    guard let self, self.provider == .spotify, !self.shuttingDown,
                          let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                          app.bundleIdentifier == MusicProvider.spotify.bundleID else { return }
                    if notification.name == NSWorkspace.didTerminateApplicationNotification {
                        self.resetConnection()
                    } else {
                        self.syncSpotify()
                    }
                }
        }
    }
    deinit { spotifyAttachment?.cancel(); polling?.cancel(); artworkTask?.cancel(); if let playbackObserver { DistributedNotificationCenter.default().removeObserver(playbackObserver) }; if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) } }
    private static func installedApplications(using lookup: @MainActor (MusicProvider) -> URL?) -> [MusicProvider: URL] { MusicProvider.allCases.reduce(into: [:]) { $0[$1] = lookup($1) } }
    private static func fallbackProvider(in applications: [MusicProvider: URL]) -> MusicProvider { MusicProvider.allCases.first { applications[$0] != nil } ?? .appleMusic }
    func refreshInstalledApplications() { let applications = Self.installedApplications(using: installedURL)
        if applications != installedApplications { installedApplications = applications }
        reconcileProvider() }
    private func reconcileProvider() { guard installedApplications[provider] == nil, !busy, !shuttingDown else { return }
        let fallback = Self.fallbackProvider(in: installedApplications); guard fallback != provider || connected else { return }; resetConnection()
        if provider != fallback { provider = fallback }
        if message != nil { message = nil } }
    func setVisible(_ value: Bool) { guard visible != value else { return }; visible = value
        if value { refreshArtwork() } else if artwork == nil { clearArtwork() }
        schedulePolling()
        syncSpotify()
    }
    func selectProvider(_ next: MusicProvider) { guard installedApplications[next] != nil, !busy, !shuttingDown else { return }
        defaults?.set(next.rawValue, forKey: "musicProvider")
        guard next != provider else { return }; resetConnection(); message = nil
        provider = next
        syncSpotify()
    }

    // Passive attachment must never open a player or request Automation permission.
    private func syncSpotify() {
        spotifyAttachment?.cancel()
        spotifySyncPending = false
        guard let spotifyCanAttach, provider == .spotify, visible, !shuttingDown else { return }
        guard !busy else {
            spotifySyncPending = true
            return
        }
        // Keep listening while the player starts, even if the first permission check was too early.
        observePlayback()
        let generation = statusGeneration
        spotifyAttachment = Task { [weak self] in
            guard !Task.isCancelled, self?.statusGeneration == generation else { return }
            if self?.connected == true {
                await self?.refresh(fromPolling: true)
                return
            }
            guard await spotifyCanAttach(), !Task.isCancelled, let self,
                  generation == self.statusGeneration else { return }
            do {
                let next = try await self.readConnectionStatus()
                guard !Task.isCancelled, generation == self.statusGeneration, next.running else { return }
                self.spotifyAttachedAutomatically = true
                self.acceptConnection(next)
                self.schedulePolling()
            } catch {
                // Leave the explicit Connect action available if Spotify is not ready.
            }
        }
    }

    private func acceptConnection(_ initial: MusicSnapshot) {
        connected = true
        message = nil
        observePlayback()
        applyStatus(initial)
    }

    private func observePlayback() {
        if playbackObserver == nil, let notificationName = provider.playbackNotification {
            playbackObserver = DistributedNotificationCenter.default().addObserver(forName: notificationName, object: nil, queue: .main) { [weak self] notification in
                MainActor.assumeIsolated {
                    guard let self, !self.shuttingDown, notification.name == self.provider.playbackNotification else { return }
                    if self.connected, let info = notification.userInfo {
                        self.receivePlaybackInfo(info)
                    } else if self.provider == .spotify && self.visible && !self.busy {
                        self.syncSpotify()
                    }
                }
            }
        }
        if wakeObserver == nil {
            wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    guard let self, self.visible, !self.busy, !self.shuttingDown else { return }
                    if self.connected { await self.refresh(fromPolling: true) }
                    else { self.syncSpotify() }
                }
            }
        }
    }
    func receivePlaybackInfo(_ info: [AnyHashable: Any]) { guard connected else { return }
        consecutivePollFailures = 0
        statusGeneration = UUID()
        let next = MusicSnapshot(running: true, playing: (info["Player State"] as? String).map { $0.lowercased() == "playing" } ?? snapshot.playing,
            title: info["Name"] as? String ?? snapshot.title, artist: info["Artist"] as? String ?? snapshot.artist, shuffle: snapshot.shuffle, repeatMode: snapshot.repeatMode)
        if snapshot != next { snapshot = next }
        enforceAudioPriority()
        refreshArtwork() }
    func openApplication() { let player = provider
        if player == .appleMusic { openMusic(); return }
        Task { if !(await openPlayer(player, true)), provider == player { message = LF("请先安装 %@，再连接。", player.name) } } }
    func connect() { guard !connected, !busy, !shuttingDown else { return }
        guard installedApplications[provider] != nil else { return }
        spotifyAttachment?.cancel()
        statusGeneration = UUID()
        busy = true
        commandTask = Task { defer { finishCommand() }
            do { if provider.supportsPlaylists { openMusic()
                    let data = try await executor.execute(.playlists)
                    guard !shuttingDown else { return }
                    playlists = try MusicPlaylist.decodeSelectable(data); connected = true; message = nil; observePlayback()
                    await refresh()
                } else { if provider.playbackNotification == nil, !requestAccessibilityAccess() { throw MusicAccessibilityError.permission }
                    guard await openPlayer(provider, false) else {
                        if !shuttingDown { message = LF("请先安装 %@，再连接。", provider.name) }
                        return }
                    guard !shuttingDown else { return }
                    let next = try await readConnectionStatus(explicitLaunch: true)
                    guard !shuttingDown else { return }
                    guard next.running else { throw MusicAccessibilityError.controlsUnavailable }
                    acceptConnection(next)
                }
                guard !shuttingDown else { return }
                schedulePolling()
            } catch {
                if !shuttingDown {
                    fail(error)
                    if provider == .spotify, !Self.isAuthorizationError(error) { spotifySyncPending = true }
                }
            } } }
    private static func isAuthorizationError(_ error: Error) -> Bool {
        if (error as? MusicAccessibilityError) == .permission { return true }
        if (error as NSError).code == -1743 { return true }
        let text = error.localizedDescription
        return text.contains("1743") || text.localizedCaseInsensitiveContains("not authorized")
    }
    private func readConnectionStatus(explicitLaunch: Bool = false) async throws -> MusicSnapshot { let statusExecutor = executor
        let spotify = provider == .spotify
        let attempts = spotify ? (explicitLaunch ? 48 : 20) : (provider.playbackNotification == nil ? 6 : 10)
        var delayNanos: UInt64 = spotify ? 100_000_000 : (provider.playbackNotification == nil ? 300_000_000 : 350_000_000)
        let deadline = ContinuousClock.now + .seconds(spotify ? (explicitLaunch ? 20 : 8) : 10)
        var lastError: Error?
        var permissionChecked = !(explicitLaunch && spotify && spotifyRequestPermission != nil)
        var consecutiveNotRunning = 0
        var relaunched = false
        for attempt in 1...attempts {
            guard !shuttingDown, !Task.isCancelled else { throw CancellationError() }
            if !permissionChecked, let requestPermission = spotifyRequestPermission {
                let status = await requestPermission()
                guard !shuttingDown, !Task.isCancelled else { throw CancellationError() }
                if status == noErr {
                    permissionChecked = true
                } else if status == OSStatus(errAEEventNotPermitted) {
                    throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
                } else {
                    consecutiveNotRunning += 1
                    lastError = NSError(domain: NSOSStatusErrorDomain, code: Int(status))
                    if !relaunched, consecutiveNotRunning >= 3 {
                        relaunched = true
                        _ = await openPlayer(.spotify, false)
                    }
                    if ContinuousClock.now >= deadline || attempt == attempts { break }
                    try await Task.sleep(nanoseconds: delayNanos)
                    delayNanos = min(delayNanos * 2, 500_000_000)
                    continue
                }
            }
            do {
                let snapshot = try JSONDecoder().decode(MusicSnapshot.self, from: await statusExecutor.execute(.status))
                if snapshot.running { return snapshot }
                consecutiveNotRunning += 1
                lastError = MusicAccessibilityError.controlsUnavailable
                if explicitLaunch && spotify && !relaunched && consecutiveNotRunning >= 3 {
                    relaunched = true
                    _ = await openPlayer(.spotify, false)
                }
                if attempt == attempts { return snapshot }
            } catch {
                if Self.isAuthorizationError(error) { throw error }
                consecutiveNotRunning = 0
                lastError = error
                if attempt == attempts { throw error }
            }
            if spotify && ContinuousClock.now >= deadline { break }
            if attempt < attempts { try await Task.sleep(nanoseconds: delayNanos) }
            if spotify { delayNanos = min(delayNanos * 2, 500_000_000) }
        }
        throw lastError ?? MusicAccessibilityError.controlsUnavailable }
    func refreshPlaylists() { guard provider.supportsPlaylists else { return }
        guard connected, !busy else { if !connected { connect() }; return }
        perform(.playlists) }
    func perform(_ command: MusicCommand) { guard connected, !shuttingDown else { return }
        guard provider.supportsPlaylists || !command.requiresAppleMusic else { return }
        if busy { guard command.playbackOption else { return }
            pendingOptions.removeAll { switch ($0, command) { case (.shuffle, .shuffle), (.repeatMode, .repeatMode): return true; default: return false } }; pendingOptions.append(command); statusGeneration = UUID()
            command.applyOption(to: &snapshot)
            return }
        if provider == .spotify { spotifyAttachedAutomatically = false }
        if command.playbackOption { activeOption = command; command.applyOption(to: &snapshot) }
        switch command {
        case .playlist: muteClockIfNeeded()
        case .playPause: if !snapshot.playing { muteClockIfNeeded() }
        case .next, .previous: if snapshot.playing { muteClockIfNeeded() }
        default: break }
        statusGeneration = UUID(); busy = true
        if provider == .mygoMusic, command == .previous || command == .next { if myGoTrackBeforeSkip == nil { myGoTrackBeforeSkip = ArtworkKey(snapshot) }
            clearArtwork() }
        commandTask = Task { defer { activeOption = nil
                finishCommand() }
            do { let data = try await executor.execute(command)
                if case .playlists = command { playlists = try MusicPlaylist.decodeSelectable(data) }
                if command.playbackOption { let options = try JSONDecoder().decode(MusicOptionsState.self, from: data)
                    statusGeneration = UUID(); confirmedShuffle = options.shuffle; confirmedRepeat = options.repeatMode; var updated = snapshot; updated.shuffle = options.shuffle; updated.repeatMode = options.repeatMode
                    pendingOptions.forEach { $0.applyOption(to: &updated) }
                    if snapshot != updated { snapshot = updated }
                    message = nil
                } else { message = nil
                    if !shuttingDown { await refresh(fromPolling: true) }
                    if provider == .mygoMusic, (command == .previous || command == .next), myGoTrackBeforeSkip != nil {
                        myGoTrackBeforeSkip = nil
                        refreshArtwork()
                    } }
            } catch { if command.playbackOption { statusGeneration = UUID()
                    var updated = snapshot; updated.shuffle = confirmedShuffle; updated.repeatMode = confirmedRepeat; pendingOptions.forEach { $0.applyOption(to: &updated) }
                    if snapshot != updated { snapshot = updated } }
                if Self.isAuthorizationError(error) { fail(error); return }
                if command.playbackOption {
                    message = L("播放模式未更改，请重试。")
                    return
                }
                switch command {
                case .playPause, .pause, .next, .previous:
                    // The player may have acted before the reply timed out. Never replay a toggle.
                    guard connected, !shuttingDown else { return }
                    await refresh(fromPolling: true)
                    if provider == .mygoMusic, myGoTrackBeforeSkip != nil {
                        myGoTrackBeforeSkip = nil
                        refreshArtwork()
                    }
                default: fail(error)
                }
            }
        }
    }
    private func finishCommand() { busy = false
        reconcileProvider()
        if spotifySyncPending {
            spotifySyncPending = false
            if !connected { syncSpotify() }
        }
        if myGoRefreshPending { refreshMyGoSession() }
        if !pendingOptions.isEmpty, !shuttingDown { perform(pendingOptions.removeFirst()) } }
    private func refreshMyGoSession() { myGoRefreshPending = false
        guard provider == .mygoMusic, connected, visible, !shuttingDown else { return }; guard !busy, !myGoRefreshInFlight else { myGoRefreshPending = true; return }; statusGeneration = UUID(); let generation = statusGeneration
        myGoRefreshInFlight = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.myGoRefreshInFlight = false
                if self.myGoRefreshPending { self.refreshMyGoSession() } }
            guard self.statusGeneration == generation, self.visible else { return }
            await self.refresh() } }
    private func refresh(fromPolling: Bool = false) async { let generation = statusGeneration
        do { let next = try JSONDecoder().decode(MusicSnapshot.self, from: await executor.execute(.status))
            guard generation == statusGeneration, !Task.isCancelled, !shuttingDown else { return }
            consecutivePollFailures = 0
            if !provider.supportsPlaylists && !next.running { resetConnection(); return }
            applyStatus(next)
        } catch {
            guard generation == statusGeneration, !Task.isCancelled, !shuttingDown else { return }
            if fromPolling && !Self.isAuthorizationError(error) {
                consecutivePollFailures += 1
                if consecutivePollFailures < 3 { return }
            }
            fail(error)
            if !Self.isAuthorizationError(error) { syncSpotify() }
        } }
    func pollStatusOnceForTesting() async { await refresh(fromPolling: true) }
    private func applyStatus(_ next: MusicSnapshot) { confirmedShuffle = next.shuffle; confirmedRepeat = next.repeatMode
        var resolved = next
        activeOption?.applyOption(to: &resolved)
        pendingOptions.forEach { $0.applyOption(to: &resolved) }
        if snapshot != resolved { snapshot = resolved }
        if let previous = myGoTrackBeforeSkip, !next.title.isEmpty, ArtworkKey(next) != previous { myGoTrackBeforeSkip = nil }
        enforceAudioPriority()
        refreshArtwork() }
    private func enforceAudioPriority() { if snapshot.playing { muteClockIfNeeded() } }
    private func muteClockIfNeeded() { if let clock, !clock.muted { clock.muted = true } }
    func toggleClockSound(_ clock: ClockModel) { guard !busy, !shuttingDown else { return }
        guard connected && (clock.muted || snapshot.playing) else { clock.muted.toggle(); return }; statusGeneration = UUID(); busy = true
        commandTask = Task { defer { finishCommand() }
            do { _ = try await executor.execute(.pause)
                guard !shuttingDown else { return }
                await refresh()
                if !shuttingDown && connected && !snapshot.playing { clock.muted = false }
            } catch { if !shuttingDown { fail(error) } } } }
    func pauseForTermination() async { guard !shuttingDown else { return }
        shuttingDown = true; statusGeneration = UUID(); pendingOptions.removeAll()
        spotifyAttachment?.cancel()
        polling?.cancel(); artworkTask?.cancel()
        myGoSessionWatcher = nil
        await commandTask?.value
        guard !spotifyAttachedAutomatically else { return }
        guard connected || (provider == .appleMusic && SystemMusicExecutor.canAutomateWithoutPrompt(provider)) else { return }
        _ = try? await executor.execute(.pause) }
    private struct ArtworkKey: Equatable { let title: String
        let artist: String; let trackID: String?
        init(_ snapshot: MusicSnapshot) { title = snapshot.title
            artist = snapshot.artist
            trackID = snapshot.trackID } }
    private func refreshArtwork() { guard !shuttingDown else { return }
        let key = ArtworkKey(snapshot); guard connected, !waitingForMyGoTrack, !snapshot.title.isEmpty else { clearArtwork(); return }
        if artworkKey == key { guard let artworkRetryAfter, ProcessInfo.processInfo.systemUptime >= artworkRetryAfter else { return } }
        clearArtwork(); guard visible else { return }; artworkKey = key; let generation = artworkGeneration
        artworkTask = Task { [weak self, executor = executor, snapshot = snapshot] in
            do { let data = try await executor.artwork(for: snapshot)
                let decoded = await Task.detached(priority: .utility) { MusicArtwork.decodeCGImage(data) }.value
                guard let self, !Task.isCancelled, self.artworkGeneration == generation else { return }
                self.artwork = decoded.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
                if self.artwork == nil { self.artworkRetryAfter = ProcessInfo.processInfo.systemUptime + 60 }
            } catch { guard let self, self.artworkGeneration == generation else { return }
                self.artworkRetryAfter = ProcessInfo.processInfo.systemUptime + 60 } } }
    private func clearArtwork() { guard artworkTask != nil || artworkKey != nil || artwork != nil else { return }
        artworkTask?.cancel(); artworkTask = nil; artworkKey = nil; artworkGeneration = UUID()
        artworkRetryAfter = nil
        if artwork != nil { artwork = nil } }
    private func fail(_ error: Error) {
        resetConnection()
        if case MusicAccessibilityError.permission = error { message = LF("请在系统设置 → 隐私与安全性 → 辅助功能中允许灯仔控制 %@，然后重试连接。", provider.name)
            return }
        if case MusicAccessibilityError.controlsUnavailable = error, provider.playbackNotification == nil { message = LF("找不到 %@ 的播放控制，请打开播放器主窗口后重试。", provider.name)
            return }
        message = Self.isAuthorizationError(error) ? LF("请在系统设置 → 隐私与安全性 → 自动化中允许灯仔控制 %@。", provider.name) : LF("无法读取音乐，请确认 %@ 已打开，再重试连接。", provider.name) }
    private func resetConnection() { statusGeneration = UUID()
        spotifyAttachment?.cancel()
        spotifyAttachedAutomatically = false
        polling?.cancel(); polling = nil
        myGoSessionWatcher = nil; myGoRefreshPending = false; myGoRefreshInFlight = false; myGoTrackBeforeSkip = nil; clearArtwork()
        if let playbackObserver { DistributedNotificationCenter.default().removeObserver(playbackObserver) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        playbackObserver = nil; wakeObserver = nil; consecutivePollFailures = 0; pendingOptions.removeAll(); activeOption = nil; confirmedShuffle = nil; confirmedRepeat = nil
        connected = false; snapshot = MusicSnapshot(); playlists = [] }
    private func schedulePolling() { polling?.cancel(); polling = nil
        guard visible, connected, !shuttingDown else { myGoSessionWatcher = nil; myGoRefreshPending = false
            return }
        if provider == .mygoMusic, myGoSessionWatcher == nil { myGoSessionWatcher = MyGoSessionWatcher { [weak self] in self?.refreshMyGoSession() }
            refreshMyGoSession() }
        let interval: Duration = provider == .appleMusic ? .seconds(45) : (provider == .neteaseMusic ? .seconds(4) : .seconds(10))
        polling = Task { [weak self] in
            var emptyTrackDelay = Duration.milliseconds(300)
            while !Task.isCancelled {
                var delay = interval
                if self?.provider == .spotify, self?.snapshot.title.isEmpty == true {
                    delay = emptyTrackDelay
                    emptyTrackDelay = min(emptyTrackDelay * 2, interval)
                } else {
                    emptyTrackDelay = .milliseconds(300)
                }
                do { try await Task.sleep(for: delay) } catch { return }
                guard let self, !Task.isCancelled else { return }
                if self.provider == .mygoMusic { self.refreshMyGoSession() } else if !self.busy { await self.refresh(fromPolling: true) } } } } }
enum MusicArtwork {
    static func decodeCGImage(_ data: Data) -> CGImage? {
        guard !data.isEmpty, data.count <= 16 * 1024 * 1024,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 64,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary) else { return nil }
        return thumbnail
    }
    static func decode(_ data: Data) -> NSImage? {
        decodeCGImage(data).map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
    }
}
