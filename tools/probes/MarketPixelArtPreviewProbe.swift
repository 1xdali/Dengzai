import AppKit
import SwiftUI

/// Renders every bundled contract mark and any PNG/JPG passed as arguments through the pixel pipeline,
/// at the companion bar (17 pt), settings (15 pt) and clock (12 pt) sizes, on dark and light backgrounds.
@main struct MarketPixelArtPreviewProbe {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        var entries: [(String, MarketAsset, CGImage?)] = ["BTC", "ETH", "HYPE", "XAU", "SOL", "NVDA", "BNB", "XRP", "DOGE", "ADA", "LINK", "DOT", "LTC", "QQQ"]
            .compactMap { MarketAsset(rawValue: $0) }.map { ($0.rawValue, $0, nil) }
        // `--fetch MU SPCX …` goes through the app's real artwork lookup, network included.
        let arguments = Array(CommandLine.arguments.dropFirst())
        if let flag = arguments.firstIndex(of: "--fetch") {
            let provider = BinanceMarketData()
            for symbol in arguments[(flag + 1)...] {
                guard let asset = MarketAsset(rawValue: symbol) else { continue }
                var image: CGImage?
                let done = DispatchSemaphore(value: 0)
                Task.detached { image = await provider.artwork(for: asset); done.signal() }
                while done.wait(timeout: .now()) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
                print(symbol, image.map { "\($0.width)x\($0.height)" } ?? "no artwork")
                entries.append((symbol + "*", asset, image))
            }
        }
        for path in arguments.prefix(while: { $0 != "--fetch" }) {
            let url = URL(fileURLWithPath: path)
            guard let data = try? Data(contentsOf: url), let image = BinanceMarketArtwork.pixelImage(data) else { print("skip \(path)"); continue }
            precondition(image.width == MarketPixelArt.side && image.height == MarketPixelArt.side)
            let name = url.deletingPathExtension().lastPathComponent
            entries.append((name, MarketAsset(rawValue: name) ?? .btc, image))
        }
        let view = VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                HStack(spacing: 14) {
                    Text(entry.0).font(.system(size: 11, design: .monospaced)).frame(width: 54, alignment: .leading)
                    ForEach([17, 15, 12] as [CGFloat], id: \.self) { size in
                        NotchPixelAssetIcon(asset: entry.1, size: size, artwork: entry.2).frame(width: 20)
                    }
                    HStack(spacing: 6) {
                        NotchPixelAssetIcon(asset: entry.1, size: 17, artwork: entry.2)
                        Text("128.45").font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(.white)
                    }.padding(.horizontal, 8).frame(height: 26).background(.black, in: Capsule())
                    NotchPixelAssetIcon(asset: entry.1, size: 60, artwork: entry.2)
                }
            }
        }.padding(16).background(Color(hex: 0xF1F1F2))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage else { fatalError("render failed") }
        let out = URL(fileURLWithPath: ".build/previews/market-pixel-art.png")
        try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: out)
        print(out.path)
    }
}
