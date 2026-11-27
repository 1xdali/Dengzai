import Foundation

struct FlightCity: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let latitude: Double
    let longitude: Double
    static let all: [FlightCity] = [
        .init(id:"DLC",name:"大连",latitude:38.91,longitude:121.61),
        .init(id:"PVG",name:"上海",latitude:31.23,longitude:121.47),
        .init(id:"HGH",name:"杭州",latitude:30.27,longitude:120.15),
        .init(id:"NKG",name:"南京",latitude:32.06,longitude:118.80),
        .init(id:"HFE",name:"合肥",latitude:31.82,longitude:117.23),
        .init(id:"WUH",name:"武汉",latitude:30.59,longitude:114.30),
        .init(id:"TAO",name:"青岛",latitude:36.07,longitude:120.38),
        .init(id:"PEK",name:"北京",latitude:39.90,longitude:116.41),
        .init(id:"CAN",name:"广州",latitude:23.13,longitude:113.26),
        .init(id:"SZX",name:"深圳",latitude:22.54,longitude:114.06),
        .init(id:"XMN",name:"厦门",latitude:24.48,longitude:118.09),
        .init(id:"TPE",name:"台北",latitude:25.03,longitude:121.57),
        .init(id:"ICN",name:"首尔",latitude:37.57,longitude:126.98),
        .init(id:"KIX",name:"大阪",latitude:34.69,longitude:135.50),
        .init(id:"NRT",name:"东京",latitude:35.68,longitude:139.69),
        .init(id:"CTU",name:"成都",latitude:30.57,longitude:104.07),
        .init(id:"BKK",name:"曼谷",latitude:13.76,longitude:100.50),
        .init(id:"SIN",name:"新加坡",latitude:1.35,longitude:103.82),
        .init(id:"DEL",name:"新德里",latitude:28.61,longitude:77.21),
        .init(id:"DXB",name:"迪拜",latitude:25.20,longitude:55.27),
        .init(id:"LHR",name:"伦敦",latitude:51.51,longitude:-0.13),
        .init(id:"SFO",name:"旧金山",latitude:37.77,longitude:-122.42),
        .init(id:"SHE",name:"沈阳",latitude:41.8,longitude:123.43),
        .init(id:"DDG",name:"丹东",latitude:40.13,longitude:124.38),
        .init(id:"JNZ",name:"锦州",latitude:41.1,longitude:121.13),
        .init(id:"YNT",name:"烟台",latitude:37.46,longitude:121.45),
        .init(id:"WEH",name:"威海",latitude:37.51,longitude:122.12),
        .init(id:"TSN",name:"天津",latitude:39.13,longitude:117.2),
        .init(id:"TNA",name:"济南",latitude:36.65,longitude:117.12),
        .init(id:"SJW",name:"石家庄",latitude:38.04,longitude:114.51),
        .init(id:"CGQ",name:"长春",latitude:43.82,longitude:125.32),
        .init(id:"HRB",name:"哈尔滨",latitude:45.8,longitude:126.53),
        .init(id:"HET",name:"呼和浩特",latitude:40.84,longitude:111.75),
        .init(id:"XIY",name:"西安",latitude:34.26,longitude:108.94),
        .init(id:"CGO",name:"郑州",latitude:34.75,longitude:113.62),
        .init(id:"CKG",name:"重庆",latitude:29.56,longitude:106.55),
        .init(id:"KMG",name:"昆明",latitude:25.04,longitude:102.72),
        .init(id:"CSX",name:"长沙",latitude:28.23,longitude:112.94),
        .init(id:"NNG",name:"南宁",latitude:22.82,longitude:108.32),
        .init(id:"HAK",name:"海口",latitude:20.04,longitude:110.32),
        .init(id:"URC",name:"乌鲁木齐",latitude:43.83,longitude:87.62),
        .init(id:"LXA",name:"拉萨",latitude:29.65,longitude:91.17),
        .init(id:"HKG",name:"香港",latitude:22.32,longitude:114.17),
        .init(id:"PUS",name:"釜山",latitude:35.18,longitude:129.08),
        .init(id:"CJU",name:"济州",latitude:33.5,longitude:126.53),
        .init(id:"FUK",name:"福冈",latitude:33.59,longitude:130.4),
        .init(id:"HIJ",name:"广岛",latitude:34.39,longitude:132.46),
        .init(id:"NGO",name:"名古屋",latitude:35.18,longitude:136.91),
        .init(id:"CTS",name:"札幌",latitude:43.06,longitude:141.35),
        .init(id:"OKA",name:"冲绳",latitude:26.21,longitude:127.68),
        .init(id:"ULN",name:"乌兰巴托",latitude:47.92,longitude:106.92),
        .init(id:"HAN",name:"河内",latitude:21.03,longitude:105.85),
        .init(id:"SGN",name:"胡志明市",latitude:10.82,longitude:106.63),
        .init(id:"KUL",name:"吉隆坡",latitude:3.14,longitude:101.69),
        .init(id:"DPS",name:"巴厘岛",latitude:-8.65,longitude:115.22),
        .init(id:"MNL",name:"马尼拉",latitude:14.6,longitude:120.98),
        .init(id:"CGK",name:"雅加达",latitude:-6.21,longitude:106.85),
        .init(id:"PNH",name:"金边",latitude:11.56,longitude:104.93),
        .init(id:"KTM",name:"加德满都",latitude:27.72,longitude:85.32),
        .init(id:"BOM",name:"孟买",latitude:19.08,longitude:72.88),
        .init(id:"CMB",name:"科伦坡",latitude:6.93,longitude:79.86),
        .init(id:"MLE",name:"马累",latitude:4.18,longitude:73.51),
        .init(id:"DOH",name:"多哈",latitude:25.29,longitude:51.53),
        .init(id:"MCT",name:"马斯喀特",latitude:23.59,longitude:58.38),
        .init(id:"IST",name:"伊斯坦布尔",latitude:41.01,longitude:28.98),
        .init(id:"ATH",name:"雅典",latitude:37.98,longitude:23.73),
        .init(id:"FCO",name:"罗马",latitude:41.9,longitude:12.5),
        .init(id:"MXP",name:"米兰",latitude:45.46,longitude:9.19),
        .init(id:"CDG",name:"巴黎",latitude:48.86,longitude:2.35),
        .init(id:"AMS",name:"阿姆斯特丹",latitude:52.37,longitude:4.9),
        .init(id:"FRA",name:"法兰克福",latitude:50.11,longitude:8.68),
        .init(id:"MUC",name:"慕尼黑",latitude:48.14,longitude:11.58),
        .init(id:"ZRH",name:"苏黎世",latitude:47.38,longitude:8.54),
        .init(id:"VIE",name:"维也纳",latitude:48.21,longitude:16.37),
        .init(id:"PRG",name:"布拉格",latitude:50.08,longitude:14.44),
        .init(id:"BCN",name:"巴塞罗那",latitude:41.39,longitude:2.17),
        .init(id:"MAD",name:"马德里",latitude:40.42,longitude:-3.7),
        .init(id:"LIS",name:"里斯本",latitude:38.72,longitude:-9.14),
        .init(id:"CPH",name:"哥本哈根",latitude:55.68,longitude:12.57),
        .init(id:"ARN",name:"斯德哥尔摩",latitude:59.33,longitude:18.07),
        .init(id:"HEL",name:"赫尔辛基",latitude:60.17,longitude:24.94),
        .init(id:"OSL",name:"奥斯陆",latitude:59.91,longitude:10.75),
        .init(id:"KEF",name:"雷克雅未克",latitude:64.15,longitude:-21.94),
        .init(id:"DUB",name:"都柏林",latitude:53.35,longitude:-6.26),
        .init(id:"CAI",name:"开罗",latitude:30.04,longitude:31.24),
        .init(id:"CMN",name:"卡萨布兰卡",latitude:33.57,longitude:-7.59),
        .init(id:"NBO",name:"内罗毕",latitude:-1.29,longitude:36.82),
        .init(id:"JNB",name:"约翰内斯堡",latitude:-26.2,longitude:28.05),
        .init(id:"CPT",name:"开普敦",latitude:-33.93,longitude:18.42),
        .init(id:"SYD",name:"悉尼",latitude:-33.87,longitude:151.21),
        .init(id:"MEL",name:"墨尔本",latitude:-37.81,longitude:144.96),
        .init(id:"BNE",name:"布里斯班",latitude:-27.47,longitude:153.03),
        .init(id:"PER",name:"珀斯",latitude:-31.95,longitude:115.86),
        .init(id:"AKL",name:"奥克兰",latitude:-36.85,longitude:174.76),
        .init(id:"CHC",name:"基督城",latitude:-43.53,longitude:172.64),
        .init(id:"NAN",name:"楠迪",latitude:-17.8,longitude:177.42),
        .init(id:"HNL",name:"檀香山",latitude:21.31,longitude:-157.86),
        .init(id:"LAX",name:"洛杉矶",latitude:34.05,longitude:-118.24),
        .init(id:"SEA",name:"西雅图",latitude:47.61,longitude:-122.33),
        .init(id:"YVR",name:"温哥华",latitude:49.28,longitude:-123.12),
        .init(id:"YYZ",name:"多伦多",latitude:43.65,longitude:-79.38),
        .init(id:"JFK",name:"纽约",latitude:40.71,longitude:-74.01),
        .init(id:"BOS",name:"波士顿",latitude:42.36,longitude:-71.06),
        .init(id:"ORD",name:"芝加哥",latitude:41.88,longitude:-87.63),
        .init(id:"MEX",name:"墨西哥城",latitude:19.43,longitude:-99.13),
        .init(id:"CUN",name:"坎昆",latitude:21.16,longitude:-86.85),
        .init(id:"LIM",name:"利马",latitude:-12.05,longitude:-77.04),
        .init(id:"BOG",name:"波哥大",latitude:4.71,longitude:-74.07),
        .init(id:"SCL",name:"圣地亚哥",latitude:-33.45,longitude:-70.67),
        .init(id:"EZE",name:"布宜诺斯艾利斯",latitude:-34.6,longitude:-58.38),
        .init(id:"GRU",name:"圣保罗",latitude:-23.55,longitude:-46.63),
        .init(id:"GIG",name:"里约热内卢",latitude:-22.91,longitude:-43.17),
    ]
    static func city(_ id: String) -> FlightCity { all.first { $0.id == id } ?? all[0] }
    func distance(to city: FlightCity) -> Double {
        let r = Double.pi / 180
        let a = pow(sin((city.latitude-latitude)*r/2),2) + cos(latitude*r)*cos(city.latitude*r)*pow(sin((city.longitude-longitude)*r/2),2)
        return 6371 * 2 * asin(sqrt(min(1,max(0,a))))
    }
    /// A stable per-trip draw from a plausible distance band. Re-rendering and
    /// restarting use the same seed; a new departure gets a different draw.
    func destination(seconds: TimeInterval, seed: UInt64 = 0, avoiding:Set<String> = []) -> FlightCity {
        let target = max(1,seconds) / 3600 * 750
        let others = Self.all.filter { $0.id != id }
        let fresh = others.filter { !avoiding.contains($0.id) }
        let pool = fresh.isEmpty ? others : fresh
        let ranked = pool.sorted { abs(distance(to:$0)-target) < abs(distance(to:$1)-target) }
        let nearestError = abs(distance(to:ranked[0])-target)
        let band = max(180,target*0.3)
        let candidates = ranked.filter { abs(distance(to:$0)-target) <= nearestError+band }.sorted { $0.id < $1.id }
        // SplitMix64 avoids patterned selections from the bits of departure dates.
        var draw = seed &+ 0x9e3779b97f4a7c15
        draw = (draw ^ (draw >> 30)) &* 0xbf58476d1ce4e5b9
        draw = (draw ^ (draw >> 27)) &* 0x94d049bb133111eb
        draw ^= draw >> 31
        return candidates[Int(draw % UInt64(candidates.count))]
    }

}
struct FocusFlight: Codable, Identifiable, Equatable {
    var id = UUID()
    var origin: FlightCity
    var destination: FlightCity
    var startedAt: Date
    var endedAt: Date
    var focusedSeconds: TimeInterval?
    var duration: TimeInterval { focusedSeconds ?? max(0,endedAt.timeIntervalSince(startedAt)) }
    var durationText: String {
        let seconds = max(0,Int(duration.rounded(.down)))
        if seconds >= 3600 { return "\(seconds/3600)h \((seconds%3600)/60)m" }
        return seconds % 60 == 0 ? "\(seconds/60)m" : "\(seconds/60)m \(seconds%60)s"
    }
    var kilometers: Int { Int(origin.distance(to:destination).rounded()) }
    /// UUID is random per flight and persisted, so old and new tickets keep their seat.
    /// Virtual VIP cabin: rows 01–04, seats A/D/G/K (four seats per row).
    var vipSeat: String {
        let bytes = withUnsafeBytes(of:id.uuid) { Array($0) }
        let index = bytes.reduce(0) { ($0 * 31 + Int($1)) % 16 }
        return String(format:"%02d%@",index / 4 + 1,["A","D","G","K"][index % 4])
    }

}
struct ActiveFocusFlight: Codable, Equatable {
    var origin: FlightCity
    var startedAt: Date
    var lastSeen: Date
    var awaySince: Date?
    var pausedSeconds: TimeInterval?
}
enum FocusFlightMode: String, Codable, CaseIterable {
    case automatic, scheduled
    var title: String {
        #if FEATURE_WORKER
        self == .automatic ? "自动航程" : "定时航班"
        #else
        self == .automatic ? L("自动航程") : L("定时航班")
        #endif
    }
}

#if !FEATURE_WORKER
extension FlightCity {
    var localizedName: String { L(name) }
}
#endif
enum TimedFlightPhase: String, Codable {
    case working, awaitingActivity, resting, awaitingWork
}
struct TimedFlightCycle: Codable {
    var origin: FlightCity
    var startedAt: Date
    var lastSeen: Date
    var wasAvailable: Bool
    var workSeconds: TimeInterval = 0
    var restSeconds: TimeInterval = 0
    var workGoal: TimeInterval
    var restGoal: TimeInterval
    var resting = false
    var phase: TimedFlightPhase?
    var workEndedAt: Date?
    var stage: TimedFlightPhase { phase ?? (resting ? .resting : .working) }
}
struct FlightLedger: Codable {
    static let landingDelay: TimeInterval = 300
    static let minimumTicketDuration: TimeInterval = 25 * 60
    var startingCityID = "DLC"
    var nextOriginID: String?
    var active: ActiveFocusFlight?
    var tickets: [FocusFlight] = []
    var flightMode: FocusFlightMode?
    var focusMinutes: Int?
    var breakMinutes: Int?
    var cycle: TimedFlightCycle?
    var settingsVersion: Int?
    var mode: FocusFlightMode { flightMode ?? .automatic }
    var configuredFocus: Int { focusMinutes ?? 30 }
    var configuredBreak: Int { breakMinutes ?? 3 }
    /// Replay issued tickets in archive order, including repeats from older versions.
    /// A completed round rolls over at the next departure; that origin starts the new round.
    /// Previews and unfinished work never add their prospective destination.
    private static let cityIDs = Set(FlightCity.all.map(\.id))
    private static func depart(_ id:String,visits:inout Set<String>) {
        if visits == cityIDs { visits.removeAll(keepingCapacity:true) }
        if cityIDs.contains(id) { visits.insert(id) }
        // A manually chosen origin can itself be the final unvisited city.
        if visits == cityIDs { visits = [id] }
    }
    func ticketVisitHistory() -> Set<String> {
        var visited = Set<String>()
        for ticket in tickets {
            Self.depart(ticket.origin.id,visits:&visited)
            if Self.cityIDs.contains(ticket.destination.id) { visited.insert(ticket.destination.id) }
        }
        return visited
    }
    func visitedCityIDs(origin:FlightCity,ticketVisits:Set<String>? = nil) -> Set<String> {
        var visited = ticketVisits ?? ticketVisitHistory()
        Self.depart(origin.id,visits:&visited)
        return visited
    }
    func routeDestination(origin:FlightCity,seconds:TimeInterval,startedAt:Date,ticketVisits:Set<String>? = nil) -> FlightCity {
        return origin.destination(seconds:seconds,seed:startedAt.timeIntervalSince1970.bitPattern,avoiding:visitedCityIDs(origin:origin,ticketVisits:ticketVisits))
    }
    func currentDestination(at now:Date,ticketVisits:Set<String>? = nil) -> FlightCity {
        if let trip = cycle { return routeDestination(origin:trip.origin,seconds:max(trip.workGoal,trip.workSeconds),startedAt:trip.startedAt,ticketVisits:ticketVisits) }
        if let trip = active { return routeDestination(origin:trip.origin,seconds:elapsed(at:now),startedAt:trip.startedAt,ticketVisits:ticketVisits) }
        let origin = FlightCity.city(nextOriginID ?? tickets.last?.destination.id ?? startingCityID)
        return origin.destination(seconds:0,avoiding:visitedCityIDs(origin:origin,ticketVisits:ticketVisits))
    }
    mutating func recover() {
        if settingsVersion == nil {
            startingCityID = "DLC"; nextOriginID = "DLC"; settingsVersion = 1
            if tickets.isEmpty { active?.origin = FlightCity.city("DLC") }
        }
        if var trip = active { trip.awaySince = trip.awaySince ?? trip.lastSeen; active = trip }
        // An unobserved gap must never grant focus time after a restart.
        if cycle?.resting == false { cycle?.wasAvailable = false }
    }
    mutating func chooseStartingCity(_ id: String) {
        guard FlightCity.all.contains(where: { $0.id == id }) else { return }
        startingCityID = id; nextOriginID = id
    }
    mutating func changeMode(_ newMode: FocusFlightMode) {
        guard newMode != mode else { return }
        // Settle observed work before changing modes; a switch must not erase it.
        var settled: FocusFlight?
        if let trip = active {
            let end = trip.awaySince ?? trip.lastSeen
            let seconds = max(0,end.timeIntervalSince(trip.startedAt)-(trip.pausedSeconds ?? 0))
            if seconds >= Self.minimumTicketDuration {
                settled = FocusFlight(origin:trip.origin,destination:routeDestination(origin:trip.origin,seconds:seconds,startedAt:trip.startedAt),startedAt:trip.startedAt,endedAt:end,focusedSeconds:seconds)
            }
        } else if let trip = cycle, trip.workSeconds >= Self.minimumTicketDuration {
            settled = FocusFlight(origin:trip.origin,destination:routeDestination(origin:trip.origin,seconds:trip.workSeconds,startedAt:trip.startedAt),startedAt:trip.startedAt,
                endedAt:trip.workEndedAt ?? trip.startedAt.addingTimeInterval(trip.workSeconds),focusedSeconds:trip.workSeconds)
        }
        if let settled { tickets.append(settled) }
        else if let origin = cycle?.origin ?? active?.origin, nextOriginID == nil { nextOriginID = origin.id }
        active = nil; cycle = nil; flightMode = newMode
    }
    private mutating func takeOrigin() -> FlightCity {
        let origin = FlightCity.city(nextOriginID ?? tickets.last?.destination.id ?? startingCityID)
        nextOriginID = nil; return origin
    }
    @discardableResult mutating func sample(at now: Date, idleSeconds: TimeInterval, available: Bool) -> FocusFlight? {
        if mode == .scheduled { return sampleTimed(at:now,available:available) }
        var landed: FocusFlight?
        if var trip = active {
            if now.timeIntervalSince(trip.lastSeen) >= Self.landingDelay { trip.awaySince = trip.awaySince ?? trip.lastSeen }
            if !available { trip.awaySince = trip.awaySince ?? now }
            if let away = trip.awaySince, now.timeIntervalSince(away) >= Self.landingDelay {
                let seconds = max(0,away.timeIntervalSince(trip.startedAt) - (trip.pausedSeconds ?? 0))
                if seconds >= Self.minimumTicketDuration {
                    let ticket = FocusFlight(origin:trip.origin,destination:routeDestination(origin:trip.origin,seconds:seconds,startedAt:trip.startedAt),startedAt:trip.startedAt,endedAt:away,focusedSeconds:seconds)
                    tickets.append(ticket); landed = ticket
                }
                active = nil
            } else {
                if available, let away = trip.awaySince {
                    trip.pausedSeconds = (trip.pausedSeconds ?? 0) + max(0,now.timeIntervalSince(away))
                    trip.awaySince = nil
                }
                trip.lastSeen = now; active = trip
            }
        }
        if active == nil && available {
            active = ActiveFocusFlight(origin:takeOrigin(),startedAt:now,lastSeen:now,awaySince:nil)
        }
        return landed
    }
    private mutating func sampleTimed(at now:Date,available:Bool) -> FocusFlight? {
        if var trip = cycle {
            let delta = max(0,now.timeIntervalSince(trip.lastSeen))
            switch trip.stage {
            case .working, .awaitingActivity:
                if trip.wasAvailable && delta < Self.landingDelay {
                    // Reaching the goal is a reminder, not the end of work.
                    trip.workSeconds += delta
                    if delta > 0 { trip.workEndedAt = now }
                    if trip.workSeconds >= trip.workGoal {
                        trip.phase = .awaitingActivity
                    }
                }
            case .resting:
                // The owner explicitly started this break. It runs while unlocked,
                // locked or asleep, but never starts the next work session itself.
                trip.restSeconds = min(trip.restGoal,trip.restSeconds+delta)
                if trip.restSeconds >= trip.restGoal { trip.phase = .awaitingWork }
            case .awaitingWork: break
            }
            trip.lastSeen = now; trip.wasAvailable = available; cycle = trip
        }
        if cycle == nil && available { startTimedCycle(at:now) }
        return nil
    }
    private mutating func startTimedCycle(at now:Date) {
        cycle = TimedFlightCycle(origin:takeOrigin(),startedAt:now,lastSeen:now,wasAvailable:true,
            workGoal:Double(configuredFocus*60),restGoal:Double(configuredBreak*60),phase:.working)
    }
    /// Only clicking the clock's phase text advances the scheduled itinerary.
    @discardableResult mutating func advanceTimed(at now:Date,available:Bool) -> FocusFlight? {
        guard mode == .scheduled else { return nil }
        _ = sampleTimed(at:now,available:available)
        guard var trip = cycle else { return nil }
        if trip.stage == .awaitingActivity {
            trip.phase = .resting; trip.resting = true; trip.restSeconds = 0
            trip.lastSeen = now; cycle = trip
            return nil
        }
        guard trip.stage == .awaitingWork, available else { return nil }
        let ticket = FocusFlight(origin:trip.origin,destination:routeDestination(origin:trip.origin,seconds:trip.workSeconds,startedAt:trip.startedAt),
            startedAt:trip.startedAt,endedAt:now,focusedSeconds:trip.workSeconds)
        let qualifies = trip.workSeconds >= Self.minimumTicketDuration
        if qualifies { tickets.append(ticket) }
        cycle = nil
        startTimedCycle(at:now)
        return qualifies ? ticket : nil
    }
    func elapsed(at now: Date) -> TimeInterval {
        if mode == .scheduled { return cycle?.workSeconds ?? 0 }
        guard let trip = active else { return 0 }
        return max(0,(trip.awaySince ?? now).timeIntervalSince(trip.startedAt)-(trip.pausedSeconds ?? 0))
    }
}
