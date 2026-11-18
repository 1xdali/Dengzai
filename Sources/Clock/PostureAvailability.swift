import AppKit
import CoreGraphics

/// Counts only intervals with an awake display and an active, unlocked user session.
/// Independent reasons prevent a system wake from resuming before the screen wakes.
final class PostureAvailability {
    enum Reason: Hashable { case display, sleep, lock, session }
    private let model: ClockModel
    private var inactive: Set<Reason> = []
    private var observers: [(NotificationCenter,NSObjectProtocol)] = []
    init(model:ClockModel) { self.model=model }
    func set(_ reason:Reason,inactive value:Bool,at now:Date = Date()) {
        if value { inactive.insert(reason) } else { inactive.remove(reason) }
        model.setPostureTrackingActive(inactive.isEmpty,at:now)
    }
    func start() {
        guard observers.isEmpty else { return }
        let center=NSWorkspace.shared.notificationCenter
        func observe(_ name:Notification.Name,_ reason:Reason,_ value:Bool) {
            let token=center.addObserver(forName:name,object:nil,queue:.main) { [weak self] _ in self?.set(reason,inactive:value) }
            observers.append((center,token))
        }
        observe(NSWorkspace.screensDidSleepNotification,.display,true)
        observe(NSWorkspace.screensDidWakeNotification,.display,false)
        observe(NSWorkspace.willSleepNotification,.sleep,true)
        observe(NSWorkspace.didWakeNotification,.sleep,false)
        observe(NSWorkspace.sessionDidResignActiveNotification,.session,true)
        observe(NSWorkspace.sessionDidBecomeActiveNotification,.session,false)
        let distributed=DistributedNotificationCenter.default()
        for (name,locked) in [("com.apple.screenIsLocked",true),("com.apple.screenIsUnlocked",false)] {
            let token=distributed.addObserver(forName:Notification.Name(name),object:nil,queue:.main) { [weak self] _ in self?.set(.lock,inactive:locked) }
            observers.append((distributed,token))
        }
        let screens=NSScreen.screens
        let anyDisplayAwake=screens.isEmpty || screens.contains { screen in
            guard let number=screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return true }
            return CGDisplayIsAsleep(CGDirectDisplayID(number.uint32Value)) == 0
        }
        if !anyDisplayAwake { inactive.insert(.display) }
        if let session=CGSessionCopyCurrentDictionary() as? [String:Any], session[kCGSessionOnConsoleKey as String] as? Bool == false { inactive.insert(.session) }
        model.setPostureTrackingActive(inactive.isEmpty)
    }
    func stop() {
        observers.forEach { $0.0.removeObserver($0.1) };observers=[]
    }
    deinit { stop() }
}
