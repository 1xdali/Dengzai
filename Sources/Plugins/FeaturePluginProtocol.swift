import Foundation

struct FeatureCommand:Codable,Sendable {
    let action:String
    var value:String? = nil
    var number:Int? = nil
    var date:Date? = nil
    var flag:Bool? = nil
}
