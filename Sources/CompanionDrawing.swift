import AppKit

/// Native, time-sampled morphing inspired by the public Grok Bot motion study.
/// Measured profiles and eye motion adapted from jeremy-prt/bloub,
/// Copyright (c) 2026 Jérémy Perret (MIT). Notice: OpenSourceCredits.swift.
/// The compact writing cycle is specific to 灯仔; it does not indicate AI work.
enum CompanionDrawing {
    private static let tau = Double.pi * 2
    private static let angles = (0..<64).map { Double($0) / 64 * tau }

    static let cycleDuration = 12.4
    private static let shapeDuration = cycleDuration / 8
    // Keep one connected body throughout; the added shapes retain the same face.
    private static let profiles: [[Double]] = [
        [Double](repeating: 1, count: 64),
        angles.map { a in 0.87 / pow(pow(abs(cos(a)), 4) + pow(abs(sin(a)), 4), 0.25) },
        CompanionProfiles.egg,
        angles.map { a in 1.03 / pow(pow(abs(cos(a)), 1.35) + pow(abs(sin(a)), 1.35), 1 / 1.35) },
        CompanionProfiles.hexagon,
        angles.map { a in 1 / sqrt(pow(cos(a) / 1.12, 2) + pow(sin(a) / 0.76, 2)) },
        angles.map { a in 0.9 + 0.13 * cos(a * 5 - .pi / 2) },
        CompanionProfiles.triangle
    ]

    private static func clamp(_ t: Double) -> Double { min(1, max(0, t)) }
    private static func ease(_ t: Double) -> Double { 1 - pow(1 - clamp(t), 5) }
    private static func sequence(_ time: Double) -> (index: Int, next: Int, local: Double, blend: Double) {
        let t = time.truncatingRemainder(dividingBy: cycleDuration)
        let index = min(7, Int(t / shapeDuration))
        let local = t - Double(index) * shapeDuration
        return (index, (index + 1) % profiles.count, local, ease((local - (shapeDuration - 0.48)) / 0.48))
    }

    static func face(at time: Double, activity: Double = 1) -> CompanionFace.Frame {
        let state = sequence(time)
        return CompanionFace.sample(index: state.index, next: state.next, local: state.local,
                                    blend: state.blend, time: time, transitionStart: shapeDuration - 0.48, activity: activity)
    }

    static func draw(in context: CGContext, bounds: CGRect, time: Double, ink: NSColor, eyes: NSColor, allowsBlink: Bool = true, activity: Double = 1) {
        let t = time.truncatingRemainder(dividingBy: cycleDuration)
        let state = sequence(time)
        let index = state.index, next = state.next, blend = state.blend
        func weight(_ shape: Int) -> Double {
            (index == shape ? 1 - blend : 0) + (next == shape ? blend : 0)
        }
        let orbit = weight(7) * activity
        let radius = min(bounds.width, bounds.height) * 0.36
        let rotation = (t - 7 * shapeDuration) * -tau * 0.8
        let turn = rotation * orbit

        context.saveGState()
        context.translateBy(x: bounds.midX, y: bounds.midY)
        context.scaleBy(x: radius, y: -radius)
        context.setAllowsAntialiasing(true)

        // Short, staggered elliptical sweeps travel around the morphing body.
        // They are confined to the orbit state, rather than a permanent spinner.
        if orbit > 0.001 {
            for index in 0..<3 {
                let offset = Double(index)
                context.saveGState()
                context.rotate(by: -0.55 + offset * 0.6)
                context.scaleBy(x: 1.25, y: 0.72 + offset * 0.08)
                context.setLineWidth(0.07)
                context.setLineCap(.round)
                context.setStrokeColor(ink.withAlphaComponent(orbit * (0.24 + offset * 0.1)).cgColor)
                context.addArc(center: .zero, radius: 1, startAngle: rotation + offset * 1.7,
                               endAngle: rotation + offset * 1.7 + 2.25, clockwise: false)
                context.strokePath()
                context.restoreGState()
            }
        }

        // Matching radial samples allow every shape to morph without a cut.
        let points: [CGPoint] = angles.enumerated().map { sample, angle in
            let raw = profiles[index][sample] + (profiles[next][sample] - profiles[index][sample]) * blend
            let r = 1 + (raw - 1) * activity
            return CGPoint(x: r * cos(angle + turn) - sin(turn) * 0.12 * orbit,
                           y: r * sin(angle + turn) + cos(turn) * 0.12 * orbit)
        }
        let body = smoothPath(points)
        context.setFillColor(ink.cgColor)
        context.addPath(body)
        context.fillPath()

        context.saveGState()
        context.addPath(body)
        context.clip()
        let bodyCentre = CGPoint(x: -sin(turn) * 0.12 * orbit, y: cos(turn) * 0.12 * orbit)
        // Project onto the actual radial contour, as the reference engine does.
        func bodyRadius(_ x: Double, _ y: Double) -> Double {
            let angle = (atan2(y, x) - turn).truncatingRemainder(dividingBy: tau)
            let sample = (angle < 0 ? angle + tau : angle) / tau * 64
            let lo = Int(sample) % 64, hi = (lo + 1) % 64, part = sample - floor(sample)
            func r(_ i: Int) -> Double { profiles[index][i] + (profiles[next][i] - profiles[index][i]) * blend }
            return 1 + (r(lo) + (r(hi) - r(lo)) * part - 1) * activity
        }
        drawEyes(in: context, frame: face(at: time, activity: activity), body: body, bodyCentre: bodyCentre,
                 ink: eyes, allowsBlink: allowsBlink, bodyRadius: bodyRadius)
        context.restoreGState()
        context.restoreGState()
    }

    private static func smoothPath(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.move(to: points[0])
        for i in points.indices {
            let p0 = points[(i + 63) % 64], p1 = points[i]
            let p2 = points[(i + 1) % 64], p3 = points[(i + 2) % 64]
            path.addCurve(to: p2,
                control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
        }
        path.closeSubpath()
        return path
    }

    /// The tangent frame changes position, width and lean as the head turns.
    /// Back-facing eyes disappear naturally during orbit, as in the reference.
    private static func drawEyes(in context: CGContext, frame: CompanionFace.Frame, body: CGPath,
                                 bodyCentre: CGPoint, ink: NSColor, allowsBlink: Bool,
                                 bodyRadius: (Double, Double) -> Double) {
        let lid = allowsBlink ? 0.06 + 0.94 * frame.lid : 1
        let visible = frame.eyes.filter { $0.depth > 0.02 }
        guard !visible.isEmpty else { return }
        // Use one radial fit and one correction for the whole pair. Fitting
        // individual centres can push two eyes together on a turning triangle.
        let radialFit = visible.map { bodyRadius($0.x, $0.y) }.min()!
        let centreX = visible.map(\.x).reduce(0, +) / Double(visible.count)
        let centreY = visible.map(\.y).reduce(0, +) / Double(visible.count)
        func path(_ eye: CompanionFace.Eye, _ inset: Double, _ openness: Double) -> CGPath {
            var transform = CGAffineTransform(a: eye.a, b: eye.b * openness, c: eye.c, d: eye.d * openness,
                tx: bodyCentre.x + (eye.x - centreX * (1 - inset)) * radialFit,
                ty: bodyCentre.y + (eye.y - centreY * (1 - inset)) * radialFit)
            let width = max(0.24, eye.width)
            let height = max(0.42, eye.height)
            return CGPath(roundedRect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height),
                          cornerWidth: width / 2, cornerHeight: width / 2, transform: &transform)
        }
        func fits(_ inset: Double) -> Bool {
            visible.allSatisfy { eye in
                let box = path(eye, inset, 1).boundingBoxOfPath.insetBy(dx: -0.015, dy: -0.015)
                return [box.minX, box.midX, box.maxX].allSatisfy { x in
                    [box.minY, box.midY, box.maxY].allSatisfy { y in body.contains(CGPoint(x: x, y: y)) }
                }
            }
        }
        var inset = 1.0
        if !fits(1) {
            var low = 0.0, high = 1.0
            for _ in 0..<7 {
                let mid = (low + high) / 2
                if fits(mid) { low = mid } else { high = mid }
            }
            // Ease the contour correction away as eyes rotate toward the limb,
            // preserving the reference's natural perspective occlusion.
            let k = clamp((visible.map(\.depth).min()! - 0.12) / 0.23)
            inset = 1 - (1 - low) * k * k * (3 - 2 * k)
        }
        for eye in visible {
            context.setFillColor(ink.withAlphaComponent(min(1, max(0, eye.depth / 0.12))).cgColor)
            context.addPath(path(eye, inset, lid))
            context.fillPath()
        }
    }
}
