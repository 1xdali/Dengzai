import Foundation

/// Single source of truth for all built-in feature plugin identifiers.
/// Raw values match `Plugins/Features/*/plugin.json` `id` fields verbatim.
enum FeaturePluginID: String, CaseIterable, Hashable, Codable, Sendable, Identifiable {
    case flight = "flight"
    case hissory = "hissory"
    case exchange = "exchange"
    case answerBook = "answer-book"
    case waterDrop = "water-drop"
    case calcPad = "calc-pad"
    case fitnessCollection = "fitness-collection"
    case ambientLight = "ambient-light"
    case dispatch = "agent-dispatch"

    var id: String { rawValue }
}

extension Set where Element == String {
    func contains(_ plugin: FeaturePluginID) -> Bool {
        contains(plugin.rawValue)
    }
}
