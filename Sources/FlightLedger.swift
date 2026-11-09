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
        .init(id:"SFO",name:"旧金山",latitude:37.77,longitude:-122.42)
    ]
    static func city(_ id: String) -> FlightCity { all.first { $0.id == id } ?? all[0] }
    func distance(to city: FlightCity) -> Double {
        let r = Double.pi / 180
        let a = pow(sin((city.latitude-latitude)*r/2),2) + cos(latitude*r)*cos(city.latitude*r)*pow(sin((city.longitude-longitude)*r/2),2)
        return 6371 * 2 * asin(sqrt(min(1,max(0,a))))
    }
    func destination(seconds: TimeInterval) -> FlightCity {
        let target = max(1,seconds) / 3600 * 750
        return Self.all.filter { $0.id != id }.min { abs(distance(to:$0)-target) < abs(distance(to:$1)-target) }!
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
    var title: String { self == .automatic ? "自动航程" : "定时航班" }
}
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
            if seconds > 0 {
                settled = FocusFlight(origin:trip.origin,destination:trip.origin.destination(seconds:seconds),startedAt:trip.startedAt,endedAt:end,focusedSeconds:seconds)
            }
        } else if let trip = cycle, trip.workSeconds > 0 {
            settled = FocusFlight(origin:trip.origin,destination:trip.origin.destination(seconds:trip.workSeconds),startedAt:trip.startedAt,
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
                if seconds > 0 {
                    let ticket = FocusFlight(origin:trip.origin,destination:trip.origin.destination(seconds:seconds),startedAt:trip.startedAt,endedAt:away,focusedSeconds:seconds)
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
            case .working:
                if trip.wasAvailable && delta < Self.landingDelay {
                    let needed = max(0,trip.workGoal-trip.workSeconds)
                    let added = min(delta,needed)
                    trip.workSeconds += added
                    if added > 0 { trip.workEndedAt = trip.lastSeen.addingTimeInterval(added) }
                    if trip.workSeconds >= trip.workGoal {
                        trip.phase = .awaitingActivity
                    }
                }
            case .resting:
                // The owner explicitly started this break. It runs while unlocked,
                // locked or asleep, but never starts the next work session itself.
                trip.restSeconds = min(trip.restGoal,trip.restSeconds+delta)
                if trip.restSeconds >= trip.restGoal { trip.phase = .awaitingWork }
            case .awaitingActivity, .awaitingWork: break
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
        let end = trip.workEndedAt ?? trip.startedAt.addingTimeInterval(trip.workSeconds)
        let ticket = FocusFlight(origin:trip.origin,destination:trip.origin.destination(seconds:trip.workSeconds),
            startedAt:trip.startedAt,endedAt:end,focusedSeconds:trip.workSeconds)
        tickets.append(ticket)
        cycle = nil
        startTimedCycle(at:now)
        return ticket
    }
    func elapsed(at now: Date) -> TimeInterval {
        if mode == .scheduled { return cycle?.workSeconds ?? 0 }
        guard let trip = active else { return 0 }
        return max(0,(trip.awaySince ?? now).timeIntervalSince(trip.startedAt)-(trip.pausedSeconds ?? 0))
    }
}
