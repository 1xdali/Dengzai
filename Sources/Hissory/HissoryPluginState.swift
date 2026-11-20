import Foundation

struct HissoryPluginState: Codable, Sendable {
    let history: [HissorySession]?
    let today: [HissorySession]
    let date: Date
    let current: String
    let bundle: String?
    let idle: Bool
    let mood: SnakeMood
    let currentSession: HissorySession?
    let previousSession: HissorySession?
    let loading: Bool
    let error: String?
}
