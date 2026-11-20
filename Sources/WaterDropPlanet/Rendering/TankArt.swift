import Foundation
import CoreGraphics

/// Pixel-space layout of one container inside a scene. Canvas coordinates: y = 0 is the top row.
struct TankLayout: Equatable {
    var sceneWidth: Int
    var sceneHeight: Int
    var level: Int
    /// Outer vessel or tank rectangle.
    var outer: (x: Int, y: Int, w: Int, h: Int)
    /// Water region (inside walls, below the surface line).
    var water: (x: Int, y: Int, w: Int, h: Int)
    var sandHeight: Int
    var vessel: Bool { level <= 4 }
    var fullBleed: Bool { level >= 13 }

    static func == (a: Self, b: Self) -> Bool { a.sceneWidth == b.sceneWidth && a.sceneHeight == b.sceneHeight && a.level == b.level }

    init(level: Int, width: Int, height: Int) {
        sceneWidth = width; sceneHeight = height; self.level = max(1, min(13, level))
        // Calibrated water swim interiors matching each of the 13 hand-painted stage scenes (lv01.png .. lv13.png).
        let box: (x: Double, y: Double, w: Double, h: Double)
        switch self.level {
        case 1:  box = (0.30, 0.28, 0.40, 0.48) // Lv.01 玻璃杯
        case 2:  box = (0.31, 0.29, 0.37, 0.45) // Lv.02 陶瓷杯视窗
        case 3:  box = (0.24, 0.29, 0.52, 0.42) // Lv.03 陶瓷碗视窗
        case 4:  box = (0.20, 0.28, 0.60, 0.50) // Lv.04 透明水罐
        case 5:  box = (0.22, 0.25, 0.53, 0.54) // Lv.05 纳米方缸
        case 6:  box = (0.12, 0.27, 0.76, 0.53) // Lv.06 桌面鱼缸
        case 7:  box = (0.10, 0.28, 0.80, 0.49) // Lv.07 小型生态缸
        case 8:  box = (0.06, 0.22, 0.88, 0.56) // Lv.08 中型生态缸
        case 9:  box = (0.03, 0.14, 0.94, 0.62) // Lv.09 大型鱼缸
        case 10: box = (0.03, 0.22, 0.94, 0.55) // Lv.10 造景鱼缸
        case 11: box = (0.04, 0.11, 0.92, 0.73) // Lv.11 主题生态缸
        case 12: box = (0.03, 0.19, 0.94, 0.55) // Lv.12 多缸组合
        default: box = (0.00, 0.04, 1.00, 0.90) // Lv.13 全景水族墙 / 4 大生态世界
        }
        let wx = Int(Double(width) * box.x)
        let wy = Int(Double(height) * box.y)
        let ww = max(12, Int(Double(width) * box.w))
        let wh = max(12, Int(Double(height) * box.h))
        outer = (max(0, wx - 2), max(0, wy - 2), min(width, ww + 4), min(height, wh + 4))
        water = (wx, wy, min(width - wx, ww), min(height - wy, wh))
        sandHeight = self.level >= 13 ? max(5, height / 10) : max(4, wh / 8)
    }

    /// Normalized swimming space (above the sand, below the surface) in SpriteKit coordinates (origin bottom-left).
    var swimRect: CGRect {
        let top = water.y + 3
        let bottom = water.y + water.h - sandHeight - 1
        let x = CGFloat(water.x + 2), w = CGFloat(max(4, water.w - 4))
        return CGRect(x: x, y: CGFloat(sceneHeight - bottom), width: w, height: CGFloat(max(2, bottom - top)))
    }
}

enum TankArt {
    static let waterBands: [UInt32] = [0x6AD8DE, 0x42B6CA, 0x2B8CB2, 0x1E6A94]
    static let room: (UInt32, UInt32) = (0x101E30, 0x1A2E44)

    static func background(_ layout: TankLayout) -> PixelCanvas {
        var c = PixelCanvas(width: layout.sceneWidth, height: layout.sceneHeight)
        var rng = SplitMix64(seed: UInt64(layout.level * 7919 + layout.sceneWidth))
        // Cozy twilight desk backdrop with subtle warm oak surface.
        for y in 0..<c.height {
            let t = Double(y) / Double(c.height)
            for x in 0..<c.width { c.set(x, y, PixelCanvas.mix(room.0, room.1, (t + PixelCanvas.bayer(x, y) * 0.25).clamped)) }
        }
        if !layout.fullBleed {
            let deskY = layout.outer.y + layout.outer.h
            c.hline(0, c.width - 1, deskY, 0x9C724E)
            c.rect(0, deskY + 1, c.width, max(1, c.height - deskY - 1), 0x6E4C32)
            for x in stride(from: 0, to: c.width, by: 9) {
                c.hline(x, min(c.width - 1, x + 4), deskY + 2, 0x553924)
            }
            // Grounded wooden coaster / tank stand shadow directly under container
            c.rect(max(0, layout.outer.x - 3), deskY, min(c.width, layout.outer.w + 6), 2, 0x422B1A)
        }
        let w = layout.water
        // Water body with bright Pixel-Aquarium-style ordered-dither bands.
        for y in w.y..<(w.y + w.h) {
            let t = Double(y - w.y) / Double(max(1, w.h - 1)) * Double(waterBands.count - 1)
            let band = min(waterBands.count - 2, Int(t))
            for x in w.x..<(w.x + w.w) {
                let pick = (t - Double(band)) > PixelCanvas.bayer(x, y) ? waterBands[band + 1] : waterBands[band]
                c.set(x, y, pick)
            }
        }
        c.hline(w.x, w.x + w.w - 1, w.y, 0xC6F6FA)
        c.hline(w.x, w.x + w.w - 1, w.y + 1, 0x86E0EC, alpha: 0.78)
        // Subtle sunlit diagonal shafts even in starter vessels (Lv.1-4)
        for k in 0..<max(2, w.w / 32) {
            let x0 = w.x + Int.random(in: 0..<max(1, w.w), using: &rng)
            for y in w.y..<(w.y + w.h * 3 / 4) {
                for d in 0..<4 { c.set(x0 + (y - w.y) / 3 + d + k, y, 0xDCFAFF, alpha: 0.08) }
            }
        }
        let sandH = layout.vessel ? max(4, w.h / 8) : layout.sandHeight
        let sandTop = w.y + w.h - sandH
        // Cozy river pebbles & mini moss inside starter vessels too!
        let rockCount = layout.vessel ? 2 : (1 + layout.level / 3)
        for _ in 0..<rockCount {
            let r = Double.random(in: 2.5...Double(max(4, min(sandH + 2, w.w / 6))), using: &rng)
            let pad = max(4, Int(r.rounded(.up)) + 2)
            let minX = w.x + pad
            let maxX = max(minX + 1, w.x + w.w - pad)
            let x = Double(Int.random(in: minX..<maxX, using: &rng))
            c.disc(x, Double(sandTop) + 1, r, 0x566D7A); c.disc(x - r * 0.3, Double(sandTop) - r * 0.3, r * 0.45, 0x88A0AC)
        }
        let plantCount = layout.vessel ? 2 : (1 + layout.level / 2)
        for _ in 0..<plantCount {
            drawPlant(&c, baseX: w.x + Int.random(in: 3..<max(4, w.w - 3), using: &rng), baseY: sandTop,
                      height: Int(Double(w.h) * Double.random(in: 0.22...0.48, using: &rng)), color: 0x4EB868, sway: 0)
        }
        // Warm sunlit sand floor
        for y in sandTop..<(w.y + w.h) { for x in w.x..<(w.x + w.w) {
            let n = PixelCanvas.bayer(x * 3 + y, y * 5 + x)
            c.set(x, y, n > 0.85 ? 0xEFE0AC : (n < 0.18 ? 0xB89A62 : 0xDBC58A))
        } }
        c.hline(w.x, w.x + w.w - 1, sandTop, 0xEBDCAA)
        return c
    }

    /// Front layer: vessel walls, glass frame, and optional procedural foreground plants.
    /// When high-res biome art is active, pass `includeScenery: false` so procedural sticks don't clutter the scene.
    static func foreground(_ layout: TankLayout, frame: Int, includeScenery: Bool = true) -> PixelCanvas {
        var c = PixelCanvas(width: layout.sceneWidth, height: layout.sceneHeight)
        var rng = SplitMix64(seed: UInt64(layout.level * 104_729 + layout.sceneWidth))
        let o = layout.outer, w = layout.water
        if !layout.vessel && includeScenery {
            let sandTop = w.y + w.h - layout.sandHeight
            let count = 2 + layout.level * 2 / 3
            for i in 0..<count {
                let x = w.x + Int.random(in: 1..<max(2, w.w - 1), using: &rng)
                let colors: [UInt32] = [0x3FA34D, 0x5CBF5A, 0x2E8A45, 0x7DD067]
                drawPlant(&c, baseX: x, baseY: sandTop + 2, height: Int(Double(w.h) * Double.random(in: 0.18...0.42, using: &rng)),
                          color: colors[i % colors.count], sway: [0, 1, 0][frame % 3] * (i % 2 == 0 ? 1 : -1))
            }
            if layout.level >= 10 {
                // Aquascape driftwood.
                let x0 = w.x + w.w / 5
                for k in 0..<(w.w / 5) { c.set(x0 + k, sandTop - k / 4, 0x6B4A2E); c.set(x0 + k, sandTop - k / 4 + 1, 0x4E3520) }
            }
        }
        switch layout.level {
        case 1, 4:
            // Crystal-clear glass tumbler / apothecary jar: bright rim, curved glass highlights, warm coaster base.
            c.hline(o.x, o.x + o.w - 1, o.y, 0xE6FAFF)
            c.hline(o.x + 1, o.x + o.w - 2, o.y + 1, 0x9AD8EA, alpha: 0.7)
            for y in o.y..<(o.y + o.h) {
                c.set(o.x, y, 0xAEE4F4, alpha: 0.9); c.set(o.x + 1, y, 0xFFFFFF, alpha: 0.25)
                c.set(o.x + o.w - 1, y, 0x6CA8C2, alpha: 0.9); c.set(o.x + o.w - 2, y, 0xB8E8F6, alpha: 0.22)
            }
            c.hline(o.x, o.x + o.w - 1, o.y + o.h - 1, 0x8AC8DC); c.hline(o.x + 1, o.x + o.w - 2, o.y + o.h - 2, 0xCBEFF8, alpha: 0.55)
            c.vline(o.x + 3, o.y + 4, o.y + o.h / 2, 0xFFFFFF, alpha: 0.42)
            if layout.level == 4 {
                c.rect(o.x + 4, max(0, o.y - 3), max(4, o.w - 8), 3, 0xC6EEFA, alpha: 0.8)
                c.hline(o.x + 4, o.x + o.w - 5, max(0, o.y - 3), 0xFFFFFF, alpha: 0.85)
            }
        case 2, 3:
            // Artisanal ceramic rim + translucent cutaway crystal viewing window so fish remain clearly visible!
            c.hline(o.x, o.x + o.w - 1, o.y, 0xF7F1E4)
            c.hline(o.x, o.x + o.w - 1, o.y + 1, 0x82C0D4)
            for y in o.y..<(o.y + o.h) {
                c.set(o.x, y, 0xEDE4D2); c.set(o.x + 1, y, 0xD2C4AC)
                c.set(o.x + o.w - 1, y, 0xBFAEA0); c.set(o.x + o.w - 2, y, 0xD8CCB8)
            }
            c.hline(o.x, o.x + o.w - 1, o.y + o.h - 1, 0xC2B29A)
            c.hline(o.x, o.x + o.w - 1, o.y + o.h - 2, 0xE6DAC6)
            c.vline(o.x + 4, o.y + 4, o.y + o.h / 2, 0xFFFFFF, alpha: 0.30)
            if layout.level == 2 {
                // Cozy curved mug handle on the right
                let hy0 = o.y + o.h / 4, hy1 = o.y + o.h * 3 / 4
                for y in hy0...hy1 { c.set(o.x + o.w + 4, y, 0xE6DAC6); c.set(o.x + o.w + 5, y, 0xC2B29A) }
                c.hline(o.x + o.w, o.x + o.w + 4, hy0, 0xF2E8D8); c.hline(o.x + o.w, o.x + o.w + 4, hy1, 0xC2B29A)
            } else {
                // Decorative celadon wave dots along the bowl rim
                for k in 0..<(o.w / 6) { c.set(o.x + 4 + k * 6, o.y + 2, 0x6EB4D6); c.set(o.x + 5 + k * 6, o.y + 2, 0x6EB4D6) }
            }
        case 13:
            c.hline(0, c.width - 1, 0, 0x2E3E55); c.hline(0, c.width - 1, c.height - 1, 0x2E3E55)
        default:
            // Sleek crystal aquarium bezel with top LED light bar & subtle front glass sheen.
            let goldTrim = layout.level == 11
            let rimCol: UInt32 = goldTrim ? 0xD8B054 : 0x9AD8EA
            let hiCol: UInt32 = goldTrim ? 0xFFF0B4 : 0xDDF8FF
            let shCol: UInt32 = goldTrim ? 0x7A5C28 : 0x3A627A
            // Top LED light bar
            let lx0 = o.x + max(4, o.w / 10), lx1 = o.x + o.w - max(4, o.w / 10)
            if o.y >= 2 {
                c.hline(lx0, lx1, o.y - 2, 0x4E647E)
                c.hline(lx0 + 1, lx1 - 1, o.y - 1, 0xE2F8FF)
            }
            c.hline(o.x, o.x + o.w - 1, o.y, hiCol); c.hline(o.x, o.x + o.w - 1, o.y + 1, rimCol, alpha: 0.72)
            c.hline(o.x, o.x + o.w - 1, o.y + o.h - 1, shCol); c.hline(o.x, o.x + o.w - 1, o.y + o.h - 2, rimCol, alpha: 0.75)
            for y in o.y..<(o.y + o.h) {
                c.set(o.x, y, rimCol); c.set(o.x + 1, y, hiCol, alpha: 0.35)
                c.set(o.x + o.w - 1, y, shCol); c.set(o.x + o.w - 2, y, rimCol, alpha: 0.35)
            }
            c.vline(o.x + 5, o.y + 4, o.y + o.h / 3, 0xFFFFFF, alpha: 0.24)
            if layout.level == 12 {
                for k in 1...2 { let x = o.x + o.w * k / 3; c.vline(x, o.y, o.y + o.h - 1, shCol); c.vline(x + 1, o.y, o.y + o.h - 1, hiCol, alpha: 0.4) }
            }
        }
        return c
    }

    static func drawPlant(_ c: inout PixelCanvas, baseX: Int, baseY: Int, height: Int, color: UInt32, sway: Int) {
        guard height > 2 else { return }
        let dark = PixelCanvas.scale(color, 0.68), light = PixelCanvas.mix(color, 0xE8FFD0, 0.35)
        for dy in 0..<height {
            let bend = Int((Double(sway) * pow(Double(dy) / Double(height), 1.6) * 2).rounded()) + Int((sin(Double(dy) * 0.5 + Double(baseX)) * 0.6).rounded())
            let x = baseX + bend, y = baseY - dy
            c.set(x, y, dy % 5 == 0 ? dark : color)
            if dy % 3 == 1 && dy > 1 {
                let side = (dy / 3) % 2 == 0 ? 1 : -1
                c.set(x + side, y, color); c.set(x + side * 2, y - 1, light)
            }
        }
        c.set(baseX + Int((Double(sway) * 2).rounded()), baseY - height, light)
    }

    // MARK: Effects

    static func bubble(radius: Int) -> PixelCanvas {
        var c = PixelCanvas(width: radius * 2 + 1, height: radius * 2 + 1)
        let r = Double(radius) + 0.4, center = Double(radius) + 0.5
        for y in 0..<c.height { for x in 0..<c.width {
            let d = hypot(Double(x) + 0.5 - center, Double(y) + 0.5 - center)
            if d <= r && d > r - 1.1 { c.set(x, y, 0xDDF7FF, alpha: 0.85) } else if d <= r - 1.1 { c.set(x, y, 0xBDEFFF, alpha: 0.18) }
        } }
        c.set(radius - 1 >= 0 ? radius - 1 : 0, radius - 1 >= 0 ? radius - 1 : 0, 0xFFFFFF)
        return c
    }

    static func ripple(step: Int) -> PixelCanvas {
        let r = 2 + step * 2
        var c = PixelCanvas(width: r * 4 + 2, height: r * 2 + 2)
        let cx = Double(c.width) / 2, cy = Double(c.height) / 2
        for y in 0..<c.height { for x in 0..<c.width {
            let dx = (Double(x) + 0.5 - cx) / 2, dy = Double(y) + 0.5 - cy
            let d = hypot(dx, dy)
            if abs(d - Double(r)) < 0.6 { c.set(x, y, 0xE6FAFF, alpha: max(0.15, 0.9 - Double(step) * 0.17)) }
        } }
        return c
    }

    static func droplet(tint: UInt32) -> PixelCanvas {
        var c = PixelCanvas(width: 5, height: 7)
        let rows = [(2, 2), (2, 2), (1, 3), (0, 4), (0, 4), (0, 4), (1, 3)]
        for (y, span) in rows.enumerated() { c.hline(span.0, span.1, y, tint) }
        c.outline(darken: 0.7)
        c.set(1, 3, 0xFFFFFF); c.set(1, 4, 0xFFFFFF, alpha: 0.6)
        return c
    }

    /// Fuller 7×8 droplet silhouette for toolbar and header icons so its optical weight matches sibling glyphs.
    static func iconDroplet(tint: UInt32) -> PixelCanvas {
        var c = PixelCanvas(width: 7, height: 8)
        let rows = [(3, 3), (2, 4), (2, 4), (1, 5), (0, 6), (0, 6), (1, 5), (2, 4)]
        for (y, span) in rows.enumerated() { c.hline(span.0, span.1, y, tint) }
        c.outline(darken: 0.72)
        c.set(2, 4, 0xFFFFFF); c.set(2, 5, 0xFFFFFF, alpha: 0.65)
        return c
    }

    // MARK: Cozy Ambient Critters (Pixel Aquarium–style sand crabs, hermit crabs & baby sea turtle)

    static func crab(frame: Int) -> PixelCanvas {
        var c = PixelCanvas(width: 18, height: 11)
        let out: UInt32 = 0x6E2424
        let body: UInt32 = 0xE85444
        let hi: UInt32 = 0xFF8C66
        let belly: UInt32 = 0xFFC88A
        // Raised claws
        let clawY = frame % 2 == 0 ? 1 : 2
        for sx in [2, 14] {
            c.rect(sx, clawY, 2, 2, hi); c.set(sx, clawY + 2, body)
            c.set(sx - 1, clawY + 1, out); c.set(sx + 2, clawY + 1, out)
        }
        // Plump oval shell
        c.hline(5, 12, 3, out)
        c.hline(4, 13, 4, hi); c.set(4, 4, out); c.set(13, 4, out)
        c.hline(4, 13, 5, body); c.set(3, 5, out); c.set(14, 5, out)
        c.hline(4, 13, 6, body); c.set(3, 6, out); c.set(14, 6, out)
        c.hline(5, 12, 7, belly); c.set(4, 7, out); c.set(13, 7, out)
        c.hline(5, 12, 8, out)
        // Cute stalk eyes
        c.set(6, 2, 0xFFF8F0); c.set(6, 3, 0x1E2638)
        c.set(11, 2, 0xFFF8F0); c.set(11, 3, 0x1E2638)
        // Scuttling little legs (2-frame alternating step)
        let step = frame % 2
        for (i, lx) in [3, 5, 12, 14].enumerated() {
            let ly = 8 + ((i + step) % 2)
            c.set(lx, ly, out); c.set(lx, min(10, ly + 1), body)
        }
        return c
    }

    static func hermitCrab(frame: Int) -> PixelCanvas {
        var c = PixelCanvas(width: 16, height: 12)
        let out: UInt32 = 0x3A2E66
        let shL: UInt32 = 0xA896E8
        let shM: UInt32 = 0x7464C4
        let shD: UInt32 = 0x524498
        let crab: UInt32 = 0xE85A4A
        let hi: UInt32 = 0xFF8E6E
        // Spiral purple-blue shell on back
        c.hline(4, 7, 1, out)
        c.hline(3, 9, 2, shL); c.set(2, 2, out); c.set(10, 2, out)
        c.hline(2, 10, 3, shM); c.hline(4, 7, 3, shL); c.set(1, 3, out); c.set(11, 3, out)
        c.hline(2, 11, 4, shM); c.hline(3, 6, 4, shD); c.set(1, 4, out); c.set(12, 4, out)
        c.hline(2, 11, 5, shD); c.hline(5, 9, 5, shM); c.set(1, 5, out); c.set(12, 5, out)
        c.hline(3, 11, 6, shD); c.set(2, 6, out); c.set(12, 6, out)
        // Cute peeking red crab face & claws on right
        c.rect(9, 6, 4, 3, crab); c.set(10, 6, hi)
        c.set(12, 6, 0xFFF8F0); c.set(13, 6, 0x1E2638) // eye
        c.set(14, 7, hi); c.set(14, 8, crab) // front claw
        // Little waddling legs
        let step = frame % 2
        c.set(8 + step, 9, out); c.set(10 + (1 - step), 9, out); c.set(12 + step, 9, crab)
        return c
    }

    static func seaTurtle(frame: Int) -> PixelCanvas {
        var c = PixelCanvas(width: 22, height: 13)
        let out: UInt32 = 0x264A32
        let shL: UInt32 = 0xB88A4C
        let shM: UInt32 = 0x8C6034
        let shD: UInt32 = 0x5E3E22
        let skin: UInt32 = 0x6EC46A
        let skinL: UInt32 = 0xA6E48C
        // Domed patterned shell
        c.hline(6, 13, 2, out)
        c.hline(5, 14, 3, shL); c.set(4, 3, out); c.set(15, 3, out)
        c.hline(4, 15, 4, shM); c.set(7, 4, shL); c.set(11, 4, shL); c.set(3, 4, out); c.set(16, 4, out)
        c.hline(4, 15, 5, shM); c.set(9, 5, shD); c.set(3, 5, out); c.set(16, 5, out)
        c.hline(4, 15, 6, shD); c.hline(5, 14, 7, 0xDFC88E); c.hline(5, 14, 8, out)
        // Cute green head facing right
        c.rect(16, 4, 4, 3, skin); c.hline(16, 19, 3, out); c.set(20, 5, out); c.hline(16, 19, 7, out)
        c.set(17, 4, skinL); c.set(18, 5, 0x1A2634) // eye
        // Tail & flippers (2-frame gentle paddle)
        c.set(2, 6, skin); c.set(1, 6, out)
        let flap = frame % 2 == 0 ? 0 : 1
        // Front flipper
        c.rect(12, 8 + flap, 3, 2, skin); c.set(14, 9 + flap, skinL); c.set(11, 9 + flap, out)
        // Back flipper
        c.rect(5, 8 + (1 - flap), 3, 2, skin); c.set(4, 9 + (1 - flap), out)
        return c
    }

    static func surfaceShimmer(width: Int, frame: Int) -> PixelCanvas {
        var c = PixelCanvas(width: max(1, width), height: 2)
        for x in 0..<c.width where (x + frame * 3) % 11 < 3 { c.set(x, 0, 0xFFFFFF, alpha: 0.55) }
        for x in 0..<c.width where (x + frame * 5 + 4) % 17 < 2 { c.set(x, 1, 0xDFF8FF, alpha: 0.35) }
        return c
    }

    /// Front glass specular reflection sheen rendered ABOVE the fish in Stage 1-3 desktop containers (Lv.1-7).
    /// Rendered with `.add` blendMode and low node alpha (`0.22`) so reflections stay whisper-soft & never opaque.
    static func glassFrontOverlay(width: Int, height: Int, rounded: Bool) -> PixelCanvas {
        var c = PixelCanvas(width: max(4, width), height: max(4, height))
        let w = c.width, h = c.height
        for y in 0..<h {
            let ny = Double(y) / Double(max(1, h - 1))
            for x in 0..<w {
                let nx = Double(x) / Double(max(1, w - 1))
                if rounded {
                    let dx = (nx - 0.5) * 2.0, dy = (ny - 0.5) * 2.0
                    if dx * dx * 0.85 + dy * dy * 0.85 > 1.05 { continue }
                }
                let diag = Double(x) + Double(y) * 0.55
                let band1 = abs(diag - Double(w) * 0.22)
                let band2 = abs(diag - Double(w) * 0.29)
                let band3 = abs(diag - Double(w) * 0.84)
                if band1 < Double(w) * 0.022 && ny < 0.78 {
                    c.set(x, y, 0xDDFEFF, alpha: 0.55 * (1.0 - ny * 0.6))
                } else if band2 < Double(w) * 0.009 && ny < 0.68 {
                    c.set(x, y, 0xFFFFFF, alpha: 0.45 * (1.0 - ny * 0.5))
                } else if band3 < Double(w) * 0.015 && ny < 0.62 {
                    c.set(x, y, 0xCCFBFF, alpha: 0.38 * (1.0 - ny * 0.5))
                } else if x == 1 || x == w - 2 {
                    c.set(x, y, 0xB8F6FF, alpha: 0.42)
                } else if y == 0 || y == 1 {
                    c.set(x, y, 0xD4FCFF, alpha: y == 0 ? 0.55 : 0.28)
                } else {
                    // Subtle uniform cyan water glaze
                    c.set(x, y, 0x4CE4E0, alpha: 0.16)
                }
            }
        }
        return c
    }

    /// Animated shimmering water-surface wave band (6 frames) rendered with `.add` blend at the top of the water.
    static func waterSurfaceShimmer(width: Int, frame: Int) -> PixelCanvas {
        let w = max(12, width), h = 10
        var c = PixelCanvas(width: w, height: h)
        let phase = Double(frame) * (.pi * 2.0 / 6.0)
        for x in 0..<w {
            let fx = Double(x)
            let wave1 = sin(fx * 0.14 + phase) * 2.0 + cos(fx * 0.07 - phase * 0.7) * 1.2
            let y0 = max(0, min(h - 2, Int((3.2 + wave1).rounded())))
            let sparkle = sin(fx * 0.28 - phase * 1.5)
            c.set(x, y0, sparkle > 0.45 ? 0xFFFFFF : 0xB8F8FF, alpha: sparkle > 0.45 ? 0.72 : 0.42)
            if y0 + 1 < h {
                c.set(x, y0 + 1, 0x7CEEFF, alpha: 0.24)
            }
            // Secondary subtle ripple slightly below the surface
            let wave2 = cos(fx * 0.11 - phase * 1.2) * 1.6
            let y1 = max(2, min(h - 1, Int((6.5 + wave2).rounded())))
            if sin(fx * 0.21 + phase) > 0.25 {
                c.set(x, y1, 0x9CF4FF, alpha: 0.28)
            }
        }
        return c
    }

    /// Animated dancing underwater caustic light web (8 frames) overlaid softly on the sand floor.
    static func sandCaustics(width: Int, height: Int, frame: Int) -> PixelCanvas {
        let w = max(16, width), h = max(8, height)
        var c = PixelCanvas(width: w, height: h)
        let phase = Double(frame) * (.pi * 2.0 / 8.0)
        for y in 0..<h {
            let ny = Double(y) / Double(max(1, h - 1))
            let persp = 1.0 + (1.0 - ny) * 0.9 // Foreshortened perspective toward back of sand
            let fade = sin(ny * .pi) * 0.85 + 0.15
            for x in 0..<w {
                let u = Double(x) * 0.11
                let v = Double(y) * 0.24 * persp
                // Two interfering drifting sine-wave caustic nets create organic shimmering cells
                let n1 = abs(sin(u + sin(v * 0.7 + phase) + phase * 0.6) + cos(v - cos(u * 0.6 - phase)))
                let n2 = abs(sin(u * 0.8 - v * 0.9 - phase * 0.8))
                if n1 < 0.24 {
                    c.set(x, y, 0xFFF6C8, alpha: (0.48 * (1.0 - n1 / 0.24)) * fade)
                } else if n2 < 0.12 && (x + y) % 2 == 0 {
                    c.set(x, y, 0xD8FFFF, alpha: 0.22 * fade)
                }
            }
        }
        return c
    }

    static func lightRays(width: Int, height: Int) -> PixelCanvas {
        var c = PixelCanvas(width: max(1, width), height: max(1, height))
        for x0 in stride(from: 0, to: width, by: 23) { for y in 0..<height { for d in 0..<4 { c.set(x0 + y / 2 + d, y, 0xE5FBFF, alpha: 0.07 * (1 - Double(y) / Double(height))) } } }
        return c
    }

    static func egg(crack: Int, accent: UInt32 = 0x8FD3F0) -> PixelCanvas {
        var c = PixelCanvas(width: 16, height: 20)
        for y in 0..<20 {
            let t = Double(y) / 19
            let half = 7.2 * sqrt(max(0, sin(Double.pi * (0.04 + 0.92 * t)))) * (0.78 + 0.22 * t)
            let x0 = Int((8 - half).rounded()), x1 = Int((8 + half).rounded()) - 1
            if x1 >= x0 { for x in x0...x1 { c.set(x, y, x < 7 && y < 12 ? 0xFFFDF6 : 0xF1E9D8) } }
        }
        for (x, y) in [(5, 6), (10, 9), (7, 13), (11, 15), (4, 12), (9, 4)] { c.set(x, y, accent) }
        c.outline(darken: 0.62)
        let cracks: [[(Int, Int)]] = [[], [(7, 8), (8, 9), (7, 10)], [(5, 9), (6, 8), (9, 10), (10, 9)], [(4, 9), (11, 10), (8, 11), (6, 7)]]
        for stage in 0...min(3, crack) { for (x, y) in cracks[stage] { c.set(x, y, 0x5A4B3A) } }
        return c
    }
}

private extension Double {
    var clamped: Double { Swift.max(0, Swift.min(1, self)) }
}
