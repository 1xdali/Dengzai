import Foundation

func testAutomaticFlights() throws {
    let t = Date(timeIntervalSince1970:1_800_000_000)
    func at(_ n:Double) -> Date { t.addingTimeInterval(n) }
    var ledger = FlightLedger()
    XCTAssertEqual(ledger.startingCityID,"DLC")
    ledger.sample(at:t,idleSeconds:0,available:true)
    ledger.sample(at:at(60),idleSeconds:9999,available:true)
    XCTAssertTrue(ledger.active?.awaySince == nil)
    XCTAssertEqual(ledger.elapsed(at:at(60)),60)
    ledger.sample(at:at(120),idleSeconds:0,available:false)
    ledger.sample(at:at(419),idleSeconds:0,available:false)
    XCTAssertEqual(ledger.tickets.count,0)
    ledger.sample(at:at(420),idleSeconds:0,available:false)
    XCTAssertEqual(ledger.tickets.count,0)
    ledger.sample(at:at(440),idleSeconds:0,available:true)
    XCTAssertEqual(ledger.active?.origin.id,"DLC")
    ledger.chooseStartingCity("NRT")
    ledger.sample(at:at(500),idleSeconds:0,available:false)
    ledger.sample(at:at(560),idleSeconds:0,available:true)
    XCTAssertEqual(ledger.active?.startedAt,at(440))
    XCTAssertEqual(ledger.elapsed(at:at(560)),60)
    var restored = try JSONDecoder().decode(FlightLedger.self,from:JSONEncoder().encode(ledger))
    restored.settingsVersion = 1
    restored.recover()
    restored.sample(at:at(3600),idleSeconds:0,available:true)
    XCTAssertEqual(restored.tickets.count,0)
    XCTAssertEqual(restored.active?.origin.id,"NRT")

    var timed = FlightLedger()
    timed.focusMinutes = 1; timed.breakMinutes = 1
    timed.changeMode(.scheduled)
    timed.sample(at:t,idleSeconds:0,available:true)
    timed.sample(at:at(60),idleSeconds:0,available:true)
    XCTAssertEqual(timed.cycle?.stage,.awaitingActivity)
    XCTAssertEqual(timed.tickets.count,0)
    timed.sample(at:at(180),idleSeconds:0,available:true)
    XCTAssertEqual(timed.cycle?.restSeconds,0)
    timed.advanceTimed(at:at(181),available:true)
    XCTAssertEqual(timed.cycle?.stage,.resting)
    timed.sample(at:at(211),idleSeconds:0,available:true)
    XCTAssertEqual(timed.cycle?.restSeconds,30)
    var wake = try JSONDecoder().decode(FlightLedger.self,from:JSONEncoder().encode(timed))
    wake.settingsVersion = 1; wake.recover()
    wake.sample(at:at(400),idleSeconds:0,available:true)
    XCTAssertEqual(wake.cycle?.stage,.awaitingWork)
    XCTAssertEqual(wake.tickets.count,0)
    wake.advanceTimed(at:at(401),available:true)
    XCTAssertEqual(wake.tickets.count,0)
    XCTAssertEqual(wake.cycle?.origin.id,"DLC")
    XCTAssertEqual(wake.cycle?.startedAt,at(401))
    wake.advanceTimed(at:at(401),available:true)
    XCTAssertEqual(wake.tickets.count,0)
    wake.changeMode(.automatic)
    XCTAssertTrue(wake.cycle == nil)
    XCTAssertEqual(wake.tickets.count,0)
    var migration = FlightLedger()
    migration.startingCityID = "PVG"; migration.recover()
    XCTAssertEqual(migration.startingCityID,"DLC")
}

func testVIPTicketSeats() throws {
    let start = Date(timeIntervalSince1970:1_800_000_000)
    let validSeats = Set((1...4).flatMap { row in ["A","D","G","K"].map { String(format:"%02d%@",row,$0) } })
    var assigned = Set<String>()
    for _ in 0..<128 {
        let ticket = FocusFlight(origin:.city("DLC"),destination:.city("TAO"),startedAt:start,endedAt:start.addingTimeInterval(3600))
        XCTAssertTrue(validSeats.contains(ticket.vipSeat))
        let restored = try JSONDecoder().decode(FocusFlight.self,from:JSONEncoder().encode(ticket))
        XCTAssertEqual(restored.vipSeat,ticket.vipSeat)
        XCTAssertEqual(restored.startedAt,start)
        assigned.insert(ticket.vipSeat)
    }
    XCTAssertGreaterThan(assigned.count,1)
}

func testTimedFlightPausesAndTicketTime() throws {
    let start = Date(timeIntervalSince1970:1800000000)
    func at(_ n:Double) -> Date { start.addingTimeInterval(n) }
    var ledger = FlightLedger()
    ledger.focusMinutes = 1; ledger.breakMinutes = 1; ledger.changeMode(.scheduled)
    ledger.sample(at:start,idleSeconds:0,available:true)
    ledger.sample(at:at(20),idleSeconds:0,available:false)
    ledger.sample(at:at(120),idleSeconds:0,available:true)
    ledger.sample(at:at(160),idleSeconds:0,available:true)
    XCTAssertEqual(ledger.cycle?.workSeconds,60)
    XCTAssertEqual(ledger.cycle?.workEndedAt,at(160))
    ledger.advanceTimed(at:at(200),available:true)
    ledger.sample(at:at(260),idleSeconds:0,available:true)
    ledger.advanceTimed(at:at(300),available:true)
    XCTAssertEqual(ledger.tickets.count,0)
    var ticket = FocusFlight(origin:.city("DLC"),destination:.city("TAO"),startedAt:start,endedAt:at(95))
    ticket.focusedSeconds = 95
    XCTAssertEqual(ticket.durationText,"1m 35s")
    var restarted = FlightLedger()
    restarted.focusMinutes = 1; restarted.changeMode(.scheduled)
    restarted.sample(at:start,idleSeconds:0,available:true)
    restarted.sample(at:at(10),idleSeconds:0,available:true)
    restarted.recover()
    restarted.sample(at:at(1000),idleSeconds:0,available:true)
    XCTAssertEqual(restarted.cycle?.workSeconds,10)
}

@MainActor func testFlightScreenSleepReasons() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:directory) }
    let store = FlightStore(directory:directory)
    let start = Date(timeIntervalSince1970:1800000000)
    func at(_ n:Double) -> Date { start.addingTimeInterval(n) }
    store.tick(at:start)
    store.setAvailabilityReason("display",unavailable:true,at:at(30))
    store.setAvailabilityReason("lock",unavailable:true,at:at(40))
    store.setAvailabilityReason("sleep",unavailable:true,at:at(50))
    store.setAvailabilityReason("display",unavailable:false,at:at(100))
    store.setAvailabilityReason("sleep",unavailable:false,at:at(110))
    XCTAssertTrue(store.waiting)
    XCTAssertEqual(store.elapsed,30)
    store.setAvailabilityReason("lock",unavailable:false,at:at(200))
    XCTAssertFalse(store.waiting)
    XCTAssertEqual(store.elapsed,30)
    store.tick(at:at(220))
    XCTAssertEqual(store.elapsed,50)
    store.setAvailabilityReason("display",unavailable:true,at:at(230))
    store.setAvailabilityReason("display",unavailable:false,at:at(600))
    XCTAssertEqual(store.ledger.tickets.count,0)
    XCTAssertEqual(store.elapsed,0)
    store.tick(at:at(620))
    XCTAssertEqual(store.elapsed,20)
}

func testFlightModeSwitchPreservesWork() {
    let start = Date(timeIntervalSince1970:1800000000)
    func at(_ n:Double) -> Date { start.addingTimeInterval(n) }
    var ledger = FlightLedger()
    ledger.sample(at:start,idleSeconds:0,available:true)
    for i in 1...25 { ledger.sample(at:at(Double(i*60)),idleSeconds:0,available:true) }
    ledger.changeMode(.scheduled)
    XCTAssertEqual(ledger.tickets.count,1)
    XCTAssertEqual(ledger.tickets[0].duration,1500)
    ledger.sample(at:at(2000),idleSeconds:0,available:true)
    XCTAssertEqual(ledger.cycle?.origin,ledger.tickets[0].destination)
    for i in 1...25 { ledger.sample(at:at(2000+Double(i*60)),idleSeconds:0,available:true) }
    ledger.sample(at:at(3500),idleSeconds:0,available:false)
    ledger.sample(at:at(4500),idleSeconds:0,available:true)
    ledger.sample(at:at(4510),idleSeconds:0,available:true)
    ledger.changeMode(.automatic)
    XCTAssertEqual(ledger.tickets.count,2)
    XCTAssertEqual(ledger.tickets[1].duration,1510)
    XCTAssertEqual(ledger.tickets[1].endedAt,at(4510))
    ledger.changeMode(.automatic)
    XCTAssertEqual(ledger.tickets.count,2)
}

func testTimedSleepBoundariesAndLegacyRecovery() throws {
    let start = Date(timeIntervalSince1970:1800000000)
    func at(_ n:Double) -> Date { start.addingTimeInterval(n) }
    var ledger = FlightLedger()
    ledger.focusMinutes = 1; ledger.breakMinutes = 1; ledger.changeMode(.scheduled)
    ledger.sample(at:start,idleSeconds:0,available:true)
    ledger.sample(at:at(20),idleSeconds:0,available:false)
    ledger.sample(at:at(2000),idleSeconds:0,available:true)
    XCTAssertEqual(ledger.cycle?.workSeconds,20)
    ledger.sample(at:at(2040),idleSeconds:0,available:true)
    XCTAssertEqual(ledger.cycle?.stage,.awaitingActivity)
    ledger.sample(at:at(3000),idleSeconds:0,available:false)
    ledger.sample(at:at(4000),idleSeconds:0,available:true)
    XCTAssertEqual(ledger.cycle?.stage,.awaitingActivity)
    XCTAssertEqual(ledger.cycle?.restSeconds,0)
    ledger.advanceTimed(at:at(4001),available:true)
    ledger.sample(at:at(4011),idleSeconds:0,available:false)
    var restored = try JSONDecoder().decode(FlightLedger.self,from:JSONEncoder().encode(ledger))
    restored.recover()
    restored.sample(at:at(8000),idleSeconds:0,available:true)
    XCTAssertEqual(restored.cycle?.stage,.awaitingWork)
    XCTAssertEqual(restored.tickets.count,0)
    restored.advanceTimed(at:at(8001),available:true)
    XCTAssertEqual(restored.tickets.count,0)
    restored.advanceTimed(at:at(8001),available:true)
    XCTAssertEqual(restored.tickets.count,0)
    var json = try JSONSerialization.jsonObject(with:JSONEncoder().encode(restored)) as! [String:Any]
    var cycle = json["cycle"] as! [String:Any]
    cycle.removeValue(forKey:"phase"); cycle.removeValue(forKey:"workEndedAt")
    json["cycle"] = cycle
    var legacy = try JSONDecoder().decode(FlightLedger.self,from:JSONSerialization.data(withJSONObject:json))
    legacy.recover()
    legacy.sample(at:at(10000),idleSeconds:0,available:true)
    XCTAssertEqual(legacy.cycle?.stage,.working)
    XCTAssertEqual(legacy.cycle?.workSeconds,0)
}

func testVariedGlobalRoutes() throws {
    let dalian = FlightCity.city("DLC")
    XCTAssertGreaterThan(FlightCity.all.count,100)
    XCTAssertEqual(Set(FlightCity.all.map(\.id)).count,FlightCity.all.count)
    let draws = (1...100).map { dalian.destination(seconds:1800,seed:UInt64($0)) }
    XCTAssertGreaterThan(Set(draws.map(\.id)).count,3)
    for city in draws {
        XCTAssertNotEqual(city.id,dalian.id)
        XCTAssertTrue(dalian.distance(to:city) < 700)
    }
    let avoided:Set<String> = ["TAO","YNT","JNZ"]
    for seed in 1...100 {
        XCTAssertFalse(avoided.contains(dalian.destination(seconds:1800,seed:UInt64(seed),avoiding:avoided).id))
    }
    let far = (1...100).map { dalian.destination(seconds:36000,seed:UInt64($0)) }
    XCTAssertGreaterThan(Set(far.map(\.id)).count,5)
    var ledger = FlightLedger()
    ledger.focusMinutes = 30; ledger.changeMode(.scheduled)
    let start = Date(timeIntervalSince1970:1800000000)
    ledger.sample(at:start,idleSeconds:0,available:true)
    let planned = ledger.currentDestination(at:start)
    let restored = try JSONDecoder().decode(FlightLedger.self,from:JSONEncoder().encode(ledger))
    XCTAssertEqual(restored.currentDestination(at:start.addingTimeInterval(100)),planned)
    // A whole flight with regular observations, then manually confirmed rest.
    for seconds in stride(from:60,through:1800,by:60) {
        ledger.sample(at:start.addingTimeInterval(Double(seconds)),idleSeconds:0,available:true)
    }
    ledger.advanceTimed(at:start.addingTimeInterval(1801),available:true)
    ledger.sample(at:start.addingTimeInterval(2000),idleSeconds:0,available:true)
    ledger.advanceTimed(at:start.addingTimeInterval(2001),available:true)
    XCTAssertEqual(ledger.tickets.last?.destination,planned)
    XCTAssertNotEqual(ledger.currentDestination(at:start.addingTimeInterval(2001)).id,"DLC")
}

func testTicketMinimumDuration() {
    let start = Date(timeIntervalSince1970:1800000000)
    for seconds in [1499,1500] {
        var auto = FlightLedger()
        auto.sample(at:start,idleSeconds:0,available:true)
        for i in stride(from:60,to:seconds,by:60) { auto.sample(at:start.addingTimeInterval(Double(i)),idleSeconds:0,available:true) }
        auto.sample(at:start.addingTimeInterval(Double(seconds)),idleSeconds:0,available:false)
        auto.sample(at:start.addingTimeInterval(Double(seconds+300)),idleSeconds:0,available:false)
        XCTAssertEqual(auto.tickets.count,seconds < 1500 ? 0 : 1)
        var switched = FlightLedger()
        switched.sample(at:start,idleSeconds:0,available:true)
        for i in stride(from:60,to:seconds,by:60) { switched.sample(at:start.addingTimeInterval(Double(i)),idleSeconds:0,available:true) }
        switched.sample(at:start.addingTimeInterval(Double(seconds)),idleSeconds:0,available:true)
        switched.changeMode(.scheduled)
        XCTAssertEqual(switched.tickets.count,seconds < 1500 ? 0 : 1)
        switched.sample(at:start.addingTimeInterval(3000),idleSeconds:0,available:true)
        for i in stride(from:60,to:seconds,by:60) { switched.sample(at:start.addingTimeInterval(3000+Double(i)),idleSeconds:0,available:true) }
        switched.sample(at:start.addingTimeInterval(3000+Double(seconds)),idleSeconds:0,available:true)
        switched.changeMode(.automatic)
        XCTAssertEqual(switched.tickets.count,seconds < 1500 ? 0 : 2)
    }
    for minutes in [24,25] {
        var timed = FlightLedger()
        timed.focusMinutes = minutes; timed.breakMinutes = 1; timed.changeMode(.scheduled)
        timed.sample(at:start,idleSeconds:0,available:true)
        for i in 1...minutes { timed.sample(at:start.addingTimeInterval(Double(i*60)),idleSeconds:0,available:true) }
        let end = Double(minutes*60)
        timed.advanceTimed(at:start.addingTimeInterval(end+1),available:true)
        timed.sample(at:start.addingTimeInterval(end+61),idleSeconds:0,available:true)
        timed.advanceTimed(at:start.addingTimeInterval(end+62),available:true)
        XCTAssertEqual(timed.tickets.count,minutes < 25 ? 0 : 1)
        XCTAssertEqual(timed.cycle?.stage,.working)
    }
}

func testOvertimeFlightUntilManualRest() throws {
    let start = Date(timeIntervalSince1970:1800000000)
    func at(_ seconds:Double)->Date { start.addingTimeInterval(seconds) }
    var ledger = FlightLedger()
    ledger.focusMinutes = 30; ledger.breakMinutes = 3; ledger.changeMode(.scheduled)
    ledger.sample(at:start,idleSeconds:0,available:true)
    for seconds in stride(from:60,through:5400,by:60) {
        ledger.sample(at:at(Double(seconds)),idleSeconds:0,available:true)
    }
    XCTAssertEqual(ledger.cycle?.stage,.awaitingActivity)
    XCTAssertEqual(ledger.cycle?.workSeconds,5400)
    XCTAssertTrue(ledger.tickets.isEmpty)
    let destination = ledger.currentDestination(at:at(5400))
    ledger.advanceTimed(at:at(5400),available:true)
    XCTAssertEqual(ledger.cycle?.stage,.resting)
    ledger.sample(at:at(5580),idleSeconds:0,available:true)
    XCTAssertEqual(ledger.cycle?.stage,.awaitingWork)
    ledger.sample(at:at(6000),idleSeconds:0,available:true)
    XCTAssertEqual(ledger.cycle?.workSeconds,5400)
    XCTAssertTrue(ledger.tickets.isEmpty)
    let ticket = ledger.advanceTimed(at:at(6000),available:true)
    XCTAssertEqual(ticket?.duration,5400)
    XCTAssertEqual(ticket?.endedAt,at(6000))
    XCTAssertEqual(ticket?.destination,destination)
    XCTAssertEqual(ledger.tickets.count,1)
    XCTAssertEqual(ledger.cycle?.startedAt,at(6000))
    XCTAssertEqual(ledger.cycle?.workSeconds,0)
    ledger.advanceTimed(at:at(6000),available:true)
    XCTAssertEqual(ledger.tickets.count,1)
}

@MainActor func testFlightBackgroundPersistenceFlush() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:directory) }
    let store = FlightStore(directory:directory)
    store.chooseCity("NRT")
    store.setFocusMinutes(90)
    store.setBreakMinutes(5)
    store.stop()
    let ledger = try JSONDecoder().decode(FlightLedger.self,from:Data(contentsOf:directory.appendingPathComponent("flights.json")))
    XCTAssertEqual(ledger.startingCityID,"NRT")
    XCTAssertEqual(ledger.configuredFocus,90)
    XCTAssertEqual(ledger.configuredBreak,5)
}
