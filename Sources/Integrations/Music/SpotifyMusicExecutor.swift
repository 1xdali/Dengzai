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
        var cleanEnv = ProcessInfo.processInfo.environment
        cleanEnv.removeValue(forKey: "ELECTRON_RUN_AS_NODE")
        configuration.environment = cleanEnv
        return (try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)) != nil } }
struct SpotifyMusicExecutor: MusicExecuting { static let unavailable = NSError(domain: "SpotifyMusic", code: 1)
    private static let artworkSession: URLSession = { let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8; configuration.timeoutIntervalForResource = 8; return URLSession(configuration: configuration)
    }()
    private static let eventQueue = DispatchQueue(label: "dengzai.spotify.events", qos: .userInitiated)

    static func canAttach() async -> Bool {
        await withCheckedContinuation { continuation in
            eventQueue.async {
                guard let target = runningTarget() else { return continuation.resume(returning: false) }
                let result = AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false)
                continuation.resume(returning: result == noErr)
            }
        }
    }

    static func requestPermission() async -> OSStatus {
        await withCheckedContinuation { continuation in
            eventQueue.async {
                guard let target = runningTarget() else { return continuation.resume(returning: OSStatus(procNotFound)) }
                let result = AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, true)
                continuation.resume(returning: result)
            }
        }
    }

    // Target the running PID so a read cannot relaunch Spotify after the user quits it.
    private static func runningTarget() -> NSAppleEventDescriptor? {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: MusicProvider.spotify.bundleID)
            .filter { !$0.isTerminated }
        let app = apps.first(where: { $0.activationPolicy == .regular && $0.isFinishedLaunching })
            ?? apps.first(where: { $0.activationPolicy == .regular })
            ?? apps.last
        guard let app else { return nil }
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

    // Use the same process and running Spotify instance for both queries and controls.
    private static func send(to target: NSAppleEventDescriptor, suite: String, id: String,
                             property: NSAppleEventDescriptor? = nil, timeout: TimeInterval = 3) throws -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass: code(suite), eventID: code(id),
                                           targetDescriptor: target, returnID: -1, transactionID: 0)
        if let property { event.setParam(property, forKeyword: code("----")) }
        let reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: timeout)
        if let error = reply.paramDescriptor(forKeyword: code("errn")), error.int32Value != 0 {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(error.int32Value))
        }
        return reply
    }

    private static func read(_ property: NSAppleEventDescriptor, from target: NSAppleEventDescriptor) throws -> NSAppleEventDescriptor {
        let reply = try send(to: target, suite: "core", id: "getd", property: property)
        guard let value = reply.paramDescriptor(forKeyword: code("----")) else { throw unavailable }
        return value
    }

    private static func readStatus(from target: NSAppleEventDescriptor) throws -> MusicSnapshot {
        // Spotify exposes player state independently of the current track.
        let state = try read(property("pPlS"), from: target).enumCodeValue
        guard [code("kPSP"), code("kPSp"), code("kPSS")].contains(state) else { throw unavailable }
        var snapshot = MusicSnapshot(running: true, playing: state == code("kPSP"))
        let track = try property("pTrk")
        do {
            snapshot.title = try read(property("pnam", of: track), from: target).stringValue ?? ""
            snapshot.artist = try read(property("pArt", of: track), from: target).stringValue ?? ""
        } catch let error as NSError where error.code == -1743 || error.code == -600 || error.code == -609 {
            throw error
        } catch {
            // A newly opened or busy player can fail track metadata queries even after playerState succeeds.
        }
        return snapshot
    }

    // Spotify.sdef command IDs in the spfy suite.
    static func eventID(for command: MusicCommand) -> String? {
        switch command {
        case .playPause: return "PlPs"
        case .pause: return "Paus"
        case .previous: return "Prev"
        case .next: return "Next"
        default: return nil
        }
    }

    private static func performEvent(_ command: MusicCommand) throws -> Data {
        guard let target = runningTarget() else {
            if command == .status { return try JSONEncoder().encode(MusicSnapshot()) }
            throw unavailable
        }
        switch command {
        case .status:
            return try JSONEncoder().encode(readStatus(from: target))
        case .artwork:
            let url = try read(property("aUrl", of: property("pTrk")), from: target).stringValue
            return Data((url ?? "").utf8)
        default:
            guard let id = eventID(for: command) else { throw unavailable }
            _ = try send(to: target, suite: "spfy", id: id)
            return Data()
        }
    }

    func execute(_ command: MusicCommand) async throws -> Data {
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            Self.eventQueue.async {
                continuation.resume(with: Result { try Self.performEvent(command) })
            }
        }
        guard command == .artwork else { return data }
        guard let url = URL(string: String(decoding: data, as: UTF8.self)), Self.isArtworkURL(url) else { return Data() }
        let (bytes, response) = try await Self.artworkSession.bytes(from: url); let limit = 2 * 1024 * 1024
        guard let response = response as? HTTPURLResponse, response.statusCode == 200, response.url.map(Self.isArtworkURL) == true, response.expectedContentLength <= Int64(limit) else { return Data() }; var image = Data()
        for try await byte in bytes { guard image.count < limit else { return Data() }
            image.append(byte) }
        return image }
    static func isArtworkURL(_ url: URL) -> Bool { url.scheme == "https" && url.host == "i.scdn.co" && url.user == nil && url.password == nil && url.port == nil } }
