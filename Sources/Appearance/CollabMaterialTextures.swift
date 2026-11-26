import AppKit
import SwiftUI

/// Seamless cached procedural surface textures for Creation Mode collaboration themes,
/// modeled on `ClockMetalGrain` and `PaperGrain`: zero idle animation, bounded memory cache.
enum CollabSurfaceTexture {
    enum Kind: Hashable {
        case neoprene(dark: Bool)
        case brushedTitanium(dark: Bool)
        case gildedSilk(dark: Bool)
        case carbonKevlar(dark: Bool)

        var tileSize: CGFloat {
            switch self {
            case .brushedTitanium: return 256
            case .neoprene, .gildedSilk, .carbonKevlar: return 192
            }
        }

        var cacheKey: NSString {
            switch self {
            case let .neoprene(dark): return "neoprene-\(dark)" as NSString
            case let .brushedTitanium(dark): return "titanium-\(dark)" as NSString
            case let .gildedSilk(dark): return "gildedSilk-\(dark)" as NSString
            case let .carbonKevlar(dark): return "carbonKevlar-\(dark)" as NSString
            }
        }
    }

    private static let scale: CGFloat = 2
    private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 4 * 1024 * 1024
        cache.countLimit = 12
        return cache
    }()

    static func image(_ kind: Kind) -> CGImage? {
        let key = kind.cacheKey
        if let hit = cache.object(forKey: key) { return hit }
        let tile = kind.tileSize
        let pixels = Int(tile * scale)
        guard let ctx = CGContext(
            data: nil,
            width: pixels,
            height: pixels,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        var painter = Painter(ctx: ctx, tile: tile, kind: kind)
        painter.draw()

        guard let image = ctx.makeImage() else { return nil }
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    private struct Painter {
        let ctx: CGContext
        let tile: CGFloat
        let kind: Kind
        var seed: UInt64 = 0x4D4B_3835_5449_4741

        mutating func nextUnit() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) & 0xFFFF) / CGFloat(0xFFFF)
        }

        mutating func draw() {
            switch kind {
            case let .neoprene(dark):
                drawNeoprene(dark: dark)
            case let .brushedTitanium(dark):
                drawBrushedTitanium(dark: dark)
            case let .gildedSilk(dark):
                drawGildedSilk(dark: dark)
            case let .carbonKevlar(dark):
                drawCarbonKevlar(dark: dark)
            }
        }

        /// Tactical 2x2 diagonal twill woven carbon-fiber / ballistic Kevlar armor texture.
        /// Drawn with direct alpha on a transparent tile (no `.blendMode`, safe on borderless panels).
        private mutating func drawCarbonKevlar(dark: Bool) {
            let cell: CGFloat = 4.0
            let count = Int(tile / cell) // 48
            for row in 0..<count {
                for col in 0..<count {
                    let phase = (row + col) % 4
                    let isHorizontalTow = phase < 2
                    let x = CGFloat(col) * cell
                    let y = CGFloat(row) * cell
                    let jitter = nextUnit() * 0.02

                    if isHorizontalTow {
                        ctx.setFillColor(CGColor(gray: 1.0, alpha: (dark ? 0.055 : 0.14) + jitter))
                        ctx.fill(CGRect(x: x + 0.35, y: y + 0.35, width: cell - 0.7, height: cell - 0.7))
                        ctx.setFillColor(CGColor(gray: 1.0, alpha: dark ? 0.045 : 0.12))
                        ctx.fill(CGRect(x: x + 0.4, y: y + cell * 0.34, width: cell - 0.8, height: cell * 0.28))
                    } else {
                        ctx.setFillColor(CGColor(gray: 0.0, alpha: (dark ? 0.22 : 0.065) + jitter))
                        ctx.fill(CGRect(x: x + 0.35, y: y + 0.35, width: cell - 0.7, height: cell - 0.7))
                    }

                    ctx.setStrokeColor(CGColor(gray: 0.0, alpha: dark ? 0.20 : 0.05))
                    ctx.setLineWidth(0.45)
                    ctx.stroke(CGRect(x: x + 0.22, y: y + 0.22, width: cell - 0.44, height: cell - 0.44))
                }
            }
        }

        /// Molded tokusatsu suit neoprene: dense fine micro-pebble grain with soft satin top-left catchlights
        /// and micro bottom-right dimple shadows, wrapped seamlessly across the 192pt tile.
        private mutating func drawNeoprene(dark: Bool) {
            let cols = 48 // 192 / 48 = 4.0pt
            let rows = 60 // 192 / 60 = 3.2pt (even count so staggered odd rows wrap cleanly)
            let dx = tile / CGFloat(cols)
            let dy = tile / CGFloat(rows)

            let highlightColor: CGColor = NSColor(
                srgbRed: dark ? 0.62 : 1.0,
                green: dark ? 0.72 : 1.0,
                blue: dark ? 0.92 : 1.0,
                alpha: dark ? 0.08 : 0.16
            ).cgColor
            let shadowColor: CGColor = NSColor(
                srgbRed: dark ? 0.01 : 0.16,
                green: dark ? 0.02 : 0.20,
                blue: dark ? 0.06 : 0.34,
                alpha: dark ? 0.25 : 0.065
            ).cgColor

            for row in 0..<rows {
                let rowShift = row.isMultiple(of: 2) ? 0 : dx * 0.5
                for col in 0..<cols {
                    let jitterX = (nextUnit() - 0.5) * 1.15
                    let jitterY = (nextUnit() - 0.5) * 0.95
                    let px = (CGFloat(col) * dx + rowShift + jitterX).truncatingRemainder(dividingBy: tile)
                    let py = (CGFloat(row) * dy + jitterY).truncatingRemainder(dividingBy: tile)
                    let baseX = px < 0 ? px + tile : px
                    let baseY = py < 0 ? py + tile : py
                    let bumpR = 0.72 + nextUnit() * 0.38

                    wrappedEllipse(
                        CGRect(x: baseX + 0.45, y: baseY + 0.45, width: bumpR * 1.85, height: bumpR * 1.65),
                        fill: shadowColor
                    )
                    wrappedEllipse(
                        CGRect(x: baseX - 0.30, y: baseY - 0.30, width: bumpR * 1.65, height: bumpR * 1.45),
                        fill: highlightColor
                    )
                }
            }
        }

        /// Milled brushed titanium drawn with direct alpha on a transparent tile (safe on non-opaque windows).
        private mutating func drawBrushedTitanium(dark: Bool) {
            var y: CGFloat = 0
            while y < tile {
                let wave = sin(y * (.pi * 2 / tile) * 3) * 0.5 + sin(y * (.pi * 2 / tile) * 11) * 0.5
                let isLight = wave + (nextUnit() - 0.5) * 0.8 > 0
                let alpha = (dark ? 0.032 : 0.042) * (0.4 + nextUnit() * 0.6)
                ctx.setFillColor(CGColor(gray: isLight ? 1.0 : 0.0, alpha: alpha))
                ctx.fill(CGRect(x: 0, y: y, width: tile, height: 0.5))
                y += 0.5
            }

            ctx.setLineCap(.butt)
            for _ in 0..<760 {
                let sy = (nextUnit() * tile * 2).rounded() / 2
                let sx = nextUnit() * tile
                let len = 18 + nextUnit() * 88
                let bright = nextUnit() > 0.48
                let alpha = bright
                    ? (dark ? 0.065 : 0.14) * (0.45 + nextUnit() * 0.55)
                    : (dark ? 0.16 : 0.055) * (0.45 + nextUnit() * 0.55)
                let color = CGColor(gray: bright ? 1.0 : 0.0, alpha: alpha)
                let lw: CGFloat = nextUnit() > 0.75 ? 0.75 : 0.5

                for offsetX in sx + len > tile ? [CGFloat(0), -tile] : [CGFloat(0)] {
                    ctx.setStrokeColor(color)
                    ctx.setLineWidth(lw)
                    ctx.move(to: CGPoint(x: sx + offsetX, y: sy))
                    ctx.addLine(to: CGPoint(x: sx + offsetX + len, y: sy))
                    ctx.strokePath()
                }
            }
        }

        /// Delicate imperial Xuan-silk weave paired with tasteful scattered 24K gold-leaf flecks (洒金).
        private mutating func drawGildedSilk(dark: Bool) {
            let threadStep: CGFloat = 3 // 192 / 3 = 64 threads
            let hThread = NSColor(srgbRed: 0.96, green: 0.80, blue: 0.40, alpha: dark ? 0.032 : 0.045).cgColor
            let vThread = NSColor(srgbRed: 0.78, green: 0.54, blue: 0.20, alpha: dark ? 0.022 : 0.028).cgColor

            var pos: CGFloat = 0
            while pos < tile {
                ctx.setStrokeColor(hThread)
                ctx.setLineWidth(0.45)
                ctx.move(to: CGPoint(x: 0, y: pos))
                ctx.addLine(to: CGPoint(x: tile, y: pos))
                ctx.strokePath()

                ctx.setStrokeColor(vThread)
                ctx.setLineWidth(0.4)
                ctx.move(to: CGPoint(x: pos, y: 0))
                ctx.addLine(to: CGPoint(x: pos, y: tile))
                ctx.strokePath()
                pos += threadStep
            }

            // Tasteful irregular 24K gold-leaf flecks (洒金) — warm antique gold & luminous specular flakes
            for index in 0..<68 {
                let cx = nextUnit() * tile
                let cy = nextUnit() * tile
                let w = 0.9 + nextUnit() * 1.9
                let h = 0.6 + nextUnit() * 1.4
                let angle = nextUnit() * .pi
                let specular = index.isMultiple(of: 7)
                let alpha = specular
                    ? (dark ? 0.34 : 0.42)
                    : (dark ? (0.10 + nextUnit() * 0.16) : (0.14 + nextUnit() * 0.22))
                let goldColor = NSColor(
                    srgbRed: specular ? 1.00 : 0.92,
                    green: specular ? 0.90 : 0.70,
                    blue: specular ? 0.52 : 0.24,
                    alpha: alpha
                ).cgColor

                for dx in (cx + w + 2 > tile ? [CGFloat(0), -tile] : [CGFloat(0)]) {
                    for dy in (cy + h + 2 > tile ? [CGFloat(0), -tile] : [CGFloat(0)]) {
                        ctx.saveGState()
                        ctx.translateBy(x: cx + dx, y: cy + dy)
                        ctx.rotate(by: angle)
                        ctx.setFillColor(goldColor)
                        let p = CGMutablePath()
                        p.move(to: CGPoint(x: -w * 0.5, y: -h * 0.35))
                        p.addLine(to: CGPoint(x: w * 0.45, y: -h * 0.5))
                        p.addLine(to: CGPoint(x: w * 0.55, y: h * 0.38))
                        p.addLine(to: CGPoint(x: -w * 0.35, y: h * 0.48))
                        p.closeSubpath()
                        ctx.addPath(p)
                        ctx.fillPath()
                        ctx.restoreGState()
                    }
                }
            }
        }

        private func wrappedEllipse(_ rect: CGRect, fill: CGColor) {
            ctx.setFillColor(fill)
            for dx in rect.maxX > tile ? [CGFloat(0), -tile] : [CGFloat(0)] {
                for dy in rect.maxY > tile ? [CGFloat(0), -tile] : [CGFloat(0)] {
                    ctx.fillEllipse(in: rect.offsetBy(dx: dx, dy: dy))
                }
            }
        }
    }
}

/// Equatable tiled raster texture overlay; zero SwiftUI redraws while typing.
struct CollabTextureView: View, Equatable {
    let kind: CollabSurfaceTexture.Kind

    var body: some View {
        if let image = CollabSurfaceTexture.image(kind) {
            Rectangle()
                .fill(ImagePaint(image: Image(decorative: image, scale: 2), scale: 1))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Ultraman Tiga sculpted anatomical armor-pod silhouette: smooth horizontal deck with tapered curved
/// Ultra-chest shoulder ends, noticeably softer and more organic than Iron Man's sharp octagons.
struct TigaPodShape: InsettableShape {
    var corner: CGFloat = 9
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > 0, r.height > 0 else { return Path() }
        let s = min(corner, r.width * 0.28, r.height * 0.48)
        let shoulderY = r.height * 0.14
        let shoulderX = s * 0.20

        var p = Path()
        p.move(to: CGPoint(x: r.minX + s, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.minY))
        p.addQuadCurve(
            to: CGPoint(x: r.maxX, y: r.midY),
            control: CGPoint(x: r.maxX - shoulderX, y: r.minY + shoulderY)
        )
        p.addQuadCurve(
            to: CGPoint(x: r.maxX - s, y: r.maxY),
            control: CGPoint(x: r.maxX - shoulderX, y: r.maxY - shoulderY)
        )
        p.addLine(to: CGPoint(x: r.minX + s, y: r.maxY))
        p.addQuadCurve(
            to: CGPoint(x: r.minX, y: r.midY),
            control: CGPoint(x: r.minX + shoulderX, y: r.maxY - shoulderY)
        )
        p.addQuadCurve(
            to: CGPoint(x: r.minX + s, y: r.minY),
            control: CGPoint(x: r.minX + shoulderX, y: r.minY + shoulderY)
        )
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> TigaPodShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// Precision CNC-machined 45-degree chamfered titanium plate exclusive to Iron Man.
struct StarkArmorShape: InsettableShape {
    var chamfer: CGFloat = 6
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > 0, r.height > 0 else { return Path() }
        let c = min(chamfer, r.width * 0.35, r.height * 0.45)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + c))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + c))
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> StarkArmorShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// Classical Chinese concave-notched imperial plaque/jade tablet (`内弧委角`) exclusive to Sun Wukong.
struct WukongPlaqueShape: InsettableShape {
    var notch: CGFloat = 4
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > 0, r.height > 0 else { return Path() }
        let n = min(notch, r.width * 0.22, r.height * 0.30)
        let pull = n * 0.82

        var p = Path()
        p.move(to: CGPoint(x: r.minX + n, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - n, y: r.minY))
        p.addQuadCurve(
            to: CGPoint(x: r.maxX, y: r.minY + n),
            control: CGPoint(x: r.maxX - pull, y: r.minY + pull)
        )
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - n))
        p.addQuadCurve(
            to: CGPoint(x: r.maxX - n, y: r.maxY),
            control: CGPoint(x: r.maxX - pull, y: r.maxY - pull)
        )
        p.addLine(to: CGPoint(x: r.minX + n, y: r.maxY))
        p.addQuadCurve(
            to: CGPoint(x: r.minX, y: r.maxY - n),
            control: CGPoint(x: r.minX + pull, y: r.maxY - pull)
        )
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + n))
        p.addQuadCurve(
            to: CGPoint(x: r.minX + n, y: r.minY),
            control: CGPoint(x: r.minX + pull, y: r.minY + pull)
        )
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> WukongPlaqueShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// Faceted Color-Timer diamond crystal micro-glyph for Ultraman Tiga buttons and capsules.
struct TigaDiamondGlyph: View {
    var size: CGFloat = 10
    var color: Color
    var glow: Color

    var body: some View {
        Canvas { context, sz in
            let cx = sz.width * 0.5
            let cy = sz.height * 0.5
            let rx = sz.width * 0.40
            let ry = sz.height * 0.48

            var outer = Path()
            outer.move(to: CGPoint(x: cx, y: cy - ry))
            outer.addLine(to: CGPoint(x: cx + rx, y: cy))
            outer.addLine(to: CGPoint(x: cx, y: cy + ry))
            outer.addLine(to: CGPoint(x: cx - rx, y: cy))
            outer.closeSubpath()

            context.stroke(outer, with: .color(color.opacity(0.92)), lineWidth: max(0.9, size * 0.12))

            var inner = Path()
            inner.move(to: CGPoint(x: cx, y: cy - ry * 0.56))
            inner.addLine(to: CGPoint(x: cx + rx * 0.56, y: cy))
            inner.addLine(to: CGPoint(x: cx, y: cy + ry * 0.56))
            inner.addLine(to: CGPoint(x: cx - rx * 0.56, y: cy))
            inner.closeSubpath()
            context.fill(inner, with: .color(glow.opacity(0.92)))
        }
        .frame(width: size, height: size * 1.15)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Miniature Mark 85 inverted Arc-Reactor core micro-glyph for Iron Man buttons.
struct StarkArcGlyph: View {
    var size: CGFloat = 12
    var color: Color

    var body: some View {
        Canvas { context, sz in
            let cx = sz.width * 0.5
            let cy = sz.height * 0.5
            let r = min(sz.width, sz.height) * 0.44

            var ring = Path()
            ring.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: .degrees(-65), endAngle: .degrees(35), clockwise: false)
            ring.move(to: CGPoint(x: cx + cos(55 * .pi / 180) * r, y: cy + sin(55 * .pi / 180) * r))
            ring.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: .degrees(55), endAngle: .degrees(145), clockwise: false)
            ring.move(to: CGPoint(x: cx + cos(165 * .pi / 180) * r, y: cy + sin(165 * .pi / 180) * r))
            ring.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: .degrees(165), endAngle: .degrees(275), clockwise: false)
            context.stroke(ring, with: .color(color.opacity(0.62)), style: StrokeStyle(lineWidth: max(0.8, size * 0.09), lineCap: .round))

            var core = Path()
            core.move(to: CGPoint(x: cx - r * 0.58, y: cy - r * 0.34))
            core.addLine(to: CGPoint(x: cx + r * 0.58, y: cy - r * 0.34))
            core.addLine(to: CGPoint(x: cx, y: cy + r * 0.62))
            core.closeSubpath()
            context.fill(core, with: .color(color.opacity(0.25)))
            context.stroke(core, with: .color(color.opacity(0.95)), style: StrokeStyle(lineWidth: max(1.0, size * 0.11), lineJoin: .round))
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Miniature stylized Tightening Headband (紧箍双卷印) crest micro-glyph for Sun Wukong buttons.
struct WukongCrestGlyph: View {
    var size: CGFloat = 11
    var color: Color

    var body: some View {
        Canvas { context, sz in
            let w = sz.width
            let h = sz.height
            let strokeW = max(1.0, size * 0.12)

            var crest = Path()
            // Gentle curved headband base
            crest.move(to: CGPoint(x: w * 0.10, y: h * 0.78))
            crest.addQuadCurve(
                to: CGPoint(x: w * 0.90, y: h * 0.78),
                control: CGPoint(x: w * 0.50, y: h * 0.54)
            )
            // Left golden curl
            crest.move(to: CGPoint(x: w * 0.44, y: h * 0.66))
            crest.addCurve(
                to: CGPoint(x: w * 0.22, y: h * 0.30),
                control1: CGPoint(x: w * 0.44, y: h * 0.22),
                control2: CGPoint(x: w * 0.22, y: h * 0.14)
            )
            // Right golden curl
            crest.move(to: CGPoint(x: w * 0.56, y: h * 0.66))
            crest.addCurve(
                to: CGPoint(x: w * 0.78, y: h * 0.30),
                control1: CGPoint(x: w * 0.56, y: h * 0.22),
                control2: CGPoint(x: w * 0.78, y: h * 0.14)
            )

            context.stroke(crest, with: .color(color.opacity(0.95)), style: StrokeStyle(lineWidth: strokeW, lineCap: .round))
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Angular Wayne-Tech stealth-wing tactical enclosure exclusive to Batman.
struct BatmanWingShape: InsettableShape {
    var bevel: CGFloat = 7
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > 0, r.height > 0 else { return Path() }
        let b = min(bevel, r.width * 0.26, r.height * 0.42)
        let wing = b * 0.58

        var p = Path()
        p.move(to: CGPoint(x: r.minX + b, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - b, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + wing))
        p.addLine(to: CGPoint(x: r.maxX - wing * 0.35, y: r.maxY - wing))
        p.addLine(to: CGPoint(x: r.maxX - b, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + b, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + wing * 0.35, y: r.maxY - wing))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + wing))
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> BatmanWingShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// Razor-sharp miniature Bat-Emblem silhouette for Batman save button, header emblem, and spotlight.
struct BatmanGlyph: View {
    var width: CGFloat = 15
    var color: Color

    var body: some View {
        Canvas { context, sz in
            let w = sz.width
            let h = sz.height
            let path = Self.batPath(in: CGRect(x: 0, y: 0, width: w, height: h))
            context.fill(path, with: .color(color))
        }
        .frame(width: width, height: width * 0.56)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func batPath(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let ox = rect.minX, oy = rect.minY
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: ox + x * w, y: oy + y * h)
        }
        var path = Path()
        // Classic 1989 Batman emblem silhouette: compact head with crisp twin ears,
        // deep rounded upper shoulder cutouts, broad oval-sweeping wings, two bold
        // semicircular lower wing scallops per side, and sharp central tail point.
        path.move(to: p(0.50, 0.25))
        path.addLine(to: p(0.535, 0.24))
        path.addLine(to: p(0.562, 0.10))
        path.addLine(to: p(0.578, 0.28))
        // Right deep rounded shoulder cutout up to upper wingtip
        path.addCurve(to: p(0.745, 0.14), control1: p(0.59, 0.46), control2: p(0.72, 0.44))
        // Right broad oval-hugging outer wing sweep
        path.addCurve(to: p(0.99, 0.44), control1: p(0.89, 0.18), control2: p(0.99, 0.28))
        path.addCurve(to: p(0.84, 0.78), control1: p(0.99, 0.60), control2: p(0.93, 0.72))
        // Right two bold rounded lower wing scallops down to central tail spike
        path.addCurve(to: p(0.665, 0.79), control1: p(0.83, 0.60), control2: p(0.69, 0.60))
        path.addCurve(to: p(0.50, 0.94), control1: p(0.64, 0.63), control2: p(0.54, 0.66))
        // Left mirrored lower wing scallops
        path.addCurve(to: p(0.335, 0.79), control1: p(0.46, 0.66), control2: p(0.36, 0.63))
        path.addCurve(to: p(0.16, 0.78), control1: p(0.31, 0.60), control2: p(0.17, 0.60))
        // Left broad oval-hugging outer wing sweep
        path.addCurve(to: p(0.01, 0.44), control1: p(0.07, 0.72), control2: p(0.01, 0.60))
        path.addCurve(to: p(0.255, 0.14), control1: p(0.01, 0.28), control2: p(0.11, 0.18))
        // Left deep rounded shoulder cutout back to head & left ear
        path.addCurve(to: p(0.422, 0.28), control1: p(0.28, 0.44), control2: p(0.41, 0.46))
        path.addLine(to: p(0.438, 0.10))
        path.addLine(to: p(0.465, 0.24))
        path.closeSubpath()
        return path
    }
}

/// Miniature IP-matched capacity progress filament beneath the word counter (zero layout expansion).
struct CollabCapacityBar: View {
    let palette: ThemePalette
    let count: Int
    let limit: Int

    private var ratio: CGFloat {
        CGFloat(min(1.0, max(0.08, Double(count) / Double(max(1, limit)))))
    }

    var body: some View {
        Group {
            if palette.isTiga {
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.ink.opacity(palette.isDark ? 0.16 : 0.13))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: palette.isDark
                                    ? [TigaColors.cyan, TigaColors.gold]
                                    : [TigaColors.violet, Color(hex: 0x1A9AD6)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(6, 46 * ratio))
                }
                .frame(width: 46, height: 2.5)
            } else if palette.heroSkin == .ironMan {
                let litSegments = max(1, Int((ratio * 10).rounded()))
                let barColor = palette.isDark ? HeroSkin.ironMan.display : Color(hex: 0x1688AB)
                HStack(spacing: 1.5) {
                    ForEach(0..<10, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 0.6)
                            .fill(index < litSegments ? barColor.opacity(0.88) : palette.ink.opacity(0.14))
                            .frame(width: 3.3, height: 2.5)
                    }
                }
            } else if palette.heroSkin == .wukong {
                HStack(spacing: 1.5) {
                    Circle().fill(HeroSkin.wukong.foil).frame(width: 2.5, height: 2.5)
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.ink.opacity(palette.isDark ? 0.18 : 0.12))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [HeroSkin.wukong.foil, Color(hex: 0xB8251C)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(4, 40 * ratio))
                    }
                    .frame(width: 40, height: 2.2)
                    Circle().fill(HeroSkin.wukong.foil).frame(width: 2.5, height: 2.5)
                }
            } else if palette.heroSkin == .batman {
                let litSegments = max(1, Int((ratio * 6).rounded()))
                let gold = HeroSkin.batman.foil
                HStack(spacing: 2) {
                    ForEach(0..<6, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 0.7)
                            .fill(index < litSegments ? gold.opacity(palette.isDark ? 0.95 : 0.92) : palette.ink.opacity(palette.isDark ? 0.18 : 0.15))
                            .overlay(
                                RoundedRectangle(cornerRadius: 0.7)
                                    .stroke(Color.black.opacity(palette.isDark ? 0.25 : 0.20), lineWidth: 0.35)
                            )
                            .frame(width: 6, height: 2.8)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
