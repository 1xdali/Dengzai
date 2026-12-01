import AppKit
import SwiftUI

/// Isolated native click/drag checks; never touches the user's icon preference.
@main struct AppIconStageProbe {
    @MainActor static func main() throws {
        let app=NSApplication.shared
        app.setActivationPolicy(.accessory)
        let suite="dz-icon-stage-"+UUID().uuidString
        let defaults=UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let store=AppIconStore(defaults:defaults)
        let root=AppIconGallery(icons:store).padding(14).frame(width:560,height:343,alignment:.top).background(Color(white:0.945))
        let host=NSHostingView(rootView:root)
        let panel=NSPanel(contentRect:NSRect(x:-2500,y:-2500,width:560,height:343),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.contentView=host;panel.orderFrontRegardless();pump()
        defer { panel.orderOut(nil) }
        if CommandLine.arguments.contains("--face") {
            for _ in 0..<4 { click(panel,x:380,top:253) }
            precondition(findStage(host)?.page == 4 && store.selected == .classic,"Could not browse to Lamp Face")
            click(panel,x:280,top:120)
            precondition(store.selected == .face,"Could not apply Lamp Face")
            _ = try snapshot(host,"icon-stage-face")
            if let bitmap = store.image(for: .face).representations.first as? NSBitmapImageRep {
                precondition(bitmap.pixelsWide == 512 && bitmap.pixelsHigh == 512 && bitmap.hasAlpha)
                checkFaceRim(bitmap)
            } else {
                fatalError("Lamp Face bitmap missing")
            }
            print("Lamp Face: browsing, applying and clean outer edge passed.")
            return
        }
        let initial=try snapshot(host,"icon-stage-classic")
        click(panel,x:380,top:253,settle:false)
        var frames=Set<Data>()
        for i in 0..<8 {
            RunLoop.main.run(until:Date().addingTimeInterval(0.045))
            frames.insert(try snapshot(host,"icon-stage-motion-"+String(i)))
        }
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            precondition(frames.count >= 3,"Transition did not draw intermediate frames")
        }
        pump()
        precondition(store.selected == .classic,"Browsing applied an icon")
        let browsed=try snapshot(host,"icon-stage-browsing")
        precondition(browsed != initial,"Arrow did not browse")
        click(panel,x:280,top:120)
        precondition(store.selected == .peek,"Center click did not apply the preview")
        click(panel,x:180,top:253)
        precondition(store.selected == .peek,"Browsing backward changed applied icon")
        click(panel,x:280,top:120)
        precondition(store.selected == .classic)
        click(panel,x:180,top:253)
        click(panel,x:280,top:120)
        precondition(store.selected == .classic,"Left boundary wrapped")
        guard let stage=findStage(host) else { fatalError("Native stage missing") }
        precondition(stage.focusRingType == .none,"Stage draws a focus ring")
        // Catch a moving shelf, then reverse while holding it. Neither grab nor
        // dragging may jump to the logical destination or apply the preview.
        stage.keyDown(with:NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,characters:"\u{F703}",charactersIgnoringModifiers:"\u{F703}",isARepeat:false,keyCode:124)!)
        RunLoop.main.run(until:Date().addingTimeInterval(0.07))
        precondition(stage.page > 0.05 && stage.page < 0.95,"No intermediate moving position")
        let beforeGrab=stage.page
        stage.mouseDown(with:event(.leftMouseDown,panel:panel,point:NSPoint(x:280,y:220)))
        let grabbed=stage.page
        precondition(abs(grabbed-beforeGrab)<0.15,"Grab jumped to destination")
        let step=AppIconStageLayout(width:stage.bounds.width).step
        stage.mouseDragged(with:event(.leftMouseDragged,panel:panel,point:NSPoint(x:268,y:220)))
        precondition(abs(stage.page-grabbed-12/step)<0.0001,"Drag does not follow pointer 1:1")
        stage.mouseDragged(with:event(.leftMouseDragged,panel:panel,point:NSPoint(x:292,y:220)))
        precondition(abs(stage.page-grabbed+12/step)<0.0001,"Reverse drag jumped")
        _ = try snapshot(host,"icon-stage-grabbed-no-ring")
        stage.mouseUp(with:event(.leftMouseUp,panel:panel,point:NSPoint(x:292,y:220)))
        pump()
        precondition(!stage.isAnimating,"Settled shelf kept an animation timer")
        precondition(store.selected == .classic,"Reversing applied a preview")
        // Native pointer drag moves the shelf, then the centered icon is applied separately.
        drag(panel,from:NSPoint(x:280,y:220),to:NSPoint(x:148,y:220))
        precondition(store.selected == .classic,"Dragging changed applied icon")
        click(panel,x:280,top:120)
        precondition(store.selected != .classic,"Drag failed to center the next icon")
        _ = try snapshot(host,"icon-stage-dragged")
        // Check the minimum-width settings presentation without touching system accessibility preferences.
        let narrow=NSHostingView(rootView:AppIconGallery(icons:store).padding(14).frame(width:480))
        narrow.frame=NSRect(x:0,y:0,width:480,height:343)
        _ = try snapshot(narrow,"icon-stage-narrow")
        print("Native shelf: no focus ring, pointer following, interrupted/reversed motion, timer stop, explicit apply and narrow layout passed.")
    }
    static func checkFaceRim(_ bitmap: NSBitmapImageRep) {
        let inset = 74
        let interior = inset..<(512 - inset)
        var darkPixels = 0
        for row in 0..<512 {
            for column in 0..<512 where !interior.contains(row) || !interior.contains(column) {
                guard let color = bitmap.colorAt(x: column, y: row)?.usingColorSpace(.sRGB), color.alphaComponent >= 0.78 else { continue }
                if max(color.redComponent, color.greenComponent, color.blueComponent) <= 0.25 { darkPixels += 1 }
            }
        }
        precondition(darkPixels == 0, "Lamp Face has \(darkPixels) near-opaque dark pixels along its outer edge")
    }
    @MainActor static func findStage(_ view:NSView)->AppIconStageView? {
        if let stage=view as? AppIconStageView { return stage }
        for child in view.subviews { if let stage=findStage(child) { return stage } }
        return nil
    }
    @MainActor static func pump() { RunLoop.main.run(until:Date().addingTimeInterval(0.55)) }
    @MainActor static func click(_ panel:NSWindow,x:CGFloat,top:CGFloat,settle:Bool=true) {
        for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
            panel.sendEvent(event(type,panel:panel,point:NSPoint(x:x,y:panel.frame.height-top)))
        }
        if settle { pump() }
    }
    @MainActor static func drag(_ panel:NSWindow,from:NSPoint,to:NSPoint) {
        for i in 0...5 {
            let t=CGFloat(i)/5
            let point=NSPoint(x:from.x+(to.x-from.x)*t,y:from.y+(to.y-from.y)*t)
            NSApp.postEvent(event(i == 0 ? .leftMouseDown : i == 5 ? .leftMouseUp : .leftMouseDragged,panel:panel,point:point),atStart:false)
        }
        let deadline=Date().addingTimeInterval(0.2)
        while let event=NSApp.nextEvent(matching:.any,until:deadline,inMode:.default,dequeue:true) { NSApp.sendEvent(event) }
        pump()
    }
    @MainActor static func event(_ type:NSEvent.EventType,panel:NSWindow,point:NSPoint)->NSEvent {
        NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:0)!
    }
    @MainActor static func snapshot(_ host:NSView,_ name:String)throws->Data {
        host.layoutSubtreeIfNeeded()
        guard let rep=host.bitmapImageRepForCachingDisplay(in:host.bounds) else { fatalError("No image") }
        host.cacheDisplay(in:host.bounds,to:rep)
        let data=rep.representation(using:.png,properties:[:])!
        try data.write(to:URL(fileURLWithPath:FileManager.default.currentDirectoryPath+"/.build/icon-reference/"+name+".png"))
        return data
    }
}
#if ICON_STAGE_STANDALONE
extension Color {
    init(hex:UInt) { self.init(red:Double((hex>>16)&255)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255) }
}
#endif
