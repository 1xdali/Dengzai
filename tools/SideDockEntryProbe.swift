import AppKit
import SwiftUI

/// Native side-dock checks; isolated stores, no sampling, no AppDelegate or map requests.
@main struct SideDockEntryProbe {
    @MainActor static var checks = 0
    @MainActor static func check(_ value:Bool,_ message:String) {
        precondition(value,message); checks += 1
    }
    @MainActor static func pump() { RunLoop.main.run(until:Date().addingTimeInterval(0.2)) }
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("side-entry-"+UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        let suite = "side-entry-"+UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        let state = HissoryDockState.shared
        let savedSide = state.side, savedController = state.controller
        let notchDefaults = UserDefaults(suiteName:"local.dali.dengzai.Notch")!
        let savedEnabled = notchDefaults.object(forKey:"enabled")
        let screen = NSScreen.main!
        let history = root.appendingPathComponent("history")
        try FileManager.default.createDirectory(at:history,withIntermediateDirectories:true)
        let now = Date()
        let records = [HissorySession(app:"Synthetic Safari",bundle:"com.apple.Safari",start:now.addingTimeInterval(-2100),end:now.addingTimeInterval(-300))]
        try JSONEncoder().encode(records).write(to:history.appendingPathComponent("sessions.json"))
        let tracker = HissoryTracker(directory:history,legacyFile:root.appendingPathComponent("absent.json")); tracker.finishHistoryLoad()
        let flights = FlightStore(directory:root.appendingPathComponent("flights")); flights.finishHistoryLoad()
        let model = ClockModel(defaults:defaults)
        let widthOnly = CommandLine.arguments.contains("--width-only")
        let spacingOnly = CommandLine.arguments.contains("--spacing-only") || widthOnly
        if spacingOnly {
            tracker.recordForeground(at:now,app:"Synthetic Finder",bundle:"com.apple.finder",idleSeconds:0)
            SnakePresenceState.shared.mood = .roaming
        }
        let time = HissorySidebarController(model:model,tracker:tracker,flights:flights,defaults:defaults)
        let flight = FlightWindowController(defaults:defaults)
        defer {
            time.setClockVisible(false,screen:screen); flight.hide()
            NotificationCenter.default.removeObserver(time)
            state.side = savedSide; state.controller = savedController
            NotchPreferences.shared.enabled = savedEnabled as? Bool ?? false
            if let savedEnabled { notchDefaults.set(savedEnabled,forKey:"enabled") } else { notchDefaults.removeObject(forKey:"enabled") }
            defaults.removePersistentDomain(forName:suite)
            try? FileManager.default.removeItem(at:root)
        }
        NotchPreferences.shared.enabled = true
        for side in [HissoryDockSide.left,.right] {
            let name = (widthOnly ? "narrow-" : spacingOnly ? "spacing-" : "") + (side == .left ? "left" : "right")
            fputs("Checking \(name)\n",stderr)
            state.side = side
            time.setClockVisible(true,screen:screen); pump()
            let body = NSApp.windows.first { $0.title == "时间小蛇 · 灯仔" }!
            check(body.frame.size == HissoryDockGeometry.size,"collapsed geometry")
            try capture([body],name:name+"-collapsed")
            pointerClick(body)
            check(time.summary && !time.detail,"native snake click expands summary")
            let entry = NSApp.windows.first { $0.title == "时间小蛇入口 · 灯仔" }!
            check(entry.isVisible && body.isVisible,"separate visible windows")
            check(body.frame.size == HissoryDockGeometry.summarySize,"summary geometry")
            check(body.frame.minY + HissoryDockGeometry.shoulderDepth-entry.frame.maxY == HissoryDockGeometry.entryVisualGap,"visible contour gap stays compact")
            check(entry.frame.midX == body.frame.midX,"mirrored button center")
            try capture([body,entry],name:name+"-summary")
            try transparentHits(body:body,entry:entry)
            // A real native down/up on the independent SwiftUI button.
            click(entry)
            check(time.detail && !time.summary && !entry.isVisible,"one click opens time and hides entry")
            if spacingOnly && !widthOnly {
                print("\(name): summary=\(HissoryDockGeometry.summarySize), contour gap=\(HissoryDockGeometry.entryVisualGap)pt; native entry click passed")
                time.toggle()
                continue
            }
            if !widthOnly {
            flight.show(model:model,flights:flights,mapEnabled:false)
            check(flight.panel!.isVisible && !time.expandedVisible && !entry.isVisible,"flight excludes time and entry")
            pointerClick(body)
            check(time.summary && !flight.panel!.isVisible && entry.isVisible,"summary excludes flight")
            pointerClick(body)
            check(!time.summary && body.frame.size == HissoryDockGeometry.size && !entry.isVisible,"native summary click collapses")
            } else {
                time.toggle()
                pointerClick(body)
                check(time.summary && entry.isVisible,"summary restored before drag")
                pointerClick(body)
                check(!time.summary && body.frame.size == HissoryDockGeometry.size,"narrow summary collapses")
            }
            time.toggle()
            // Drive the existing native pointer loop through several moves, rehosting included.
            let destination = NSPoint(x:side == .left ? screen.frame.maxX-20 : screen.frame.minX+20,y:screen.visibleFrame.midY-80)
            try nativeDrag(body,to:destination)
            check(state.side != side && state.side != .notch,"single native drag reaches opposite edge")
            check(time.summary && entry.isVisible,"summary and detached entry restored after drag")
            fputs("drag: destination=\(destination), frame=\(body.frame)\n",stderr)
            check(abs(body.frame.midY-destination.y) < 1,"drag continues through rehosting")
            time.toggle()
        }
        if spacingOnly && !widthOnly {
            print("PASS: \(checks) spacing and native hit assertions; synthetic history only")
            return
        }
        // Verify full assembly fits even at both screen extremes, on both sides.
        for side in [HissoryDockSide.left,.right] {
            for y in [screen.visibleFrame.minY,screen.visibleFrame.maxY-1] {
                time.drag(to:NSPoint(x:side == .left ? screen.frame.minX+10 : screen.frame.maxX-10,y:y),ended:true)
                if !time.summary { time.toggle() }
                let body = NSApp.windows.first { $0.title == "时间小蛇 · 灯仔" }!
                let entry = NSApp.windows.first { $0.title == "时间小蛇入口 · 灯仔" }!
                check(screen.visibleFrame.contains(body.frame) && screen.visibleFrame.contains(entry.frame),"actual extreme frames fit visible screen")
                time.toggle()
            }
        }
        if widthOnly {
            print("PASS: \(checks) width/layout, native clicks, transparent routing, drag and edge assertions; synthetic stores only")
            return
        }
        time.drag(to:NSPoint(x:screen.frame.midX,y:screen.frame.maxY-2),ended:false)
        check(state.side == .notch,"top menu return during drag")
        time.drag(to:NSPoint(x:screen.frame.midX,y:screen.frame.maxY-2),ended:true)
        check(!NSApp.windows.contains { $0.isVisible && ($0.title == "时间小蛇 · 灯仔" || $0.title == "时间小蛇入口 · 灯仔") },"return hides both panels")
        print("PASS: \(checks) native side-entry assertions; synthetic history; maps/sampling disabled")
    }
    @MainActor static func transparentHits(body:NSWindow,entry:NSWindow) throws {
        let under = NSPanel(contentRect:body.frame.union(entry.frame).insetBy(dx:-4,dy:-4),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        under.backgroundColor = .gray; under.level = NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue-1)
        under.orderFrontRegardless(); body.orderFrontRegardless(); entry.orderFrontRegardless(); pump()
        defer { under.orderOut(nil) }
        let original = NSEvent.mouseLocation
        defer { CGWarpMouseCursorPosition(NSPoint(x:original.x,y:NSScreen.screens[0].frame.maxY-original.y)) }
        let outsideX = body.frame.minX < NSScreen.main!.frame.midX ? body.frame.maxX-1 : body.frame.minX+1
        let points = [NSPoint(x:entry.frame.midX,y:entry.frame.maxY+3),
                      NSPoint(x:entry.frame.minX+1,y:entry.frame.minY+1),
                      NSPoint(x:outsideX,y:body.frame.maxY-2),
                      NSPoint(x:outsideX,y:body.frame.minY+2),
                      NSPoint(x:entry.frame.midX,y:entry.frame.midY)]
        for (index,point) in points.enumerated() {
            let screenPoint = NSPoint(x:point.x,y:NSScreen.screens[0].frame.maxY-point.y)
            CGEvent(mouseEventSource:nil,mouseType:.mouseMoved,mouseCursorPosition:screenPoint,mouseButton:.left)!.post(tap:.cgSessionEventTap)
            pump()
            CGEvent(mouseEventSource:nil,mouseType:.leftMouseDown,mouseCursorPosition:screenPoint,mouseButton:.left)!.post(tap:.cgSessionEventTap)
            CGEvent(mouseEventSource:nil,mouseType:.leftMouseUp,mouseCursorPosition:screenPoint,mouseButton:.left)!.post(tap:.cgSessionEventTap)
            guard let down = NSApp.nextEvent(matching:.leftMouseDown,until:Date().addingTimeInterval(1),inMode:.default,dequeue:true) else { throw NSError(domain:"transparent-hit-event-missing",code:index) }
            fputs("hit \(index): actual=\(down.windowNumber) under=\(under.windowNumber) entry=\(entry.windowNumber)\n",stderr)
            check(down.windowNumber == (index == points.count-1 ? entry.windowNumber : under.windowNumber),"window server routes gap/body shoulders/circle corners through and button center to entry")
            _ = NSApp.nextEvent(matching:.leftMouseUp,until:Date().addingTimeInterval(1),inMode:.default,dequeue:true)
        }
    }
    @MainActor static func click(_ panel:NSWindow) {
        let point = NSPoint(x:panel.frame.width/2,y:panel.frame.height/2)
        for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] { panel.sendEvent(event(type,panel:panel,point:point)) }
        pump()
    }
    @MainActor static func event(_ type:NSEvent.EventType,panel:NSWindow,point:NSPoint) -> NSEvent {
        NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:0)!
    }
    @MainActor static func pointerClick(_ panel:NSWindow) {
        panel.contentView?.layoutSubtreeIfNeeded()
        let point = NSPoint(x:panel.frame.width/2,y:panel.frame.height/2)
        let hit = panel.contentView?.hitTest(point)
        check(hit is HissoryPointerView,"pointer center resolves to native surface before down")
        let original = NSEvent.mouseLocation
        let target = panel.convertPoint(toScreen:point)
        let screenPoint = NSPoint(x:target.x,y:NSScreen.screens[0].frame.maxY-target.y)
        defer { CGWarpMouseCursorPosition(NSPoint(x:original.x,y:NSScreen.screens[0].frame.maxY-original.y)) }
        pump()
        // The production pointer loop uses NSEvent.mouseLocation. Synthetic local
        // down/up with a remote (or still restoring) global cursor can look like a drag.
        CGWarpMouseCursorPosition(screenPoint)
        let deadline = Date().addingTimeInterval(1)
        while hypot(NSEvent.mouseLocation.x-target.x,NSEvent.mouseLocation.y-target.y)>=1 && Date()<deadline {
            RunLoop.main.run(until:Date().addingTimeInterval(0.01))
        }
        fputs("cursor settled: target=\(target), actual=\(NSEvent.mouseLocation)\n",stderr)
        check(hypot(NSEvent.mouseLocation.x-target.x,NSEvent.mouseLocation.y-target.y)<1,"global pointer has reached actual click target")
        CGEvent(mouseEventSource:nil,mouseType:.leftMouseDown,mouseCursorPosition:screenPoint,mouseButton:.left)!.post(tap:.cgSessionEventTap)
        CGEvent(mouseEventSource:nil,mouseType:.leftMouseUp,mouseCursorPosition:screenPoint,mouseButton:.left)!.post(tap:.cgSessionEventTap)
        guard let down = NSApp.nextEvent(matching:.leftMouseDown,until:Date().addingTimeInterval(1),inMode:.default,dequeue:true) else { preconditionFailure("native pointer down missing") }
        fputs("pointer ready: frame=\(panel.frame), hit=\(String(describing:hit)), target=\(target), global=\(NSEvent.mouseLocation), routed=\(down.windowNumber) expected=\(panel.windowNumber)\n",stderr)
        check(down.windowNumber == panel.windowNumber,"window server routes narrow snake click to body")
        panel.sendEvent(down); pump()
    }
    @MainActor static func nativeDrag(_ panel:NSWindow,to end:NSPoint) throws {
        pump()
        let original = NSEvent.mouseLocation
        let start = NSPoint(x:panel.frame.midX,y:panel.frame.midY)
        func warp(_ point:NSPoint) { CGWarpMouseCursorPosition(NSPoint(x:point.x,y:NSScreen.screens[0].frame.maxY-point.y)) }
        warp(start)
        pump()
        check(hypot(NSEvent.mouseLocation.x-start.x,NSEvent.mouseLocation.y-start.y)<1,"drag starts at the native pointer target")
        defer { warp(original) }
        var timers:[Timer] = []
        for index in 1...4 {
            let fraction = CGFloat(index)/4
            let point = NSPoint(x:start.x+(end.x-start.x)*fraction,y:start.y+(end.y-start.y)*fraction)
            let timer = Timer(timeInterval:Double(index)*0.08,repeats:false) { _ in
                MainActor.assumeIsolated {
                    warp(point)
                    NSApp.postEvent(event(index == 4 ? .leftMouseUp : .leftMouseDragged,panel:panel,point:panel.convertPoint(fromScreen:point)),atStart:false)
                }
            }
            timers.append(timer); RunLoop.main.add(timer,forMode:.eventTracking)
        }
        panel.sendEvent(event(.leftMouseDown,panel:panel,point:NSPoint(x:panel.frame.width/2,y:panel.frame.height/2)))
        timers.forEach { $0.invalidate() }; pump()
    }
    @MainActor static func capture(_ windows:[NSWindow],name:String) throws {
        pump()
        // Native compositor snapshots on a neutral synthetic background, with edge context.
        let union = windows.map(\.frame).reduce(NSRect.null) { $0.union($1) }
        let size = NSSize(width:110,height:230)
        let image = NSImage(size:size)
        image.lockFocus()
        NSColor(calibratedRed:0.55,green:0.57,blue:0.6,alpha:1).setFill(); NSRect(origin:.zero,size:size).fill()
        let left = union.minX < NSScreen.main!.frame.midX
        for window in windows {
            guard let cg = CGWindowListCreateImage(.null,.optionIncludingWindow,CGWindowID(window.windowNumber),[.boundsIgnoreFraming,.bestResolution]) else { throw NSError(domain:"snapshot",code:1) }
            let x = left ? window.frame.minX-union.minX : size.width-union.width+window.frame.minX-union.minX
            NSImage(cgImage:cg,size:window.frame.size).draw(in:NSRect(x:x,y:(size.height-union.height)/2+window.frame.minY-union.minY,width:window.frame.width,height:window.frame.height))
        }
        image.unlockFocus()
        let bitmap = NSBitmapImageRep(data:image.tiffRepresentation!)!
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/side-entry-"+name+".png"))
    }
}
