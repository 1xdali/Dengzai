import AppKit
import SwiftUI

/// 纸纹：预渲染一块可无缝平铺的小图并缓存，主界面纸面与主题面板预览共用同一张。
/// 窗口缩放只是 GPU 平铺，不再重撒成千上万个点；参数变了才重画一块 192pt 的图。
enum PaperGrain {
    /// 平铺单元（pt）。线条步长都取它的约数，左右上下接缝对得上。
    static let tile: CGFloat = 192
    private static let scale: CGFloat = 2
    private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        cache.countLimit = 40
        return cache
    }()

    struct Key: Hashable {
        var material: ThemeMaterial
        /// 纹理强度 0...20（与 ThemeStore 的 20 档量化一致）
        var amount: Int
        /// 0...23 色相桶
        var hue: Int
        var dark: Bool

        init(material: ThemeMaterial, amount: Double, hue: Int, dark: Bool) {
            self.material = material
            self.amount = Int((min(1, max(0, amount)) * 20).rounded())
            self.hue = hue
            self.dark = dark
        }
    }

    static func image(_ key: Key) -> CGImage? {
        let id = "\(key.material.rawValue)-\(key.amount)-\(key.hue)-\(key.dark)" as NSString
        if let hit = cache.object(forKey: id) { return hit }
        let pixels = Int(tile * scale)
        guard let ctx = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        var painter = Painter(ctx: ctx, key: key)
        painter.draw()
        guard let image = ctx.makeImage() else { return nil }
        cache.setObject(image, forKey: id, cost: image.bytesPerRow * image.height)
        return image
    }

    private struct Painter {
        let ctx: CGContext
        let key: Key
        let t = PaperGrain.tile
        var seed: UInt64 = 71429

        init(ctx: CGContext, key: Key) {
            self.ctx = ctx
            self.key = key
        }

        /// 拨杆 0...1 → 可见强度：0% 仍有淡纹理，100% 最重。
        var strength: CGFloat {
            let raw = CGFloat(key.amount) / 20
            return 0.36 + pow(raw, 0.72) * 0.64
        }
        var overall: CGFloat { 0.55 + 0.45 * strength }

        func color(_ base: NSColor, _ alpha: CGFloat) -> CGColor {
            base.withAlphaComponent(min(1, base.alphaComponent * alpha * overall)).cgColor
        }
        var tint: NSColor { NSColor(calibratedHue: CGFloat(key.hue) / 24, saturation: 0.22, brightness: 0.48, alpha: 1) }
        /// 夜间高光压暗、暗点换成黑：深色纸上不会像满天星
        var highlight: NSColor { key.dark ? NSColor(white: 1, alpha: 0.28) : .white }
        var speck: NSColor { key.dark ? .black : .brown }

        mutating func random() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
        }

        /// 越过右/下边缘的点在对侧补画一份，平铺无缝。
        func dot(_ rect: CGRect, _ fill: CGColor) {
            ctx.setFillColor(fill)
            for dx in rect.maxX > t ? [0, -t] : [0] {
                for dy in rect.maxY > t ? [0, -t] : [0] {
                    ctx.fillEllipse(in: rect.offsetBy(dx: dx, dy: dy))
                }
            }
        }

        func line(from a: CGPoint, to b: CGPoint, _ stroke: CGColor, width: CGFloat) {
            ctx.setStrokeColor(stroke)
            ctx.setLineWidth(width)
            ctx.move(to: a)
            ctx.addLine(to: b)
            ctx.strokePath()
        }

        /// 步长取 tile 的约数：强度高更密
        func step(_ options: [CGFloat]) -> CGFloat {
            let raw = CGFloat(key.amount) / 20
            return raw > 0.66 ? options[0] : raw > 0.33 ? options[1] : options[2]
        }

        mutating func draw() {
            let s = strength
            let area = t * t
            switch key.material {
            case .grain:
                // 密度保底，低档不靠「变稀」而是「变淡」
                for index in 0..<Int(area / (16 + (1 - s) * 12)) {
                    let rect = CGRect(x: random() * t, y: random() * t, width: 0.35 + random() * 1.25, height: 0.35 + random() * 0.7)
                    let fill = index % 4 == 0 ? color(speck, 0.08 + 0.14 * s)
                        : index % 4 == 1 ? color(highlight, 0.22 + 0.32 * s) : color(tint, 0.06 + 0.12 * s)
                    dot(rect, fill)
                }
            case .sand:
                for index in 0..<Int(area / (20 + (1 - s) * 16)) {
                    let r = 0.6 + random() * 1.8
                    let rect = CGRect(x: random() * t, y: random() * t, width: r, height: r * (0.55 + random() * 0.7))
                    dot(rect, index % 3 == 0 ? color(tint, 0.10 + 0.18 * s) : color(highlight, 0.16 + 0.26 * s))
                }
            case .denim:
                // 45° 斜纹：步长整除 tile，平移一个 tile 后线条正好接上
                let gap = step([4, 6, 8])
                var c = -t
                while c < t {
                    line(from: CGPoint(x: 0, y: c), to: CGPoint(x: t, y: c + t), color(tint, 0.07 + 0.14 * s), width: 0.7)
                    c += gap
                }
                c = 0
                while c < 2 * t {
                    line(from: CGPoint(x: 0, y: c), to: CGPoint(x: t, y: c - t), color(highlight, 0.05 + 0.10 * s), width: 0.55)
                    c += gap * 2
                }
                for _ in 0..<Int(area / 420) {
                    dot(CGRect(x: random() * t, y: random() * t, width: 0.8, height: 0.8), color(tint, 0.07 + 0.12 * s))
                }
            case .tweed:
                let gap = step([6, 8, 12])
                var x: CGFloat = 0
                while x < t {
                    line(from: CGPoint(x: x, y: 0), to: CGPoint(x: x, y: t), color(tint, 0.06 + 0.12 * s), width: 0.6)
                    line(from: CGPoint(x: 0, y: x), to: CGPoint(x: t, y: x), color(highlight, 0.05 + 0.10 * s), width: 0.55)
                    x += gap
                }
                for _ in 0..<Int(area / 300) {
                    let px = random() * t, py = random() * t
                    let fleck = random() > 0.5 ? color(tint, 0.08 + 0.14 * s) : color(highlight, 0.08 + 0.12 * s)
                    let length = 1.5 + random() * 2, drift = random() * 1.2 - 0.4
                    for dx in px + length > t ? [0, -t] : [0] {
                        line(from: CGPoint(x: px + dx, y: py), to: CGPoint(x: px + dx + length, y: py + drift), fleck, width: 0.7)
                    }
                }
            }
        }
    }
}

/// 平铺纸纹。Equatable：参数不变时 SwiftUI 直接跳过。
struct PaperGrainView: View, Equatable {
    let key: PaperGrain.Key

    var body: some View {
        if let image = PaperGrain.image(key) {
            Rectangle()
                .fill(ImagePaint(image: Image(decorative: image, scale: 2), scale: 1))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
