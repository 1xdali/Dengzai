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
