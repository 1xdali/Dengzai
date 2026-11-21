import AppKit
import SwiftUI

/// Preset coin marks and on-demand pixel artwork for configured contracts.
struct NotchPixelAssetIcon: View {
    let asset: MarketAsset
    var size: CGFloat = 17
    var artwork: CGImage? = nil
    private static let coin = MarketPixelArt.coin
    private static let empty = Array(repeating: "000000000000000", count: 15)
    private static func centered(_ rows: [String]) -> [String] {
        let inset = (15 - rows.count) / 2
        return empty.enumerated().map { index, row in
            guard rows.indices.contains(index - inset) else { return row }
            let mark = rows[index - inset]
            return String(repeating: "0", count: (15 - mark.count) / 2) + mark
        }
    }
    private static func mark(_ rows: [Int: String]) -> [String] {
        empty.enumerated().map { rows[$0.offset] ?? $0.element }
    }
    private static let marks: [MarketAsset: [String]] = [
        .btc: [
            "000000000000000", "000000101000000", "000000101000000",
            "000011111100000", "000001000110000", "000001000110000",
            "000001111100000", "000001000110000", "000001000110000",
            "000001000110000", "000011111100000", "000000101000000",
            "000000101000000", "000000000000000", "000000000000000"
        ],
        .eth: mark([
            1: "000000010000000", 2: "000000111000000", 3: "000000111000000",
            4: "000001111100000", 5: "000001111100000", 6: "000011111110000",
            7: "000011111110000", 8: "000010000010000", 9: "000011000110000",
            10: "000001101100000", 11: "000000111000000", 12: "000000010000000"
        ]),
        .hype: mark([
            4: "000110000011000", 5: "001110000011100", 6: "001111000111100",
            7: "001111111111100", 8: "001111000111100", 9: "001110000011100",
            10: "000110000011000"
        ]),
        .xau: mark([
            3: "000001111100000", 4: "000011111110000", 5: "000011111110000",
            7: "000111101111000", 8: "000111101111000", 9: "001111101111100",
            10: "001111101111100"
        ]),
        .sol: centered(["011111111", "111111110", "000000000", "111111110", "011111111", "000000000", "011111111", "111111110"])
    ]

    private static let brandColors: [String: UInt] = [
        "NVDA": 0x356100, "BNB": 0x876200, "XRP": 0x262D35, "DOGE": 0x87652B,
        "ADA": 0x2454A2, "LINK": 0x284BA2, "DOT": 0xA60055, "LTC": 0x305B9A
    ]
    static func hasArtwork(for asset: MarketAsset) -> Bool {
        marks[asset] != nil || brandColors[asset.rawValue] != nil || asset.rawValue == "QQQ"
    }

    private var colors: (coin: Color, mark: Color) {
        switch asset {
        case .sol: (Color(hex: 0x1B1329), Color(hex: 0x79FFC8))
        case .btc: (Color(hex: 0xF7931A), .white)
        case .eth: (Color(hex: 0x627EEA), .white)
        case .hype: (Color(hex: 0x97FCE4), Color(hex: 0x072723))
        case .xau: (Color(hex: 0xC99B20), Color(hex: 0xFFF2B5))
        default: (Color(hex: Self.brandColors[asset.rawValue] ?? 0x3A485A), .white)
        }
    }

    @MainActor private static func vector(for ticker: String) -> NSImage? {
        var url = Bundle.main.url(forResource: ticker, withExtension: "svg", subdirectory: "MarketIcons")
        #if WINDOW_TRANSITION_TEST
        if url == nil { url = URL(fileURLWithPath: "Resources/MarketIcons/\(ticker).svg") }
        #endif
        return url.flatMap(NSImage.init(contentsOf:))
    }

    // The QQQ symbol has a specific blue mark. Keep its colours and pixelate it like fetched artwork, only on use.
    @MainActor private static let qqqArtwork: CGImage? = {
        let side = 90
        guard let source = vector(for: "QQQ"),
              let bitmap = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                 bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)
        source.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.makeImage().flatMap { MarketPixelArt.pixelate($0) }
    }()

    @MainActor private static var artworkLayers: [ObjectIdentifier: (image: CGImage, layers: [(color: CGColor, cells: Path)])] = [:]

    @MainActor private static func layers(for image: CGImage) -> [(color: CGColor, cells: Path)] {
        if let cached = artworkLayers[ObjectIdentifier(image)], cached.image === image { return cached.layers }
        let grid = image.width == MarketPixelArt.side && image.height == MarketPixelArt.side ? image : MarketPixelArt.pixelate(image)
        let layers = grid.map(MarketPixelArt.layers(of:))?.map { layer in
            (layer.color, layer.cells.reduce(into: Path()) { $0.addRect(CGRect(origin: $1, size: CGSize(width: 1, height: 1))) })
        } ?? []
        if artworkLayers.count > 32 { artworkLayers.removeAll() }
        artworkLayers[ObjectIdentifier(image)] = (image, layers)
        return layers
    }

    // Rasterize only the selected mark. Reuse its grid across quote updates and surfaces.
    @MainActor private static var generatedMarks: [MarketAsset: Path] = [:]

    @MainActor private static func generatedMark(for asset: MarketAsset) -> Path? {
        guard brandColors[asset.rawValue] != nil else { return nil }
        if let cached = generatedMarks[asset] { return cached }
        // The mark fills the coin's 11 inner cells so each of its pixels is one coin pixel.
        let grid = 11, samples = 8, side = grid * samples
        guard let source = vector(for: asset.rawValue),
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: side * 4, bitsPerPixel: 32),
              let context = NSGraphicsContext(bitmapImageRep: bitmap), let pixels = bitmap.bitmapData else { return nil }
        pixels.initialize(repeating: 0, count: bitmap.bytesPerRow * side)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        source.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        let coverage = (0..<grid * grid).map { cell in
            var total = 0
            for y in (cell / grid * samples)..<((cell / grid + 1) * samples) {
                for x in (cell % grid * samples)..<((cell % grid + 1) * samples) { total += Int(pixels[y * bitmap.bytesPerRow + x * 4 + 3]) }
            }
            return Double(total) / Double(255 * samples * samples)
        }
        // Thin marks such as XRP's would break into dots at half coverage; lower the bar until the shape holds.
        let threshold = [0.45, 0.32, 0.22].first { level in coverage.filter { $0 >= level }.count >= 16 } ?? 0.22
        let rows = (0..<grid).map { row in String((0..<grid).map { coverage[row * grid + $0] >= threshold ? "1" : "0" }) }
        guard rows.contains(where: { $0.contains("1") }) else { return nil }
        let glyph = path(for: rows).applying(CGAffineTransform(translationX: 2, y: 2))
        generatedMarks[asset] = glyph
        return glyph
    }

    private static func path(for rows: [String]) -> Path {
        var path = Path()
        for (y, row) in rows.enumerated() {
            for (x, value) in row.enumerated() where value == "1" {
                path.addRect(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
        return path
    }

    private static let coinPath = path(for: coin)
    private static let presetPaths = marks.mapValues(path(for:))

    @MainActor var body: some View {
        if let artwork = artwork ?? (asset.rawValue == "QQQ" ? Self.qqqArtwork : nil) {
            let layers = Self.layers(for: artwork)
            Canvas { context, rect in
                let unit = min(rect.width, rect.height) / CGFloat(MarketPixelArt.side)
                let scale = CGAffineTransform(scaleX: unit, y: unit)
                for layer in layers { context.fill(layer.cells.applying(scale), with: .color(Color(cgColor: layer.color))) }
            }.frame(width: size, height: size).accessibilityHidden(true)
        } else if let glyph = Self.presetPaths[asset] ?? Self.generatedMark(for: asset) {
            let colors = colors
            Canvas { context, rect in
                let unit = min(rect.width, rect.height) / 15
                let scale = CGAffineTransform(scaleX: unit, y: unit)
                context.fill(Self.coinPath.applying(scale), with: .color(colors.coin))
                context.fill(glyph.applying(scale), with: .color(colors.mark))
            }.frame(width: size, height: size).accessibilityHidden(true)
        } else {
            MarketTickerTag(asset: asset, height: size)
        }
    }
}

/// Plain ticker for contracts without an identified mark; never invent a logo from initials.
struct MarketTickerTag: View {
    let asset: MarketAsset
    let height: CGFloat

    var body: some View {
        Text(asset.rawValue).font(.system(size: height * 0.51, weight: .semibold, design: .monospaced))
            .lineLimit(1).minimumScaleFactor(0.8).truncationMode(.tail)
            .padding(.horizontal, 3).frame(maxWidth: height * 2.3)
            .frame(height: height * 0.78)
            .foregroundStyle(.white)
            .background(Color(hex: 0x374453), in: RoundedRectangle(cornerRadius: 3))
            .accessibilityLabel(asset.rawValue)
    }
}
