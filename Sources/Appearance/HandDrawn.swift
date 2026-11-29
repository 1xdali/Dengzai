import SwiftUI

/// Deterministic hand-drawn geometry after Rough.js: every point gets a seeded offset and strokes are
/// doubled. Seeds are fixed so a shape keeps the same wobble on every redraw instead of shimmering
/// while the user types.
enum Sketch {
    static func noise(_ seed: Int, _ index: Int) -> CGFloat {
        var x = UInt64(bitPattern: Int64((seed &* 73_856_093) ^ (index &* 19_349_663)))
        x ^= x >> 33; x &*= 0xFF51_AFD7_ED55_8CCD
        x ^= x >> 33; x &*= 0xC4CE_B9FE_1A85_EC53
        x ^= x >> 33
        return CGFloat(x & 0xFFFF) / CGFloat(0xFFFF) * 2 - 1
    }

    static func jitter(_ points: [CGPoint], seed: Int, amount: CGFloat) -> [CGPoint] {
        points.enumerated().map { index, point in
            CGPoint(x: point.x + noise(seed, index * 2) * amount, y: point.y + noise(seed, index * 2 + 1) * amount)
        }
    }

    /// Perimeter samples of a rounded rectangle, clockwise in y-down coordinates.
    static func roundedRectPoints(_ r: CGRect, radius: CGFloat, step: CGFloat) -> [CGPoint] {
        let c = max(0, min(radius, r.width / 2, r.height / 2))
        var points: [CGPoint] = []
        func edge(_ a: CGPoint, _ b: CGPoint) {
            let count = max(1, Int((hypot(b.x - a.x, b.y - a.y) / step).rounded()))
            for k in 0..<count {
                let t = CGFloat(k) / CGFloat(count)
                points.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
        }
        func arc(_ center: CGPoint, from start: CGFloat) {
            guard c > 0 else { return }
            let count = max(2, Int((c * .pi / 2 / step).rounded()) + 1)
            for k in 0..<count {
                let a = start + CGFloat(k) / CGFloat(count) * .pi / 2
                points.append(CGPoint(x: center.x + cos(a) * c, y: center.y + sin(a) * c))
            }
        }
        edge(CGPoint(x: r.minX + c, y: r.minY), CGPoint(x: r.maxX - c, y: r.minY))
        arc(CGPoint(x: r.maxX - c, y: r.minY + c), from: -.pi / 2)
        edge(CGPoint(x: r.maxX, y: r.minY + c), CGPoint(x: r.maxX, y: r.maxY - c))
        arc(CGPoint(x: r.maxX - c, y: r.maxY - c), from: 0)
        edge(CGPoint(x: r.maxX - c, y: r.maxY), CGPoint(x: r.minX + c, y: r.maxY))
        arc(CGPoint(x: r.minX + c, y: r.maxY - c), from: .pi / 2)
        edge(CGPoint(x: r.minX, y: r.maxY - c), CGPoint(x: r.minX, y: r.minY + c))
        arc(CGPoint(x: r.minX + c, y: r.minY + c), from: .pi)
        return points
    }

    private static func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }

    static func smoothClosed(_ p: [CGPoint]) -> Path {
        Path { path in
            guard p.count > 2 else { return }
            path.move(to: mid(p[p.count - 1], p[0]))
            for i in p.indices {
                path.addQuadCurve(to: mid(p[i], p[(i + 1) % p.count]), control: p[i])
            }
            path.closeSubpath()
        }
    }

    static func smoothOpen(_ p: [CGPoint]) -> Path {
        Path { path in
            guard let first = p.first, let last = p.last else { return }
            path.move(to: first)
            guard p.count > 2 else { path.addLine(to: last); return }
            for i in 1..<(p.count - 1) {
                path.addQuadCurve(to: mid(p[i], p[i + 1]), control: p[i])
            }
            path.addLine(to: last)
        }
    }

    /// A wobbly horizontal line, as if pulled across the page by hand.
    static func line(from a: CGPoint, to b: CGPoint, seed: Int, amount: CGFloat, step: CGFloat = 12) -> Path {
        let count = max(2, Int((hypot(b.x - a.x, b.y - a.y) / step).rounded()))
        let points = (0...count).map { k -> CGPoint in
            let t = CGFloat(k) / CGFloat(count)
            return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        }
        return smoothOpen(jitter(points, seed: seed, amount: amount))
    }

    static func star(center: CGPoint, radius: CGFloat, seed: Int, amount: CGFloat) -> Path {
        let points = (0..<10).map { i -> CGPoint in
            let angle = CGFloat(i) * .pi / 5 - .pi / 2
            let r = i.isMultiple(of: 2) ? radius : radius * 0.48
            return CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
        }
        return Path { path in
            path.addLines(jitter(points, seed: seed, amount: amount))
            path.closeSubpath()
        }
    }

    /// Wax crayon: a solid pass plus two offset broken passes, so the paper shows through the stroke.
    static func crayon(_ context: GraphicsContext, _ path: Path, color: Color, width: CGFloat, strength: Double = 1) {
        context.stroke(path, with: .color(color.opacity(0.62 * strength)),
                       style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        var upper = context
        upper.translateBy(x: width * 0.22, y: -width * 0.18)
        upper.stroke(path, with: .color(color.opacity(0.5 * strength)),
                     style: StrokeStyle(lineWidth: width * 0.72, lineCap: .round, lineJoin: .round, dash: [2.4, 0.9, 0.7, 1.2]))
        var lower = context
        lower.translateBy(x: -width * 0.18, y: width * 0.22)
        lower.stroke(path, with: .color(color.opacity(0.4 * strength)),
                     style: StrokeStyle(lineWidth: width * 0.55, lineCap: .round, lineJoin: .round, dash: [0.8, 1.5, 3.1, 0.7]))
    }
}

/// Rounded rectangle traced by hand. `passes: 2` gives the doubled outline; fills should use one pass.
struct SketchRect: InsettableShape {
    var radius: CGFloat = 9
    var roughness: CGFloat = 0.8
    var seed = 1
    var passes = 2
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount + roughness, dy: insetAmount + roughness)
        guard r.width > 4, r.height > 4 else { return Path() }
        let step = max(7, min(14, min(r.width, r.height) * 0.45))
        let base = Sketch.roundedRectPoints(r, radius: radius, step: step)
        var path = Path()
        for pass in 0..<max(1, passes) {
            path.addPath(Sketch.smoothClosed(Sketch.jitter(base, seed: seed &* 31 &+ pass, amount: roughness)))
        }
        return path
    }

    func inset(by amount: CGFloat) -> SketchRect {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}
