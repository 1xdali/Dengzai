import AppKit
import ApplicationServices
import CoreAudio
enum MusicAccessibilityError: Error {
    case permission, controlsUnavailable }
final class AccessibilityMusicExecutor: MusicExecuting, @unchecked Sendable { let provider: MusicProvider
    private static let queue = DispatchQueue(label: "dengzai.music.accessibility", qos: .userInitiated)
    private var mygoPlaybackHint: (pid: pid_t, playing: Bool, deadline: TimeInterval)?
    private var mygoTrack: (pid: pid_t, track: MyGoTrack)?
    private var neteaseTrack: (pid: pid_t, track: NeteaseTrack)?
    init(provider: MusicProvider) { self.provider = provider }
    @MainActor static func requestAccess() -> Bool { if AXIsProcessTrusted() { return true }
        return AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
    func execute(_ command: MusicCommand) async throws -> Data { guard !command.requiresAppleMusic else { throw MusicAccessibilityError.controlsUnavailable }
        if command == .artwork { return try await readArtwork(for: nil) }
        guard let pid = try await runningPID() else { return command == .status ? try JSONEncoder().encode(MusicSnapshot()) : Data() }
        return try await onAccessibilityQueue { try self.execute(command, pid: pid) } }
    func artwork(for snapshot: MusicSnapshot) async throws -> Data { try await readArtwork(for: snapshot) }
    private func readArtwork(for expected: MusicSnapshot?) async throws -> Data { guard let pid = try await runningPID() else { return Data() }
        let urls = try await onAccessibilityQueue { if self.provider == .mygoMusic { let track = expected == nil ? MyGoTrack.current() : self.mygoTrack.flatMap { $0.pid == pid ? $0.track : nil }
                guard let track, let cover = track.cover, expected.map({ $0.trackID == track.identity && $0.title == track.name && $0.artist == track.artist }) ?? true
                else { return [] as [URL] }
                return [cover] }
            if self.provider == .neteaseMusic {
                let track = expected == nil ? NeteaseTrack.current() : self.neteaseTrack.flatMap { $0.pid == pid ? $0.track : nil } ?? NeteaseTrack.current()
                guard let track, let cover = track.cover,
                      expected.map({ $0.title == track.name && $0.artist == track.artist && ($0.trackID == nil || $0.trackID == track.id) }) ?? true
                else { return [] as [URL] }
                return [cover]
            }
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.5)
            guard let player = self.podcastPlayer(in: app), let metadata = self.podcastMetadata(in: self.children(player)), expected.map({ $0.title == metadata.title && $0.artist == metadata.subtitle }) ?? true
            else { return [] }
            return PodcastArtwork.covers(title: metadata.title, subtitle: metadata.subtitle) }
        return try await AccessibleMusicCover.download(urls) }
    private func runningPID() async throws -> pid_t? { guard AXIsProcessTrusted() else { throw MusicAccessibilityError.permission }
        return await MainActor.run { NSRunningApplication.runningApplications(withBundleIdentifier: provider.bundleID).first?.processIdentifier } }
    private func onAccessibilityQueue<T>(_ work: @escaping @Sendable () throws -> T) async throws -> T { return try await withCheckedThrowingContinuation { continuation in
            Self.queue.async { continuation.resume(with: Result(catching: work)) } } }
    private func execute(_ command: MusicCommand, pid: pid_t) throws -> Data { let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        if provider == .mygoMusic { return try mygo(command, app: app, pid: pid) }
        if provider == .neteaseMusic { return try netease(command, app: app, pid: pid) }
        if let player = podcastPlayer(in: app) { return try podcast(command, player: player) }
        throw MusicAccessibilityError.controlsUnavailable }
    private func podcastPlayer(in app: AXUIElement) -> AXUIElement? { let windows = attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
        for window in windows.prefix(8) { if let player = podcastPlayer(inWindow: window) { return player } }
        return nil }
    private func podcastPlayer(inWindow window: AXUIElement) -> AXUIElement? { var nodes = [window]
        for index in 0..<120 { guard index < nodes.count else { return nil }
            let node = nodes[index]; let id = identifier(node)
            if id.hasPrefix("podcasts.miniPlayer.contentView") { return node }
            if !id.hasPrefix("podcasts.tabBar.") { nodes.append(contentsOf: children(node).prefix(24)) } }
        return nil }
    private func podcastMetadata(in nodes: [AXUIElement]) -> (title: String, subtitle: String)? { let prefix = "podcasts.miniPlayer."
        guard let region = nodes.first(where: { identifier($0).hasPrefix(prefix + "metadataRegion") }) else { return nil }; let metadata = children(region)
        guard let title = metadata.first(where: { text($0, kAXRoleAttribute) == "AXGenericElement" }).map({ text($0, kAXDescriptionAttribute) }), !title.isEmpty else { return nil }
        let subtitle = metadata.first { identifier($0) == prefix + "subtitle" }.map { text($0, kAXDescriptionAttribute) } ?? ""
        return (title, subtitle) }
    private func podcast(_ command: MusicCommand, player: AXUIElement) throws -> Data { let nodes = children(player)
        let prefix = "podcasts.miniPlayer."; let control: String
        switch command {
        case .previous: control = "leadingTransportControl"
        case .next: control = "trailingTransportControl"
        default: control = "playbackTransportControl" }
        guard let button = nodes.first(where: { identifier($0) == prefix + control }) else { throw MusicAccessibilityError.controlsUnavailable }
        if command == .status || command == .pause { let label = text(button, kAXDescriptionAttribute).lowercased()
            let playing: Bool
            switch label {
            case "pause", "暂停", "暫停": playing = true
            case "play", "播放": playing = false
            default: throw MusicAccessibilityError.controlsUnavailable }
            if command == .pause { if playing { try press(button) }
                return Data() }
            let metadata = podcastMetadata(in: nodes)
            return try JSONEncoder().encode(MusicSnapshot(running: true, playing: playing, title: metadata?.title ?? "", artist: metadata?.subtitle ?? "")) }
        try press(button)
        return Data() }
    private static let neteasePlayingTitles = ["暂停", "暫停", "Pause"]
    private static let neteasePausedTitles = ["播放", "Play"]
    private static let neteaseToggleTitles = neteasePlayingTitles + neteasePausedTitles + ["播放/暂停", "播放/暫停", "Play/Pause"]
    private func netease(_ command: MusicCommand, app: AXUIElement, pid: pid_t) throws -> Data {
        let titles: [String]
        switch command {
        case .previous: titles = ["上一个", "上一首", "Previous", "Previous Track"]
        case .next: titles = ["下一个", "下一首", "Next", "Next Track"]
        default: titles = Self.neteaseToggleTitles
        }
        guard let bar = attribute(app, kAXMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID(),
              let menu = children(bar as! AXUIElement).first(where: { ["控制", "Controls", "Playback"].contains(text($0, kAXTitleAttribute)) }),
              let item = children(menu).flatMap(children).first(where: {
                  text($0, kAXRoleAttribute) == kAXMenuItemRole && titles.contains(text($0, kAXTitleAttribute))
              }) else { throw MusicAccessibilityError.controlsUnavailable }
        let title = text(item, kAXTitleAttribute)
        if command == .status || command == .pause {
            let playing: Bool
            if Self.neteasePlayingTitles.contains(title) {
                playing = true
            } else if Self.neteasePausedTitles.contains(title) {
                playing = false
            } else {
                playing = mygoAudioOutput(pid: pid) ?? false
            }
            if command == .status {
                let track = NeteaseTrack.current()
                neteaseTrack = track.map { (pid, $0) }
                return try JSONEncoder().encode(MusicSnapshot(
                    running: true,
                    playing: playing,
                    title: track?.name ?? "",
                    artist: track?.artist ?? "",
                    trackID: track?.id
                ))
            }
            if !playing { return Data() }
        }
        try press(item)
        return Data()
    }
    private static let mygoPlayTitles = ["播放/暂停", "播放/暫停", "Play/Pause"]
    private func mygo(_ command: MusicCommand, app: AXUIElement, pid: pid_t) throws -> Data { let titles: [String]
        switch command {
        case .previous: titles = ["上一首", "Previous", "Previous Track"]
        case .next: titles = ["下一首", "Next", "Next Track"]
        default: titles = Self.mygoPlayTitles }
        guard let bar = attribute(app, kAXMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID(), let menu = children(bar as! AXUIElement).first(where: { ["控制", "Controls", "Playback"].contains(text($0, kAXTitleAttribute)) }),
              let item = children(menu).flatMap(children).first(where: { text($0, kAXRoleAttribute) == kAXMenuItemRole && titles.contains(text($0, kAXTitleAttribute))
              }) else { throw MusicAccessibilityError.controlsUnavailable }
        let hasOutput = mygoPlaying(pid: pid)
        if command == .status || command == .pause { let playing = try hasOutput ?? isMyGoProgressAdvancing(app)
            if command == .status { let track = MyGoTrack.current()
                mygoTrack = track.map { (pid, $0) }
                return try JSONEncoder().encode(MusicSnapshot(running: true, playing: playing, title: track?.name ?? "", artist: track?.artist ?? "", trackID: track?.identity)) }
            if !playing { return Data() } }
        try press(item)
        if command == .playPause || command == .pause, let hasOutput { mygoPlaybackHint = (pid, !hasOutput, ProcessInfo.processInfo.systemUptime + (hasOutput ? 10 : 2))
        } else { mygoPlaybackHint = nil }
        return Data() }
    private func mygoPlaying(pid: pid_t) -> Bool? { let hasOutput = mygoAudioOutput(pid: pid)
        if let hint = mygoPlaybackHint, hint.pid == pid, hint.playing != hasOutput, hint.deadline > ProcessInfo.processInfo.systemUptime { return hint.playing }
        mygoPlaybackHint = nil
        return hasOutput }
    private func mygoAudioOutput(pid: pid_t) -> Bool? { guard #available(macOS 14.2, *) else { return nil }
        var identifier = pid; var process = AudioObjectID(kAudioObjectUnknown)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<AudioObjectID>.size); guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, UInt32(MemoryLayout<pid_t>.size), &identifier, &size, &process) == noErr else { return nil }
        if process == kAudioObjectUnknown { return false }
        address.mSelector = kAudioProcessPropertyIsRunningOutput; var active: UInt32 = 0; size = UInt32(MemoryLayout<UInt32>.size); guard AudioObjectGetPropertyData(process, &address, 0, nil, &size, &active) == noErr else { return nil }
        return active != 0 }
    private func isMyGoProgressAdvancing(_ app: AXUIElement) throws -> Bool { let windows = attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
        guard let progress = windows.prefix(8).lazy.flatMap(children).first(where: { node in
            text(node, kAXRoleAttribute) == kAXSliderRole && ["播放进度", "播放進度", "Playback Progress", "Progress"].contains(text(node, kAXDescriptionAttribute))
        }), let start = attribute(progress, kAXValueAttribute) as? Double else { throw MusicAccessibilityError.controlsUnavailable }
        Thread.sleep(forTimeInterval: 1.15)
        guard let end = attribute(progress, kAXValueAttribute) as? Double else { return false }
        return end > start && end - start <= 2.5 }
    private func press(_ node: AXUIElement) throws { guard AXUIElementPerformAction(node, kAXPressAction as CFString) == .success else { throw MusicAccessibilityError.controlsUnavailable } }
    private func identifier(_ node: AXUIElement) -> String { text(node, kAXIdentifierAttribute) }
    private func children(_ node: AXUIElement) -> [AXUIElement] { attribute(node, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    private func text(_ node: AXUIElement, _ key: String) -> String { attribute(node, key) as? String ?? "" }
    private func attribute(_ node: AXUIElement, _ key: String) -> CFTypeRef? { var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(node, key as CFString, &value) == .success ? value : nil } }
