import AppKit
import SwiftUI
import Combine

@main struct ExpandableNotchProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "expandable-notch-" + UUID().uuidString
        let d = UserDefaults(suiteName: domain)!
        defer { d.removePersistentDomain(forName: domain) }
        let prefs = NotchPreferences(defaults: d), model = ClockModel(defaults: d)
        precondition(!prefs.allowsExpansion)
        prefs.allowsExpansion = true
        precondition(NotchPreferences(defaults: d).allowsExpansion)
        let market = MarketStore(defaults: d, provider: ExpansionMarket())
        market.setVisible(true)
        defer { market.setVisible(false) }
        let music = AppleMusicStore(executor: ExpansionMusic(), openMusic: {})
        music.setVisible(true); music.connect()
        func wait(_ seconds: Double = 0.25) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        wait()
        let layout = NotchGeometry.metrics(width: 1512,cameraGap:180,safeTop:37,menuHeight:24,showsMusic:true,showsMarket:true,showsSeconds:true,expandable:true)
        let fixed = NotchGeometry.metrics(width:1512,cameraGap:180,safeTop:37,menuHeight:24,showsMusic:true,showsMarket:true,showsSeconds:true)
        precondition(layout.size.width < fixed.size.width - 150)
        let screen = NSScreen.main!.frame
        let parent = DengzaiPanel(contentRect:layout.frame(on:screen),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        parent.isReleasedWhenClosed=false; parent.level = NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue+1)
        let expansion = NotchExpansionState()
        func mount() -> NSView {
        let geometry = layout.expanded(expansion.expanded)
        parent.setFrame(geometry.frame(on: screen), display: true)
        let host = NSHostingView(rootView:NotchPresentationView(model:model,preferences:prefs,music:music,market:market,geometry:geometry,expansion:expansion,write:{},settings:{}).ignoresSafeArea())
        if #available(macOS 13.3, *) { host.safeAreaRegions=[] }
        parent.contentView=host
        return host
        }
        let host = mount()
        let subscription = expansion.$expanded.dropFirst().sink { _ in DispatchQueue.main.async { _ = mount() } }
        defer { subscription.cancel() }
        parent.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true); wait()
        func click(_ window:NSWindow,_ point:NSPoint) {
            for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
                NSApp.postEvent(NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!,atStart:false)
            }
            let until=Date().addingTimeInterval(0.25)
            while let event=NSApp.nextEvent(matching:.any,until:until,inMode:.default,dequeue:true){NSApp.sendEvent(event)}
        }
        func capture(_ view:NSView,_ name:String) throws {
            view.layoutSubtreeIfNeeded();view.needsDisplay=true;view.displayIfNeeded()
            if let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds) {
                view.cacheDisplay(in:view.bounds,to:bitmap)
                try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/"+name+".png"))
            }
        }
        try capture(host,"expandable-compact")
        precondition((parent.childWindows ?? []).isEmpty)
        click(parent,NSPoint(x:parent.frame.width/2,y:layout.height/2));wait()
        precondition(expansion.expanded)
        precondition((parent.childWindows ?? []).isEmpty)
        precondition(parent.frame.height == layout.height + 32)
        precondition(parent.frame.width == layout.expanded(true).size.width)
        try capture(parent.contentView!,"expandable-panel")
        let outside = NSWindow(contentRect:NSRect(x:screen.minX+20,y:screen.midY,width:70,height:70),styleMask:[.borderless],backing:.buffered,defer:false)
        outside.isReleasedWhenClosed=false;outside.orderFrontRegardless()
        NotificationCenter.default.post(name:NSMenu.didBeginTrackingNotification,object:NSMenu())
        click(outside,NSPoint(x:20,y:20));precondition(expansion.expanded,"Menu tracking cannot close the expansion")
        NotificationCenter.default.post(name:NSMenu.didEndTrackingNotification,object:NSMenu())
        click(outside,NSPoint(x:20,y:20));precondition(!expansion.expanded)
        parent.makeKeyAndOrderFront(nil);click(parent,NSPoint(x:parent.frame.width/2,y:layout.height/2));wait()
        precondition(expansion.expanded)
        let escape = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:parent.windowNumber,context:nil,characters:"\u{1b}",charactersIgnoringModifiers:"\u{1b}",isARepeat:false,keyCode:53)!
        NSApp.sendEvent(escape);wait()
        precondition(!expansion.expanded)
        outside.orderOut(nil);parent.orderOut(nil);music.setVisible(false)
        print("PASS: opt-in persistence, compact geometry, native click expansion, unified window, menu-safe outside dismissal and Esc")
    }
}
private struct ExpansionMusic: MusicExecuting {
    func execute(_ command:MusicCommand) async throws -> Data {
        switch command {
        case .status:return Data(#"{"running":true,"playing":true,"title":"我爱你","artist":"王菲"}"#.utf8)
        case .playlists:return Data(#"[{"id":"favorite","name":"喜欢的音乐"}]"#.utf8)
        default:return Data("{}".utf8)
        }
    }
}

private struct ExpansionMarket: MarketDataProviding {
    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset,MarketQuote)->Void) async throws {
        receive(.btc,MarketQuote(price:78646,changePercent:0.5,time:Date()))
        try await Task.sleep(nanoseconds:60_000_000_000)
    }
}
