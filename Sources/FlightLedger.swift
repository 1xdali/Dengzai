import Foundation

struct FlightCity: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let latitude: Double
    let longitude: Double
    static let all: [FlightCity] = [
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
    var duration: TimeInterval { max(0,endedAt.timeIntervalSince(startedAt)) }
    var kilometers: Int { Int(origin.distance(to:destination).rounded()) }
}
struct ActiveFocusFlight: Codable, Equatable {
    var origin: FlightCity
    var startedAt: Date
    var lastSeen: Date
    var awaySince: Date?
}
struct FlightLedger: Codable {
    static let landingDelay: TimeInterval = 300
    var startingCityID = "PVG"
    var nextOriginID: String?
    var active: ActiveFocusFlight?
    var tickets: [FocusFlight] = []
    mutating func recover() { if var trip = active { trip.awaySince = trip.awaySince ?? trip.lastSeen; active = trip } }
    mutating func chooseStartingCity(_ id: String) {
        guard FlightCity.all.contains(where: { $0.id == id }) else { return }
        startingCityID = id; nextOriginID = id
    }
    @discardableResult mutating func sample(at now: Date, idleSeconds: TimeInterval, available: Bool) -> FocusFlight? {
        let idle = max(0,idleSeconds.isFinite ? idleSeconds : 0)
        var landed: FocusFlight?
        if var trip = active {
            // A checkpoint gap (sleep/crash/restart) must not become flight time.
            if now.timeIntervalSince(trip.lastSeen) >= Self.landingDelay { trip.awaySince = trip.awaySince ?? trip.lastSeen }
            if !available { trip.awaySince = trip.awaySince ?? now }
            else if idle >= 30 {
                let input = max(trip.startedAt, now.addingTimeInterval(-idle))
                trip.awaySince = min(trip.awaySince ?? input,input)
            }
            if let away = trip.awaySince, now.timeIntervalSince(away) >= Self.landingDelay {
                if away > trip.startedAt {
                    let seconds = away.timeIntervalSince(trip.startedAt)
                    let ticket = FocusFlight(origin:trip.origin,destination:trip.origin.destination(seconds:seconds),startedAt:trip.startedAt,endedAt:away)
                    tickets.append(ticket); landed = ticket
                }
                active = nil
            } else {
                if available && idle < 30 { trip.awaySince = nil }
                trip.lastSeen = now; active = trip
            }
        }
        if active == nil && available && idle < 30 {
            let origin = FlightCity.city(nextOriginID ?? tickets.last?.destination.id ?? startingCityID)
            active = ActiveFocusFlight(origin:origin,startedAt:now,lastSeen:now,awaySince:nil)
            nextOriginID = nil
        }
        return landed
    }
    func elapsed(at now: Date) -> TimeInterval {
        guard let trip = active else { return 0 }
        return max(0,(trip.awaySince ?? now).timeIntervalSince(trip.startedAt))
    }
}
