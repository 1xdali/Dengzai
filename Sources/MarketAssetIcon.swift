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
            if let url, let image = NSImage(contentsOf: url) { result[asset] = image }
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
