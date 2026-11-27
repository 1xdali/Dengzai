import Foundation
import Combine
extension SnakePresenceState {
    func updatePace(today sessions:[HissorySession],now:Date) {
        let cutoff = now.addingTimeInterval(-600)
        let switches = sessions.suffix(6).filter { $0.start > cutoff }.count
        let lap = switches >= 6 ? 6.0 : switches <= 1 ? 9.5 : 8
        if lapSeconds != lap { lapSeconds = lap }
    }
}

#if !UNIT_TEST && !FEATURE_WORKER
@MainActor final class HissoryTracker:ObservableObject {
    @Published private(set) var current=L("等待应用")
    @Published private(set) var currentBundle:String?
    @Published private(set) var idle=false
    @Published var day=Calendar.current.startOfDay(for:Date())
    @Published private(set) var storageError:String?
    @Published private(set) var isLoading=false
    @Published private(set) var currentSession:HissorySession?
    @Published private(set) var previousSession:HissorySession?
    private let engine=FeaturePluginSession()
    private var started=false
    @Published private var days:[Date:[HissorySession]]=[:]
    private var observedToday=Calendar.current.startOfDay(for:Date())
    init(directory:URL?=nil,legacyFile:URL?=nil) {}
    func start() {
        guard !started,PluginManager.shared.installedListing(.hissory) != nil else { return }
        started=true
        PluginManager.shared.setRuntimeStatus(L("正在加载"), for: .hissory)
        isLoading=true
        engine.onError={ [weak self] message in PluginManager.shared.setRuntimeStatus(L(message), for: .hissory);self?.storageError=L(message);self?.isLoading=false;self?.started=false }
        engine.start(id:FeaturePluginID.hissory.rawValue,as:HissoryPluginState.self) { [weak self] state in
            guard let self else { return }
            let status=state.error.map { L($0) } ?? (state.loading ? L("正在加载") : L("运行中"))
            PluginManager.shared.setRuntimeStatus(status, for: .hissory)
            self.apply(state)
        }
    }
    func apply(_ state:HissoryPluginState) {
        let calendar=Calendar.current
        if let history=state.history { days=Dictionary(grouping:history) { calendar.startOfDay(for:$0.start) } }
        let today=calendar.startOfDay(for:state.date)
        if today != observedToday {
            if calendar.isDate(day,inSameDayAs:observedToday) { day=today }
            observedToday=today
        }
        // The first sample after midnight can extend or create yesterday's last record.
        // The worker includes that record as previousSession, outside its today array.
        if let previous=state.previousSession,previous.duration>0,previous != previousSession {
            let previousDay=calendar.startOfDay(for:previous.start)
            if previousDay != today { merge([previous],on:previousDay) }
        }
        merge(state.today,on:today)
        let localizedCurrent = (state.current == "等待应用" || state.current == "暂停记录") ? L(state.current) : state.current
        if current != localizedCurrent { current=localizedCurrent }
        if currentBundle != state.bundle { currentBundle=state.bundle }
        if idle != state.idle { idle=state.idle }
        if currentSession != state.currentSession { currentSession=state.currentSession }
        if previousSession != state.previousSession { previousSession=state.previousSession }
        if isLoading != state.loading { isLoading=state.loading }
        let localizedError = state.error.map { L($0) }
        if storageError != localizedError { storageError=localizedError }
        let snake=SnakePresenceState.shared
        if snake.mood != state.mood { snake.mood=state.mood }
        snake.updatePace(today:days[today] ?? [],now:state.date)
    }
    private func merge(_ records:[HissorySession],on day:Date) {
        var updated:[HissorySession]?
        let existing=days[day] ?? []
        for record in records {
            if let index=(updated ?? existing).lastIndex(where:{$0.id==record.id}) {
                guard (updated ?? existing)[index] != record else { continue }
                if updated == nil { updated=existing }
                updated?[index]=record
            } else {
                if updated == nil { updated=existing }
                updated?.append(record)
            }
        }
        if let updated { days[day]=updated }
    }
    func finishHistoryLoad() {}
    func stop() {}
    func save() {}
    var visible:[HissorySession] { self.sessions(on:day) }
    var total:TimeInterval { visible.reduce(0) { $0+$1.duration } }
    var totals:[(String,TimeInterval)] { HissoryDayFilter(sessions:visible,bundle:nil).apps.map { ($0.name,$0.duration) } }
    func shift(_ offset:Int) { if let value=Calendar.current.date(byAdding:.day,value:offset,to:day),value<=Date() { day=value } }
    func sessions(on date:Date)->[HissorySession] { days[Calendar.current.startOfDay(for:date)] ?? [] }
    func recordedDays(in range:Range<Date>) -> [Date] {
        days.keys.filter { range.contains($0) && days[$0]?.contains(where: { $0.duration > 0 }) == true }
    }
    func stopPlugin() async throws {
        try await engine.stop()
        started=false
        days=[:];currentBundle=nil;currentSession=nil;previousSession=nil;isLoading=false
    }
}
#endif
