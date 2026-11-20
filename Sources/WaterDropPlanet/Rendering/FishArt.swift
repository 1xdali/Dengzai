import Foundation

/// Procedural pixel art for the 12 launch species.
/// These are clearly labelled placeholders (see `PlaceholderAssets`) until final sprite sheets are delivered.
struct FishLook {
    enum Tail { case fork, round, fan, long, short }
    enum Pattern { case none, neonStripe, moonSpot, spine, goldSpots, bars, lateralLine, crown, koi, iridescent }
    var length: Int
    var height: Int
    var body: UInt32
    var belly: UInt32
    var accent: UInt32
    var fin: UInt32
    var tail: Tail
    var tailLength: Int
    var tailSpread: Int
    var pattern: Pattern
    var finAlpha = 0.85
    var bodyAlpha = 1.0
    var longFins = false
    var ray = false
}

enum FishArt {
    static func look(_ speciesID: String) -> FishLook {
        switch speciesID {
        case "blue-dot-tetra": return .init(length: 15, height: 7, body: 0x2F6FB4, belly: 0xCFE9F5, accent: 0x5AF4FF, fin: 0xE8463C, tail: .fork, tailLength: 5, tailSpread: 3, pattern: .neonStripe)
        case "orange-moonfish": return .init(length: 16, height: 9, body: 0xF2892F, belly: 0xFFD596, accent: 0x3A2618, fin: 0xFF5C22, tail: .round, tailLength: 5, tailSpread: 4, pattern: .moonSpot)
        case "glass-fin": return .init(length: 17, height: 8, body: 0xBFEAF2, belly: 0xE6F8FB, accent: 0x6F9EAD, fin: 0xD7F4FA, tail: .fork, tailLength: 6, tailSpread: 4, pattern: .spine, finAlpha: 0.45, bodyAlpha: 0.62, longFins: true)
        case "gold-bubble": return .init(length: 14, height: 11, body: 0xF2BF3A, belly: 0xFFE9A6, accent: 0xFFF6CF, fin: 0xD98F27, tail: .round, tailLength: 5, tailSpread: 4, pattern: .goldSpots)
        case "cyan-carplet": return .init(length: 20, height: 9, body: 0x3A9895, belly: 0xD5F1E6, accent: 0x84DCC6, fin: 0x2B6F6C, tail: .fork, tailLength: 6, tailSpread: 4, pattern: .bars)
        case "silver-dart": return .init(length: 19, height: 6, body: 0xC5D2DE, belly: 0xEEF4F8, accent: 0x5D84A3, fin: 0x9BB2C6, tail: .fork, tailLength: 5, tailSpread: 3, pattern: .lateralLine)
        case "violet-butterfly": return .init(length: 17, height: 10, body: 0x8B68D4, belly: 0xD8C7F7, accent: 0xF0E3FF, fin: 0xC9A8FF, tail: .long, tailLength: 9, tailSpread: 5, pattern: .none, finAlpha: 0.75, longFins: true)
        case "red-crown": return .init(length: 17, height: 9, body: 0x34466A, belly: 0x9EB1D1, accent: 0xEA3B3B, fin: 0xEA3B3B, tail: .short, tailLength: 3, tailSpread: 3, pattern: .crown)
        case "moon-betta": return .init(length: 16, height: 9, body: 0x2A3A7E, belly: 0x5F72C4, accent: 0xCBD6FF, fin: 0x6C85EA, tail: .fan, tailLength: 11, tailSpread: 7, pattern: .none, finAlpha: 0.9, longFins: true)
        case "silver-koi": return .init(length: 28, height: 11, body: 0xEEF0F6, belly: 0xFFFFFF, accent: 0xE2533A, fin: 0xDCE3EE, tail: .fan, tailLength: 8, tailSpread: 5, pattern: .koi, finAlpha: 0.8)
        case "glaze-guppy": return .init(length: 13, height: 6, body: 0x8DD5E8, belly: 0xE3F7FC, accent: 0xFF7AD9, fin: 0x47C9FF, tail: .fan, tailLength: 8, tailSpread: 5, pattern: .iridescent)
        case "aurora-ray": return .init(length: 34, height: 20, body: 0x264A8E, belly: 0x6E8FD8, accent: 0x6CF0C2, fin: 0xB98CFF, tail: .long, tailLength: 16, tailSpread: 1, pattern: .none, ray: true)
        default: return .init(length: 14, height: 7, body: 0x7FB8D8, belly: 0xDDEFF7, accent: 0xFFFFFF, fin: 0x5A8FB0, tail: .fork, tailLength: 4, tailSpread: 3, pattern: .none)
        }
    }

    enum Pose { case swim(Int), turn, dart }

    /// Fish face right. Swim frames wag the tail; turn shows a foreshortened body; dart tucks fins with a streak.
    static func draw(_ speciesID: String, pose: Pose) -> PixelCanvas {
        let look = look(speciesID)
        if look.ray { return drawRay(look, pose: pose) }
        let finRoom = look.longFins ? 4 : 2
        let width = look.length + look.tailLength + 3
        let height = look.height + finRoom * 2 + max(0, look.tailSpread * 2 - look.height) + 2
        var c = PixelCanvas(width: width, height: height)
        let cy = Double(height) / 2
        var length = look.length
        var tailLength = look.tailLength
        var spread = look.tailSpread
        var wag = 0
        switch pose {
        case .swim(let frame): wag = [0, 1, 0, -1][frame % 4]
        case .turn: length = max(6, look.length * 6 / 10); tailLength = max(2, look.tailLength / 2)
        case .dart: spread = max(1, spread - 2); tailLength = max(2, tailLength - 1)
        }
        let bodyStart = width - length - 1
        // Body profile: blunt head on the right, tapering peduncle on the left.
        var top = [Int](repeating: 0, count: width), bottom = [Int](repeating: 0, count: width)
        for i in 0..<length {
            let t = Double(i) / Double(max(1, length - 1))
            let profile = pow(sin(Double.pi * (0.1 + 0.82 * t)), 0.6) * (0.55 + 0.45 * min(1, t * 1.6))
            let half = max(1, Double(look.height) / 2 * profile)
            let x = bodyStart + i
            top[x] = Int((cy - half).rounded()); bottom[x] = Int((cy + half).rounded()) - 1
            for y in top[x]...bottom[x] {
                let v = Double(y - top[x]) / Double(max(1, bottom[x] - top[x]))
                let color = v > 0.62 ? look.belly : (v < 0.18 ? PixelCanvas.scale(look.body, 0.82) : look.body)
                c.set(x, y, color, alpha: look.bodyAlpha)
            }
        }
        // Tail fin, wagging proportionally to its distance from the body.
        let joint = bodyStart
        for k in 0..<tailLength {
            let x = joint - 1 - k
            let reach = Double(k + 1) / Double(tailLength)
            let shift = Int((Double(wag) * reach * 1.6).rounded())
            let s = Int((Double(spread) * reach + 0.6).rounded())
            let mid = Int(cy.rounded(.down)) + shift
            switch look.tail {
            case .fork:
                for d in max(0, s - 1)...s { c.set(x, mid - d, look.fin, alpha: look.finAlpha); c.set(x, mid + d - (look.height % 2 == 0 ? 1 : 0), look.fin, alpha: look.finAlpha) }
                if k < 2 { c.vline(x, mid - 1, mid, look.fin, alpha: look.finAlpha) }
            case .round, .fan, .long:
                let edge = max(1, look.tail == .long ? Int((Double(spread) * (reach < 0.5 ? reach * 2 : 1)).rounded()) : s)
                for y in (mid - edge)...(mid + edge - 1) {
                    let tip = look.pattern == .iridescent ? PixelCanvas.mix(look.fin, look.accent, reach) : look.fin
                    c.set(x, y, k == tailLength - 1 && look.tail == .fan ? PixelCanvas.mix(tip, 0xFFFFFF, 0.35) : tip, alpha: look.finAlpha)
                }
            case .short:
                for y in (mid - max(1, s))...(mid + max(1, s) - 1) { c.set(x, y, look.fin, alpha: look.finAlpha) }
            }
        }
        // Dorsal and anal fins.
        let finLen = look.longFins ? max(4, length / 2) : max(3, length / 4)
        let dorsalStart = bodyStart + length * 3 / 10
        if !pose.isDart {
            for i in 0..<finLen {
                let x = dorsalStart + i - (look.longFins ? 2 : 0)
                guard x > 0, x < width else { continue }
                let rise = look.longFins ? max(1, finRoom - i / 3) : (i < finLen / 2 ? 2 : 1)
                for d in 1...rise { c.set(x, top[min(width - 1, max(bodyStart, x))] - d, look.fin, alpha: look.finAlpha * (d == rise ? 0.8 : 1)) }
                if look.longFins || i % 2 == 0 {
                    let drop = look.longFins ? max(1, rise - 1) : 1
                    for d in 1...drop { c.set(x, bottom[min(width - 1, max(bodyStart, x))] + d, look.fin, alpha: look.finAlpha * 0.9) }
                }
            }
        } else {
            for k in 1...3 { c.set(bodyStart - look.tailLength - k * 2, Int(cy), 0xFFFFFF, alpha: 0.35 / Double(k)) }
        }
        // Patterns.
        let mid = Int(cy.rounded(.down))
        switch look.pattern {
        case .neonStripe:
            for x in (bodyStart + 2)..<(bodyStart + length - 3) { c.set(x, mid - 1, look.accent) }
            for x in (bodyStart + 1)..<(bodyStart + length / 3) { c.set(x, mid + 1, look.fin) }
        case .moonSpot:
            c.rect(bodyStart + 1, mid - 1, 2, 2, look.accent)
        case .spine:
            for x in bodyStart..<(bodyStart + length - 2) { c.set(x, mid, look.accent, alpha: 0.85) }
            for x in stride(from: bodyStart + 1, to: bodyStart + length - 3, by: 2) { c.set(x, mid - 1, look.accent, alpha: 0.45) }
        case .goldSpots:
            for (dx, dy) in [(3, -2), (6, 1), (8, -3), (10, 0), (5, -1)] where dx < length - 2 { c.set(bodyStart + dx, mid + dy, look.accent) }
        case .bars:
            for x in stride(from: bodyStart + 3, to: bodyStart + length - 4, by: 4) { c.vline(x, top[x] + 1, mid + 1, look.accent) }
        case .lateralLine:
            for x in bodyStart..<(bodyStart + length - 2) { c.set(x, mid, look.accent) }
        case .crown:
            for x in (bodyStart + length - 6)..<(bodyStart + length) where x < width { for y in top[x]...min(bottom[x], top[x] + 2) { c.set(x, y, look.accent) } }
        case .koi:
            for (dx, dy, w, h) in [(4, -3, 5, 3), (12, -4, 4, 3), (length - 7, -3, 4, 2), (9, 1, 3, 2)] { c.rect(bodyStart + dx, mid + dy, w, h, look.accent) }
            for (dx, dy) in [(16, -1), (7, 2)] where dx < length { c.set(bodyStart + dx, mid + dy, 0x23262F) }
        case .iridescent:
            for x in bodyStart..<(bodyStart + length - 3) { c.set(x, mid - 1, PixelCanvas.mix(look.accent, 0xFFD84D, Double(x - bodyStart) / Double(length)), alpha: 0.75) }
        case .none:
            if look.longFins { for x in stride(from: bodyStart + 2, to: bodyStart + length - 3, by: 3) { c.set(x, mid, look.accent, alpha: 0.6) } }
        }
        c.outline(darken: 0.58) { x, _ in x >= bodyStart - 1 }
        // Eye and gill.
        let eyeX = bodyStart + length - max(3, length / 6)
        let eyeY = mid - (look.height >= 9 ? 1 : 0)
        c.set(eyeX, eyeY, 0xFFFFFF); c.set(eyeX + 1, eyeY, 0x101820)
        if length >= 10 { c.vline(eyeX - 2, eyeY, eyeY + max(1, look.height / 4), PixelCanvas.scale(look.body, 0.72), alpha: look.bodyAlpha) }
        if look.pattern == .koi { c.set(bodyStart + length, mid + 2, 0xC9B79A); c.set(bodyStart + length + 1, mid + 3, 0xC9B79A) }
        return c
    }

    /// Side-on manta silhouette whose wing tips flap instead of a tail wag.
    private static func drawRay(_ look: FishLook, pose: Pose) -> PixelCanvas {
        let width = look.length + look.tailLength + 2
        let height = look.height + 8
        var c = PixelCanvas(width: width, height: height)
        let cy = Double(height) / 2
        var flap = 0
        switch pose { case .swim(let frame): flap = [0, 2, 3, 1][frame % 4]; case .turn: flap = 1; case .dart: flap = 3 }
        let bodyStart = look.tailLength
        let span = pose.isTurn ? look.length * 6 / 10 : look.length
        for i in 0..<span {
            let t = Double(i) / Double(max(1, span - 1))
            let wing = sin(Double.pi * t) * Double(look.height) / 2
            let lift = Double(flap) * sin(Double.pi * t)
            let x = bodyStart + i
            let up = Int((cy - wing - lift * 0.6).rounded()), down = Int((cy + wing * 0.35).rounded())
            for y in up...down {
                let v = Double(y - up) / Double(max(1, down - up))
                let aurora = (i / 3 + y) % 7 == 0 ? look.accent : ((i / 4 + y) % 9 == 0 ? look.fin : look.body)
                c.set(x, y, v > 0.75 ? look.belly : aurora)
            }
        }
        for k in 0..<look.tailLength { c.set(bodyStart - 1 - k, Int(cy) + (k / 5), PixelCanvas.mix(look.body, look.accent, Double(k) / Double(look.tailLength))) }
        c.outline(darken: 0.6)
        c.set(bodyStart + span - 5, Int(cy) - 1, 0xFFFFFF); c.set(bodyStart + span - 4, Int(cy) - 1, 0x0D1424)
        return c
    }
}

private extension FishArt.Pose {
    var isTurn: Bool { if case .turn = self { return true }; return false }
    var isDart: Bool { if case .dart = self { return true }; return false }
}

/// Inventory of procedurally generated placeholders; shown in the app so they are never mistaken for final art.
enum PlaceholderAssets {
    static let note = "当前鱼类、容器、水草与特效均为程序生成的像素占位素材，正式美术交付后替换。"
    static var list: [String] {
        PlanetCatalog.species.map { "fish.\($0.speciesID)（\($0.name)）· 游动 4 帧 / 转向 / 冲刺" }
        + PlanetCatalog.containers.map { "\($0.assetID)（\($0.name)）" }
        + ["ecosystem.freshwater.background", "decoration.plants.sway ×3", "effect.bubble", "effect.ripple ×5", "effect.droplet", "ui.egg ×4"]
    }
}
