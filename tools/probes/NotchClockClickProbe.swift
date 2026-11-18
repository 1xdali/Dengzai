import AppKit
import SwiftUI
import Combine
@main struct NotchClockClickProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let prefs = NotchPreferences.shared
        let previous = (prefs.enabled,prefs.allowsExpansion,prefs.showsMarket,prefs.showsMusic)
        defer { prefs.enabled=previous.0;prefs.allowsExpansion=previous.1;prefs.showsMarket=previous.2;prefs.showsMusic=previous.3 }
        prefs.enabled=true;prefs.allowsExpansion=true;prefs.showsMarket=true;prefs.showsMusic=true
        let domain = "notch-motion-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:domain)!
        defer { defaults.removePersistentDomain(forName:domain) }
        let app = AppDelegate(clockModel:ClockModel(defaults:defaults))
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(domain)
        defer { try? FileManager.default.removeItem(at:directory) }
        app.store=NoteStore(directory:directory,readToken:{""})
        app.window=DengzaiPanel(contentRect:NSRect(x:300,y:300,width:360,height:80),styleMask:[.borderless,.resizable,.nonactivatingPanel],backing:.buffered,defer:false)
        app.window.isReleasedWhenClosed=false;app.window.delegate=app
        app.noteHost=NSView();app.clockHost=app.makeClockHost()
        app.modes.showClock(app.store);app.appliedMode = .clock
        app.applyMode();app.window.orderFrontRegardless()
        RunLoop.main.run(until:Date().addingTimeInterval(0.1))
        let prefChanges = prefs.objectWillChange.sink { app.scheduleModeUpdate(clockOnly:true) }
        let expansionChanges = app.notchExpansion.objectWillChange.sink { app.scheduleModeUpdate(clockOnly:true) }
        defer { prefChanges.cancel(); expansionChanges.cancel() }
        app.notchExpansion.expanded=true;app.applyMode()
        RunLoop.main.run(until:Date().addingTimeInterval(0.3))
        app.window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        let point=NSPoint(x:app.window.frame.width-64,y:19)
        for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
            NSApp.postEvent(NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:app.window.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!,atStart:false)
        }
        let deadline=Date().addingTimeInterval(0.5)
        while let event=NSApp.nextEvent(matching:.any,until:deadline,inMode:.default,dequeue:true) { NSApp.sendEvent(event) }
        RunLoop.main.run(until:Date().addingTimeInterval(0.3))
        precondition(!prefs.enabled,"Clock button did not exit Notch")
        precondition(!app.renderedNotch,"Classic clock did not mount")
        app.window.orderOut(nil)
        print("PASS: real classic-clock button click exits simple Notch and mounts classic clock")
    }
}
