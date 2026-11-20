import AppKit
import Combine
import CoreGraphics
import SwiftUI

struct HissorySession: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var app: String
    var bundle: String
    var start: Date
    var end: Date
    var recordedInApplications: Bool? = nil
    var duration: TimeInterval { max(0,end.timeIntervalSince(start)) }
}

/// Uses the installed bundle location, with exact identities for known system overlays.
enum HissoryAppPolicy {
    static let excludedBundles:Set<String> = [
        "com.apple.notificationcenterui", "com.apple.UserNotificationCenter",
        "com.apple.SecurityAgent", "com.apple.SecurityAgentHelper",
        "com.apple.SecurityAgentHelper.arm64", "com.apple.SecurityAgentHelper.x86_64",
        "com.apple.LocalAuthentication.UIAgent"
    ]
    static func excludes(bundle:String?,executablePath:String? = nil) -> Bool {
        if let bundle,excludedBundles.contains(bundle) { return true }
        guard let executablePath else { return false }
        let path = URL(fileURLWithPath:executablePath).standardizedFileURL.path
        let paths:Set<String> = [
            "/System/Library/CoreServices/NotificationCenter.app/Contents/MacOS/NotificationCenter",
            "/System/Library/CoreServices/UserNotificationCenter.app/Contents/MacOS/UserNotificationCenter",
            "/System/Library/Frameworks/LocalAuthentication.framework/Support/coreautha.bundle/Contents/MacOS/coreautha",
            "/System/Library/Frameworks/Security.framework/Versions/A/MachServices/SecurityAgent.bundle/Contents/MacOS/SecurityAgent"
        ]
        if paths.contains(path) { return true }
        let root = "/System/Library/Frameworks/Security.framework/Versions/A/MachServices/SecurityAgent.bundle/Contents/XPCServices/"
        return ["arm64","x86_64"].contains { path == root+"SecurityAgentHelper-"+$0+".xpc/Contents/MacOS/SecurityAgentHelper-"+$0 }
    }
    static func includes(_ session:HissorySession) -> Bool { !excludes(bundle:session.bundle) }

    private static let applicationRoots = [
        URL(fileURLWithPath: "/Applications", isDirectory: true),
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true),
        URL(fileURLWithPath: "/System/Applications", isDirectory: true),
        // Safari's entry in /Applications resolves to the system's sealed app volume.
        URL(fileURLWithPath: "/System/Cryptexes/App/System/Applications", isDirectory: true)
    ].map { $0.resolvingSymlinksInPath().standardizedFileURL.pathComponents }

    static func isInstalledApp(_ bundleURL: URL?, executableURL: URL? = nil) -> Bool {
        guard let bundleURL, bundleURL.isFileURL, bundleURL.pathExtension.lowercased() == "app" else { return false }
        let bundle = bundleURL.resolvingSymlinksInPath().standardizedFileURL
        let parts = bundle.pathComponents
        let packageExtensions: Set<String> = ["app", "bundle", "xpc", "framework", "appex", "plugin"]
        guard bundle.pathExtension.lowercased() == "app", applicationRoots.contains(where: { root in
            parts.count > root.count && parts.starts(with: root) && parts.dropFirst(root.count).dropLast().allSatisfy {
                !packageExtensions.contains(($0 as NSString).pathExtension.lowercased())
            }
        }) else { return false }
        guard let executableURL else { return true }
        let executable = executableURL.resolvingSymlinksInPath().standardizedFileURL
        return executable.deletingLastPathComponent().pathComponents == parts + ["Contents", "MacOS"]
    }

}

struct HissoryAppUsage: Identifiable {
    var id:String { bundle }
    let bundle:String
    let name:String
    var duration:TimeInterval
}

/// Summaries use bundle identity, including when an app changes its display name.
struct HissoryDayFilter {
    let sessions:[HissorySession]
    let bundle:String?
    var apps:[HissoryAppUsage] {
        var totals:[String:HissoryAppUsage] = [:]
        for session in sessions where HissoryAppPolicy.includes(session) && session.duration > 0 {
            let previous = totals[session.bundle]?.duration ?? 0
            totals[session.bundle] = HissoryAppUsage(bundle:session.bundle,name:session.app,duration:previous+session.duration)
        }
        return totals.values.sorted {
            if $0.duration != $1.duration { return $0.duration > $1.duration }
            if $0.name != $1.name { return $0.name < $1.name }
            return $0.bundle < $1.bundle
        }
    }
    var visible:[HissorySession] { sessions.filter { HissoryAppPolicy.includes($0) && $0.duration > 0 && (bundle == nil || $0.bundle == bundle) } }
    var total:TimeInterval { visible.reduce(0) { $0+$1.duration } }
    var isDayEmpty:Bool { !sessions.contains { HissoryAppPolicy.includes($0) && $0.duration > 0 } }
    var isSelectionEmpty:Bool { !isDayEmpty && visible.isEmpty }
}

/// Sampling attributes the elapsed interval to the previous foreground app.
/// Unknown gaps, idle time and unavailable intervals never become app usage.
struct HissoryLedger {
    var sessions: [HissorySession] = []
    private var last: Date?
    private var previous: (name:String,bundle:String)?
    private var wasAvailable = false
    mutating func sample(at now:Date,app:String?,bundle:String?,available:Bool,idleSeconds:Double,calendar:Calendar = .current,executablePath:String? = nil,installedApp:Bool = true) {
        let excluded = !installedApp || HissoryAppPolicy.excludes(bundle:bundle,executablePath:executablePath)
        defer {
            last = max(last ?? now,now)
            previous = excluded ? nil : app.flatMap { name in bundle.map { (name,$0) } }
            wasAvailable = !excluded && available && idleSeconds < 120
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
                sessions.append(HissorySession(app:previous.name,bundle:previous.bundle,start:cursor,end:boundary,recordedInApplications:true))
            }
            cursor = boundary
        }
    }
}

#if UNIT_TEST || FEATURE_WORKER
@MainActor final class HissoryTracker: ObservableObject {
    private(set) var sessions: [HissorySession] = []
    @Published private(set) var current = "等待应用"
    @Published private(set) var currentBundle:String?
    @Published private(set) var idle = false
    @Published var day = Calendar.current.startOfDay(for:Date())
    @Published private(set) var storageError: String?
    @Published private(set) var isLoading = true
    private var loader:HistoryLoader<HissoryHistory>?
    private var ledger = HissoryLedger()
    private var presence = SnakePresence()
    private var foregroundSession:HissorySession?
    private var timer: Timer?
    private var observations: [(NotificationCenter,NSObjectProtocol)] = []
    private var reasons = Set<String>()
    private var lastSave = Date.distantPast
    private var observedDay = Calendar.current.startOfDay(for:Date())
    private var days:[Date:[HissorySession]] = [:]
    private var dayTotals:[Date:TimeInterval] = [:]
    private var appTotals:[Date:[String:TimeInterval]] = [:]
    private var dirtyDays=Set<Date>()
    private var hiddenLegacyIDs=Set<UUID>()
    private var foregroundInstallation: (pid: pid_t, url: URL?, allowed: Bool)?
    private let file:URL
    private let writer = DispatchQueue(label:"local.dali.dengzai.hissory-save",qos:.utility)
    init(directory:URL? = nil,legacyFile:URL? = nil,
         legacyApplicationURL: @escaping @Sendable (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }) {
        let directory = directory ?? DengzaiData.current.directory(.hissory)
        file = directory.appendingPathComponent("sessions.json")
        let file=self.file
        let legacy=legacyFile ?? DengzaiData.current.support.appendingPathComponent("HissoryPhosphor/sessions.json")
        loader=HistoryLoader(load: {
            var records:[HissorySession]=[]
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            let daily=directory.appendingPathComponent("days")
            let marker=directory.appendingPathComponent("daily-v1")
            if FileManager.default.fileExists(atPath:marker.path) {
                let files=try FileManager.default.contentsOfDirectory(at:daily,includingPropertiesForKeys:nil).filter { $0.pathExtension == "json" }
                records=try files.flatMap { try JSONDecoder().decode([HissorySession].self,from:Data(contentsOf:$0)) }.sorted { $0.start < $1.start }
            } else {
                let source=FileManager.default.fileExists(atPath:file.path) ? file : legacy
                if FileManager.default.fileExists(atPath:source.path) {
                    records=try JSONDecoder().decode([HissorySession].self,from:Data(contentsOf:source))
                }
                try FileManager.default.createDirectory(at:daily,withIntermediateDirectories:true)
                let grouped=Dictionary(grouping:records) { Calendar.current.startOfDay(for:$0.start) }
                for (day,records) in grouped {
                    try JSONEncoder().encode(records).write(to:HissoryTracker.dayFile(day,in:directory),options:.atomic)
                }
                // Commit migration only after every shard is safely written. Keep the source intact.
                try Data("1".utf8).write(to:marker,options:.atomic)
            }
            return HissoryHistory(records, legacyApplicationURL: legacyApplicationURL)
        },finished:{ [weak self] in self?.finishHistoryLoad() })
    }
    func finishHistoryLoad() {
        guard isLoading,let loader else { return }
        switch loader.completed() {
        case .success(let history):
            let recent=ledger.sessions
            days=history.days;dayTotals=history.totals;appTotals=history.apps
            hiddenLegacyIDs=history.hiddenIDs
            for session in recent { index(session) }
            sessions=history.sessions+sessions
        case .failure:
            storageError="使用记录读取失败，原文件已保留"
        }
        ledger.sessions=Array(ledger.sessions.suffix(1))
        isLoading=false;self.loader=nil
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
        let url = front?.bundleURL
        if let front {
            if foregroundInstallation?.pid != front.processIdentifier || foregroundInstallation?.url != url {
                foregroundInstallation = (front.processIdentifier,url,HissoryAppPolicy.isInstalledApp(url,executableURL:front.executableURL))
            }
        } else { foregroundInstallation = nil }
        recordForeground(at:now,app:front?.localizedName,bundle:front?.bundleIdentifier ?? front?.localizedName,idleSeconds:idleSeconds,
                         executablePath:front?.executableURL?.path,installedApp:foregroundInstallation?.allowed == true)
    }
    func recordForeground(at now:Date,app:String?,bundle:String?,idleSeconds:Double,executablePath:String? = nil,installedApp:Bool = true) {
        let systemOverlay = HissoryAppPolicy.excludes(bundle:bundle,executablePath:executablePath)
        let excluded = !installedApp || systemOverlay
        let mood = presence.sample(at:now,bundle:bundle,idle:idleSeconds,available:reasons.isEmpty && !systemOverlay)
        if SnakePresenceState.shared.mood != mood { SnakePresenceState.shared.mood = mood }
        let isIdle = excluded || !reasons.isEmpty || idleSeconds >= 120
        if idle != isIdle { idle = isIdle }
        if foregroundSession?.bundle != bundle || idle {
            foregroundSession = nil
            if !idle,let app,let bundle { foregroundSession = HissorySession(app:app,bundle:bundle,start:now,end:now) }
        }
        if !idle,foregroundSession == nil,let app,let bundle {
            foregroundSession = HissorySession(app:app,bundle:bundle,start:now,end:now)
        }
        let name = excluded ? "暂停记录" : (app ?? "等待应用")
        if current != name { current = name }
        let visibleBundle = excluded ? nil : bundle
        if currentBundle != visibleBundle { currentBundle = visibleBundle }
        let previousCount=ledger.sessions.count
        let previousLast=ledger.sessions.last
        ledger.sample(at:now,app:app,bundle:bundle,available:reasons.isEmpty,idleSeconds:idleSeconds,executablePath:executablePath,installedApp:installedApp)
        if previousCount != ledger.sessions.count || previousLast?.end != ledger.sessions.last?.end {
            objectWillChange.send()
            if let previousLast, let replacement=ledger.sessions.dropFirst(previousCount-1).first,
               replacement.end != previousLast.end {
                index(replacement,replacing:previousLast)
                if let last=sessions.indices.last,sessions[last].id == replacement.id { sessions[last]=replacement }
            }
            for session in ledger.sessions.dropFirst(previousCount) {
                index(session)
                if HissoryAppPolicy.includes(session) { sessions.append(session) }
            }
            if !isLoading && ledger.sessions.count > 1 { ledger.sessions=Array(ledger.sessions.suffix(1)) }
        }
        if now.timeIntervalSince(lastSave) >= 30 { save() }
    }
    func save() {
        guard !isLoading,storageError == nil else { return }
        lastSave = Date()
        let snapshots=dirtyDays.map { ($0,days[$0] ?? []) }
        guard !snapshots.isEmpty else { return }
        dirtyDays.removeAll()
        let directory=file.deletingLastPathComponent()
        writer.async { [weak self] in
            do {
                for (day,records) in snapshots {
                    try JSONEncoder().encode(records).write(to:Self.dayFile(day,in:directory),options:.atomic)
                }
            } catch {
                Task { @MainActor [weak self] in
                    self?.dirtyDays.formUnion(snapshots.map { $0.0 })
                    self?.storageError = "使用记录保存失败，原文件已保留"
                }
            }
        }
    }
    nonisolated static func dayFile(_ day:Date,in directory:URL) -> URL {
        directory.appendingPathComponent("days").appendingPathComponent(String(Int64(day.timeIntervalSince1970))+".json")
    }
    private func index(_ session:HissorySession,replacing old:HissorySession? = nil) {
        let day=Calendar.current.startOfDay(for:session.start)
        if let old,let last=days[day]?.indices.last,days[day]?[last].id == old.id { days[day]?[last]=session }
        else { days[day,default:[]].append(session) }
        guard HissoryAppPolicy.includes(session) else { return }
        let delta=session.duration-(old?.duration ?? 0)
        dayTotals[day,default:0] += delta
        appTotals[day,default:[:]][session.app,default:0] += delta
        dirtyDays.insert(day)
    }

    func stop() {
        finishHistoryLoad()
        timer?.invalidate(); timer = nil
        observations.forEach { $0.0.removeObserver($0.1) }; observations = []
        tick(); save(); writer.sync {}
    }
    var visible: [HissorySession] { sessions(on:day) }
    var total: TimeInterval { dayTotals[Calendar.current.startOfDay(for:day)] ?? 0 }
    var totals: [(String,TimeInterval)] {
        (appTotals[Calendar.current.startOfDay(for:day)] ?? [:]).map { ($0.key,$0.value) }.sorted { $0.1 > $1.1 }
    }
    func shift(_ offset:Int) {
        if let next = Calendar.current.date(byAdding:.day,value:offset,to:day), next <= Date() { day = next }
    }
    func sessions(on date:Date) -> [HissorySession] {
        (days[Calendar.current.startOfDay(for:date)] ?? []).filter { !hiddenLegacyIDs.contains($0.id) }
    }
    func recentSessions(on date:Date,limit:Int) -> [HissorySession] {
        let records=days[Calendar.current.startOfDay(for:date)] ?? []
        return Array(records.reversed().lazy.filter { !self.hiddenLegacyIDs.contains($0.id) }.prefix(limit)).reversed()
    }
    func recordedDays(in range:Range<Date>) -> [Date] {
        dayTotals.keys.filter { range.contains($0) && dayTotals[$0,default:0] > 0 }
    }
    var currentSession:HissorySession? {
        guard !idle else { return nil }
        if let last = sessions.last,last.bundle == currentBundle,
           Calendar.current.isDateInToday(last.end),
           last.end >= (foregroundSession?.start ?? .distantPast) { return last }
        return foregroundSession
    }
    var previousSession:HissorySession? {
        if let currentSession, sessions.last?.id == currentSession.id { return sessions.dropLast().last }
        return sessions.last
    }

}

#endif

func hissoryDurationText(_ seconds:TimeInterval) -> String {
    let n = Int(seconds)
    return n >= 3600 ? String(format:"%dh %02dm",n/3600,n%3600/60) : n >= 60 ? "\(n/60)m \(n%60)s" : "\(n)s"
}

private struct HissoryHistory {
    var sessions:[HissorySession]
    var days:[Date:[HissorySession]]
    var totals:[Date:TimeInterval]=[:]
    var apps:[Date:[String:TimeInterval]]=[:]
    var hiddenIDs = Set<UUID>()
    init(_ sessions:[HissorySession], legacyApplicationURL: (String) -> URL?) {
        self.sessions=[]
        // Keep the raw shards intact; older entries lack a source path, so resolve once per bundle.
        days=Dictionary(grouping:sessions) { Calendar.current.startOfDay(for:$0.start) }
        var legacyAllowed: [String:Bool] = [:]
        for session in sessions {
            let allowed: Bool
            if !HissoryAppPolicy.includes(session) { allowed = false }
            else if let recorded = session.recordedInApplications { allowed = recorded }
            else if let cached = legacyAllowed[session.bundle] { allowed = cached }
            else {
                allowed = HissoryAppPolicy.isInstalledApp(legacyApplicationURL(session.bundle))
                legacyAllowed[session.bundle] = allowed
            }
            guard allowed else { hiddenIDs.insert(session.id); continue }
            self.sessions.append(session)
            let day = Calendar.current.startOfDay(for:session.start)
            totals[day,default:0] += session.duration
            apps[day,default:[:]][session.app,default:0] += session.duration
        }
    }
}
