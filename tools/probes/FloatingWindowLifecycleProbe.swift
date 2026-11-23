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
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.finishLaunching()
        app.activate(ignoringOtherApps: true)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("floating-lifecycle-" + UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        let suite = "floating-lifecycle-" + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        let savedController = HissoryDockState.shared.controller
        defer {
            HissoryDockState.shared.controller = savedController
            defaults.removePersistentDomain(forName:suite)
            try? FileManager.default.removeItem(at:root)
        }
        let flights = FlightStore(directory:root.appendingPathComponent("flights"))
        flights.finishHistoryLoad()
        let tracker = HissoryTracker(directory:root.appendingPathComponent("history"),legacyFile:root.appendingPathComponent("absent-legacy.json"))
        tracker.finishHistoryLoad()
        let model = ClockModel(defaults:defaults)
        let flight = FlightWindowController(defaults:defaults)
        let time = HissorySidebarController(tracker:tracker,defaults:defaults)
        // stop() calls tracker.tick() even when start() was never called. Avoid it:
        // no timer/activation observers exist, so order out and unregister directly.
        defer {
            flight.hide()
            time.setClockVisible(false,screen:NSScreen.main)
            NotificationCenter.default.removeObserver(time)
        }
        let counts = Counts()
        let nc = NotificationCenter.default
        nc.addObserver(counts,selector:#selector(Counts.openedFlight(_:)),name:CompanionPanelEvent.willShow,object:flight)
        nc.addObserver(counts,selector:#selector(Counts.openedTime(_:)),name:CompanionPanelEvent.willShow,object:time)
        defer { nc.removeObserver(counts) }
        func showFlight() { flight.show(flights:flights,mapEnabled:false) }
        func opening(_ f:Int,_ t:Int,_ label:String,_ action:()->Void) {
            let before = (counts.flight,counts.time)
            action()
            check(counts.flight-before.0 == f && counts.time-before.1 == t,label + " notification counts/no recursion")
        }
        func state(_ f:Bool,_ d:Bool,_ label:String) {
            check((flight.panel?.isVisible ?? false) == f,label + " flight visibility")
            check(time.detail == d,label + " detail flag")
            check(time.expandedVisible == d,label + " expanded native visibility")
            let visibleTimeWindows = NSApp.windows.filter { $0.title.hasPrefix("时间小蛇") && $0.isVisible }
            check(visibleTimeWindows.count == (d ? 1 : 0),label + " no edge snake or summary entry")
            check(!(f && time.expandedVisible),label + " mutual exclusion")
        }
        func escape(from panel: NSWindow) {
            let deadline = Date().addingTimeInterval(0.5)
            while !panel.isKeyWindow, Date() < deadline,
                  let event = app.nextEvent(matching: .any, until: deadline, inMode: .default, dequeue: true) {
                app.sendEvent(event)
            }
            check(panel.isKeyWindow, "\(panel.title) receives keyboard focus on opening")
            app.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                                          context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                                          isARepeat: false, keyCode: 53)!)
        }
        for content in ClockScreenContent.allCases {
            model.screenContentRaw = content.rawValue
            time.setClockVisible(true,screen:NSScreen.main)
            state(false,false,"idle with \(content.rawValue) on the clock screen")
        }
        model.screenContentRaw = ClockScreenContent.flight.rawValue
        model.showsFlightDisplay = false
        time.setClockVisible(true,screen:NSScreen.main)
        state(false,false,"idle with the clock screen hidden")
        model.showsFlightDisplay = true
        time.setClockVisible(true,screen:NSScreen.main)
        opening(0,1,"Notch toggle") { time.toggle() }
        state(false,true,"Notch direct details")
        let panel = NSApp.windows.first { $0.title == "时间小蛇 · 灯仔" }! as! ControlFloatingPanel
        let timeID = ObjectIdentifier(panel)
        check(panel.frame.width == 260,"real detail geometry")
        opening(0,0,"time Esc key") { escape(from: panel) }
        state(false,false,"Notch Esc")
        check(!panel.isVisible,"collapsed panel ordered out, no edge snake left behind")
        opening(0,1,"expand") { time.expand() }
        state(false,true,"details")
        opening(1,0,"flight replaces time") { showFlight() }
        state(true,false,"flight replaces detail")
        let flightID = ObjectIdentifier(flight.panel!)
        opening(0,0,"ordinary resign-active notification") {
            nc.post(name:NSApplication.didResignActiveNotification,object:NSApp)
        }
        state(true,false,"flight survives resign-active")
        opening(1,0,"repeat flight") { showFlight() }
        state(true,false,"repeat flight")
        check(ObjectIdentifier(flight.panel!) == flightID,"flight panel retained")
        opening(0,1,"time replaces flight") { time.toggle() }
        state(false,true,"time replaces flight")
        opening(1,0,"flight replaces time again") { showFlight() }
        state(true,false,"flight replaces time again")
        opening(0,1,"expand replaces flight") { time.expand() }
        opening(0,1,"repeat expand") { time.expand() }
        state(false,true,"repeat expand")
        check(ObjectIdentifier(panel) == timeID,"time panel retained")
        opening(0,0,"time toggle collapse") { time.toggle() }
        state(false,false,"time collapsed")
        opening(1,0,"flight after time collapse") { showFlight() }
        state(true,false,"flight still opens")
        opening(0,0,"flight Esc key") { escape(from: flight.panel!) }
        state(false,false,"flight Esc")
        opening(0,1,"Notch reopens") { time.toggle() }
        // A denied flight request must not collapse the open time panel.
        flight.setClockVisible(false)
        opening(0,0,"denied flight gate") { showFlight() }
        state(false,true,"denied flight preserves time")
        flight.setClockVisible(true)
        showFlight()
        time.setClockVisible(false,screen:NSScreen.main)
        opening(0,0,"denied time toggle") { time.toggle() }
        opening(0,0,"denied time expand") { time.expand() }
        check(flight.panel!.isVisible && !time.expandedVisible,"denied time preserves flight")
        time.setClockVisible(true,screen:NSScreen.main)
        state(true,false,"time gate restored without stale open")
        // Ordinary explicit hide retains flight host; reenable does not reopen it.
        opening(0,0,"ordinary flight hide") { flight.hide() }
        flight.setClockVisible(true)
        state(false,false,"hide stays hidden")
        showFlight()
        // Same visibility inputs used for app-hidden / non-clock / transition.
        flight.setClockVisible(false); time.setClockVisible(false,screen:NSScreen.main)
        check(!flight.panel!.isVisible && !panel.isVisible,"mode/app-hidden gates hide both native panels")
        flight.setClockVisible(true); time.setClockVisible(true,screen:NSScreen.main)
        state(false,false,"mode restored after flight")
        showFlight()
        state(true,false,"explicit flight after mode restore")
        time.expand()
        time.setClockVisible(false,screen:NSScreen.main)
        check(time.detail && !time.expandedVisible && !panel.isVisible,"time hidden retains detail intent")
        time.setClockVisible(true,screen:NSScreen.main)
        state(false,true,"existing time detail restores on visibility")
        // Exercise the real SwiftUI collapse button using native panel mouse events.
        opening(0,0,"native detail collapse button") { click(panel,x:230,top:22) }
        state(false,false,"native detail collapsed")
        showFlight()
        state(true,false,"flight after native collapse")
        // Repeated alternating calls catch stale flags or recursive toggle inversions.
        for index in 0..<12 {
            opening(0,1,"alternation \(index) time") { time.expand() }
            state(false,true,"alternation \(index) time")
            opening(1,0,"alternation \(index) flight") { showFlight() }
            state(true,false,"alternation \(index) flight")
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
