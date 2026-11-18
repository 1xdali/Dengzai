import AppKit
import Combine
import CoreGraphics

#if UNIT_TEST || (FEATURE_WORKER && FLIGHT_ENGINE)
@MainActor final class FlightStore: ObservableObject {
    static let shared = FlightStore()
    @Published private(set) var earnedSouvenirs:[FlightSouvenir]=[]
    @Published private(set) var ledger: FlightLedger {
        didSet {
            // Existing tickets are immutable; only issue/load changes the collection.
            if oldValue.tickets.count != ledger.tickets.count || (earnedSouvenirs.isEmpty && !ledger.tickets.isEmpty) {
                earnedSouvenirs=FlightSouvenir.earned(tickets:ledger.tickets)
            }
        }
    }
    @Published private(set) var now = Date()
    @Published private(set) var storageError: String?
    @Published private(set) var isLoading = true
    private var loader:HistoryLoader<FlightLedger>?
    private var pendingActions:[()->Void]=[]
    private var timer: Timer?
    private var available = true
    private var reasons: Set<String> = []
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private let writer = DispatchQueue(label:"local.dali.dengzai.flight-save",qos:.utility)
    private let file: URL
    init(directory: URL? = nil) {
        let dir = directory ?? FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("DengzaiFlights")
        file = dir.appendingPathComponent("flights.json")
        ledger=FlightLedger()
        let file=self.file
        loader=HistoryLoader(load: {
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            var loaded=FlightLedger()
            if FileManager.default.fileExists(atPath:file.path) { loaded=try JSONDecoder().decode(FlightLedger.self,from:Data(contentsOf:file)) }
            loaded.recover()
            return loaded
        },finished:{ [weak self] in self?.finishHistoryLoad() })
    }
    func finishHistoryLoad() {
        guard isLoading,let loader else { return }
        switch loader.completed() {
        case .success(let loaded): ledger=loaded
        case .failure: storageError="航程记录读取失败，原文件已保留"
        }
        self.loader=nil;isLoading=false
        let actions=pendingActions;pendingActions=[]
        actions.forEach { $0() }
    }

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
    func advance() {
        let date=Date(),state=available
        if isLoading { pendingActions.append { [weak self] in self?.advance(at:date,available:state) };return }
        advance(at:date,available:state)
    }
    private func advance(at date:Date,available:Bool) { _=ledger.advanceTimed(at:date,available:available);now=date;persist() }
    var title: String {
        if let actionText { return actionText }
        if resting { return "活动中" }
        if waiting { return "已暂停" }
        return flying ? "飞行中" : "已落地"
    }
    var departure: FlightCity { ledger.cycle?.origin ?? ledger.active?.origin ?? FlightCity.city(ledger.nextOriginID ?? ledger.tickets.last?.destination.id ?? ledger.startingCityID) }
    var destination: FlightCity { ledger.currentDestination(at:now) }
    var visitedCityCount:Int { ledger.visitedCityIDs(origin:departure).count }
    var elapsedText: String { let m = Int(elapsed)/60; return m >= 60 ? "\(m/60)h \(m%60)m" : "\(m)m" }
    var countdown: String {
        guard let trip = ledger.cycle else { return "" }
        let seconds = Int(ceil(max(0,resting ? trip.restGoal-trip.restSeconds : trip.workGoal-trip.workSeconds)))
        return String(format:"%02d:%02d",seconds/60,seconds%60)
    }
    func setMode(_ mode:FocusFlightMode) {
        if isLoading { pendingActions.append { [weak self] in self?.setMode(mode) };return }
        guard mode != ledger.mode else { return }
        tick()
        ledger.changeMode(mode)
        tick(); persist()
    }
    func setFocusMinutes(_ value:Int) { if isLoading { pendingActions.append { [weak self] in self?.setFocusMinutes(value) };return }; ledger.focusMinutes = min(240,max(1,value)); persist() }
    func setBreakMinutes(_ value:Int) { if isLoading { pendingActions.append { [weak self] in self?.setBreakMinutes(value) };return }; ledger.breakMinutes = min(60,max(1,value)); persist() }
    func start() {
        guard timer == nil else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        func observe(_ center: NotificationCenter, _ name: Notification.Name, _ reason: String, _ value: Bool) {
            let token = center.addObserver(forName:name,object:nil,queue:.main) { [weak self] _ in
                // Record the boundary synchronously, before the machine can sleep.
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.setAvailabilityReason(reason,unavailable:value)
                }
            }
            observers.append((center,token))
        }
        observe(workspace,NSWorkspace.willSleepNotification,"sleep",true)
        observe(workspace,NSWorkspace.didWakeNotification,"sleep",false)
        observe(workspace,NSWorkspace.screensDidSleepNotification,"display",true)
        observe(workspace,NSWorkspace.screensDidWakeNotification,"display",false)
        observe(workspace,NSWorkspace.sessionDidResignActiveNotification,"session",true)
        observe(workspace,NSWorkspace.sessionDidBecomeActiveNotification,"session",false)
        observe(DistributedNotificationCenter.default(),Notification.Name("com.apple.screenIsLocked"),"lock",true)
        observe(DistributedNotificationCenter.default(),Notification.Name("com.apple.screenIsUnlocked"),"lock",false)
        if let session = CGSessionCopyCurrentDictionary() as? [String:Any] {
            if session["CGSSessionScreenIsLocked"] as? Bool == true { reasons.insert("lock") }
            if session[kCGSessionOnConsoleKey as String] as? Bool == false { reasons.insert("session") }
        }
        if CGDisplayIsAsleep(CGMainDisplayID()) != 0 { reasons.insert("display") }
        available = reasons.isEmpty
        tick()
        timer = Timer.scheduledTimer(withTimeInterval:2,repeats:true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        timer?.tolerance = 0.3
    }
    func tick(at date: Date = Date()) {
        if isLoading {
            let state=available
            pendingActions.append { [weak self] in self?.setAvailable(state,at:date) }
            return
        }
        now = date
        let previousAway = ledger.active?.awaySince
        let previouslyActive = ledger.active != nil
        let previousPhase = ledger.cycle?.stage
        let landed = ledger.sample(at:date,idleSeconds:0,available:available)
        if previousPhase != ledger.cycle?.stage || landed != nil || previouslyActive != (ledger.active != nil) || previousAway != ledger.active?.awaySince || Int(date.timeIntervalSince1970) % 15 < 2 { persist() }
    }
    func setAvailabilityReason(_ reason:String,unavailable:Bool,at date:Date = Date()) {
        if unavailable { reasons.insert(reason) } else { reasons.remove(reason) }
        setAvailable(reasons.isEmpty,at:date)
    }
    func setAvailable(_ value: Bool, at date: Date = Date()) { available = value; tick(at:date) }
    func chooseCity(_ id: String) { if isLoading { pendingActions.append { [weak self] in self?.chooseCity(id) };return }; ledger.chooseStartingCity(id); persist() }
    func stop() { finishHistoryLoad(); observers.forEach { $0.0.removeObserver($0.1) }; observers = []; setAvailable(false); timer?.invalidate(); timer = nil; persist(); writer.sync {} }
    private func persist() {
        guard !isLoading,storageError == nil else { return }
        let snapshot = ledger, destination = file
        writer.async { [weak self] in
            do { try JSONEncoder().encode(snapshot).write(to:destination,options:.atomic) }
            catch { Task { @MainActor [weak self] in self?.storageError = "航程暂未保存，请检查本地存储空间" } }
        }
    }
}

#endif
