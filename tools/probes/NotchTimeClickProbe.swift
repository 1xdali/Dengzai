import AppKit
import SwiftUI
@main struct NotchTimeClickProbe {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        for character in "起来活动继续工作" {
            let rows=PixelClockGlyph.rows[character]!
            precondition(rows.count==12 && rows.allSatisfy { $0.count==12 })
            precondition(!PixelClockGlyph(character:character).path(in:CGRect(x:0,y:0,width:24,height:24)).isEmpty)
        }
        let domain="notch-time-click-"+UUID().uuidString
        let d=UserDefaults(suiteName:domain)!
        let pref=NotchPreferences(defaults:d),model=ClockModel(defaults:d)
        let music=AppleMusicStore(openMusic:{})
        model.numberVisibilityRaw=NumberVisibility.hideSeconds.rawValue
        pref.showsMusic=false;pref.showsMarket=false
        let expansion=NotchExpansionState()
        for simple in [false,true] {
            pref.allowsExpansion=simple;model.use24Hour=true
            let geometry=NotchGeometry.metrics(width:1440,cameraGap:0,safeTop:0,menuHeight:32,showsMusic:false,showsMarket:false,showsSeconds:false,expandable:simple)
            let host=NotchHostingView(rootView:NotchPresentationView(model:model,preferences:pref,music:music,market:nil,geometry:geometry,expansion:expansion,write:{},settings:{}).ignoresSafeArea())
            if #available(macOS 13.3,*) { host.safeAreaRegions=[] }
            let window=NSPanel(contentRect:NSRect(x:300,y:300,width:geometry.size.width,height:geometry.size.height),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            window.isReleasedWhenClosed=false;window.contentView=host;window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps:true)
            RunLoop.main.run(until:Date().addingTimeInterval(0.1))
            let point=NSPoint(x:simple ? geometry.size.width-40 : 40,y:16)
            func click(_ point:NSPoint) {
                for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
                    NSApp.postEvent(NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!,atStart:false)
                }
                let end=Date().addingTimeInterval(0.1)
                while let event=NSApp.nextEvent(matching:.any,until:end,inMode:.default,dequeue:true) { NSApp.sendEvent(event) }
            }
            for expected in [false,true] {
                for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
                    NSApp.postEvent(NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!,atStart:false)
                }
                let end=Date().addingTimeInterval(0.1)
                while let event=NSApp.nextEvent(matching:.any,until:end,inMode:.default,dequeue:true) { NSApp.sendEvent(event) }
                precondition(model.use24Hour==expected)
                precondition(!expansion.expanded,"Time click must not expand the compact header")
                precondition(ClockModel(defaults:d).use24Hour==expected)
            }
            let timeHost=NSHostingView(rootView:NotchTimeButton(model:model,showsSession:!simple))
            let normalSize=timeHost.fittingSize
            model.postureEnabled=true
            let start=Date()
            model.sessionStart=start
            _=model.consumePostureReminder(at:start.addingTimeInterval(model.postureIntervalSeconds+1))
            precondition(model.postureDue && model.postureReminderText=="起来活动")
            RunLoop.main.run(until:Date().addingTimeInterval(0.05))
            precondition(timeHost.fittingSize==normalSize,"Reminder must preserve the time slot")
            click(point)
            precondition(!model.postureDue && model.isStanding)
            precondition(model.use24Hour && !expansion.expanded)
            _=model.consumePostureReminder(at:model.sessionStart.addingTimeInterval(model.postureIntervalSeconds+1))
            precondition(model.postureDue && model.postureReminderText=="继续工作")
            RunLoop.main.run(until:Date().addingTimeInterval(0.05))
            precondition(timeHost.fittingSize==normalSize)
            click(point)
            precondition(!model.postureDue && !model.isStanding)
            precondition(model.use24Hour && !expansion.expanded)
            model.postureEnabled=false
            window.orderOut(nil)
        }
        d.removePersistentDomain(forName:domain)
        print("PASS: fixed/simple Notch format clicks and work/activity reminders with stable time-slot size")
    }
}
