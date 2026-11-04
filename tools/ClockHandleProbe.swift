import AppKit
import SwiftUI

@main struct ClockHandleProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "clock-handle-" + UUID().uuidString
        let d = UserDefaults(suiteName: domain)!
        defer { d.removePersistentDomain(forName: domain) }
        let model = ClockModel(defaults: d)
        let market = MarketStore(defaults: d)
        market.enabled = true // Never marked visible; no network connection.
        let expanded = NSHostingView(rootView: ClockModeView(model: model, market: market, write: {}, settings: {}))
        let compact = NSHostingView(rootView: ClockModeView(model: model, write: {}, settings: {}))
        let size = compact.fittingSize
        precondition(expanded.fittingSize.height - size.height >= 28, "Disabled market must not reserve an icon row")
        let window = DengzaiPanel(contentRect: NSRect(origin: NSPoint(x: 300, y: 300), size: size), styleMask: [.borderless,.nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.filtersClockClicks = true
        window.contentView = compact; window.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        compact.layoutSubtreeIfNeeded(); compact.needsDisplay = true; compact.displayIfNeeded()
        if let bitmap = compact.bitmapImageRepForCachingDisplay(in: compact.bounds) {
            compact.cacheDisplay(in: compact.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/clock-handle.png"))
        }
        let preferences = NotchPreferences.shared, old = preferences.enabled
        defer { preferences.enabled = old }
        preferences.enabled = false
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSApp.postEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: size.width / 2,y: size.height - 6),modifierFlags: [],timestamp: ProcessInfo.processInfo.systemUptime,windowNumber: window.windowNumber,context: nil,eventNumber: 0,clickCount: 1,pressure: 1)!,atStart: false)
        }
        let until = Date().addingTimeInterval(0.2)
        while let event = NSApp.nextEvent(matching: .any,until: until,inMode: .default,dequeue: true) { NSApp.sendEvent(event) }
        precondition(preferences.enabled, "Clicking the compact handle must select Notch")
        window.orderOut(nil)
        print("PASS: compact handle removes header row and native click selects Notch")
    }
}
