import AppKit
import Foundation

/// The logo TradingView shows beside a Binance perpetual. Used first so a pair looks the same as on the chart;
/// only the configured contracts are looked up, never the browsing list.
enum TradingViewMarketArtwork {
    static let searchHost = "symbol-search.tradingview.com"
    static let logoHost = "s3-symbol-logo.tradingview.com"
    private static let limit = 256 * 1024

    static func load(_ asset: MarketAsset, session: URLSession) async -> CGImage? {
        guard let id = await logoID(for: asset, session: session), !Task.isCancelled, let url = logoURL(id),
              let data = await fetch(url, host: logoHost, session: session), !Task.isCancelled else { return nil }
        return await MainActor.run { rasterize(data) }.flatMap { MarketPixelArt.pixelate($0) }
    }

    static func searchURL(for asset: MarketAsset) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = searchHost
        components.path = "/symbol_search/v3/"
        components.queryItems = [.init(name: "text", value: searchText(for: asset)), .init(name: "exchange", value: "BINANCE"),
                                 .init(name: "domain", value: "production"), .init(name: "lang", value: "en")]
        return components.url
    }

    static func logoURL(_ id: String) -> URL? {
        // Logo ids look like `spacex` or `crypto/XTVCBTC`; anything else is not trusted into a URL path.
        guard id.range(of: "^[A-Za-z0-9-]+(/[A-Za-z0-9-]+)?$", options: .regularExpression) != nil else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = logoHost
        // The plain 18 pt file is TradingView's small-size mark (e.g. Micron's M rather than its wordmark),
        // which survives the 15-cell grid; the `--big` file is often a wide wordmark.
        components.path = "/\(id).svg"
        return components.url
    }

    /// Binance's Chinese-named contracts are listed by TradingView under a pinyin ticker (我踏马来了 → WOTAMALAILIAO)
    /// that cannot be derived, so those are searched by name and matched on the `我踏马来了 (…)` description.
    static func searchText(for asset: MarketAsset) -> String {
        asset.rawValue.allSatisfy(\.isASCII) ? asset.symbol + ".P" : asset.rawValue
    }

    static func decodeLogoID(_ data: Data, for asset: MarketAsset) -> String? {
        struct Response: Decodable {
            struct Symbol: Decodable {
                struct Logo: Decodable { let logoid: String? }
                let symbol: String?
                let type: String?
                let description: String?
                let logoid: String?
                let logo: Logo?
                let baseLogo: String?
                enum CodingKeys: String, CodingKey { case symbol, type, description, logoid, logo, baseLogo = "base-currency-logoid" }
            }
            let symbols: [Symbol]
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        // Search highlights the matched text with <em> tags.
        func plain(_ text: String?) -> String { (text ?? "").replacingOccurrences(of: "<em>", with: "").replacingOccurrences(of: "</em>", with: "") }
        let ascii = asset.rawValue.allSatisfy(\.isASCII)
        let match = response.symbols.first { item in
            guard item.type == "swap" else { return false }
            if ascii { return plain(item.symbol) == asset.symbol + ".P" }
            return plain(item.symbol).hasSuffix("USDT.P") && plain(item.description).hasPrefix(asset.rawValue + " (")
        }
        return match.flatMap { $0.logo?.logoid ?? $0.logoid ?? $0.baseLogo }
    }
    private static func logoID(for asset: MarketAsset, session: URLSession) async -> String? {
        guard let url = searchURL(for: asset) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 8)
        // The search service answers only requests that come from TradingView's own pages.
        request.setValue("https://www.tradingview.com", forHTTPHeaderField: "Origin")
        request.setValue("https://www.tradingview.com/", forHTTPHeaderField: "Referer")
        guard let data = await fetch(request, host: searchHost, session: session) else { return nil }
        return decodeLogoID(data, for: asset)
    }

    private static func fetch(_ url: URL, host: String, session: URLSession) async -> Data? {
        await fetch(URLRequest(url: url, timeoutInterval: 8), host: host, session: session)
    }

    private static func fetch(_ request: URLRequest, host: String, session: URLSession) async -> Data? {
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url?.host == host,
                  response.expectedContentLength <= limit else { return nil }
            var data = Data()
            for try await byte in bytes {
                guard data.count < limit else { return nil }
                data.append(byte)
            }
            return data
        } catch { return nil }
    }

    @MainActor static func rasterize(_ svg: Data) -> CGImage? {
        let side = 90
        guard let image = NSImage(data: svg), image.size.width > 0,
              let bitmap = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                     space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)
        image.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.makeImage()
    }
}
