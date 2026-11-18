import AppKit
import ApplicationServices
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
        var opened = 0
        let music = AppleMusicStore(openMusic: { fatalError("Spotify controls must not open Music") },
                                    defaults: defaults, spotifyExecutor: executor, openSpotify: { _ in opened += 1; return true })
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

        let settings = NotchDisplaySettingsCard(palette: .mono(.white), music: music)
        let settingsSize = NSSize(width: 490, height: 270)
        mount(settings, size: settingsSize)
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
        mount(NotchExpandedPanel(model: model, preferences: prefs, music: music, market: nil, activity: {}, write: {}, settings: {}, close: {}), size: NSSize(width: 440, height: 32))
        press("播放或暂停")
        precondition(music.snapshot.playing)
        precondition(!elements(window).map { label($0) }.contains("更换播放列表与播放模式"))
        let controls = executor.commands.filter { [.previous, .next, .playPause].contains($0) }
        precondition(controls == [.next, .previous, .playPause, .playPause])
        mount(settings, size: settingsSize)
        press("Apple Music")
        precondition(music.provider == .appleMusic && !music.connected && music.artwork == nil)
        print("PASS: native settings switch, explicit Spotify connect, artwork reuse after hiding, transport in both companion layouts, no Spotify playlist menu")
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
