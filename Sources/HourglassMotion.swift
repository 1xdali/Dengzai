import Foundation

/// A quiet interval of falling sand, followed by a slow flip. Alternate direction
/// each cycle so the glass turns over and back without a rotation discontinuity.
struct HourglassMotion {
    let angle: Double
    let topFill: Double
    let flowing: Bool

    static func state(elapsed: TimeInterval, reducedMotion: Bool = false) -> HourglassMotion {
        if reducedMotion { return .init(angle: 0, topFill: 0.5, flowing: false) }
        let elapsed = max(0, elapsed)
        let cycle = Int(elapsed / 6)
        let phase = elapsed.truncatingRemainder(dividingBy: 6)
        let upright = cycle.isMultiple(of: 2)
        let drain = min(1, phase / 4.8)
        let flip = max(0, (phase - 4.8) / 1.2)
        let eased = flip * flip * (3 - 2 * flip)
        return .init(angle: upright ? 180 * eased : 180 * (1 - eased),
            topFill: upright ? 1 - drain : drain, flowing: phase < 4.8)
    }
}
