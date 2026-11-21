import Foundation
import ImageIO

/// Binance's published asset imagery. Index entries contain only paths on the official CDN.
enum BinanceMarketArtwork {
    static let host = "bin.bnbstatic.com"
    private static let paths: [String: String] = {
        var url = Bundle.main.url(forResource: "BinanceAssets", withExtension: "json", subdirectory: "MarketIcons")
        #if WINDOW_TRANSITION_TEST
        if url == nil { url = URL(fileURLWithPath: "Resources/MarketIcons/BinanceAssets.json") }
        #endif
        guard let url, let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }()

    static func url(for asset: MarketAsset) -> URL? {
        guard !MarketAsset.catalogShortcuts.contains(asset), let path = paths[asset.rawValue] else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        return components.url
    }

    static func load(_ asset: MarketAsset, session: URLSession) async -> CGImage? {
        guard let url = url(for: asset) else { return nil }
        let limit = 256 * 1024
        do {
            let (bytes, response) = try await session.bytes(for: URLRequest(url: url, timeoutInterval: 8))
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url?.host == host,
                  response.expectedContentLength <= limit else { return nil }
            var data = Data()
            for try await byte in bytes {
                guard data.count < limit else { return nil }
                data.append(byte)
            }
            return pixelImage(data)
        } catch { return nil }
    }

    static func pixelImage(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let metadata = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = metadata[kCGImagePropertyPixelWidth] as? Int, (1...1024).contains(width),
              let height = metadata[kCGImagePropertyPixelHeight] as? Int, (1...1024).contains(height),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return MarketPixelArt.pixelate(image)
    }
}
