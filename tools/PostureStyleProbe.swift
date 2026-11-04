import AppKit
import SwiftUI

@main struct PostureStyleProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "dengzai-posture-style-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:domain)!
        defer { defaults.removePersistentDomain(forName:domain) }
        let model = ClockModel(defaults:defaults)
        model.sessionStart = Date().addingTimeInterval(-711); model.date = Date()
        for (name, scheme, appearance) in [("light",ColorScheme.light,NSAppearance.Name.aqua),("dark",.dark,.darkAqua)] {
            let host = NSHostingView(rootView:PosturePanel(model:model,close:{}).environment(\.colorScheme,scheme))
            let size = host.fittingSize
            precondition(abs(size.width-228)<1 && size.height<360)
            let window = NSWindow(contentRect:NSRect(origin:NSPoint(x:-2000,y:-2000),size:size),styleMask:[.borderless],backing:.buffered,defer:false)
            window.isReleasedWhenClosed=false; window.appearance=NSAppearance(named:appearance)
            window.contentView=host; window.orderFront(nil)
            RunLoop.main.run(until:Date().addingTimeInterval(0.1)); host.layoutSubtreeIfNeeded()
            if let bitmap=host.bitmapImageRepForCachingDisplay(in:host.bounds) {
                host.cacheDisplay(in:host.bounds,to:bitmap)
                try bitmap.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:".build/posture-flat-\(name).png"))
            }
            window.orderOut(nil)
            print("PASS: \(name) flat posture panel \(Int(size.width))×\(Int(size.height))")
        }
    }
}
