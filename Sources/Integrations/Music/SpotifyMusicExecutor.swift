import AppKit
enum MusicProvider: String, CaseIterable {
    case appleMusic, spotify, podcasts, mygoMusic
    var name: String { switch self {
        case .appleMusic: return "Apple Music"
        case .spotify: return "Spotify"
        case .podcasts: return L("播客")
        case .mygoMusic: return "MyGo Music" } }
    var bundleID: String { switch self {
        case .appleMusic: return "com.apple.Music"
        case .spotify: return "com.spotify.client"
        case .podcasts: return "com.apple.podcasts"
        case .mygoMusic: return "dev.egoist.music" } }
    var playbackNotification: Notification.Name? { switch self {
        case .appleMusic: return Notification.Name("com.apple.Music.playerInfo")
        case .spotify: return Notification.Name("com.spotify.client.PlaybackStateChanged")
        case .podcasts, .mygoMusic: return nil } }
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
    static func script(for command: MusicCommand) -> String? { let body: String
        switch command {
        case .status:
            body = """
            var result={running:false,playing:false,title:'',artist:''};
            try{result.running=Boolean(spotify.running());}catch(error){}
            if(result.running){
                try{result.playing=String(spotify.playerState()).toLowerCase()==='playing';}catch(error){
                    var msg=String(error||'');
                    if(msg.indexOf('1743')!==-1||msg.toLowerCase().indexOf('not authorized')!==-1){throw error;}
                    result.running=false;
                }
                if(result.running){
                    try{var track=spotify.currentTrack;result.title=track.name()||'';result.artist=track.artist()||'';}catch(error){}
                }
            }
            JSON.stringify(result);
            """
        case .artwork: body = "var u='';try{if(spotify.running())u=String(spotify.currentTrack.artworkUrl()||'');}catch(error){}u;"
        case .playPause: body = "if(spotify.running())spotify.playpause();'{}';"
        case .pause: body = "if(spotify.running())spotify.pause();'{}';"
        case .previous: body = "if(spotify.running())spotify.previousTrack();'{}';"
        case .next: body = "if(spotify.running())spotify.nextTrack();'{}';"
        default: return nil }
        return "var spotify=Application('\(MusicProvider.spotify.bundleID)');\n" + body }
    func execute(_ command: MusicCommand) async throws -> Data { guard let script = Self.script(for: command) else { throw Self.unavailable }
        let data = try await SystemMusicExecutor.runScript(script, language: "JavaScript"); guard case .artwork = command else { return data }
        guard let text = String(data: data, encoding: .utf8), let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), Self.isArtworkURL(url) else { return Data() }
        let (bytes, response) = try await Self.artworkSession.bytes(from: url); let limit = 2 * 1024 * 1024
        guard let response = response as? HTTPURLResponse, response.statusCode == 200, response.url.map(Self.isArtworkURL) == true, response.expectedContentLength <= Int64(limit) else { return Data() }; var image = Data()
        for try await byte in bytes { guard image.count < limit else { return Data() }
            image.append(byte) }
        return image }
    static func isArtworkURL(_ url: URL) -> Bool { url.scheme == "https" && url.host == "i.scdn.co" && url.user == nil && url.password == nil && url.port == nil } }
