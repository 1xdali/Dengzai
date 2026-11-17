import AppKit
import SwiftUI

@main struct TravelCompanionProbe {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        var ledger = FlightLedger(); ledger.recover()
        let date = Date(timeIntervalSince1970:100000)
        ledger.tickets = FlightSouvenir.catalog.enumerated().map { index,item in FocusFlight(origin:FlightCity.city("DLC"),destination:FlightCity.city(item.id),startedAt:date,endedAt:date.addingTimeInterval(Double(index+1)*1800),focusedSeconds:1800) }
        try JSONEncoder().encode(ledger).write(to:folder.appendingPathComponent("flights.json"))
        let store = FlightStore(directory:folder); store.finishHistoryLoad()
        let suite = "travel-probe-"+UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        defaults.set("时间轴",forKey:"hissory-view")
        let model = ClockModel(defaults:defaults)
        let controller = FlightWindowController(defaults:defaults)
        let previousKey = NSApp.keyWindow
        controller.show(model:model,flights:store,mapEnabled:false)
        precondition(NSApp.keyWindow === previousKey)
        let panel = controller.panel!
        let first = ObjectIdentifier(panel)
        controller.show(model:model,flights:store,mapEnabled:false)
        precondition(ObjectIdentifier(controller.panel!) == first && panel.isVisible)
        controller.toggle(model:model,flights:store,mapEnabled:false)
        precondition(!panel.isVisible, "Second small-screen click must collapse the itinerary")
        controller.toggle(model:model,flights:store,mapEnabled:false)
        precondition(panel.isVisible && ObjectIdentifier(controller.panel!) == first)
        precondition(!panel.hidesOnDeactivate)
        NotificationCenter.default.post(name:NSApplication.didResignActiveNotification,object:NSApp)
        precondition(panel.isVisible)
        panel.setFrameOrigin(NSPoint(x:200,y:200)); controller.windowDidMove(Notification(name:NSWindow.didMoveNotification,object:panel))
        precondition(defaults.string(forKey:"flight.window.frame") != nil)
        controller.hide(); precondition(!panel.isVisible)
        controller.show(model:model,flights:store,mapEnabled:false); precondition(panel.isVisible && ObjectIdentifier(panel) == first)
        controller.setClockVisible(false); precondition(!panel.isVisible)
        controller.show(model:model,flights:store,mapEnabled:false); precondition(!panel.isVisible)
        controller.setClockVisible(true); controller.show(model:model,flights:store,mapEnabled:false)
        RunLoop.main.run(until:Date().addingTimeInterval(0.2))
        try capture(panel.contentView!,name:"travel-window")
        click(panel,x:125,top:52)
        try capture(panel.contentView!,name:"travel-tickets")
        click(panel,x:50,top:52)
        try capture(panel.contentView!,name:"travel-return")
        let historyFolder = folder.appendingPathComponent("history")
        try FileManager.default.createDirectory(at:historyFolder,withIntermediateDirectories:true)
        let day = Calendar.current.startOfDay(for:Date()).addingTimeInterval(-86400)
        let session = HissorySession(app:"Synthetic Editor",bundle:"test.editor",start:day.addingTimeInterval(36000),end:day.addingTimeInterval(39600))
        try JSONEncoder().encode([session]).write(to:historyFolder.appendingPathComponent("sessions.json"))
        let tracker = HissoryTracker(directory:historyFolder,legacyFile:folder.appendingPathComponent("absent.json"))
        tracker.finishHistoryLoad(); tracker.day = day
        let sidebar = HissorySidebarController(model:model,tracker:tracker,flights:store,defaults:defaults)
        sidebar.setClockVisible(true,screen:NSScreen.main)
        sidebar.toggle()
        precondition(!panel.isVisible && sidebar.expandedVisible)
        sidebar.toggle(); precondition(!sidebar.expandedVisible)
        sidebar.expand()
        controller.show(model:model,flights:store,mapEnabled:false)
        precondition(panel.isVisible && !sidebar.expandedVisible && !sidebar.detail && !sidebar.summary)
        let timePanel = NSApp.windows.first { $0.title == "时间小蛇 · 灯仔" }!
        try capturePair(panel,timePanel,name:"mutual-flight")
        sidebar.expand()
        precondition(!panel.isVisible && sidebar.expandedVisible)
        let time = NSApp.windows.first { $0.title == "时间小蛇 · 灯仔" }!
        try capturePair(panel,time,name:"mutual-time")
        pump()
        try capture(time.contentView!,name:"time-timeline")
        click(time,x:27,top:56)
        let popover = NSApp.windows.first { $0.isVisible && $0 !== time && $0 !== panel && $0.frame.width > 280 && $0.frame.width < 340 }
        if let popover {
            try capture(popover.contentView!,name:"time-filter-menu")
            click(popover,x:70,top:65)
        } else { preconditionFailure("Synthetic app filter popover missing") }
        try capture(time.contentView!,name:"time-filtered")
        click(time,x:79,top:22)
        try capture(time.contentView!,name:"time-blocks")
        precondition(defaults.string(forKey:"hissory-view") == "数码宠物")
        click(time,x:128,top:22)
        precondition(defaults.string(forKey:"hissory-view") == "纪念品")
        try capture(time.contentView!,name:"time-collection")
        precondition(tracker.day == day)
        click(time,x:28,top:22)
        precondition(tracker.day == day)
        try capture(time.contentView!,name:"time-return")
        let beforeCollection = try Data(contentsOf:URL(fileURLWithPath:".build/time-filtered.png"))
        let afterCollection = try Data(contentsOf:URL(fileURLWithPath:".build/time-return.png"))
        precondition(beforeCollection == afterCollection)
        let emptyStore = FlightStore(directory:folder.appendingPathComponent("empty")); emptyStore.finishHistoryLoad()
        let empty = NSHostingView(rootView:HissoryContentView(tracker:tracker,flights:emptyStore).defaultAppStorage(defaults).frame(width:260,height:450))
        let emptyPanel = NSPanel(contentRect:NSRect(x:0,y:0,width:260,height:450),styleMask:.borderless,backing:.buffered,defer:false)
        emptyPanel.contentView = empty; emptyPanel.orderFrontRegardless(); pump()
        click(emptyPanel,x:128,top:22)
        precondition(defaults.string(forKey:"hissory-view") == "纪念品")
        try capture(empty,name:"time-collection-empty")
        emptyPanel.orderOut(nil)
        // A fresh native host gives a complete unfiltered time-block reference,
        // separate from the retained host used for the filter restoration check.
        defaults.set("数码宠物",forKey:"hissory-view")
        let blocks = NSHostingView(rootView:HissoryContentView(tracker:tracker,flights:store).defaultAppStorage(defaults).frame(width:260,height:450))
        let blocksPanel = NSPanel(contentRect:NSRect(x:0,y:0,width:260,height:450),styleMask:.borderless,backing:.buffered,defer:false)
        blocksPanel.contentView = blocks; blocksPanel.orderFrontRegardless(); pump()
        try capture(blocks,name:"time-blocks")
        blocksPanel.orderOut(nil)
        sidebar.stop()
        controller.hide()
        // Synthetic state sheet, same native bitmap drawing as Notch and side snake.
        let sheet = NSView(frame:NSRect(x:0,y:0,width:400,height:160)); sheet.wantsLayer = true; sheet.layer?.backgroundColor = NSColor.black.cgColor
        for (index,mood) in [SnakeMood.peeking,.roaming,.settled,.sleeping].enumerated() {
            let label = NSTextField(labelWithString:mood.rawValue); label.textColor = .white; label.frame = NSRect(x:index*100,y:130,width:100,height:20);sheet.addSubview(label)
            for (offset,size) in [CGSize(width:20,height:20),CGSize(width:26,height:72)].enumerated() {
                let image = mood == .roaming ? HissoryNotchAnimationView.frame(size:size,density:2,color:.green,phase:0.4,lap:1,wideLoop:offset == 0) : HissoryNotchAnimationView.presenceFrame(size:size,density:2,color:.green,mood:mood)
                let view = NSImageView(frame:NSRect(x:index*100+offset*40+12,y:30,width:Int(size.width),height:Int(size.height)))
                view.image = image.map { NSImage(cgImage:$0,size:size) }; sheet.addSubview(view)
            }
        }
        try capture(sheet,name:"snake-states")
        let souvenirs = NSHostingView(rootView:HStack(spacing:16) {
            ForEach(FlightSouvenir.catalog) { souvenir in
                VStack { SouvenirPixels(souvenir:souvenir).scaleEffect(2).frame(height:24); Text(souvenir.name).font(.system(size:12)) }
            }
        }.padding(16).foregroundStyle(.green).background(.black))
        souvenirs.frame = NSRect(origin:.zero,size:souvenirs.fittingSize)
        try capture(souvenirs,name:"travel-souvenirs")
        let native = HissoryNotchAnimationView(frame:NSRect(x:0,y:0,width:20,height:20))
        let nativePanel = NSPanel(contentRect:native.bounds,styleMask:.borderless,backing:.buffered,defer:false)
        nativePanel.contentView = native
        native.configure(color:.green,accent:.green,scale:0.65,wideLoop:true,active:true,reduced:true,mood:.peeking)
        precondition(native.layer?.animationKeys()?.isEmpty ?? true)
        native.configure(color:.green,accent:.green,scale:0.65,wideLoop:true,active:false,reduced:false,mood:.peeking)
        precondition(native.layer?.animationKeys()?.isEmpty ?? true)
        native.configure(color:.green,accent:.green,scale:0.65,wideLoop:true,active:true,reduced:false,mood:.peeking)
        precondition(native.layer?.animation(forKey:"presence") != nil)
        native.stop(); precondition(native.layer?.animationKeys()?.isEmpty ?? true)
        print("PASS: retained window lifecycle, bidirectional exclusion, hidden mode gate, collection/date restoration and 4 native animation assertions; isolated synthetic data; no map requests")
    }
    @MainActor static func capturePair(_ flight:NSWindow,_ time:NSWindow,name:String) throws {
        precondition(flight.isVisible != time.isVisible)
        let sheet = NSView(frame:NSRect(x:0,y:0,width:600,height:490))
        sheet.wantsLayer = true; sheet.layer?.backgroundColor = NSColor.black.cgColor
        for (index,window) in [flight,time].enumerated() {
            let x = CGFloat(index)*310
            let label = NSTextField(labelWithString:window.title + (window.isVisible ? " · 展开" : " · 已收起"))
            label.textColor = .green; label.frame = NSRect(x:x+8,y:465,width:290,height:20); sheet.addSubview(label)
            if window.isVisible {
                try capture(window.contentView!,name:name+"-visible")
                let preview = NSImageView(frame:NSRect(x:x,y:5,width:window.frame.width,height:450))
                preview.image = NSImage(contentsOfFile:".build/"+name+"-visible.png"); preview.imageScaling = .scaleProportionallyUpOrDown
                sheet.addSubview(preview)
            }
        }
        try capture(sheet,name:name)
    }
    @MainActor static func pump() { RunLoop.main.run(until:Date().addingTimeInterval(0.25)) }
    @MainActor static func click(_ panel:NSWindow,x:CGFloat,top:CGFloat) {
        let point = NSPoint(x:x,y:panel.frame.height-top)
        for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
            let event = NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:0)!
            panel.sendEvent(event)
        }
        pump()
    }
    @MainActor static func capture(_ view:NSView,name:String) throws {
        pump()
        view.layoutSubtreeIfNeeded()
        view.window?.displayIfNeeded()
        if let window = view.window, window.contentView === view, window.isVisible,
           let picture = CGWindowListCreateImage(.null,.optionIncludingWindow,CGWindowID(window.windowNumber),[.boundsIgnoreFraming,.bestResolution]) {
            let bitmap = NSBitmapImageRep(cgImage:picture)
            // An immediately re-ordered panel can precede its compositor surface.
            // Reject a blank surface and render our retained local view instead.
            let painted = stride(from:1,to:8,by:1).contains { x in
                stride(from:1,to:8,by:1).contains { y in
                    guard let color = bitmap.colorAt(x:bitmap.pixelsWide*x/8,y:bitmap.pixelsHigh*y/8)?.usingColorSpace(.deviceRGB) else { return false }
                    return max(color.redComponent,color.greenComponent,color.blueComponent) > 0.08
                }
            }
            if painted {
                try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/"+name+".png"))
                return
            }
        }
        view.layoutSubtreeIfNeeded()
        view.needsDisplay = true
        view.displayIfNeeded()
        let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
        view.cacheDisplay(in:view.bounds,to:bitmap)
        if let layer = view.layer, let context = NSGraphicsContext(bitmapImageRep:bitmap)?.cgContext {
            context.saveGState()
            context.concatenate(context.ctm.inverted())
            context.clear(CGRect(x:0,y:0,width:bitmap.pixelsWide,height:bitmap.pixelsHigh))
            if view.isFlipped {
                context.translateBy(x:0,y:CGFloat(bitmap.pixelsHigh))
                context.scaleBy(x:CGFloat(bitmap.pixelsWide)/view.bounds.width,y:-CGFloat(bitmap.pixelsHigh)/view.bounds.height)
            } else {
                context.scaleBy(x:CGFloat(bitmap.pixelsWide)/view.bounds.width,y:CGFloat(bitmap.pixelsHigh)/view.bounds.height)
            }
            layer.render(in:context)
            context.restoreGState()
        }
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/"+name+".png"))
    }
}
