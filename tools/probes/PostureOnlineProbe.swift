import AppKit
@main struct PostureOnlineProbe {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain="posture-online-"+UUID().uuidString
        let d=UserDefaults(suiteName:domain)!
        defer { d.removePersistentDomain(forName:domain) }
        let t=Calendar.current.date(from:DateComponents(year:2026,month:11,day:5,hour:12))!
        let m=ClockModel(defaults:d);m.sessionStart=t;m.date=t;m.postureEnabled=true
        let online=PostureAvailability(model:m)
        online.set(.display,inactive:true,at:t.addingTimeInterval(600))
        online.set(.sleep,inactive:true,at:t.addingTimeInterval(601))
        precondition(m.postureElapsed(at:t.addingTimeInterval(5000))==600)
        online.set(.sleep,inactive:false,at:t.addingTimeInterval(4200))
        precondition(m.postureElapsed(at:t.addingTimeInterval(5000))==600)
        online.set(.display,inactive:false,at:t.addingTimeInterval(4201))
        precondition(m.postureElapsed(at:t.addingTimeInterval(4801))==1200)
        precondition(!m.consumePostureReminder(at:t.addingTimeInterval(4801)))
        precondition(m.consumePostureReminder(at:t.addingTimeInterval(5401)))
        let restored=ClockModel(defaults:d)
        precondition(restored.postureElapsed(at:t.addingTimeInterval(4801))==1200)
        let paused=Date().addingTimeInterval(-200)
        m.setPostureTrackingActive(false,at:paused)
        let reboot=ClockModel(defaults:d)
        let before=reboot.postureElapsed(at:Date())
        reboot.setPostureTrackingActive(true)
        precondition(abs(reboot.postureElapsed(at:Date())-before)<1)
        // Activity across midnight: only ten minutes of the resumed day count.
        let d2name=domain+"-midnight",d2=UserDefaults(suiteName:domain+"-midnight")!
        defer { d2.removePersistentDomain(forName:d2name) }
        let a=ClockModel(defaults:d2)
        let evening=Calendar.current.date(from:DateComponents(year:2026,month:11,day:5,hour:23,minute:40))!
        a.togglePosture(at:evening)
        a.setPostureTrackingActive(false,at:evening.addingTimeInterval(600))
        a.setPostureTrackingActive(true,at:evening.addingTimeInterval(3600))
        a.date=evening.addingTimeInterval(4200)
        precondition(a.standingMinutesToday==10)
        precondition(a.cycleStandingElapsed==1200)
        a.togglePosture(at:a.date)
        precondition(a.standingMinutesToday==10)
        // Locked and screen-off reasons may arrive in either order.
        let lock=PostureAvailability(model:a),at=a.date
        lock.set(.lock,inactive:true,at:at)
        lock.set(.display,inactive:true,at:at.addingTimeInterval(1))
        lock.set(.lock,inactive:false,at:at.addingTimeInterval(300))
        precondition(a.postureElapsed(at:at.addingTimeInterval(400))==0)
        lock.set(.display,inactive:false,at:at.addingTimeInterval(600))
        precondition(a.postureElapsed(at:at.addingTimeInterval(660))==60)
        print("PASS: sleep/screen overlap, frozen reminders, persisted offline time, resume, midnight totals and lock/display ordering")
    }
}
