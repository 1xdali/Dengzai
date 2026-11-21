import CoreGraphics

/// Turns contract artwork into the 15-cell coin grid the preset marks use: one solid colour per cell,
/// at most four colours, and the same round silhouette, so fetched logos sit beside BTC or ETH as pixel art.
enum MarketPixelArt {
    static let side = 15
    static let coin = [
        "000011111110000", "001111111111100", "011111111111110",
        "011111111111110", "111111111111111", "111111111111111",
        "111111111111111", "111111111111111", "111111111111111",
        "111111111111111", "111111111111111", "011111111111110",
        "011111111111110", "001111111111100", "000011111110000"
    ]
    private static let mask: [Bool] = coin.flatMap { $0.map { $0 == "1" } }

    /// Returns a 15 × 15 image with fully opaque or fully clear cells.
    static func pixelate(_ image: CGImage, colors limit: Int = 4) -> CGImage? {
        let samples = 6, big = side * samples
        guard let source = bitmap(big) else { return nil }
        source.interpolationQuality = .high
        let w = CGFloat(image.width), h = CGFloat(image.height), fit = CGFloat(big) / max(w, h)
        source.draw(image, in: CGRect(x: (CGFloat(big) - w * fit) / 2, y: (CGFloat(big) - h * fit) / 2, width: w * fit, height: h * fit))
        guard let data = source.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: source.bytesPerRow * big)

        // Average each cell in premultiplied space, then un-premultiply so soft edges keep their hue.
        var cells = [RGB?](repeating: nil, count: side * side)
        for row in 0..<side {
            for column in 0..<side where mask[row * side + column] {
                var r = 0, g = 0, b = 0, a = 0
                for y in row * samples..<(row + 1) * samples {
                    for x in column * samples..<(column + 1) * samples {
                        let i = y * source.bytesPerRow + x * 4
                        r += Int(pixels[i]); g += Int(pixels[i + 1]); b += Int(pixels[i + 2]); a += Int(pixels[i + 3])
                    }
                }
                guard a * 2 >= 255 * samples * samples else { continue }
                let alpha = Double(a) / 255
                cells[row * side + column] = RGB(r: Double(r) / alpha, g: Double(g) / alpha, b: Double(b) / alpha)
            }
        }
        let palette = quantize(cells.compactMap { $0 }, limit: limit)
        guard !palette.isEmpty, let output = bitmap(side), let out = output.data else { return nil }
        let target = out.bindMemory(to: UInt8.self, capacity: output.bytesPerRow * side)
        for (index, cell) in cells.enumerated() {
            guard let cell else { continue }
            let colour = palette.min { $0.distance(to: cell) < $1.distance(to: cell) }!
            let i = (index / side) * output.bytesPerRow + (index % side) * 4
            target[i] = colour.byte(colour.r); target[i + 1] = colour.byte(colour.g); target[i + 2] = colour.byte(colour.b); target[i + 3] = 255
        }
        return output.makeImage()
    }

    /// Cells grouped by colour in top-down cell coordinates (bitmap memory starts at the top row).
    static func layers(of image: CGImage) -> [(color: CGColor, cells: [CGPoint])] {
        guard image.width == side, image.height == side, let context = bitmap(side) else { return [] }
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = context.data else { return [] }
        let pixels = data.bindMemory(to: UInt8.self, capacity: context.bytesPerRow * side)
        var groups: [UInt32: [CGPoint]] = [:], order: [UInt32] = []
        for y in 0..<side {
            for x in 0..<side {
                let i = y * context.bytesPerRow + x * 4
                guard pixels[i + 3] > 127 else { continue }
                let key = UInt32(pixels[i]) << 16 | UInt32(pixels[i + 1]) << 8 | UInt32(pixels[i + 2])
                if groups[key] == nil { order.append(key) }
                groups[key, default: []].append(CGPoint(x: x, y: y))
            }
        }
        return order.map { key in
            let color = CGColor(srgbRed: CGFloat(key >> 16 & 0xFF) / 255, green: CGFloat(key >> 8 & 0xFF) / 255,
                                blue: CGFloat(key & 0xFF) / 255, alpha: 1)
            return (color, groups[key]!)
        }
    }

    private static func bitmap(_ side: Int) -> CGContext? {
        CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    struct RGB: Equatable {
        var r: Double, g: Double, b: Double
        func distance(to other: RGB) -> Double {
            // Weighted toward green as the eye is; enough to keep a logo's accent apart from its base.
            let dr = r - other.r, dg = g - other.g, db = b - other.b
            return 0.3 * dr * dr + 0.59 * dg * dg + 0.11 * db * db
        }
        func byte(_ value: Double) -> UInt8 { UInt8(max(0, min(255, value)).rounded()) }
        var luma: Double { 0.3 * r + 0.59 * g + 0.11 * b }
    }

    /// Small deterministic k-means: seeds spread across brightness, then merges colours too close to tell apart.
    static func quantize(_ colours: [RGB], limit: Int) -> [RGB] {
        guard !colours.isEmpty, limit > 0 else { return [] }
        let sorted = colours.sorted { $0.luma < $1.luma }
        let colourCount = sorted.count
        let k = min(limit, colourCount)
        let denominator = 2 * k
        var centres: [RGB] = (0..<k).map { index in
            let midpoint = 2 * index + 1
            let seed = midpoint * colourCount / denominator
            return sorted[seed]
        }
        for _ in 0..<8 {
            var sums = [RGB](repeating: RGB(r: 0, g: 0, b: 0), count: centres.count)
            var counts = [Int](repeating: 0, count: centres.count)
            for colour in colours {
                let nearest = centres.indices.min { centres[$0].distance(to: colour) < centres[$1].distance(to: colour) }!
                sums[nearest].r += colour.r; sums[nearest].g += colour.g; sums[nearest].b += colour.b; counts[nearest] += 1
            }
            centres = sums.indices.compactMap { index -> RGB? in
                guard counts[index] > 0 else { return nil }
                let count = Double(counts[index])
                let sum = sums[index]
                return RGB(r: sum.r / count, g: sum.g / count, b: sum.b / count)
            }
        }
        var merged: [RGB] = []
        for centre in centres where !merged.contains(where: { $0.distance(to: centre) < 18 * 18 }) { merged.append(centre) }
        return merged
    }
}
