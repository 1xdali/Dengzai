import Foundation

struct FeatureCommand:Codable,Sendable {
    let action:String
    var value:String? = nil
    var number:Int? = nil
    var date:Date? = nil
    var flag:Bool? = nil
}
struct FlightPluginState:Codable,@unchecked Sendable {
    let ledger:FlightLedger
    let now:Date
    let loading:Bool
    let error:String?
    var ticketOffset:Int? = nil

    func applying(to previous:FlightLedger) -> FlightLedger? {
        guard let ticketOffset else { return ledger }
        guard ticketOffset == previous.tickets.count else { return nil }
        var updated = ledger
        updated.tickets = previous.tickets
        if !ledger.tickets.isEmpty { updated.tickets.append(contentsOf:ledger.tickets) }
        return updated
    }
}
struct HissoryPluginState:Codable,Sendable {
    let history:[HissorySession]?
    let today:[HissorySession]
    let date:Date
    let current:String
    let bundle:String?
    let idle:Bool
    let mood:SnakeMood
    let currentSession:HissorySession?
    let previousSession:HissorySession?
    let loading:Bool
    let error:String?
}
