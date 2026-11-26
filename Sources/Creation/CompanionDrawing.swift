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

    static func draw(in context: CGContext, bounds: CGRect, time: Double, ink: NSColor, eyes: NSColor, allowsBlink: Bool = true, activity: Double = 1, shinchan: Bool = false, tiga: Bool = false, heroSkin: HeroSkin? = nil) {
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
            let shinchanRings: [NSColor] = [
                ThemePalette.rgb(0xE24034),
                ThemePalette.rgb(0xF9C835),
                ThemePalette.rgb(0x5BC09A)
            ]
            let tigaRings: [NSColor] = [
                ThemePalette.rgb(0x38D4FF),
                ThemePalette.rgb(0x7C5CFF),
                ThemePalette.rgb(0xFFD257)
            ]
            let ironManRings: [NSColor] = [
                ThemePalette.rgb(0xD6242C),
                ThemePalette.rgb(0xEBC35E),
                ThemePalette.rgb(0x4BE2FF)
            ]
            let wukongRings: [NSColor] = [
                ThemePalette.rgb(0xF2C24E),
                ThemePalette.rgb(0xC82E22),
                ThemePalette.rgb(0xFFF2C8)
            ]
            let batmanRings: [NSColor] = [
                ThemePalette.rgb(0xF2C94C),
                ThemePalette.rgb(0x6B7D96),
                ThemePalette.rgb(0x1E2534)
            ]
            let themed = shinchan || tiga || heroSkin != nil
            for index in 0..<3 {
                let offset = Double(index)
                context.saveGState()
                context.rotate(by: -0.55 + offset * 0.6)
                context.scaleBy(x: 1.25, y: 0.72 + offset * 0.08)
                context.setLineWidth(themed ? 0.095 : 0.07)
                context.setLineCap(.round)
                let ringColor: NSColor
                if shinchan { ringColor = shinchanRings[index] }
                else if tiga { ringColor = tigaRings[index] }
                else if heroSkin == .ironMan { ringColor = ironManRings[index] }
                else if heroSkin == .wukong { ringColor = wukongRings[index] }
                else if heroSkin == .batman { ringColor = batmanRings[index] }
                else { ringColor = ink }
                context.setStrokeColor(ringColor.withAlphaComponent(orbit * (themed ? 0.72 : (0.24 + offset * 0.1))).cgColor)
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

        if shinchan {
            context.setStrokeColor(ThemePalette.rgb(0x2D1F1C).withAlphaComponent(0.42).cgColor)
            context.setLineWidth(0.11)
            context.addPath(body)
            context.strokePath()
        } else if tiga || heroSkin != nil {
            context.setStrokeColor(ThemePalette.rgb(0xEBC35E).withAlphaComponent(0.68).cgColor)
            context.setLineWidth(0.11)
            context.addPath(body)
            context.strokePath()
        }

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
        let faceFrame = face(at: time, activity: activity)
        let faceAnchor = drawEyes(in: context, frame: faceFrame, body: body, bodyCentre: bodyCentre,
                                  ink: eyes, bodyInk: ink, allowsBlink: allowsBlink, time: time, activity: activity,
                                  shinchan: shinchan, tiga: tiga, heroSkin: heroSkin, bodyRadius: bodyRadius)
        context.restoreGState()
        if let anchor = faceAnchor {
            if heroSkin == .wukong {
                drawWukongFeathers(in: context, anchor: anchor, time: time, activity: activity)
            } else if heroSkin == .batman {
                drawBatmanEars(in: context, anchor: anchor)
            }
        }
        context.restoreGState()
    }

    private struct FaceAccessoryAnchor {
        let midX, midY, rightX, rightY, downX, downY, alpha: Double
        func pt(_ rx: Double, _ dy: Double) -> CGPoint {
            CGPoint(x: midX + rightX * rx + downX * dy, y: midY + rightY * rx + downY * dy)
        }
    }

    /// Draws Sun Wukong's twin sweeping crimson-gold pheasant feathers (冲天双翎) outside the body clip
    /// while staying 100% locked to the exact 3D face-plane projection of the headband and eyes.
    private static func drawWukongFeathers(in context: CGContext, anchor: FaceAccessoryAnchor, time: Double, activity: Double) {
        let alpha = anchor.alpha
        let sway = sin(time * 7.0) * 0.09 * activity
        context.setLineCap(.round)
        for side: Double in [-1, 1] {
            let feather = CGMutablePath()
            feather.move(to: anchor.pt(side * 0.12, -0.48))
            feather.addQuadCurve(
                to: anchor.pt(side * 0.96 + sway, -1.16),
                control: anchor.pt(side * 0.42, -1.24)
            )
            // Deep bronze outline for crisp silhouette on both light and dark themes
            context.setStrokeColor(ThemePalette.rgb(0x4D1C0C).withAlphaComponent(alpha * 0.88).cgColor)
            context.setLineWidth(0.24)
            context.addPath(feather)
            context.strokePath()

            // Vivid cinnabar-vermilion feather body
            context.setStrokeColor(ThemePalette.rgb(0xD8291C).withAlphaComponent(alpha * 0.96).cgColor)
            context.setLineWidth(0.16)
            context.addPath(feather)
            context.strokePath()

            // Gleaming 24K gold spine highlight
            context.setStrokeColor(ThemePalette.rgb(0xFFEA88).withAlphaComponent(alpha).cgColor)
            context.setLineWidth(0.075)
            context.addPath(feather)
            context.strokePath()
        }
    }

    /// Draws Batman's sharp pointed cowl bat-ears outside the body clip, 100% locked to the 3D face plane.
    private static func drawBatmanEars(in context: CGContext, anchor: FaceAccessoryAnchor) {
        let alpha = anchor.alpha
        context.setLineJoin(.round)
        for side: Double in [-1, 1] {
            let ear = CGMutablePath()
            ear.move(to: anchor.pt(side * 0.58, -0.52))
            ear.addLine(to: anchor.pt(side * 0.70, -1.22))
            ear.addLine(to: anchor.pt(side * 0.24, -0.74))
            ear.closeSubpath()

            context.setFillColor(ThemePalette.rgb(0x161B25).withAlphaComponent(alpha).cgColor)
            context.addPath(ear)
            context.fillPath()

            context.setStrokeColor(ThemePalette.rgb(0xF2C94C).withAlphaComponent(alpha * 0.88).cgColor)
            context.setLineWidth(0.11)
            context.addPath(ear)
            context.strokePath()
        }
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
    @discardableResult
    private static func drawEyes(in context: CGContext, frame: CompanionFace.Frame, body: CGPath,
                                 bodyCentre: CGPoint, ink: NSColor, bodyInk: NSColor, allowsBlink: Bool,
                                 time: Double, activity: Double, shinchan: Bool, tiga: Bool, heroSkin: HeroSkin?,
                                 bodyRadius: (Double, Double) -> Double) -> FaceAccessoryAnchor? {
        let lid = allowsBlink ? 0.06 + 0.94 * frame.lid : 1
        let visible = frame.eyes.filter { $0.depth > 0.02 }
        guard !visible.isEmpty else { return nil }
        // Use one radial fit and one correction for the whole pair. Fitting
        // individual centres can push two eyes together on a turning triangle.
        let radialFit = visible.map { bodyRadius($0.x, $0.y) }.min()!
        let centreX = visible.map(\.x).reduce(0, +) / Double(visible.count)
        let centreY = visible.map(\.y).reduce(0, +) / Double(visible.count)
        func eyeTransform(_ eye: CompanionFace.Eye, _ inset: Double, _ openness: Double) -> CGAffineTransform {
            CGAffineTransform(a: eye.a, b: eye.b * openness, c: eye.c, d: eye.d * openness,
                tx: bodyCentre.x + (eye.x - centreX * (1 - inset)) * radialFit,
                ty: bodyCentre.y + (eye.y - centreY * (1 - inset)) * radialFit)
        }
        func path(_ eye: CompanionFace.Eye, _ inset: Double, _ openness: Double) -> CGPath {
            var transform = eyeTransform(eye, inset, openness)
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
        let comicInk = ThemePalette.rgb(0x231513)
        let browColor = ThemePalette.contrast(comicInk, bodyInk) >= 2.6 ? comicInk : ink
        let browLift = (1 - lid) * 0.08 + sin(time * 9.5) * 0.055 * activity

        // Iron Man: Full golden armored faceplate mask fitted onto the 3D-tracked face!
        if heroSkin == .ironMan, visible.count == 2, let first = visible.first, let second = visible.last {
            let minDepth = min(first.depth, second.depth)
            if minDepth > 0.06 {
                let alpha = min(1, max(0, minDepth / 0.22))
                let t0 = eyeTransform(first, inset, 1)
                let t1 = eyeTransform(second, inset, 1)
                let midX = (t0.tx + t1.tx) / 2
                let midY = (t0.ty + t1.ty) / 2
                let rightX = (first.a + second.a) / 2
                let rightY = (first.b + second.b) / 2
                let downX = (first.c + second.c) / 2
                let downY = (first.d + second.d) / 2
                func pt(_ rx: Double, _ dy: Double) -> CGPoint {
                    CGPoint(x: midX + rightX * rx + downX * dy, y: midY + rightY * rx + downY * dy)
                }
                let faceplate = CGMutablePath()
                faceplate.move(to: pt(-0.62, -0.58))
                faceplate.addLine(to: pt(-0.22, -0.58))
                faceplate.addLine(to: pt(-0.14, -0.34))
                faceplate.addLine(to: pt(0.14, -0.34))
                faceplate.addLine(to: pt(0.22, -0.58))
                faceplate.addLine(to: pt(0.62, -0.58))
                faceplate.addLine(to: pt(0.74, -0.05))
                faceplate.addLine(to: pt(0.58, 0.56))
                faceplate.addLine(to: pt(0.28, 0.72))
                faceplate.addLine(to: pt(-0.28, 0.72))
                faceplate.addLine(to: pt(-0.58, 0.56))
                faceplate.addLine(to: pt(-0.74, -0.05))
                faceplate.closeSubpath()
                context.setFillColor(ThemePalette.rgb(0xF0C04A).withAlphaComponent(alpha * 0.96).cgColor)
                context.addPath(faceplate)
                context.fillPath()
                context.setStrokeColor(ThemePalette.rgb(0x4D2414).withAlphaComponent(alpha * 0.82).cgColor)
                context.setLineWidth(0.09)
                context.addPath(faceplate)
                context.strokePath()

                // Iconic Iron Man mouth slit on the golden faceplate
                let slit = CGMutablePath()
                slit.move(to: pt(-0.26, 0.44))
                slit.addLine(to: pt(0.26, 0.44))
                context.setStrokeColor(ThemePalette.rgb(0x3B1D14).withAlphaComponent(alpha * 0.85).cgColor)
                context.setLineWidth(0.10)
                context.setLineCap(.round)
                context.addPath(slit)
                context.strokePath()
            }
        }

        // Sun Wukong / Batman: shared 3D face-plane accessory anchor
        var accessoryAnchor: FaceAccessoryAnchor? = nil
        if (heroSkin == .wukong || heroSkin == .batman), visible.count == 2, let first = visible.first, let second = visible.last {
            let minDepth = min(first.depth, second.depth)
            if minDepth > 0.08 {
                let alpha = min(1, max(0, minDepth / 0.24))
                let t0 = eyeTransform(first, inset, 1)
                let t1 = eyeTransform(second, inset, 1)
                let anchor = FaceAccessoryAnchor(
                    midX: (t0.tx + t1.tx) / 2,
                    midY: (t0.ty + t1.ty) / 2,
                    rightX: (first.a + second.a) / 2,
                    rightY: (first.b + second.b) / 2,
                    downX: (first.c + second.c) / 2,
                    downY: (first.d + second.d) / 2,
                    alpha: alpha
                )
                accessoryAnchor = anchor

                if heroSkin == .wukong {
                    // Golden Tightening Headband (紧箍儿) hugging the 3D forehead with classic twin center curls
                    let band = CGMutablePath()
                    band.move(to: anchor.pt(-0.72, -0.34))
                    band.addQuadCurve(to: anchor.pt(-0.10, -0.46), control: anchor.pt(-0.40, -0.48))
                    band.addQuadCurve(to: anchor.pt(-0.18, -0.60), control: anchor.pt(-0.02, -0.56))
                    band.move(to: anchor.pt(0.72, -0.34))
                    band.addQuadCurve(to: anchor.pt(0.10, -0.46), control: anchor.pt(0.40, -0.48))
                    band.addQuadCurve(to: anchor.pt(0.18, -0.60), control: anchor.pt(0.02, -0.56))
                    context.setStrokeColor(ThemePalette.rgb(0x4D2A10).withAlphaComponent(alpha * 0.85).cgColor)
                    context.setLineWidth(0.22)
                    context.setLineCap(.round)
                    context.addPath(band)
                    context.strokePath()

                    context.setStrokeColor(ThemePalette.rgb(0xFFE680).withAlphaComponent(alpha).cgColor)
                    context.setLineWidth(0.12)
                    context.addPath(band)
                    context.strokePath()
                } else if heroSkin == .batman {
                    // Subtle cold-steel brooding brow ridge above the slanted Detective-Mode eyes (no mouth/jaw!)
                    let brow = CGMutablePath()
                    brow.move(to: anchor.pt(-0.56, -0.26))
                    brow.addLine(to: anchor.pt(0.0, -0.10))
                    brow.addLine(to: anchor.pt(0.56, -0.26))
                    context.setStrokeColor(ThemePalette.rgb(0x8899B4).withAlphaComponent(alpha * 0.55).cgColor)
                    context.setLineWidth(0.08)
                    context.setLineCap(.round)
                    context.addPath(brow)
                    context.strokePath()
                }
            }
        }

        for (idx, eye) in visible.enumerated() {
            let depthAlpha = min(1, max(0, eye.depth / 0.12))
            if heroSkin == .ironMan {
                // Dark visor socket + glowing horizontal Arc-cyan slit eye on the golden mask!
                var slitT = eyeTransform(eye, inset, lid)
                let w = max(0.32, eye.width * 1.45)
                let h = max(0.18, eye.height * 0.48)
                let socket = CGPath(roundedRect: CGRect(x: -w * 0.58, y: -h * 0.65, width: w * 1.16, height: h * 1.3),
                                    cornerWidth: h * 0.35, cornerHeight: h * 0.35, transform: &slitT)
                context.setFillColor(ThemePalette.rgb(0x18222E).withAlphaComponent(depthAlpha * 0.9).cgColor)
                context.addPath(socket)
                context.fillPath()
                let glowEye = CGPath(roundedRect: CGRect(x: -w * 0.48, y: -h * 0.42, width: w * 0.96, height: h * 0.84),
                                     cornerWidth: h * 0.3, cornerHeight: h * 0.3, transform: &slitT)
                context.setFillColor(ThemePalette.rgb(0x9CF7FF).withAlphaComponent(depthAlpha).cgColor)
                context.addPath(glowEye)
                context.fillPath()
                continue
            }
            if heroSkin == .batman {
                // Piercing glowing white Detective-Mode triangular slanted Batman lens eyes!
                let lensT = eyeTransform(eye, inset, lid)
                let w = max(0.34, eye.width * 1.56)
                let h = max(0.20, eye.height * 0.52)
                let outerSide: CGFloat = idx == 0 ? -1 : 1
                let lens = CGMutablePath()
                lens.move(to: CGPoint(x: -outerSide * w * 0.48, y: h * 0.36), transform: lensT)
                lens.addLine(to: CGPoint(x: outerSide * w * 0.58, y: -h * 0.48), transform: lensT)
                lens.addLine(to: CGPoint(x: outerSide * w * 0.40, y: h * 0.44), transform: lensT)
                lens.closeSubpath()
                context.setFillColor(ThemePalette.rgb(0xFFFFFF).withAlphaComponent(depthAlpha).cgColor)
                context.addPath(lens)
                context.fillPath()
                continue
            }
            if tiga || heroSkin == .wukong {
                var glowT = eyeTransform(eye, inset, lid)
                let w = max(0.24, eye.width) * 1.42
                let h = max(0.42, eye.height) * 1.24
                let glow = CGPath(ellipseIn: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), transform: &glowT)
                let glowRGB: UInt = heroSkin == .wukong ? 0xFFB830 : 0xFFF099
                context.setFillColor(ThemePalette.rgb(glowRGB).withAlphaComponent(depthAlpha * (0.42 + 0.22 * activity)).cgColor)
                context.addPath(glow)
                context.fillPath()
            }
            let eyeFill: NSColor
            if tiga { eyeFill = ThemePalette.rgb(0xFFFBE6) }
            else if heroSkin == .wukong { eyeFill = ThemePalette.rgb(0xFFF099) }
            else { eyeFill = ink }
            context.setFillColor(eyeFill.withAlphaComponent(depthAlpha).cgColor)
            context.addPath(path(eye, inset, lid))
            context.fillPath()

            if shinchan && eye.depth > 0.08 {
                var full = eyeTransform(eye, inset, 1)
                let w = max(0.24, eye.width)
                let h = max(0.42, eye.height)
                // Thick iconic caterpillar eyebrow tracking the 3D eye tangent frame
                let browW = w * 1.48
                let browH = max(0.16, w * 0.56)
                let browY = -(h * 0.5 + browH * 0.55 + 0.08 + browLift)
                let brow = CGPath(roundedRect: CGRect(x: -browW / 2, y: browY - browH / 2, width: browW, height: browH),
                                  cornerWidth: browH / 2, cornerHeight: browH / 2, transform: &full)
                context.setFillColor(browColor.withAlphaComponent(depthAlpha * 0.96).cgColor)
                context.addPath(brow)
                context.fillPath()

                // Soft rosy cheek tucked slightly below and outward from each eye
                let side: Double = visible.count == 2 ? (idx == 0 ? -0.14 : 0.14) : 0
                let cheekW = w * 1.15
                let cheekH = w * 0.62
                let cheekY = h * 0.5 + 0.14
                let cheek = CGPath(ellipseIn: CGRect(x: side - cheekW / 2, y: cheekY - cheekH / 2, width: cheekW, height: cheekH),
                                   transform: &full)
                context.setFillColor(ThemePalette.rgb(0xFF7B72).withAlphaComponent(depthAlpha * (0.42 + 0.22 * activity)).cgColor)
                context.addPath(cheek)
                context.fillPath()
            }
        }
        // 3D-tracked forehead crystal for Tiga
        if tiga, visible.count == 2, let first = visible.first, let second = visible.last {
            let minDepth = min(first.depth, second.depth)
            if minDepth > 0.12 {
                let alpha = min(1, max(0, minDepth / 0.25))
                let t0 = eyeTransform(first, inset, 1)
                let t1 = eyeTransform(second, inset, 1)
                let midX = (t0.tx + t1.tx) / 2
                let midY = (t0.ty + t1.ty) / 2
                let upX = -((first.c + second.c) / 2)
                let upY = -((first.d + second.d) / 2)
                let gemX = midX + upX * 0.42
                let gemY = midY + upY * 0.42
                let r = 0.17 + 0.03 * sin(time * 6) * activity
                let diamond = CGMutablePath()
                diamond.move(to: CGPoint(x: gemX, y: gemY + r * 1.35))
                diamond.addLine(to: CGPoint(x: gemX + r * 0.90, y: gemY))
                diamond.addLine(to: CGPoint(x: gemX, y: gemY - r * 1.35))
                diamond.addLine(to: CGPoint(x: gemX - r * 0.90, y: gemY))
                diamond.closeSubpath()
                // Deep sapphire-indigo bezel so the crystal stays unmistakable on bright silver dark-mode bodies too
                context.setStrokeColor(ThemePalette.rgb(0x1E2656).withAlphaComponent(alpha * 0.92).cgColor)
                context.setLineWidth(0.11)
                context.setLineJoin(.round)
                context.addPath(diamond)
                context.strokePath()
                context.setFillColor(ThemePalette.rgb(0x1EC8FF).withAlphaComponent(alpha).cgColor)
                context.addPath(diamond)
                context.fillPath()
                // Crisp specular core glint
                let coreR = r * 0.48
                let coreDiamond = CGMutablePath()
                coreDiamond.move(to: CGPoint(x: gemX, y: gemY + coreR * 1.3))
                coreDiamond.addLine(to: CGPoint(x: gemX + coreR * 0.85, y: gemY))
                coreDiamond.addLine(to: CGPoint(x: gemX, y: gemY - coreR * 1.3))
                coreDiamond.addLine(to: CGPoint(x: gemX - coreR * 0.85, y: gemY))
                coreDiamond.closeSubpath()
                context.setFillColor(ThemePalette.rgb(0xE8FDFF).withAlphaComponent(alpha * 0.95).cgColor)
                context.addPath(coreDiamond)
                context.fillPath()
            }
        }
        return accessoryAnchor
    }
}
