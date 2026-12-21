import AppKit
import Carbon
enum MusicProvider: String, CaseIterable {
    case appleMusic, spotify, neteaseMusic, podcasts, mygoMusic
    var name: String { switch self {
        case .appleMusic: return "Apple Music"
        case .spotify: return "Spotify"
        case .neteaseMusic: return L("网易云音乐")
        case .podcasts: return L("播客")
        case .mygoMusic: return "MyGo Music" } }
    var bundleID: String { switch self {
        case .appleMusic: return "com.apple.Music"
        case .spotify: return "com.spotify.client"
        case .neteaseMusic: return "com.netease.163music"
        case .podcasts: return "com.apple.podcasts"
        case .mygoMusic: return "dev.egoist.music" } }
    var playbackNotification: Notification.Name? { switch self {
        case .appleMusic: return Notification.Name("com.apple.Music.playerInfo")
        case .spotify: return Notification.Name("com.spotify.client.PlaybackStateChanged")
        case .neteaseMusic, .podcasts, .mygoMusic: return nil } }
    var supportsPlaylists: Bool { self == .appleMusic }
    @MainActor func installedURL() -> URL? { guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID), (try? url.checkResourceIsReachable()) == true,
              Bundle(url: url)?.bundleIdentifier == bundleID else { return nil }
        return url }
    @MainActor func open(activate: Bool) async -> Bool { guard let url = installedURL() else { return false }
        if !activate && NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).contains(where: { !$0.isTerminated }) {
            return true
        }
        let configuration = NSWorkspace.OpenConfiguration(); configuration.activates = activate
        return (try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)) != nil } }
struct SpotifyMusicExecutor: MusicExecuting { static let unavailable = NSError(domain: "SpotifyMusic", code: 1)
    private static let artworkSession: URLSession = { let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8; configuration.timeoutIntervalForResource = 8; return URLSession(configuration: configuration)
    }()
    private static let statusQueue = DispatchQueue(label: "dengzai.spotify.status", qos: .userInitiated)

    static func canAttach() async -> Bool {
        await withCheckedContinuation { continuation in
            statusQueue.async {
                guard let target = runningTarget() else { return continuation.resume(returning: false) }
                let result = AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false)
                continuation.resume(returning: result == noErr)
            }
        }
    }

    // Target the running PID so a read cannot relaunch Spotify after the user quits it.
    private static func runningTarget() -> NSAppleEventDescriptor? {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: MusicProvider.spotify.bundleID)
        guard let app = apps.first(where: { !$0.isTerminated }) else { return nil }
        return NSAppleEventDescriptor(processIdentifier: app.processIdentifier)
    }

    private static func code(_ value: String) -> FourCharCode {
        value.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }

    private static func property(_ name: String, of parent: NSAppleEventDescriptor = .null()) throws -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(.init(typeCode: code("prop")), forKeyword: code("want"))
        record.setDescriptor(.init(enumCode: code("prop")), forKeyword: code("form"))
        record.setDescriptor(.init(typeCode: code(name)), forKeyword: code("seld"))
        record.setDescriptor(parent, forKeyword: code("from"))
        guard let specifier = record.coerce(toDescriptorType: code("obj ")) else { throw unavailable }
        return specifier
    }

    private static func readStatus() throws -> MusicSnapshot {
        guard let target = runningTarget() else { return MusicSnapshot() }
        func read(_ property: NSAppleEventDescriptor) throws -> NSAppleEventDescriptor {
            let event = NSAppleEventDescriptor(eventClass: code("core"), eventID: code("getd"),
                                               targetDescriptor: target, returnID: -1, transactionID: 0)
            event.setParam(property, forKeyword: code("----"))
            let reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 1)
            if let error = reply.paramDescriptor(forKeyword: code("errn")), error.int32Value != 0 {
                throw NSError(domain: NSOSStatusErrorDomain, code: Int(error.int32Value))
            }
            guard let value = reply.paramDescriptor(forKeyword: code("----")) else { throw unavailable }
            return value
        }

        // Spotify exposes player state independently of the current track.
        let state = try read(property("pPlS")).enumCodeValue
        guard [code("kPSP"), code("kPSp"), code("kPSS")].contains(state) else { throw unavailable }
        var snapshot = MusicSnapshot(running: true, playing: state == code("kPSP"))
        let track = try property("pTrk")
        do {
            snapshot.title = try read(property("pnam", of: track)).stringValue ?? ""
            snapshot.artist = try read(property("pArt", of: track)).stringValue ?? ""
        } catch let error as NSError where error.code == -1728 || error.code == -10000 {
            // A newly opened player can have no current track yet.
        }
        return snapshot
    }

    static func script(for command: MusicCommand) -> String? { let body: String
        switch command {
        case .artwork: body = "var u='';try{if(spotify.running())u=String(spotify.currentTrack.artworkUrl()||'');}catch(error){}u;"
        case .playPause: body = "if(spotify.running())spotify.playpause();'{}';"
        case .pause: body = "if(spotify.running())spotify.pause();'{}';"
        case .previous: body = "if(spotify.running())spotify.previousTrack();'{}';"
        case .next: body = "if(spotify.running())spotify.nextTrack();'{}';"
        default: return nil }
        return "var spotify=Application('\(MusicProvider.spotify.bundleID)');\n" + body }
    func execute(_ command: MusicCommand) async throws -> Data {
        if command == .status {
            return try await withCheckedThrowingContinuation { continuation in
                Self.statusQueue.async {
                    continuation.resume(with: Result { try JSONEncoder().encode(Self.readStatus()) })
                }
            }
        }
        guard let script = Self.script(for: command) else { throw Self.unavailable }
        let data = try await SystemMusicExecutor.runScript(script, language: "JavaScript"); guard case .artwork = command else { return data }
        guard let text = String(data: data, encoding: .utf8), let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), Self.isArtworkURL(url) else { return Data() }
        let (bytes, response) = try await Self.artworkSession.bytes(from: url); let limit = 2 * 1024 * 1024
        guard let response = response as? HTTPURLResponse, response.statusCode == 200, response.url.map(Self.isArtworkURL) == true, response.expectedContentLength <= Int64(limit) else { return Data() }; var image = Data()
        for try await byte in bytes { guard image.count < limit else { return Data() }
            image.append(byte) }
        return image }
    static func isArtworkURL(_ url: URL) -> Bool { url.scheme == "https" && url.host == "i.scdn.co" && url.user == nil && url.password == nil && url.port == nil } }
