import AppKit
import CoreGraphics

/// A tiny RGBA pixel grid. All Water Drop Planet art is drawn here and shown with nearest-neighbour sampling.
struct PixelCanvas {
    let width: Int
    let height: Int
    private(set) var pixels: [UInt32]   // 0xAARRGGBB, y = 0 is the top row

    init(width: Int, height: Int, fill: UInt32 = 0) {
        self.width = max(1, width); self.height = max(1, height)
        pixels = Array(repeating: fill, count: self.width * self.height)
    }

    func inside(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < width && y < height }

    subscript(x: Int, y: Int) -> UInt32 {
        get { inside(x, y) ? pixels[y * width + x] : 0 }
        set { if inside(x, y) { pixels[y * width + x] = newValue } }
    }

    /// Opaque RGB plus optional alpha (0...1).
    mutating func set(_ x: Int, _ y: Int, _ rgb: UInt32, alpha: Double = 1) {
        guard inside(x, y), alpha > 0 else { return }
        if alpha >= 1 { self[x, y] = 0xFF00_0000 | (rgb & 0xFFFFFF); return }
        let a = UInt32((alpha * 255).rounded())
        let under = self[x, y]
        if under >> 24 == 0 { self[x, y] = (a << 24) | (rgb & 0xFFFFFF); return }
        self[x, y] = 0xFF00_0000 | Self.mix(under & 0xFFFFFF, rgb, alpha)
    }

    mutating func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ rgb: UInt32, alpha: Double = 1) {
        guard w > 0, h > 0 else { return }
        for yy in y..<(y + h) { for xx in x..<(x + w) { set(xx, yy, rgb, alpha: alpha) } }
    }

    mutating func hline(_ x0: Int, _ x1: Int, _ y: Int, _ rgb: UInt32, alpha: Double = 1) {
        guard x1 >= x0 else { return }
        for x in x0...x1 { set(x, y, rgb, alpha: alpha) }
    }

    mutating func vline(_ x: Int, _ y0: Int, _ y1: Int, _ rgb: UInt32, alpha: Double = 1) {
        guard y1 >= y0 else { return }
        for y in y0...y1 { set(x, y, rgb, alpha: alpha) }
    }

    mutating func disc(_ cx: Double, _ cy: Double, _ r: Double, _ rgb: UInt32, alpha: Double = 1) {
        let minX = Int((cx - r).rounded(.down)), maxX = Int((cx + r).rounded(.up))
        let minY = Int((cy - r).rounded(.down)), maxY = Int((cy + r).rounded(.up))
        for y in minY...maxY { for x in minX...maxX {
            let dx = Double(x) + 0.5 - cx, dy = Double(y) + 0.5 - cy
            if dx * dx + dy * dy <= r * r { set(x, y, rgb, alpha: alpha) }
        } }
    }

    /// Darkens opaque edge pixels that touch transparency: a selective pixel outline.
    mutating func outline(darken: Double = 0.55, only mask: ((Int, Int) -> Bool)? = nil) {
        let source = self
        for y in 0..<height { for x in 0..<width {
            let p = source[x, y]
            guard p >> 24 > 0x80, mask?(x, y) ?? true else { continue }
            let edge = [(1, 0), (-1, 0), (0, 1), (0, -1)].contains { source[x + $0.0, y + $0.1] >> 24 < 0x40 }
            if edge { self[x, y] = (p & 0xFF00_0000) | Self.scale(p & 0xFFFFFF, darken) }
        } }
    }

    static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func c(_ v: UInt32, _ s: UInt32) -> Double { Double((v >> s) & 0xFF) }
        let r = c(a, 16) + (c(b, 16) - c(a, 16)) * t
        let g = c(a, 8) + (c(b, 8) - c(a, 8)) * t
        let bl = c(a, 0) + (c(b, 0) - c(a, 0)) * t
        return (UInt32(r.rounded()) << 16) | (UInt32(g.rounded()) << 8) | UInt32(bl.rounded())
    }

    static func scale(_ rgb: UInt32, _ k: Double) -> UInt32 {
        let r = min(255, Double((rgb >> 16) & 0xFF) * k), g = min(255, Double((rgb >> 8) & 0xFF) * k), b = min(255, Double(rgb & 0xFF) * k)
        return (UInt32(r) << 16) | (UInt32(g) << 8) | UInt32(b)
    }

    /// 4×4 Bayer threshold for ordered dithering between palette bands.
    static func bayer(_ x: Int, _ y: Int) -> Double {
        let m = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
        return (Double(m[(y & 3) * 4 + (x & 3)]) + 0.5) / 16
    }

    var cgImage: CGImage? {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for i in 0..<pixels.count {
            let p = pixels[i]
            let a = Double(p >> 24) / 255
            bytes[i * 4] = UInt8(Double((p >> 16) & 0xFF) * a)
            bytes[i * 4 + 1] = UInt8(Double((p >> 8) & 0xFF) * a)
            bytes[i * 4 + 2] = UInt8(Double(p & 0xFF) * a)
            bytes[i * 4 + 3] = UInt8(p >> 24)
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    var image: NSImage? { cgImage.map { NSImage(cgImage: $0, size: NSSize(width: width, height: height)) } }
}
