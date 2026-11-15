import Foundation
import Combine
#if !UNIT_TEST && !FEATURE_WORKER
@MainActor final class FlightStore:ObservableObject {
    static let shared=FlightStore()
    @Published private(set) var ledger=FlightLedger()
    @Published private(set) var now=Date()
    @Published private(set) var isLoading=false
    @Published private(set) var storageError:String?
    @Published private(set) var earnedSouvenirs:[FlightSouvenir]=[]
    private let engine=FeaturePluginSession()
    private var started=false
    init(directory:URL?=nil) {}
    var elapsed: TimeInterval { ledger.elapsed(at:now) }
    var scheduled: Bool { ledger.mode == .scheduled }
    var phase: TimedFlightPhase? { ledger.cycle?.stage }
    var waiting: Bool { scheduled ? !(ledger.cycle?.wasAvailable ?? false) : ledger.active?.awaySince != nil }
    var resting: Bool { scheduled && (phase == .resting || phase == .awaitingWork) }
    var flying: Bool { scheduled ? (phase == .working || phase == .awaitingActivity) : ledger.active != nil }
    var actionText: String? {
        guard scheduled else { return nil }
        if phase == .awaitingActivity { return "起来活动" }
        if phase == .awaitingWork { return "回到工作" }
        return nil
    }
    var clockHelp: String {
        if phase == .awaitingActivity { return "专注仍在累计，点击开始休息" }
        if phase == .awaitingWork { return (ledger.cycle?.workSeconds ?? 0) >= FlightLedger.minimumTicketDuration ? "点击生成本程机票，并开始下一程专注" : "点击开始下一程专注" }
        return "点击切换 12／24 小时制"
    }
    var title: String {
        if let actionText { return actionText }
        if resting { return "活动中" }
        if waiting { return "已暂停" }
        return flying ? "飞行中" : "已落地"
    }
    var departure: FlightCity { ledger.cycle?.origin ?? ledger.active?.origin ?? FlightCity.city(ledger.nextOriginID ?? ledger.tickets.last?.destination.id ?? ledger.startingCityID) }
    var destination: FlightCity { ledger.currentDestination(at:now) }
    var elapsedText: String { let m = Int(elapsed)/60; return m >= 60 ? "\(m/60)h \(m%60)m" : "\(m)m" }
    var countdown: String {
        guard let trip = ledger.cycle else { return "" }
        let seconds = Int(ceil(max(0,resting ? trip.restGoal-trip.restSeconds : trip.workGoal-trip.workSeconds)))
        return String(format:"%02d:%02d",seconds/60,seconds%60)
    }

    func start() {
        guard !started,PluginManager.shared.installed.contains("flight") else { return }
        started=true
        PluginManager.shared.runtime["flight"]="正在加载"
        isLoading=true
        engine.onError={ [weak self] error in PluginManager.shared.runtime["flight"]=error;self?.storageError=error;self?.isLoading=false;self?.started=false }
        engine.start(id:"flight",as:FlightPluginState.self) { [weak self] state in
            guard let self else { return }
            if PluginManager.shared.runtime["flight"] != "运行中" { PluginManager.shared.runtime["flight"]=state.error ?? (state.loading ? "正在加载" : "运行中") }
            let changed=self.ledger.tickets.count != state.ledger.tickets.count || (self.earnedSouvenirs.isEmpty && !state.ledger.tickets.isEmpty)
            self.ledger=state.ledger;self.now=state.now;self.isLoading=state.loading;self.storageError=state.error
            if changed { self.earnedSouvenirs=FlightSouvenir.earned(tickets:state.ledger.tickets) }
        }
    }
    func finishHistoryLoad() {}
    func advance() { engine.send(FeatureCommand(action:"advance")) }
    func setMode(_ mode:FocusFlightMode) { engine.send(FeatureCommand(action:"mode",value:mode.rawValue)) }
    func setFocusMinutes(_ value:Int) { engine.send(FeatureCommand(action:"focus",number:value)) }
    func setBreakMinutes(_ value:Int) { engine.send(FeatureCommand(action:"rest",number:value)) }
    func chooseCity(_ id:String) { engine.send(FeatureCommand(action:"city",value:id)) }
    func stop() {}
    func stopPlugin() async throws {
        try await engine.stop()
        started=false
        ledger=FlightLedger();earnedSouvenirs=[];isLoading=false;storageError=nil
    }
}
#endif
