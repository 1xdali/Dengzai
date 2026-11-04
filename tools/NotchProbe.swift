import AppKit
import SwiftUI

@main struct NotchProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let playlists = try MusicPlaylist.decodeSelectable(Data(#"[{"id":"system","name":"音乐","kind":"Music"},{"id":"mine","name":"音乐","kind":"none"},{"id":"folder","name":"分类","kind":"folder"},{"id":"genius","name":"Genius Mix","kind":"Genius"},{"id":"library","name":"资料库","kind":"Library"}]"#.utf8))
        precondition(Set(playlists.map(\.id)) == Set(["mine", "genius"]), "Filter types, preserving a custom playlist called Music")

        let sampleDate = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 4, hour: 23, minute: 59, second: 7))!
        precondition(NotchTimeDisplay.text(date: sampleDate, use24Hour: true, showsSeconds: false) == "23:59")
        precondition(NotchTimeDisplay.text(date: sampleDate, use24Hour: true, showsSeconds: true) == "23:59:07")
        precondition(NotchTimeDisplay.text(date: sampleDate, use24Hour: false, showsSeconds: false) == "11:59 PM")
        precondition(NotchTimeDisplay.text(date: sampleDate, use24Hour: false, showsSeconds: true) == "11:59:07 PM")
        precondition(SongMarqueeMotion.offset(elapsed: 0.5, distance: 96) == 0)
        precondition(SongMarqueeMotion.offset(elapsed: 2.6, distance: 96) == 48)
        precondition(SongMarqueeMotion.offset(elapsed: 5, distance: 96) == 96)
        precondition(SongMarqueeMotion.offset(elapsed: 8, distance: 96) == 48)
        precondition(SongMarqueeMotion.offset(elapsed: 10, distance: 96) == 0)
        precondition(SongMarqueeMotion.offset(elapsed: 100, distance: 0) == 0)

        let domain = "notch-probe-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let pref = NotchPreferences(defaults: defaults), model = ClockModel(defaults: defaults)
        let music = AppleMusicStore(executor: ProbeMusic(), openMusic: {})
        music.setVisible(true)
        defer { music.setVisible(false) }
        music.connect()
        for _ in 0..<100 { if !music.busy { break }; RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        let market = MarketStore(defaults: defaults, provider: ProbeMarkets())
        market.setVisible(true)
        defer { market.setVisible(false) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        let geometry = NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 24, showsMusic: true, showsMarket: true, showsSeconds: true)
        let noCamera = NotchGeometry.metrics(width: 1920, cameraGap: 180, safeTop: 0, menuHeight: 24, showsMusic: true, showsMarket: true, showsSeconds: true)
        precondition(geometry.gap == 180 && geometry.height == 37 && noCamera.gap == 0 && noCamera.height == 32)
        precondition(abs(geometry.frame(on: NSRect(x: 0, y: 0, width: 1512, height: 982)).minX + geometry.wing + geometry.gap / 2 - 756) < 1)
        precondition(NotchMinuteColor.index(at: Date(timeIntervalSince1970: 6000)) == NotchMinuteColor.index(at: Date(timeIntervalSince1970: 6059)))
        precondition(NotchMinuteColor.index(at: Date(timeIntervalSince1970: 6000)) != NotchMinuteColor.index(at: Date(timeIntervalSince1970: 6060)))
        let host = NSHostingView(rootView: NotchView(model: model, preferences: pref, music: music, market: market, geometry: geometry, write: {}, settings: {}))
        let window = NSPanel(contentRect: NSRect(x: 100,y: 300,width: geometry.size.width,height: geometry.height),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.15)); host.layoutSubtreeIfNeeded() }
        func capture(_ name: String) throws {
            wait(); guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { fatalError("bitmap") }
            host.needsDisplay = true; host.displayIfNeeded()
            host.cacheDisplay(in: host.bounds,to:bitmap)
            try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/"+name+".png"))
        }
        for _ in 0..<50 { if music.artwork != nil { break }; RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        precondition(music.artwork != nil, "Music artwork must decode")
        try capture("notch-native")
        let renderer = ImageRenderer(content: host.rootView)
        renderer.scale = 2
        if let cg = renderer.cgImage { try NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/notch-render.png")) }
        precondition(host.fittingSize == geometry.size)
        // Exercise all display combinations, including the widest 12-hour readout.
        model.use24Hour = false
        for safeTop: CGFloat in [0, 37] {
            for showMusic in [false, true] {
                for showMarket in [false, true] {
                    pref.showsMusic = showMusic; pref.showsMarket = showMarket
                    let layout = NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: safeTop, menuHeight: 24, showsMusic: showMusic, showsMarket: showMarket, showsSeconds: true)
                    let sample = NSHostingView(rootView: NotchView(model: model, preferences: pref, music: music, market: market, geometry: layout, write: {}, settings: {}))
                    let preview = NSPanel(contentRect: NSRect(origin: NSPoint(x: 100, y: 300), size: layout.size), styleMask: [.borderless], backing: .buffered, defer: false)
                    preview.isReleasedWhenClosed = false; preview.contentView = sample; preview.orderFrontRegardless()
                    RunLoop.main.run(until: Date().addingTimeInterval(0.1)); sample.layoutSubtreeIfNeeded()
                    precondition(sample.fittingSize == layout.size)
                    precondition((layout.rightWing ?? 0) >= (showMusic ? 310 : 184), "Controls require breathing room")
                    if !showMusic {
                        precondition(layout.wing >= (showMarket ? 240 : 128), "Price and pixel clock need independent padding")
                        sample.needsDisplay = true; sample.displayIfNeeded()
                        if let bitmap = sample.bitmapImageRepForCachingDisplay(in: sample.bounds) {
                            sample.cacheDisplay(in: sample.bounds, to: bitmap)
                            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/notch-no-music-" + String(Int(safeTop)) + "-" + String(showMarket) + ".png"))
                        }
                    }
                    preview.orderOut(nil)
                }
            }
        }
        pref.showsMusic = true; pref.showsMarket = true

        pref.showsMarket = false; pref.showsMusic = false; wait()
        precondition(host.fittingSize == geometry.size)
        model.startFocus(minutes:25); try capture("notch-focus")
        precondition(host.fittingSize.height == geometry.height)
        let feedback = FeedbackToastPresenter(); feedback.show("起来活动",below:window,accent:.mint)
        precondition(feedback.panel!.frame.maxY < window.frame.minY)
        feedback.hide()
        let anchor = PanelAnchorView(frame: NSRect(x: 710, y: 0, width: 25, height: 22))
        host.addSubview(anchor)
        if let area = window.screen?.visibleFrame { window.setFrameOrigin(NSPoint(x: window.frame.minX, y: area.maxY - geometry.height - 4)) }
        let coordinator = ArrowlessControlPanel.Coordinator()
        window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        for selection in [ClockControlPanel.timer, .sitting] {
            coordinator.update(anchor: anchor, selection: selection, content: AnyView(selection == .timer ? AnyView(FocusTimerPanel(model: model, close: {})) : AnyView(PosturePanel(model: model, close: {}))), placement: .anchor)
            wait()
            guard let panel = window.childWindows?.first else { fatalError("Missing anchored panel") }
            precondition(abs(panel.frame.midX - (window.frame.minX + 722.5)) < 1)
            precondition(panel.frame.maxY <= window.frame.minY - 7)
            precondition(panel.level == window.level)
        }
        coordinator.close(notify: false); window.orderOut(nil)
        // Integrate actual app route without launching another instance or touching Music.
        let shared = NotchPreferences.shared, old = shared.enabled
        defer { shared.enabled = old }
        let app = AppDelegate(clockModel:model, market:market)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:directory) }
        app.store = NoteStore(directory:directory,targetDefaults:defaults,readToken:{""})
        app.window = DengzaiPanel(contentRect:NSRect(x:300,y:200,width:360,height:420),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        app.window.isReleasedWhenClosed = false; app.window.delegate = app
        app.noteHost = app.makeNotebookHost(surface:.editor); app.clockHost = app.makeClockHost()
        app.noteFrame = NSRect(x: 125, y: 180, width: 360, height: 420)
        shared.enabled = true; app.applyMode(); wait()
        precondition(app.renderedNotch && !(app.window as! DengzaiPanel).filtersClockClicks)
        let screen = app.window.screen ?? NSScreen.main!
        precondition(abs(app.window.frame.maxY-screen.frame.maxY)<1)
        app.modes.showText(app.store); app.applyMode(); wait()
        precondition(abs(app.window.frame.minX - 125) < 1 && abs(app.window.frame.minY - 180) < 1, "Editor must restore its previous position")
        app.modes.showClock(app.store); app.applyMode(); wait()
        app.modes.openSettings(app.store,tab:.clock); app.applyMode(); wait()
        precondition(app.modes.mode == .text && app.store.showSettings)
        if let view = app.window.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/notch-settings.png"))
        }
        app.modes.closeSettings(app.store); app.applyMode(); wait()
        precondition(app.modes.mode == .clock && app.renderedNotch)
        shared.enabled = false; app.applyMode(); wait()
        precondition(!app.renderedNotch && (app.window as! DengzaiPanel).filtersClockClicks)
        if let view = app.window.contentView {
            view.needsDisplay = true; view.displayIfNeeded()
            if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: bitmap)
                try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/clock-mode-jump.png"))
            }
        }
        market.asset = .eth
        model.togglePosture()
        wait()
        if let view = app.window.contentView {
            view.needsDisplay = true; view.displayIfNeeded()
            if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: bitmap)
                try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/eth-posture-color.png"))
            }
        }
        app.window.orderOut(nil)
        print("PASS: 12/24-hour and seconds formats, marquee endpoints, native Notch fixed geometry, music visibility, focus, toast, classic settings route and classic-clock restoration")
    }
}
private struct ProbeMusic: MusicExecuting {
    func execute(_ command:MusicCommand) async throws -> Data {
        if case .artwork = command {
            return Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGO4GlP9HwAGYgKsCcIPNAAAAABJRU5ErkJggg==")!
        }
        return Data(({
            switch command {
            case .artwork: return ""
            case .status:return #"{"running":true,"playing":true,"title":"七里香","artist":"周杰伦"}"#
            case .playlists:return #"[{"id":"A","name":"喜欢的音乐"}]"#
            default:return "{}"
            }
        }()).utf8)
    }
}

private struct ProbeMarkets: MarketDataProviding {
    func stream(receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        receive(.btc, MarketQuote(price: 68432.5, changePercent: 2.41, time: Date()))
        try await Task.sleep(nanoseconds: 60_000_000_000)
    }
}
