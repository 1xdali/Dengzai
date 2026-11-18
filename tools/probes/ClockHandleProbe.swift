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
        precondition(expanded.fittingSize.height - size.height >= 20, "Disabled market must not reserve an icon row")
        let window = DengzaiPanel(contentRect: NSRect(origin: NSPoint(x: 300, y: 300), size: size), styleMask: [.borderless,.nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.filtersClockClicks = true
        window.contentView = compact; window.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        compact.layoutSubtreeIfNeeded(); compact.needsDisplay = true; compact.displayIfNeeded()
        if let bitmap = compact.bitmapImageRepForCachingDisplay(in: compact.bounds) {
            compact.cacheDisplay(in: compact.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/clock-handle.png"))
        }
        // The former compact handle no longer exists. Pointer ownership is
        // covered by MarketLayoutProbe against every current action region.
        window.orderOut(nil)
        print("PASS: instrument dimensions and optional ticker layout")
    }
}
