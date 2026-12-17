import AppKit
import ApplicationServices
import SQLite3
import SwiftUI

@main struct SpotifyCompanionProbe {
    @MainActor static func main() {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        application.finishLaunching()
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let domain = "dengzai.spotify-probe.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let executor = ProbeSpotifyExecutor()
        let mygo = ProbeMyGoExecutor()
        let live = CommandLine.arguments.contains("--live-accessibility")
        var opened = 0
        var installed: Set<MusicProvider> = [.appleMusic, .podcasts]
        defaults.set(MusicProvider.mygoMusic.rawValue, forKey: "musicProvider")
        let music = AppleMusicStore(openMusic: { fatalError("Spotify controls must not open Music") },
                                    defaults: defaults, spotifyExecutor: executor,
                                    mygoExecutor: live ? AccessibilityMusicExecutor(provider: .mygoMusic) : mygo,
                                    openPlayer: { provider, activate in
            if live { return await provider.open(activate: activate) }
            if provider == .spotify { opened += 1 }
            return true
        }, requestAccessibilityAccess: { !live || AXIsProcessTrusted() },
                                    installedURL: { provider in
            installed.contains(provider) ? provider.installedURL() ?? URL(fileURLWithPath: "/Applications/\(provider.name).app") : nil
        })
        let model = ClockModel(defaults: defaults)
        let prefs = NotchPreferences(defaults: defaults)
        let geometry = NotchGeometry.metrics(width: 1200, cameraGap: 0, safeTop: 0, menuHeight: 32, showsMusic: true, showsMarket: false)
        let window = NSWindow(contentRect: NSRect(x: 100, y: 240, width: 490, height: 330), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.orderOut(nil) }

        func mount<Content: View>(_ content: Content, size: NSSize) {
            window.setContentSize(size)
            window.contentView = NSHostingView(rootView: content)
            window.makeKeyAndOrderFront(nil)
            settle()
        }
        func settle() {
            for _ in 0..<100 {
                RunLoop.main.run(until: Date().addingTimeInterval(0.025))
                if !music.busy { break }
            }
            precondition(!music.busy, "Playback command did not settle")
            window.contentView?.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        func attribute(_ element: NSObject, _ key: String) -> Any? {
            element.responds(to: NSSelectorFromString(key)) ? element.value(forKey: key) : nil
        }
        func elements(_ element: NSObject) -> [NSObject] {
            [element] + ((attribute(element, "accessibilityChildren") as? [NSObject]) ?? []).flatMap { elements($0) }
        }
        func label(_ element: NSObject) -> String {
            (attribute(element, "accessibilityLabel") as? String) ?? (attribute(element, "accessibilityTitle") as? String) ?? ""
        }
        func press(_ name: String) {
            let nodes = elements(window) + (window.contentView.map(elements) ?? [])
            guard let frame = nodes.filter({ label($0) == name }).compactMap({ (attribute($0, "accessibilityFrame") as? NSValue)?.rectValue }).first(where: { !$0.isEmpty }) else {
                let descriptions = nodes.map { [String(describing: type(of: $0)), label($0), String(describing: attribute($0, "accessibilityRole")), String(describing: attribute($0, "accessibilityValue"))].joined(separator: ":") }
                fatalError("Missing control \(name); found: \(descriptions)")
            }
            let point = window.convertPoint(fromScreen: NSPoint(x: frame.midX, y: frame.midY))
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
                application.postEvent(event, atStart: false)
            }
            let until = Date().addingTimeInterval(0.05)
            while let event = application.nextEvent(matching: [.leftMouseDown, .leftMouseUp], until: until, inMode: .default, dequeue: true) {
                window.sendEvent(event)
            }
            settle()
        }

        let settings = NotchDisplaySettingsCard(palette: .mono(.white), model: model, preferences: prefs, music: music)
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: 270, alignment: .bottom)
        let settingsSize = NSSize(width: 490, height: 270)
        mount(settings, size: settingsSize)
        if live {
            precondition(AXIsProcessTrusted(), "Live playback verification requires Accessibility access")
            installed.formUnion([.mygoMusic, .podcasts])
            music.refreshInstalledApplications()
            settle()
            for provider in [MusicProvider.mygoMusic, .podcasts] {
                press(provider.name)
                precondition(music.provider == provider && !music.connected && music.artwork == nil)
                music.setVisible(true)
                mount(NotchView(model: model, preferences: prefs, music: music, market: nil, geometry: geometry,
                                write: {}, settings: {}), size: geometry.size)
                press("连接 \(provider.name)")
                precondition(music.connected && !music.snapshot.title.isEmpty, "\(provider.name): missing current title")
                if provider == .mygoMusic {
                    precondition(!music.snapshot.artist.isEmpty, "MyGo: missing current artist")
                }
                let deadline = Date().addingTimeInterval(16)
                while music.artwork == nil, Date() < deadline {
                    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                }
                precondition(music.artwork != nil, "\(provider.name): missing decoded cover")
                settle()
                precondition(elements(window).map(label).contains("在 \(provider.name) 中打开当前音乐"))
                print("PASS: \(provider.name) connects in the companion and displays current metadata and decoded artwork")
                mount(settings, size: settingsSize)
            }
            return
        }
        verifyAccessibilityMetadata()
        verifyMyGoSessionWatcher()
        func visibleProviders() -> Set<String> {
            let labels = Set((elements(window) + (window.contentView.map(elements) ?? [])).map(label))
            return labels.intersection(MusicProvider.allCases.map(\.name))
        }
        precondition(music.provider == .appleMusic && visibleProviders() == ["Apple Music", "播客"], "Uninstalled options must not appear")
        music.selectProvider(.mygoMusic)
        precondition(music.provider == .appleMusic, "Cannot select an uninstalled app")
        press("播客")
        precondition(music.provider == .podcasts && !music.connected)
        installed.formUnion([.spotify, .mygoMusic]); music.refreshInstalledApplications(); settle()
        precondition(visibleProviders() == Set(MusicProvider.allCases.map(\.name)))
        press("MyGo Music")
        precondition(music.provider == .mygoMusic && !music.connected)
        installed.remove(.mygoMusic); music.refreshInstalledApplications(); settle()
        precondition(music.provider == .appleMusic && !visibleProviders().contains("MyGo Music"))
        press("Spotify")
        precondition(music.provider == .spotify && opened == 0 && !music.connected)
        music.setVisible(true)
        mount(NotchView(model: model, preferences: prefs, music: music, market: nil, geometry: geometry, write: {}, settings: {}), size: geometry.size)
        press("连接 Spotify")
        precondition(music.connected && opened == 1 && music.snapshot.title == "试听曲目" && music.snapshot.artist == "测试艺人")
        for _ in 0..<100 {
            if music.artwork != nil { break }
            RunLoop.main.run(until: Date().addingTimeInterval(0.015))
        }
        guard let cover = music.artwork else { fatalError("Spotify artwork did not load") }
        let requests = executor.commands.filter { $0 == .artwork }.count
        music.setVisible(false)
        mount(settings, size: settingsSize)
        music.setVisible(true)
        mount(NotchView(model: model, preferences: prefs, music: music, market: nil, geometry: geometry, write: {}, settings: {}), size: geometry.size)
        precondition(music.artwork === cover && executor.commands.filter { $0 == .artwork }.count == requests,
                     "Returning to the companion must reuse the same track's artwork")
        precondition(!elements(window).map { label($0) }.contains("更换播放列表与播放模式"))
        press("下一首")
        press("上一首")
        press("播放或暂停")
        precondition(!music.snapshot.playing)
        mount(NotchExpandedPanel(model: model, preferences: prefs, music: music, market: nil, write: {}, settings: {}, close: {}), size: NSSize(width: 440, height: 32))
        press("播放或暂停")
        precondition(music.snapshot.playing)
        precondition(!elements(window).map { label($0) }.contains("更换播放列表与播放模式"))
        let controls = executor.commands.filter { [.previous, .next, .playPause].contains($0) }
        precondition(controls == [.next, .previous, .playPause, .playPause])
        mount(settings, size: settingsSize)
        press("Apple Music")
        precondition(music.provider == .appleMusic && !music.connected && music.artwork == nil)
        print("PASS: native icon options reflect installations, selection falls back after removal, explicit Spotify connect, artwork reuse and both companion layouts")

        installed.insert(.mygoMusic)
        music.refreshInstalledApplications(); settle()
        press("MyGo Music")
        mount(NotchView(model: model, preferences: prefs, music: music, market: nil, geometry: geometry,
                        write: {}, settings: {}), size: geometry.size)
        press("连接 MyGo Music")
        precondition(music.artwork != nil && music.snapshot.trackID == "old")
        press("下一首")
        precondition(music.artwork == nil, "A stale MyGo session must not bring back the previous cover")
        precondition(elements(window).map(label).contains("等待 MyGo 数据"))
        press("上一首")
        precondition(music.artwork == nil && elements(window).map(label).contains("等待 MyGo 数据"))
        mygo.trackID = "new"
        press("播放或暂停")
        precondition(music.artwork != nil && music.snapshot.trackID == "new")
        precondition(!elements(window).map(label).contains("等待 MyGo 数据"))
        mount(NotchExpandedPanel(model: model, preferences: prefs, music: music, market: nil,
                                 write: {}, settings: {}, close: {}), size: NSSize(width: 440, height: 32))
        press("下一首")
        precondition(music.artwork == nil && elements(window).map(label).contains("等待 MyGo 数据"))
        mount(settings, size: settingsSize)
        press("Apple Music")
        precondition(!music.connected && music.artwork == nil)
        print("PASS: both companion layouts hide stale MyGo artwork after skipping, keep waiting across repeats, and show the newly identified track")
    }

    private static func verifyAccessibilityMetadata() {
        let queue = """
            [{"id":"a","name":"Other","source":"a"},
             {"id":"b","name":"Current","source":"b","artists":[{"name":"One"},{"name":"Two"}],
              "album":{"imageUrl":"https://images.example.com/%7Bsize%7D.jpg"}}]
            """
        func track(order: String, at: Int) -> MyGoTrack? {
            MyGoTrack.current(in: Data("{\"queue\":\(queue),\"order\":\(order),\"at\":\(at)}".utf8))
        }
        let current = track(order: "[1,0]", at: 0)
        precondition(current?.name == "Current" && current?.artist == "One, Two")
        precondition(current?.cover?.absoluteString == "https://images.example.com/120.jpg")
        precondition(track(order: "[1,0]", at: 1)?.identity != current?.identity)
        precondition(track(order: "[9,0]", at: 0) == nil && track(order: "[]", at: -1) == nil)
        precondition(MyGoTrack.current(in: Data("{".utf8)) == nil)
        for url in ["file:///tmp/x", "http://example.com/x", "https://127.0.0.1/x", "https://p.local/x", "https://u:p@example.com/x"] {
            precondition(AccessibleMusicCover.webURL(url) == nil)
        }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        var database: OpaquePointer?
        precondition(sqlite3_open(url.path, &database) == SQLITE_OK)
        let sql = """
            CREATE TABLE ZMTPODCAST (Z_PK INTEGER, ZTITLE TEXT, ZARTWORKTEMPLATEURL TEXT, ZIMAGEURL TEXT);
            CREATE TABLE ZMTEPISODE (ZPODCAST INTEGER, ZTITLE TEXT, ZCLEANEDTITLE TEXT, ZARTWORKTEMPLATEURL TEXT);
            INSERT INTO ZMTPODCAST VALUES (1,'Show','https://is1-ssl.mzstatic.com/show/{w}x{h}bb.{f}',NULL),
              (2,'Other Show',NULL,'https://is2-ssl.mzstatic.com/other.jpg');
            INSERT INTO ZMTEPISODE VALUES (1,'It''s live','Live','https://is1-ssl.mzstatic.com/episode/{w}x{h}bb.{f}'),
              (2,'Repeated',NULL,NULL),(1,'Repeated',NULL,NULL),
              (2,'Untrusted',NULL,'https://mzstatic.com.example.com/wrong.jpg');
            """
        precondition(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(database)
        let expected = ["https://is1-ssl.mzstatic.com/episode/120x120bb.jpg", "https://is1-ssl.mzstatic.com/show/120x120bb.jpg"]
        precondition(PodcastArtwork.covers(title: "It's live", subtitle: "42 分钟", in: url).map(\.absoluteString) == expected)
        precondition(PodcastArtwork.covers(title: "Live", subtitle: "", in: url).map(\.absoluteString) == expected)
        precondition(PodcastArtwork.covers(title: "Repeated", subtitle: "", in: url).isEmpty)
        precondition(PodcastArtwork.covers(title: "Repeated", subtitle: "Other Show", in: url).map(\.absoluteString) == ["https://is2-ssl.mzstatic.com/other.jpg"])
        precondition(PodcastArtwork.covers(title: "Untrusted", subtitle: "", in: url).count == 1)
        precondition(PodcastArtwork.covers(title: "Missing", subtitle: "", in: url).isEmpty)
        print("PASS: MyGo shuffled session and cover URL; Podcasts episode/show covers and ambiguous or missing matches")
    }

    @MainActor private static func verifyMyGoSessionWatcher() {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! manager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: directory) }
        let file = directory.appendingPathComponent("session.json")
        let partial = directory.appendingPathComponent("session.json.part")
        var received: [String] = []
        var watcher = MyGoSessionWatcher(url: file) {
            if let title = MyGoTrack.current(in: file)?.name { received.append(title) }
        }
        precondition(watcher != nil)
        for title in ["First", "Second"] {
            let session = Data(#"{"queue":[{"id":"id","name":"\#(title)"}],"order":[0],"at":0}"#.utf8)
            try! session.write(to: partial)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            precondition(!received.contains(title), "A partial write must not publish a track")
            let start = ProcessInfo.processInfo.systemUptime
            precondition(rename(partial.path, file.path) == 0)
            while received.last != title, ProcessInfo.processInfo.systemUptime - start < 1 {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            precondition(received.last == title, "Atomic session replacement was missed")
            print("PASS: MyGo session replacement observed in \(Int((ProcessInfo.processInfo.systemUptime - start) * 1000)) ms")
        }
        precondition(received == ["First", "Second"])
        watcher = nil
        let third = Data(#"{"queue":[{"id":"id","name":"Third"}],"order":[0],"at":0}"#.utf8)
        try! third.write(to: file, options: .atomic)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        precondition(received.count == 2)
    }
}

@MainActor private final class ProbeMyGoExecutor: MusicExecuting {
    var trackID = "old"

    func execute(_ command: MusicCommand) async throws -> Data {
        switch command {
        case .status:
            return try JSONEncoder().encode(MusicSnapshot(running: true, playing: true,
                title: "同名歌曲", artist: "测试歌手", trackID: trackID))
        case .artwork:
            return Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGO4GlP9HwAGYgKsCcIPNAAAAABJRU5ErkJggg==")!
        default:
            return Data()
        }
    }
}

@MainActor private final class ProbeSpotifyExecutor: MusicExecuting {
    private(set) var commands: [MusicCommand] = []
    private var playing = true

    func execute(_ command: MusicCommand) async throws -> Data {
        commands.append(command)
        switch command {
        case .status:
            return try JSONEncoder().encode(MusicSnapshot(running: true, playing: playing, title: "试听曲目", artist: "测试艺人"))
        case .artwork:
            return Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGO4GlP9HwAGYgKsCcIPNAAAAABJRU5ErkJggg==")!
        case .playPause:
            playing.toggle()
        default: break
        }
        return Data()
    }
}
