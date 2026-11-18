import SwiftUI
import AppKit

private enum MarketIconImages {
    // Loaded once from bundled files: changing contracts never fetches an icon.
    static let images: [MarketAsset: NSImage] = {
        var result: [MarketAsset: NSImage] = [:]
        for asset in [MarketAsset.btc, .eth, .hype] {
            var url = Bundle.main.url(forResource: asset.rawValue, withExtension: "svg", subdirectory: "MarketIcons")
            #if WINDOW_TRANSITION_TEST
            if url == nil {
                url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                    .appendingPathComponent("Resources/MarketIcons/\(asset.rawValue).svg")
            }
            #endif
            if let url, let source = NSImage(contentsOf: url),
               let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 256, bitsPerPixel: 32),
               let context = NSGraphicsContext(bitmapImageRep: bitmap) {
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = context
                source.draw(in: NSRect(x: 0, y: 0, width: 64, height: 64))
                NSGraphicsContext.restoreGraphicsState()
                let image = NSImage(size: NSSize(width: 64, height: 64))
                image.addRepresentation(bitmap)
                result[asset] = image
            }
        }
        return result
    }()
}

struct MarketAssetIcon: View {
    let asset: MarketAsset
    var size: CGFloat = 15
    var body: some View {
        Group {
            if asset == .xau {
                ZStack {
                    Circle().fill(Color(hex: 0xC99B20))
                    GoldBars().fill(Color(hex: 0xFFF2B5)).padding(size * 0.16)
                }
            } else if let image = MarketIconImages.images[asset] {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
            } else {
                // A missing resource remains identifiable, rather than blank.
                Circle().fill(Color.white.opacity(0.12))
                    .overlay(Text(String(asset.rawValue.prefix(1))).font(.system(size: size * 0.6, weight: .bold)))
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct MonochromeMarketAssetIcon: View {
    let asset: MarketAsset
    let tint: Color
    @MainActor var body: some View {
        Group {
            if let image = Self.symbols[asset] {
                Image(decorative: image, scale: 3).renderingMode(.template).foregroundStyle(tint)
            } else {
                Text(String(asset.rawValue.prefix(1))).font(.system(size: 8, weight: .bold)).foregroundStyle(tint)
            }
        }.frame(width: 12, height: 12).accessibilityHidden(true)
    }

    @MainActor private static let symbols = Dictionary(uniqueKeysWithValues: MarketAsset.allCases.compactMap { asset -> (MarketAsset, CGImage)? in
        let width = 36, height = 36
        guard let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let pixels = bitmap.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        if asset == .xau {
            let bars = GoldBars().path(in: bounds.insetBy(dx: bounds.width * 0.16, dy: bounds.height * 0.16))
            bitmap.translateBy(x: 0, y: bounds.height)
            bitmap.scaleBy(x: 1, y: -1)
            bitmap.setFillColor(NSColor.white.cgColor)
            bitmap.addPath(bars.cgPath)
            bitmap.fillPath()
        } else if let icon = MarketIconImages.images[asset] {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)
            icon.draw(in: bounds)
            NSGraphicsContext.restoreGraphicsState()
        } else { return nil }
        for offset in stride(from: 0, to: width * height * 4, by: 4) {
            let alpha = Double(pixels[offset + 3])
            guard alpha > 0 else { continue }
            let luminance = (0.2126 * Double(pixels[offset]) + 0.7152 * Double(pixels[offset + 1])
                             + 0.0722 * Double(pixels[offset + 2])) / alpha
            let coverage = max(0, min(1, (luminance - 0.75) * 8 + 0.5))
            let value = UInt8((coverage * alpha).rounded())
            for channel in 0..<4 { pixels[offset + channel] = value }
        }
        return bitmap.makeImage().map { (asset, $0) }
    })
}

private struct GoldBars: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for points in [
            [(0.34, 0.12), (0.66, 0.12), (0.78, 0.46), (0.22, 0.46)],
            [(0.12, 0.54), (0.42, 0.54), (0.51, 0.88), (0.02, 0.88)],
            [(0.59, 0.54), (0.88, 0.54), (0.98, 0.88), (0.49, 0.88)]
        ] {
            path.addLines(points.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) })
            path.closeSubpath()
        }
        return path
    }
}
