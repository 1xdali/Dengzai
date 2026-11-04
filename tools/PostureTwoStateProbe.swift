import AppKit
import SwiftUI

@main struct PostureTwoStateProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "dengzai-two-state-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let model = ClockModel(defaults: defaults)
        model.workIntervalMinutes = 1; model.activityIntervalMinutes = 1
        let now = Date(); model.date = now; model.sessionStart = now.addingTimeInterval(-61)
        model.postureEnabled = false
        func render<V: View>(_ view: V, name: String) throws -> NSSize {
            let host = NSHostingView(rootView: view)
            let size = host.fittingSize
            host.frame = NSRect(origin:.zero,size:size)
            let window = NSWindow(contentRect:NSRect(origin:NSPoint(x:-2000,y:-2000),size:size),styleMask:[.borderless],backing:.buffered,defer:false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
            RunLoop.main.run(until:Date().addingTimeInterval(0.05)); host.layoutSubtreeIfNeeded()
            if let bitmap = host.bitmapImageRepForCachingDisplay(in:host.bounds) {
                host.cacheDisplay(in:host.bounds,to:bitmap)
                try bitmap.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:".build/two-state-\(name).png"))
            }
            window.orderOut(nil)
            return size
        }
        func clock(_ name: String) throws -> NSSize { try render(ClockModeView(model:model,write:{},settings:{}),name:name) }
        let base = try clock("work")
        let offPanel = try render(PosturePanel(model:model,close:{}),name:"panel-off")
        let started = model.sessionStart
        model.postureEnabled = true
        _ = model.consumePostureReminder(at:now)
        precondition(model.postureDue && !model.isStanding && model.sessionStart == started)
        let workDue = try clock("work-due")
        let onPanel = try render(PosturePanel(model:model,close:{}),name:"panel-on")
        precondition(abs(base.height-workDue.height)<0.5 && abs(base.width-workDue.width)<0.5)
        precondition(abs(offPanel.height-onPanel.height)<0.5 && abs(offPanel.width-onPanel.width)<0.5, "Reminder switch cannot alter panel geometry")
        model.togglePosture(at:now)
        model.date = now.addingTimeInterval(61)
        _ = model.consumePostureReminder(at:model.date)
        precondition(model.postureDue && model.isStanding && model.postureReminderText == "继续工作")
        let activeDue = try clock("activity-due")
        precondition(abs(base.height-activeDue.height)<0.5)
        model.postureEnabled = false
        precondition(model.isStanding && !model.postureDue)
        _ = try render(PosturePanel(model:model,close:{}),name:"panel-activity-off")
        print("PASS: two-state main-time takeover and restoration; reminder switch preserves clock/panel geometry and activity phase")
        print("Panel: \(Int(onPanel.width))×\(Int(onPanel.height)); clock: \(base.width)×\(base.height)")
    }
}
