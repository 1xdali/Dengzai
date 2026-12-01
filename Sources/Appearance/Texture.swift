import AppKit
import SwiftUI
enum PaperGrain { static let tile: CGFloat = 192
    private static let scale: CGFloat = 2
    private static let cache: NSCache<NSString, CGImage> = { let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 8 * 1024 * 1024
        cache.countLimit = 16
        return cache
    }()
    struct Key: Hashable { var material: ThemeMaterial
        var amount: Int
        var hue: Int
        var dark: Bool
        init(material: ThemeMaterial, amount: Double, hue: Int, dark: Bool) { self.material = material
            self.amount = Int((min(1, max(0, amount)) * 20).rounded())
            self.hue = hue
            self.dark = dark } }
    static func image(_ key: Key) -> CGImage? { let id = "\(key.material.rawValue)-\(key.amount)-\(key.hue)-\(key.dark)" as NSString
        if let hit = cache.object(forKey: id) { return hit }
        let pixels = Int(tile * scale)
        guard let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        var painter = Painter(ctx: ctx, key: key)
        painter.draw()
        guard let image = ctx.makeImage() else { return nil }
        cache.setObject(image, forKey: id, cost: image.bytesPerRow * image.height)
        return image }
    private struct Painter { let ctx: CGContext
        let key: Key
        let t = PaperGrain.tile
        var seed: UInt64 = 71429
        init(ctx: CGContext, key: Key) { self.ctx = ctx
            self.key = key }
        var strength: CGFloat { let raw = CGFloat(key.amount) / 20
            return 0.36 + pow(raw, 0.72) * 0.64 }
        var overall: CGFloat { 0.55 + 0.45 * strength }
        func color(_ base: NSColor, _ alpha: CGFloat) -> CGColor { base.withAlphaComponent(min(1, base.alphaComponent * alpha * overall)).cgColor }
        var tint: NSColor { NSColor(calibratedHue: CGFloat(key.hue) / 24, saturation: 0.22, brightness: 0.48, alpha: 1) }
        var highlight: NSColor { key.dark ? NSColor(white: 1, alpha: 0.28) : .white }
        var speck: NSColor { key.dark ? .black : .brown }
        mutating func random() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1) }
        func dot(_ rect: CGRect, _ fill: CGColor) { ctx.setFillColor(fill)
            for dx in rect.maxX > t ? [0, -t] : [0] { for dy in rect.maxY > t ? [0, -t] : [0] { ctx.fillEllipse(in: rect.offsetBy(dx: dx, dy: dy)) } } }
        func line(from a: CGPoint, to b: CGPoint, _ stroke: CGColor, width: CGFloat) { ctx.setStrokeColor(stroke)
            ctx.setLineWidth(width)
            ctx.move(to: a)
            ctx.addLine(to: b)
            ctx.strokePath() }
        func step(_ options: [CGFloat]) -> CGFloat { let raw = CGFloat(key.amount) / 20
            return raw > 0.66 ? options[0] : raw > 0.33 ? options[1] : options[2] }
        mutating func draw() { let s = strength
            let area = t * t
            switch key.material {
            case .grain: for index in 0..<Int(area / (16 + (1 - s) * 12)) { let rect = CGRect(x: random() * t, y: random() * t, width: 0.35 + random() * 1.25, height: 0.35 + random() * 0.7)
                    let fill = index % 4 == 0 ? color(speck, 0.08 + 0.14 * s)
                        : index % 4 == 1 ? color(highlight, 0.22 + 0.32 * s) : color(tint, 0.06 + 0.12 * s)
                    dot(rect, fill) }
            case .sand: for index in 0..<Int(area / (20 + (1 - s) * 16)) { let r = 0.6 + random() * 1.8
                    let rect = CGRect(x: random() * t, y: random() * t, width: r, height: r * (0.55 + random() * 0.7))
                    dot(rect, index % 3 == 0 ? color(tint, 0.10 + 0.18 * s) : color(highlight, 0.16 + 0.26 * s)) }
            case .denim: let gap = step([4, 6, 8])
                var c = -t
                while c < t { line(from: CGPoint(x: 0, y: c), to: CGPoint(x: t, y: c + t), color(tint, 0.07 + 0.14 * s), width: 0.7)
                    c += gap }
                c = 0
                while c < 2 * t { line(from: CGPoint(x: 0, y: c), to: CGPoint(x: t, y: c - t), color(highlight, 0.05 + 0.10 * s), width: 0.55)
                    c += gap * 2 }
                for _ in 0..<Int(area / 420) { dot(CGRect(x: random() * t, y: random() * t, width: 0.8, height: 0.8), color(tint, 0.07 + 0.12 * s)) }
            case .tweed: let gap = step([6, 8, 12])
                var x: CGFloat = 0
                while x < t { line(from: CGPoint(x: x, y: 0), to: CGPoint(x: x, y: t), color(tint, 0.06 + 0.12 * s), width: 0.6)
                    line(from: CGPoint(x: 0, y: x), to: CGPoint(x: t, y: x), color(highlight, 0.05 + 0.10 * s), width: 0.55)
                    x += gap }
                for _ in 0..<Int(area / 300) { let px = random() * t, py = random() * t
                    let fleck = random() > 0.5 ? color(tint, 0.08 + 0.14 * s) : color(highlight, 0.08 + 0.12 * s)
                    let length = 1.5 + random() * 2, drift = random() * 1.2 - 0.4
                    for dx in px + length > t ? [0, -t] : [0] { line(from: CGPoint(x: px + dx, y: py), to: CGPoint(x: px + dx + length, y: py + drift), fleck, width: 0.7) } } } } } }
struct PaperGrainView: View, Equatable { let key: PaperGrain.Key
    var body: some View { if let image = PaperGrain.image(key) { Rectangle().fill(ImagePaint(image: Image(decorative: image, scale: 2), scale: 1)).allowsHitTesting(false).accessibilityHidden(true) } } }
