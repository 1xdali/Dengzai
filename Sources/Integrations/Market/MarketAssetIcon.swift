import SwiftUI
import AppKit
private enum MarketIconImages {
    private static var cache: [String: NSImage] = [:]
    private static var missing: Set<String> = []
    private static let lock = NSLock()

    static func image(for asset: MarketAsset) -> NSImage? {
        let key = asset.rawValue
        lock.lock()
        if let cached = cache[key] { lock.unlock(); return cached }
        if missing.contains(key) { lock.unlock(); return nil }
        lock.unlock()

        var url = Bundle.main.url(forResource: key, withExtension: "svg", subdirectory: "MarketIcons")
        #if WINDOW_TRANSITION_TEST
        if url == nil { url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/MarketIcons/\(key).svg") }
        #endif
        var rendered: NSImage?
        if let url, let source = NSImage(contentsOf: url), let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 256, bitsPerPixel: 32), let context = NSGraphicsContext(bitmapImageRep: bitmap) {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            source.draw(in: NSRect(x: 0, y: 0, width: 64, height: 64))
            NSGraphicsContext.restoreGraphicsState()
            let image = NSImage(size: NSSize(width: 64, height: 64))
            image.addRepresentation(bitmap)
            rendered = image
        }

        lock.lock()
        if let rendered { cache[key] = rendered } else { missing.insert(key) }
        lock.unlock()
        return rendered
    }
}
struct MarketAssetIcon: View {
    let asset: MarketAsset
    var size: CGFloat = 15
    var artwork: CGImage? = nil

    private static let monochromeBrandColors: [String: UInt] = [
        "BNB": 0xE5AA14,
        "NVDA": 0x76B900,
        "XRP": 0x23292F,
        "DOGE": 0xC2A633,
        "ADA": 0x0033AD,
        "LINK": 0x375BD2,
        "DOT": 0xE6007A,
        "LTC": 0x345D9D
    ]

    private static let fallbackPalette: [UInt] = [
        0x4A6B8A, 0x5B6E8C, 0x4E7A6B, 0x7A6489, 0x8A6652, 0x527488
    ]

    private var fallbackColor: Color {
        let hash = asset.rawValue.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        let hex = Self.fallbackPalette[abs(hash) % Self.fallbackPalette.count]
        return Color(hex: hex)
    }

    var body: some View {
        Group {
            if let artwork {
                Image(decorative: artwork, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .clipShape(Circle())
            } else if asset == .xau {
                ZStack {
                    Circle().fill(Color(hex: 0xC99B20))
                    GoldBars().fill(Color(hex: 0xFFF2B5)).padding(size * 0.16)
                }
            } else if let brandHex = Self.monochromeBrandColors[asset.rawValue],
                      let image = MarketIconImages.image(for: asset) {
                ZStack {
                    Circle().fill(Color(hex: brandHex))
                    Image(nsImage: image)
                        .renderingMode(.template)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .foregroundStyle(.white)
                        .padding(size * 0.21)
                }
            } else if let image = MarketIconImages.image(for: asset) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .clipShape(Circle())
            } else {
                Circle()
                    .fill(fallbackColor)
                    .overlay(
                        Text(asset.iconLabel)
                            .font(.system(size: size * 0.52, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    )
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
struct MonochromeMarketAssetIcon: View { let asset: MarketAsset
    let tint: Color
    @MainActor var body: some View { Group { if let image = Self.symbols[asset] { Image(decorative: image, scale: 3).renderingMode(.template).foregroundStyle(tint)
            } else { Text(asset.iconLabel).font(.system(size: 8, weight: .bold)).foregroundStyle(tint) }
        }.frame(width: 12, height: 12).accessibilityHidden(true) }
    @MainActor private static let symbols = Dictionary(uniqueKeysWithValues: MarketAsset.presets.compactMap { asset -> (MarketAsset, CGImage)? in
        let width = 36, height = 36
        guard let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue), let pixels = bitmap.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        if asset == .xau { let bars = GoldBars().path(in: bounds.insetBy(dx: bounds.width * 0.16, dy: bounds.height * 0.16))
            bitmap.translateBy(x: 0, y: bounds.height)
            bitmap.scaleBy(x: 1, y: -1)
            bitmap.setFillColor(NSColor.white.cgColor)
            bitmap.addPath(bars.cgPath)
            bitmap.fillPath()
        } else if let icon = MarketIconImages.image(for: asset) { NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)
            icon.draw(in: bounds)
            NSGraphicsContext.restoreGraphicsState()
        } else { return nil }
        for offset in stride(from: 0, to: width * height * 4, by: 4) { let alpha = Double(pixels[offset + 3])
            guard alpha > 0 else { continue }
            let luminance = (0.2126 * Double(pixels[offset]) + 0.7152 * Double(pixels[offset + 1])
                             + 0.0722 * Double(pixels[offset + 2])) / alpha
            let coverage = max(0, min(1, (luminance - 0.75) * 8 + 0.5))
            let value = UInt8((coverage * alpha).rounded())
            for channel in 0..<4 { pixels[offset + channel] = value } }
        return bitmap.makeImage().map { (asset, $0) }}) }
private struct GoldBars: Shape { func path(in rect: CGRect) -> Path { var path = Path()
        for points in [[(0.34, 0.12), (0.66, 0.12), (0.78, 0.46), (0.22, 0.46)], [(0.12, 0.54), (0.42, 0.54), (0.51, 0.88), (0.02, 0.88)], [(0.59, 0.54), (0.88, 0.54), (0.98, 0.88), (0.49, 0.88)]
        ] { path.addLines(points.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) })
            path.closeSubpath() }
        return path } }
