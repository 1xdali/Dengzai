import AppKit
import SwiftUI
@main struct NotchMarketClickProbe {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain="market-click-"+UUID().uuidString
        let defaults=UserDefaults(suiteName:domain)!
        defer { defaults.removePersistentDomain(forName:domain) }
        let market=MarketStore(defaults:defaults)
        var opened=0
        let host=NotchHostingView(rootView:NotchMarketView(store:market,open:{ opened += 1;return nil }).frame(width:120,height:32,alignment:.leading))
        let window=NSPanel(contentRect:NSRect(x:300,y:300,width:120,height:32),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false;window.contentView=host
        window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        RunLoop.main.run(until:Date().addingTimeInterval(0.1))
        // Icon centre, inter-item gap, price glyph, and empty vertical padding.
        for point in [NSPoint(x:8,y:16),NSPoint(x:21,y:16),NSPoint(x:28,y:16),NSPoint(x:8,y:5),NSPoint(x:8,y:27)] {
            let before=opened
            for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
                NSApp.postEvent(NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!,atStart:false)
            }
            let deadline=Date().addingTimeInterval(0.08)
            while let event=NSApp.nextEvent(matching:.any,until:deadline,inMode:.default,dequeue:true) { NSApp.sendEvent(event) }
            RunLoop.main.run(until:Date().addingTimeInterval(0.04))
            precondition(opened == before+1,"BTC click missed at \(point)")
        }
        window.orderOut(nil)
        print("PASS: native BTC clicks hit icon, gap, price and transparent top/bottom padding; mock opener only")
    }
}
