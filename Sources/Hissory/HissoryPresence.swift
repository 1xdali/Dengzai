import Foundation
import Combine

enum SnakeMood: String, Codable { case roaming, peeking, settled, sleeping }

struct SnakePresence {
    private(set) var bundle: String?
    private(set) var changedAt: Date?
    mutating func sample(at now: Date, bundle: String?, idle: Double, available: Bool) -> SnakeMood {
        if self.bundle != bundle || changedAt == nil { self.bundle = bundle; changedAt = now }
        if !available || idle >= 120 { return .sleeping }
        let elapsed = now.timeIntervalSince(changedAt ?? now)
        if elapsed < 4 { return .peeking }
        return elapsed >= 600 ? .settled : .roaming
    }
}

@MainActor final class SnakePresenceState: ObservableObject {
    static let shared = SnakePresenceState()
    @Published var mood = SnakeMood.roaming
    @Published var lapSeconds: Double = 8
}
