import AppKit
import SwiftUI

/// Compile with all Sources and WINDOW_TRANSITION_TEST; never constructs AppDelegate.
@main struct FloatingWindowLifecycleProbe {
    @MainActor static var assertions = 0
    @MainActor static var failures = 0
    final class Counts: NSObject {
        var flight = 0; var time = 0
        @objc func openedFlight(_ notification: Notification) { flight += 1 }
        @objc func openedTime(_ notification: Notification) { time += 1 }
    }
    @MainActor static func check(_ value: @autoclosure () -> Bool, _ label: String) {
        assertions += 1
        if !value() { failures += 1; print("FAIL: \(label)") }
    }
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("floating-lifecycle-" + UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        let suite = "floating-lifecycle-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        // Only the uninjected Notch gate uses its real suite. Restore absence as well as value.
        let notchDefaults = UserDefaults(suiteName:"local.dali.dengzai.Notch")!
        let savedEnabled = notchDefaults.object(forKey:"enabled")
        let prefs = NotchPreferences.shared
        let savedSide = HissoryDockState.shared.side
        let savedController = HissoryDockState.shared.controller
        let savedAnchor = HissoryDockState.shared.notchFrame
        defer {
            prefs.enabled = savedEnabled as? Bool ?? false
            if let savedEnabled { notchDefaults.set(savedEnabled,forKey:"enabled") }
            else { notchDefaults.removeObject(forKey:"enabled") }
            HissoryDockState.shared.side = savedSide
            HissoryDockState.shared.controller = savedController
            HissoryDockState.shared.notchFrame = savedAnchor
            defaults.removePersistentDomain(forName:suite)
            try? FileManager.default.removeItem(at:root)
        }
        let flights = FlightStore(directory:root.appendingPathComponent("flights"))
        flights.finishHistoryLoad()
        let tracker = HissoryTracker(directory:root.appendingPathComponent("history"),legacyFile:root.appendingPathComponent("absent-legacy.json"))
        tracker.finishHistoryLoad()
        let model = ClockModel(defaults:defaults)
        let flight = FlightWindowController(defaults:defaults)
        let time = HissorySidebarController(model:model,tracker:tracker,flights:flights,defaults:defaults)
        // stop() calls tracker.tick() even when start() was never called. Avoid it:
        // no timer/activation observers exist, so order out and unregister directly.
        defer {
            flight.hide()
            time.setClockVisible(false,screen:NSScreen.main)
            NotificationCenter.default.removeObserver(time)
        }
        let counts = Counts()
        let nc = NotificationCenter.default
        nc.addObserver(counts,selector:#selector(Counts.openedFlight(_:)),name:FlightWindowController.willShowFlight,object:nil)
        nc.addObserver(counts,selector:#selector(Counts.openedTime(_:)),name:FlightWindowController.willShowTime,object:nil)
        defer { nc.removeObserver(counts) }
        func showFlight() { flight.show(model:model,flights:flights,mapEnabled:false) }
        func opening(_ f:Int,_ t:Int,_ label:String,_ action:()->Void) {
            let before = (counts.flight,counts.time)
            action()
            check(counts.flight-before.0 == f && counts.time-before.1 == t,label + " notification counts/no recursion")
        }
        func state(_ f:Bool,_ d:Bool,_ s:Bool,_ label:String) {
            check((flight.panel?.isVisible ?? false) == f,label + " flight visibility")
            check(time.detail == d && time.summary == s,label + " detail/summary flags")
            check(time.expandedVisible == (d || s),label + " expanded native visibility")
            check(!(f && time.expandedVisible),label + " mutual exclusion")
        }
        prefs.enabled = true
        HissoryDockState.shared.side = .left
        time.setClockVisible(true,screen:NSScreen.main)
        opening(0,1,"side toggle") { time.toggle() }
        state(false,false,true,"side summary")
        let panel = NSApp.windows.first { $0.title == "时间浮窗 · 灯仔" }! as! ControlFloatingPanel
        let timeID = ObjectIdentifier(panel)
        check(panel.frame.size == HissoryDockGeometry.summarySize,"real side summary geometry")
        opening(0,0,"side summary Esc responder entry") { panel.cancelOperation(nil) }
        state(false,false,false,"side summary Esc")
        check(panel.isVisible && panel.frame.width == 26,"side Esc retains collapsed snake panel")
        opening(0,1,"side summary reopens") { time.toggle() }
        state(false,false,true,"side summary reopened")
        opening(0,1,"summary expand") { time.expand() }
        state(false,true,false,"side details")
        check(panel.frame.width == 260,"real detail geometry")
        opening(1,0,"flight replaces time") { showFlight() }
        state(true,false,false,"flight replaces detail")
        let flightID = ObjectIdentifier(flight.panel!)
        opening(0,0,"ordinary resign-active notification") {
            nc.post(name:NSApplication.didResignActiveNotification,object:NSApp)
        }
        state(true,false,false,"flight survives resign-active")
        opening(1,0,"repeat flight") { showFlight() }
        state(true,false,false,"repeat flight")
        check(ObjectIdentifier(flight.panel!) == flightID,"flight panel retained")
        opening(0,1,"time replaces flight") { time.toggle() }
        state(false,false,true,"summary replaces flight")
        opening(1,0,"flight replaces summary") { showFlight() }
        state(true,false,false,"flight replaces summary")
        opening(0,1,"expand replaces flight") { time.expand() }
        opening(0,1,"repeat expand") { time.expand() }
        state(false,true,false,"repeat expand")
        check(ObjectIdentifier(panel) == timeID,"time panel retained")
        opening(0,0,"time toggle collapse") { time.toggle() }
        state(false,false,false,"time collapsed")
        opening(1,0,"flight after time collapse") { showFlight() }
        state(true,false,false,"flight still opens")
        opening(0,0,"flight Esc responder entry") { flight.panel!.cancelOperation(nil) }
        state(false,false,false,"flight Esc")
        HissoryDockState.shared.side = .notch
        opening(0,1,"Notch toggle") { time.toggle() }
        state(false,true,false,"Notch direct details")
        opening(0,0,"time Esc responder entry") { panel.cancelOperation(nil) }
        state(false,false,false,"Notch Esc")
        check(!panel.isVisible,"collapsed Notch panel ordered out")
        opening(0,1,"Notch reopens") { time.toggle() }
        // A denied flight request must not collapse the open time panel.
        flight.setClockVisible(false)
        opening(0,0,"denied flight gate") { showFlight() }
        state(false,true,false,"denied flight preserves time")
        flight.setClockVisible(true)
        showFlight()
        time.setClockVisible(false,screen:NSScreen.main)
        opening(0,0,"denied time toggle") { time.toggle() }
        opening(0,0,"denied time expand") { time.expand() }
        check(flight.panel!.isVisible && !time.expandedVisible,"denied time preserves flight")
        time.setClockVisible(true,screen:NSScreen.main)
        state(true,false,false,"time gate restored without stale open")
        // Ordinary explicit hide retains flight host; reenable does not reopen it.
        opening(0,0,"ordinary flight hide") { flight.hide() }
        flight.setClockVisible(true)
        state(false,false,false,"hide stays hidden")
        showFlight()
        // Same visibility inputs used for app-hidden / non-clock / transition.
        flight.setClockVisible(false); time.setClockVisible(false,screen:NSScreen.main)
        check(!flight.panel!.isVisible && !panel.isVisible,"mode/app-hidden gates hide both native panels")
        flight.setClockVisible(true); time.setClockVisible(true,screen:NSScreen.main)
        state(false,false,false,"mode restored after flight")
        showFlight()
        state(true,false,false,"explicit flight after mode restore")
        time.expand()
        time.setClockVisible(false,screen:NSScreen.main)
        check(time.detail && !time.expandedVisible && !panel.isVisible,"time hidden retains detail intent")
        time.setClockVisible(true,screen:NSScreen.main)
        state(false,true,false,"existing time detail restores on visibility")
        // Exercise the real SwiftUI collapse button using native panel mouse events.
        opening(0,0,"native detail collapse button") { click(panel,x:230,top:22) }
        state(false,false,false,"native detail collapsed")
        showFlight()
        state(true,false,false,"flight after native collapse")
        // Repeated alternating calls catch stale flags or recursive toggle inversions.
        for index in 0..<12 {
            opening(0,1,"alternation \(index) time") { time.expand() }
            state(false,true,false,"alternation \(index) time")
            opening(1,0,"alternation \(index) flight") { showFlight() }
            state(true,false,false,"alternation \(index) flight")
        }
        check(ObjectIdentifier(panel) == timeID && ObjectIdentifier(flight.panel!) == flightID,"retained identities after all lifecycle paths")
        print("\(failures == 0 ? "PASS" : "FAIL"): \(assertions) assertions; \(failures) failures; willShowFlight=\(counts.flight), willShowTime=\(counts.time); isolated stores/defaults; sampling never started; maps disabled")
        if failures > 0 { throw NSError(domain:"FloatingWindowLifecycleProbe",code:failures) }
    }
    @MainActor static func click(_ panel:NSWindow,x:CGFloat,top:CGFloat) {
        RunLoop.main.run(until:Date().addingTimeInterval(0.2))
        for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
            panel.sendEvent(NSEvent.mouseEvent(with:type,location:NSPoint(x:x,y:panel.frame.height-top),modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:0)!)
        }
        RunLoop.main.run(until:Date().addingTimeInterval(0.2))
    }
}
