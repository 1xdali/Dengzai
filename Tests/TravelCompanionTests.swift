import AppKit

@MainActor func testSnakePresenceBoundaries() {
    var state = SnakePresence()
    let start = Date(timeIntervalSince1970:1000)
    func sample(_ seconds:Double,_ bundle:String = "test.editor",_ idle:Double = 0,_ available:Bool = true,_ rest:Bool = false)->SnakeMood {
        state.sample(at:start.addingTimeInterval(seconds),bundle:bundle,idle:idle,available:available,resting:rest)
    }
    precondition(sample(0) == .peeking)
    precondition(sample(4) == .roaming)
    precondition(sample(600) == .settled)
    precondition(sample(601,"test.other") == .peeking)
    precondition(sample(605,"test.other",119) == .roaming)
    precondition(sample(606,"test.other",120) == .sleeping)
    precondition(sample(607,"test.other",0,false) == .sleeping)
    precondition(sample(608,"test.other",0,true,true) == .sleeping)
    precondition(sample(609,"test.other") == .roaming)
}
func testSouvenirsFromCompletedTickets() throws {
    let start = Date(timeIntervalSince1970:1000)
    func ticket(_ city:String,_ duration:Double = 1500)->FocusFlight {
        FocusFlight(origin:FlightCity.city("DLC"),destination:FlightCity.city(city),startedAt:start,endedAt:start.addingTimeInterval(duration),focusedSeconds:duration)
    }
    precondition(FlightSouvenir.earned(tickets:[]).isEmpty)
    precondition(FlightSouvenir.earned(tickets:[ticket("PEK",1499),ticket("HGH",1200)]).isEmpty)
    precondition(FlightSouvenir.catalog.count == FlightCity.all.count)
    precondition(Set(FlightSouvenir.catalog.map(\.name)).count == FlightSouvenir.catalog.count)
    precondition(SouvenirScene.cities.count == FlightCity.all.count)
    for city in FlightCity.all {
        guard let scene = SouvenirScene.cities[city.id] else {
            fatalError("Missing scene for \(city.id)")
        }
        precondition(scene.pixels.contains { $0 != 0 }, "Empty scene for \(city.id)")
    }
    let tickets = [ticket("PEK"),ticket("PEK"),ticket("NRT"),ticket("HGH")]
    let earned = FlightSouvenir.earned(tickets:tickets)
    precondition(Set(earned.map(\.id)) == ["PEK","NRT","HGH"] && earned.count == 3)
    let all = FlightSouvenir.catalog.map { ticket($0.id) }
    precondition(Set(FlightSouvenir.earned(tickets:all + all.reversed()).map(\.id)) == Set(FlightSouvenir.catalog.map(\.id)))
    precondition(FlightSouvenir.earned(tickets:all.filter { $0.destination.id != "PEK" }).count == FlightSouvenir.catalog.count - 1)
    let restored = try JSONDecoder().decode([FocusFlight].self,from:JSONEncoder().encode(tickets))
    precondition(FlightSouvenir.earned(tickets:restored) == earned)
    let visits = [ticket("PEK",1500),ticket("HGH",1700),ticket("NRT",1900)]
    precondition(FlightSouvenir.earned(tickets:visits.reversed()).map(\.id) == ["NRT","HGH","PEK"])
    let revisited = visits + [ticket("PEK",2100),ticket("HGH",1499)]
    precondition(FlightSouvenir.earned(tickets:revisited).map(\.id) == ["PEK","NRT","HGH"])
}
@MainActor func testFlightWindowPlacement() {
    let area = NSRect(x:100,y:50,width:900,height:700)
    let size = NSSize(width:324,height:440)
    let rect = FlightWindowController.placed(size:size,saved:NSRect(x:-900,y:2000,width:1,height:1),area:area)
    precondition(area.contains(rect))
    let remembered = NSRect(x:250,y:120,width:324,height:440)
    // A remembered size below the 460pt floor is lifted to it, not restored as-is.
    precondition(FlightWindowController.placed(size:size,saved:NSRect(x:250,y:120,width:324,height:520),area:area) == NSRect(x:250,y:120,width:324,height:520))
    precondition(FlightWindowController.placed(size:size,saved:remembered,area:area) == NSRect(x:250,y:120,width:324,height:460))
}
