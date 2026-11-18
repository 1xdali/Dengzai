import AppKit
import SwiftUI
@main struct NotchMotionProbe {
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
        let top=app.window.frame.maxY
        let output=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent(".build/notch-motion")
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        for (phase,expanded) in [false,true,false].enumerated() {
            app.notchExpansion.expanded=expanded;app.applyMode()
            for step in 0..<18 {
                RunLoop.main.run(until:Date().addingTimeInterval(1.0/60))
                precondition(abs(app.window.frame.maxY-top)<1,"Top screen edge moved during animation")
                let host=app.window.contentView!
                host.layoutSubtreeIfNeeded();host.displayIfNeeded()
                if let bitmap=host.bitmapImageRepForCachingDisplay(in:host.bounds) {
                    host.cacheDisplay(in:host.bounds,to:bitmap)
                    try bitmap.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent("\(phase)-\(step).png"))
                }
            }
        }
        app.window.orderOut(nil)
        print("PASS: 54 live animation samples, screen top fixed; images saved for glyph-position inspection")
    }
}
