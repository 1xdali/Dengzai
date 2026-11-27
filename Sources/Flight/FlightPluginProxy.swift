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
    private var requestedTicketHistory=false
    private var ticketVisits=Set<String>()
    var canRestart: Bool { storageError != nil && engine.canStart }
    init(directory:URL?=nil) {}
    var elapsed: TimeInterval { ledger.elapsed(at:now) }
    var scheduled: Bool { ledger.mode == .scheduled }
    var phase: TimedFlightPhase? { ledger.cycle?.stage }
    var waiting: Bool { scheduled ? !(ledger.cycle?.wasAvailable ?? false) : ledger.active?.awaySince != nil }
    var resting: Bool { scheduled && (phase == .resting || phase == .awaitingWork) }
    var flying: Bool { scheduled ? (phase == .working || phase == .awaitingActivity) : ledger.active != nil }
    var actionText: String? {
        guard scheduled else { return nil }
        if phase == .awaitingActivity { return L("起来活动") }
        if phase == .awaitingWork { return L("回到工作") }
        return nil
    }
    var clockHelp: String {
        if phase == .awaitingActivity { return L("专注仍在累计，点击开始休息") }
        if phase == .awaitingWork { return (ledger.cycle?.workSeconds ?? 0) >= FlightLedger.minimumTicketDuration ? L("点击生成本程机票，并开始下一程专注") : L("点击开始下一程专注") }
        return L("点击切换 12／24 小时制")
    }
    var title: String {
        if let actionText { return actionText }
        if resting { return L("活动中") }
        if waiting { return L("已暂停") }
        return flying ? L("飞行中") : L("已落地")
    }
    var departure: FlightCity { ledger.cycle?.origin ?? ledger.active?.origin ?? FlightCity.city(ledger.nextOriginID ?? ledger.tickets.last?.destination.id ?? ledger.startingCityID) }
    var destination: FlightCity { ledger.currentDestination(at:now,ticketVisits:ticketVisits) }
    var visitedCityCount:Int { ledger.visitedCityIDs(origin:departure,ticketVisits:ticketVisits).count }
    var elapsedText: String { let m = Int(elapsed)/60; return m >= 60 ? "\(m/60)h \(m%60)m" : "\(m)m" }
    var countdown: String {
        guard let trip = ledger.cycle else { return "" }
        let seconds = Int(ceil(max(0,resting ? trip.restGoal-trip.restSeconds : trip.workGoal-trip.workSeconds)))
        return String(format:"%02d:%02d",seconds/60,seconds%60)
    }

    func start() {
        guard engine.canStart,PluginManager.shared.installedListing(.flight) != nil else { return }
        PluginManager.shared.setRuntimeStatus(L("正在加载"), for: .flight)
        isLoading=true;storageError=nil
        requestedTicketHistory=false
        engine.onError={ [weak self] error in let message=L(error); PluginManager.shared.setRuntimeStatus(message, for: .flight);self?.storageError=message;self?.isLoading=false }
        engine.start(id:FeaturePluginID.flight.rawValue,as:FlightPluginState.self) { [weak self] state in
            guard let self else { return }
            let status=state.error.map { L($0) } ?? (state.loading ? L("正在加载") : L("运行中"))
            PluginManager.shared.setRuntimeStatus(status, for: .flight)
            guard !state.loading else { return }
            guard let ledger=state.applying(to:self.ledger) else {
                if !self.requestedTicketHistory {
                    self.requestedTicketHistory=true
                    self.engine.send(FeatureCommand(action:"ticket-history"))
                }
                return
            }
            if state.ticketOffset == nil { self.requestedTicketHistory=false }
            let ticketsChanged = state.ticketOffset == nil || !state.ledger.tickets.isEmpty
            if ticketsChanged { self.ticketVisits=ledger.ticketVisitHistory() }
            self.ledger=ledger;self.now=state.now
            if self.isLoading { self.isLoading=false }
            let localizedError = state.error.map { L($0) }
            if self.storageError != localizedError { self.storageError=localizedError }
            if ticketsChanged { self.earnedSouvenirs=FlightSouvenir.earned(tickets:ledger.tickets) }
        }
    }
    func finishHistoryLoad() {}
    private func send(_ command: FeatureCommand) { start(); engine.send(command) }
    func advance() { send(FeatureCommand(action:"advance")) }
    func setMode(_ mode:FocusFlightMode) { send(FeatureCommand(action:"mode",value:mode.rawValue)) }
    func setFocusMinutes(_ value:Int) { send(FeatureCommand(action:"focus",number:value)) }
    func setBreakMinutes(_ value:Int) { send(FeatureCommand(action:"rest",number:value)) }
    func chooseCity(_ id:String) { send(FeatureCommand(action:"city",value:id)) }
    func stop() {}
    func stopPlugin() async throws {
        try await engine.stop()
        ticketVisits=[];ledger=FlightLedger();earnedSouvenirs=[];isLoading=false;storageError=nil
    }
}
#endif
