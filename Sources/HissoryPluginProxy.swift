import Foundation
import Combine
extension SnakePresenceState {
    /// Publishes only quantised changes, so the per-tick state sync rarely rebuilds snake frames.
    func observe(today sessions:[HissorySession],current:String?,now:Date = Date()) {
        var totals:[String:TimeInterval] = [:]
        for session in sessions { totals[session.bundle,default:0] += session.duration }
        let others = totals.filter { $0.key != current }.sorted { $0.value > $1.value }.prefix(3).reversed()
        var raw = others.map { ($0.key,$0.value) }
        if let current { raw.append((current,max(totals[current] ?? 0,1))) }
        let sum = raw.reduce(0) { $0+$1.1 }
        let next = sum > 0 ? raw.map { SnakeBand(rgb:HissoryBrightColors.rgb($0.0),share:max(1,($0.1/sum*8).rounded())/8) } : []
        if bands != next { bands = next }
        let switches = sessions.filter { now.timeIntervalSince($0.start) < 600 }.count
        let lap = switches >= 6 ? 6.0 : switches <= 1 ? 9.5 : 8
        if lapSeconds != lap { lapSeconds = lap }
    }
}

#if !UNIT_TEST && !FEATURE_WORKER
@MainActor final class HissoryTracker:ObservableObject {
    @Published private(set) var sessions:[HissorySession]=[]
    @Published private(set) var current="等待应用"
    @Published private(set) var currentBundle:String?
    @Published private(set) var idle=false
    @Published var day=Calendar.current.startOfDay(for:Date())
    @Published private(set) var storageError:String?
    @Published private(set) var isLoading=false
    var isResting:()->Bool={false}
    private var foreground:HissorySession?
    private var previous:HissorySession?
    private let engine=FeaturePluginSession()
    private var started=false
    private var days:[Date:[HissorySession]]=[:]
    private var lastRest:Bool?
    private var observedToday=Calendar.current.startOfDay(for:Date())
    private var flightChanges:AnyCancellable?
    init(directory:URL?=nil,legacyFile:URL?=nil) {}
    func start() {
        guard !started,PluginManager.shared.installed.contains("hissory") else { return }
        started=true
        PluginManager.shared.runtime["hissory"]="正在加载"
        isLoading=true
        engine.onError={ [weak self] message in PluginManager.shared.runtime["hissory"]=message;self?.storageError=message;self?.isLoading=false;self?.started=false }
        engine.start(id:"hissory",as:HissoryPluginState.self) { [weak self] state in
            guard let self else { return }
            if PluginManager.shared.runtime["hissory"] != "运行中" { PluginManager.shared.runtime["hissory"]=state.error ?? (state.loading ? "正在加载" : "运行中") }
            if let history=state.history { self.sessions=history;self.days=Dictionary(grouping:history) { Calendar.current.startOfDay(for:$0.start) } }
            let today=Calendar.current.startOfDay(for:state.date)
            if today != self.observedToday {
                if Calendar.current.isDate(self.day,inSameDayAs:self.observedToday) { self.day=today }
                self.observedToday=today
            }
            var records=self.days[today] ?? []
            var changed=false
            for record in state.today {
                if let index=records.lastIndex(where:{$0.id==record.id}) {
                    if records[index].end != record.end { records[index]=record;changed=true }
                } else { records.append(record);changed=true }
            }
            if changed {
                self.days[today]=records
                if self.sessions.last.map({ Calendar.current.isDate($0.start,inSameDayAs:today) }) == true {
                    let first=self.sessions.firstIndex { Calendar.current.isDate($0.start,inSameDayAs:today) } ?? self.sessions.count
                    self.sessions.replaceSubrange(first...,with:records)
                } else { self.sessions.append(contentsOf:records) }
            }
            self.current=state.current;self.currentBundle=state.bundle;self.idle=state.idle
            self.foreground=state.currentSession;self.previous=state.previousSession
            self.isLoading=state.loading;self.storageError=state.error
            if SnakePresenceState.shared.mood != state.mood { SnakePresenceState.shared.mood=state.mood }
            SnakePresenceState.shared.observe(today:records,current:state.idle ? nil : state.bundle)
            let resting=self.isResting()
            if self.lastRest != resting { self.lastRest=resting;self.engine.send(FeatureCommand(action:"resting",flag:resting)) }
        }
    }
    func finishHistoryLoad() {}
    func stop() {}
    func save() {}
    var visible:[HissorySession] { self.sessions(on:day) }
    var total:TimeInterval { visible.reduce(0) { $0+$1.duration } }
    var totals:[(String,TimeInterval)] { HissoryDayFilter(sessions:visible,bundle:nil).apps.map { ($0.name,$0.duration) } }
    func shift(_ offset:Int) { if let value=Calendar.current.date(byAdding:.day,value:offset,to:day),value<=Date() { day=value } }
    func sessions(on date:Date)->[HissorySession] { days[Calendar.current.startOfDay(for:date)] ?? [] }
    var currentSession:HissorySession? { foreground }
    var previousSession:HissorySession? { previous }
    func stopPlugin() async throws {
        try await engine.stop()
        started=false
        sessions=[];days=[:];currentBundle=nil;foreground=nil;previous=nil;isLoading=false;lastRest=nil
    }
}
#endif
