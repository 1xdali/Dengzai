import AppKit
import SwiftUI

@main struct FocusTimerPanelProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "dengzai-timer-preview-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let model = ClockModel(defaults: defaults)
        for state in ["ready", "focus", "stopwatch"] {
            if state == "focus" { model.startFocus(minutes: 25); model.date = Date().addingTimeInterval(123); model.updateFocus(at: model.date) }
            if state == "stopwatch" { model.stopFocus(); model.startStopwatch(); model.updateStopwatch(at: Date().addingTimeInterval(84)) }
            let host = NSHostingView(rootView: FocusTimerPanel(model: model, close: {}))
            let size = host.fittingSize
            precondition(abs(size.width - 228) < 1 && size.height < 260)
            host.frame = NSRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -2000, y: -2000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host; window.orderFront(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            host.layoutSubtreeIfNeeded()
            guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { fatalError("Missing preview bitmap") }
            host.cacheDisplay(in: host.bounds, to: bitmap)
            guard let data = bitmap.representation(using: .png, properties: [:]) else { fatalError("Missing PNG") }
            try data.write(to: URL(fileURLWithPath: ".build/focus-panel-\(state).png"))
            window.orderOut(nil)
            print("PASS: \(state) panel \(Int(size.width))×\(Int(size.height))")
        }
        if CommandLine.arguments.contains("--focus-only") { return }
        for state in ["off", "due", "standing", "reward"] {
            model.postureEnabled = state != "off"
            if state == "due" {
                model.sessionStart = Date().addingTimeInterval(-3601)
                _ = model.consumePostureReminder(at: Date()); model.updateElapsed()
            }
            if state == "standing" || state == "reward" { model.togglePosture() }
            if state == "reward" {
                model.date = Date().addingTimeInterval(125)
                _ = model.consumePostureReminder(at: model.date); model.updateElapsed(at: model.date)
            }
            let host = NSHostingView(rootView: PosturePanel(model: model, close: {}))
            let size = host.fittingSize
            precondition(abs(size.width - 228) < 1 && size.height < 340)
            host.frame = NSRect(origin: .zero, size: size); host.layoutSubtreeIfNeeded()
            if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: ".build/posture-\(state).png"))
            }
            print("PASS: posture \(state) \(Int(size.width))×\(Int(size.height))")
        }
    }
}
