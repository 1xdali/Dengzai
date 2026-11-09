import AppKit
import Combine
import CoreGraphics
import SwiftUI

struct HissorySession: Codable, Identifiable, Sendable {
    var id = UUID()
    var app: String
    var bundle: String
    var start: Date
    var end: Date
    var duration: TimeInterval { max(0,end.timeIntervalSince(start)) }
}

/// Sampling attributes the elapsed interval to the previous foreground app.
/// Unknown gaps, idle time and unavailable intervals never become app usage.
struct HissoryLedger {
    var sessions: [HissorySession] = []
    private var last: Date?
    private var previous: (name:String,bundle:String)?
    private var wasAvailable = false
    mutating func sample(at now:Date,app:String?,bundle:String?,available:Bool,idleSeconds:Double,calendar:Calendar = .current) {
        defer {
            last = max(last ?? now,now)
            previous = app.flatMap { name in bundle.map { (name,$0) } }
            wasAvailable = available && idleSeconds < 120
        }
        guard let last, let previous, wasAvailable, now > last, now.timeIntervalSince(last) < 15 else { return }
        let end = min(now,now.addingTimeInterval(120-max(0,idleSeconds)))
        var cursor = last
        while cursor < end {
            let midnight = calendar.date(byAdding:.day,value:1,to:calendar.startOfDay(for:cursor))!
            let boundary = min(end,midnight)
            if let index = sessions.indices.last, sessions[index].bundle == previous.bundle,
               abs(sessions[index].end.timeIntervalSince(cursor)) < 0.01,
               calendar.isDate(sessions[index].start,inSameDayAs:cursor) {
                sessions[index].end = boundary
            } else {
                sessions.append(HissorySession(app:previous.name,bundle:previous.bundle,start:cursor,end:boundary))
            }
            cursor = boundary
        }
    }
}

@MainActor final class HissoryTracker: ObservableObject {
    @Published private(set) var sessions: [HissorySession] = []
    @Published private(set) var current = "等待应用"
    @Published private(set) var currentBundle:String?
    @Published private(set) var idle = false
    @Published var day = Calendar.current.startOfDay(for:Date())
    @Published private(set) var storageError: String?
    private var ledger = HissoryLedger()
    private var foregroundSession:HissorySession?
    private var timer: Timer?
    private var observations: [(NotificationCenter,NSObjectProtocol)] = []
    private var reasons = Set<String>()
    private var lastSave = Date.distantPast
    private var observedDay = Calendar.current.startOfDay(for:Date())
    private let file:URL
    private let writer = DispatchQueue(label:"local.dali.dengzai.hissory-save",qos:.utility)
    init(directory:URL? = nil,legacyFile:URL? = nil) {
        let support = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
        let directory = directory ?? support.appendingPathComponent("DengzaiHissory")
        file = directory.appendingPathComponent("sessions.json")
        do {
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            let legacy = legacyFile ?? support.appendingPathComponent("HissoryPhosphor/sessions.json")
            let source = FileManager.default.fileExists(atPath:file.path) ? file : legacy
            if FileManager.default.fileExists(atPath:source.path) {
                ledger.sessions = try JSONDecoder().decode([HissorySession].self,from:Data(contentsOf:source))
                sessions = ledger.sessions
                if source != file { try JSONEncoder().encode(sessions).write(to:file,options:.atomic) }
            }
        } catch { storageError = "使用记录读取失败，原文件已保留" }
    }
    func start() {
        guard timer == nil else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        func observe(_ center:NotificationCenter,_ name:Notification.Name,reason:String? = nil,unavailable:Bool = false) {
            let token = center.addObserver(forName:name,object:nil,queue:.main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if let reason {
                        if unavailable { self.reasons.insert(reason) } else { self.reasons.remove(reason) }
                    }
                    self.tick(); self.save()
                }
            }
            observations.append((center,token))
        }
        observe(workspace,NSWorkspace.didActivateApplicationNotification)
        observe(workspace,NSWorkspace.willSleepNotification,reason:"sleep",unavailable:true)
        observe(workspace,NSWorkspace.didWakeNotification,reason:"sleep")
        observe(workspace,NSWorkspace.screensDidSleepNotification,reason:"display",unavailable:true)
        observe(workspace,NSWorkspace.screensDidWakeNotification,reason:"display")
        observe(workspace,NSWorkspace.sessionDidResignActiveNotification,reason:"session",unavailable:true)
        observe(workspace,NSWorkspace.sessionDidBecomeActiveNotification,reason:"session")
        observe(DistributedNotificationCenter.default(),Notification.Name("com.apple.screenIsLocked"),reason:"lock",unavailable:true)
        observe(DistributedNotificationCenter.default(),Notification.Name("com.apple.screenIsUnlocked"),reason:"lock")
        if CGDisplayIsAsleep(CGMainDisplayID()) != 0 { reasons.insert("display") }
        if let session = CGSessionCopyCurrentDictionary() as? [String:Any] {
            if session["CGSSessionScreenIsLocked"] as? Bool == true { reasons.insert("lock") }
            if session[kCGSessionOnConsoleKey as String] as? Bool == false { reasons.insert("session") }
        }
        tick()
        timer = Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        timer?.tolerance = 0.3
    }
    func tick() {
        let now = Date(), front = NSWorkspace.shared.frontmostApplication
        let today = Calendar.current.startOfDay(for:now)
        if today != observedDay {
            if Calendar.current.isDate(day,inSameDayAs:observedDay) { day = today }
            observedDay = today
        }
        let idleSeconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:CGEventType(rawValue:UInt32.max)!)
        recordForeground(at:now,app:front?.localizedName,bundle:front?.bundleIdentifier ?? front?.localizedName,idleSeconds:idleSeconds)
    }
    func recordForeground(at now:Date,app:String?,bundle:String?,idleSeconds:Double) {
        let isIdle = !reasons.isEmpty || idleSeconds >= 120
        if idle != isIdle { idle = isIdle }
        if foregroundSession?.bundle != bundle || idle {
            foregroundSession = nil
            if !idle,let app,let bundle { foregroundSession = HissorySession(app:app,bundle:bundle,start:now,end:now) }
        }
        if !idle,foregroundSession == nil,let app,let bundle {
            foregroundSession = HissorySession(app:app,bundle:bundle,start:now,end:now)
        }
        let name = app ?? "等待应用"
        if current != name { current = name }
        if currentBundle != bundle { currentBundle = bundle }
        ledger.sample(at:now,app:app,bundle:bundle,available:reasons.isEmpty,idleSeconds:idleSeconds)
        if sessions.count != ledger.sessions.count || sessions.last?.id != ledger.sessions.last?.id || sessions.last?.end != ledger.sessions.last?.end {
            sessions = ledger.sessions
        }
        if now.timeIntervalSince(lastSave) >= 30 { save() }
    }
    func save() {
        guard storageError == nil else { return }
        lastSave = Date()
        let snapshot = sessions, destination = file
        writer.async { [weak self] in
            do { try JSONEncoder().encode(snapshot).write(to:destination,options:.atomic) }
            catch { Task { @MainActor [weak self] in self?.storageError = "使用记录保存失败" } }
        }
    }
    func stop() {
        timer?.invalidate(); timer = nil
        observations.forEach { $0.0.removeObserver($0.1) }; observations = []
        tick(); save(); writer.sync {}
    }
    var visible: [HissorySession] { sessions(on:day) }
    var total: TimeInterval { visible.reduce(0) { $0+$1.duration } }
    var totals: [(String,TimeInterval)] {
        Dictionary(grouping:visible,by:\.app).map { ($0.key,$0.value.reduce(0) { $0+$1.duration }) }.sorted { $0.1 > $1.1 }
    }
    func shift(_ offset:Int) {
        if let next = Calendar.current.date(byAdding:.day,value:offset,to:day), next <= Date() { day = next }
    }
    func sessions(on date:Date) -> [HissorySession] {
        sessions.filter { Calendar.current.isDate($0.start,inSameDayAs:date) }
    }
    var currentSession:HissorySession? {
        guard !idle else { return nil }
        if let last = sessions.last,last.bundle == currentBundle,
           Calendar.current.isDateInToday(last.end) { return last }
        return foregroundSession
    }
    var previousSession:HissorySession? {
        if let currentSession { return sessions.last { $0.id != currentSession.id } }
        return sessions.last
    }

}

func hissoryDurationText(_ seconds:TimeInterval) -> String {
    let n = Int(seconds)
    return n >= 3600 ? String(format:"%dh %02dm",n/3600,n%3600/60) : n >= 60 ? "\(n/60)m \(n%60)s" : "\(n)s"
}
