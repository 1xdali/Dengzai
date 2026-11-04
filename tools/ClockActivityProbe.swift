import AppKit
import SwiftUI

@main struct ClockActivityProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "dengzai-activity-probe-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let model = ClockModel(defaults: defaults)
        model.use24Hour = true
        var idleSize = NSSize.zero
        for state in CommandLine.arguments.contains("--interaction-only") ? [] : ["idle", "focus", "both", "stopwatch"] {
            if state == "focus" { model.startFocus(minutes: 25) }
            if state == "both" { model.startStopwatch(); model.updateStopwatch(at: Date().addingTimeInterval(83)) }
            if state == "stopwatch" { model.stopFocus() }
            let host = NSHostingView(rootView: ClockModeView(model: model, write: {}, settings: {}))
            let size = host.fittingSize
            if state == "idle" { idleSize = size }
            precondition(abs(size.height - idleSize.height) < 1, "Starting timers must not change clock height")
            host.frame = NSRect(origin: .zero, size: size); host.layoutSubtreeIfNeeded()
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: ".build/clock-activity-\(state).png"))
            }
            print("PASS: clock \(state) height \(size.height)")
        }
        if CommandLine.arguments.contains("--layout-only") { return }
        model.postureEnabled = true
        let mouse = NSEvent.mouseLocation
        let panel = DengzaiPanel(contentRect: NSRect(x: mouse.x-130, y: mouse.y-100, width: 260, height: 200), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false; panel.filtersClockClicks = true
        var opened = 0
        panel.contentView = NSHostingView(rootView: PostureControl(model: model, settings: { opened += 1 }).frame(width: 260, height: 200))
        panel.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        func click(_ right: Bool) {
            for type in right ? [NSEvent.EventType.rightMouseDown, .rightMouseUp] : [.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: NSPoint(x:130,y:100), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
                NSApp.postEvent(event, atStart: false)
            }
            let until = Date().addingTimeInterval(0.15)
            while let event = NSApp.nextEvent(matching: .any, until: until, inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
        }
        let started = model.sessionStart
        click(false)
        precondition(opened == 1 && !model.isStanding && model.sessionStart == started, "Click opens panel without switching or resetting")
        click(false)
        precondition(opened == 2 && !model.isStanding, "Repeated clicks never switch state")
        click(true)
        precondition(opened == 2 && !model.isStanding, "Right click has no posture action")
        model.togglePosture()
        let activityStarted = model.sessionStart
        click(false)
        precondition(opened == 3 && model.isStanding && model.sessionStart == activityStarted, "Click in activity only opens panel")
        panel.orderOut(nil)
        print("PASS: clicks only open panel in either state; right click has no action; timing is unchanged")
    }
}
