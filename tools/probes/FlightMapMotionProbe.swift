import AppKit
import MapKit
import SwiftUI

/// Samples native MapKit projection and aircraft layer across a former camera recenter interval.
@main struct FlightMapMotionProbe {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let window = NSWindow(contentRect:NSRect(x:100,y:100,width:276,height:172),styleMask:[.titled],backing:.buffered,defer:false)
        let origin = FlightCity.city("DLC"), destination = FlightCity.city("TAO")
        let start = Date()
        func surface(elapsed:Double = 30, sampledAt:Date = start, moving:Bool = true, time:String = "24:30") -> FlightMapSurface {
            FlightMapSurface(origin:origin,destination:destination,elapsed:elapsed,sampledAt:sampledAt,duration:1500,
                tint:.blue,moving:moving,active:true,time:time,timeLabel:"专注剩余")
        }
        let host = NSHostingView(rootView:surface())
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        let deadline = Date().addingTimeInterval(14)
        while findMap(in:host)?.alphaValue != 1 && Date() < deadline {
            RunLoop.main.run(until:Date().addingTimeInterval(0.05))
        }
        guard let map = findMap(in:host), map.alphaValue == 1,
              let overlay = map.subviews.compactMap({ $0 as? FlightRouteDrawing }).first,
              let aircraft = overlay.layer?.sublayers?.last else { fatalError("Native map did not load") }
        let landmark = map.centerCoordinate
        var previous = map.convert(landmark,toPointTo:overlay)
        var steps:[Double] = [], separation:[Double] = []
        var span = 0.0
        for i in 0..<480 {
            // An unrelated view update must not reset the interpolation clock.
            if i == 180 { host.rootView = surface(time:"24:27") }
            RunLoop.main.run(until:Date().addingTimeInterval(1.0/60))
            let point = map.convert(landmark,toPointTo:overlay)
            steps.append(hypot(point.x-previous.x,point.y-previous.y))
            previous = point
            span += steps.last!
            if let join = (overlay.layer?.sublayers?.first as? CAShapeLayer)?.path?.currentPoint {
                separation.append(hypot(join.x-aircraft.position.x,join.y-aircraft.position.y))
            }
        }
        let peak = steps.max()!, movingSamples = steps.filter { $0 > 0.02 }.count
        print(String(format:"Map drift: %.1fpt total, %.2fpt peak/sample, %d/480 moving samples; max route/aircraft gap %.2fpt",
                     span,peak,movingSamples,separation.max() ?? -1))
        precondition(span > 15 && peak < 3 && movingSamples > 140,"Camera motion stopped or jumped between updates")
        precondition(!separation.isEmpty && separation.max()! < 1.5,"Route and aircraft do not move together")

        let pause = Date()
        host.rootView = surface(elapsed:30+pause.timeIntervalSince(start),sampledAt:pause,moving:false)
        RunLoop.main.run(until:Date().addingTimeInterval(0.2))
        let parked = map.convert(landmark,toPointTo:overlay)
        RunLoop.main.run(until:Date().addingTimeInterval(0.5))
        let stationary = map.convert(landmark,toPointTo:overlay)
        precondition(hypot(stationary.x-parked.x,stationary.y-parked.y)<0.1,"Paused camera drifted")
        print("PASS: follow motion, synchronized route, view refresh and pause")
        #if UNIT_TEST
        window.contentView = NSView()
        app.activate(ignoringOtherApps:true)
        try checkPanelLifecycle()
        #endif
        window.orderOut(nil)
    }

    @MainActor static func findMap(in view:NSView) -> MKMapView? {
        (view as? MKMapView) ?? view.subviews.lazy.compactMap { findMap(in:$0) }.first
    }

    #if UNIT_TEST
    @MainActor static func checkPanelLifecycle() throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite="dengzai-map-probe-"+UUID().uuidString
        let defaults=UserDefaults(suiteName:suite)!
        let controller=FlightWindowController(defaults:defaults)
        let flights=FlightStore(directory:directory)
        defer {
            controller.hide();flights.stop()
            defaults.removePersistentDomain(forName:suite)
            try? FileManager.default.removeItem(at:directory)
        }
        flights.finishHistoryLoad()
        let now=Date()
        flights.tick(at:now.addingTimeInterval(-30));flights.tick(at:now)
        controller.show(flights:flights)
        let panel=controller.panel!, host=panel.contentView!
        panel.makeKeyAndOrderFront(nil)
        func currentMap() -> MKMapView? { findMap(in:host) }
        func spin(_ seconds:TimeInterval) { RunLoop.main.run(until:Date().addingTimeInterval(seconds)) }
        func until(_ label:String,seconds:TimeInterval=3,_ ready:()->Bool) {
            let end=Date().addingTimeInterval(seconds)
            while !ready() && Date()<end { spin(0.02) }
            if !ready() {
                fatalError("\(label); visible=\(panel.isVisible) occlusion=\(panel.occlusionState.rawValue) presented=\(controller.presentation.presented) keepsMap=\(controller.presentation.keepsMap) mapAlpha=\(String(describing:currentMap()?.alphaValue))")
            }
        }
        func sample(_ phase:String) {
            let start=ProcessInfo.processInfo.systemUptime, cpuBefore=clock()
            spin(3)
            let duration=ProcessInfo.processInfo.systemUptime-start
            let cpu=Double(clock()-cpuBefore)/Double(CLOCKS_PER_SEC)/duration*100
            var info=task_vm_info_data_t()
            var count=mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size/MemoryLayout<integer_t>.size)
            let result=withUnsafeMutablePointer(to:&info) { pointer in
                pointer.withMemoryRebound(to:integer_t.self,capacity:Int(count)) {
                    task_info(mach_task_self_,task_flavor_t(TASK_VM_INFO),$0,&count)
                }
            }
            let footprint=result == KERN_SUCCESS ? Double(info.phys_footprint)/1_048_576 : .nan
            print(String(format:"%@: CPU %.2f%%, physical footprint %.1f MiB (%0.1fs)",phase,cpu,footprint,duration))
        }
        until("flight panel map failed to load",seconds:14) { currentMap()?.alphaValue == 1 }
        weak let firstMap=currentMap()
        func dashesRunning() -> Bool {
            currentMap()?.subviews.compactMap { $0 as? FlightRouteDrawing }.first?.layer?.sublayers?[1].animation(forKey:"flightDash") != nil
        }
        until("visible route is not moving") { dashesRunning() }
        sample("Flight tab")
        controller.presentation.tab = .tickets
        until("ticket tab did not pause route") { !dashesRunning() }
        precondition(currentMap() === firstMap,"ticket tab should retain the warm map")
        sample("Tickets tab")
        controller.presentation.tab = .flight
        until("returning to the flight tab did not resume route") { dashesRunning() }
        precondition(currentMap() === firstMap,"returning from tickets should reuse the same map")
        panel.cancelOperation(nil)
        until("closing the panel should detach the map") { !panel.isVisible && currentMap() == nil }
        sample("Collapsed window")
        controller.show(flights:flights)
        until("reopening should restore the map",seconds:14) { currentMap()?.alphaValue == 1 && dashesRunning() }
        precondition(controller.panel === panel && (firstMap == nil || currentMap() !== firstMap))
        controller.presentation.tab = .tickets
        controller.hide()
        until("closing from tickets should also detach the map") { currentMap() == nil }
        controller.show(flights:flights)
        spin(0.5)
        precondition(panel.isVisible && controller.presentation.tab == .tickets && currentMap() == nil)
        print("PASS: tab pause/reuse, Esc teardown, reopen/resume, and no map when reopening on tickets")
    }
    #endif
}
