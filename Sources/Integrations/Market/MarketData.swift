import Foundation
import CoreGraphics

struct MarketAsset: RawRepresentable, Hashable, Identifiable, Codable, Sendable {
    let rawValue: String
    static let btc = MarketAsset(rawValue: "BTC")!
    static let eth = MarketAsset(rawValue: "ETH")!
    static let hype = MarketAsset(rawValue: "HYPE")!
    static let xau = MarketAsset(rawValue: "XAU")!
    static let sol = MarketAsset(rawValue: "SOL")!
    static let presets: [MarketAsset] = [.btc, .eth, .hype, .xau]

    static let catalogShortcuts = presets + [.sol]

    init?(rawValue: String) {
        guard (1...24).contains(rawValue.count), rawValue == rawValue.uppercased(),
              rawValue.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) || $0 == "_" }) else { return nil }
        self.rawValue = rawValue
    }
    init?(symbol: String) {
        guard symbol.hasSuffix("USDT") else { return nil }
        self.init(rawValue: String(symbol.dropLast(4)))
    }
    var id: String { rawValue }
    var symbol: String { rawValue + "USDT" }
    var name: String { self == .xau ? L("黄金") : rawValue }
    var iconLabel: String { String(rawValue.prefix(1)) }
    var precision: Int { self == .hype ? 3 : 2 }
}

struct MarketQuote: Equatable, Sendable {
    let price: Double
    let changePercent: Double
    let time: Date
    func isFresh(at now: Date) -> Bool { now.timeIntervalSince(time) <= 20 }
}

enum MarketDataError: Error {
    case invalidResponse, unavailable(Int)
    case throttled(status: Int, until: Date)
}

struct MarketRetryPolicy {
    static let minimumSpacing: TimeInterval = 10
    static func delay(attempt: Int) -> TimeInterval { min(300, 10 * pow(2, Double(min(5, max(0, attempt))))) }
    static func cooldown(status: Int, retryAfter: String?, now: Date = Date()) -> Date {
        let fallback: TimeInterval = status == 418 ? 1800 : 120
        return now.addingTimeInterval(max(fallback, HTTPRetryAfter.delay(retryAfter, fallback: fallback, now: now)))
    }
}

protocol MarketDataProviding: Sendable {
    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws
    func contracts() async throws -> [MarketAsset]
    func price(for asset: MarketAsset) async throws -> MarketQuote
    func artwork(for asset: MarketAsset) async -> CGImage?
}

extension MarketDataProviding {
    func contracts() async throws -> [MarketAsset] { MarketAsset.presets }
    func price(for asset: MarketAsset) async throws -> MarketQuote { throw MarketDataError.invalidResponse }
    func artwork(for asset: MarketAsset) async -> CGImage? { nil }
}

/// Public USD-M futures data only. No credentials, private endpoints or orders.
struct BinanceMarketData: MarketDataProviding {
    let session: URLSession
    init(session: URLSession = .shared) { self.session = session }

    private static func quote(_ json: [String: Any]) -> MarketQuote? {
        guard let price = number(json["c"]), price > 0,
              let change = number(json["P"]),
              let time = number(json["E"]), time > 0,
              time / 1000 <= Date().timeIntervalSince1970 + 300 else { return nil }
        return MarketQuote(price: price, changePercent: change, time: Date(timeIntervalSince1970: time / 1000))
    }
    static func decodeStreamEvent(_ data: Data) throws -> (MarketAsset, MarketQuote)? {
        guard let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw MarketDataError.invalidResponse }
        let json = envelope["data"] as? [String: Any] ?? envelope
        guard let symbol = json["s"] as? String,
              let asset = MarketAsset(symbol: symbol),
              json["e"] as? String == "24hrTicker", let quote = quote(json) else { return nil }
        return (asset, quote)
    }
    static func decodeEvent(_ data: Data, asset: MarketAsset) throws -> MarketQuote? {
        guard let (receivedAsset, quote) = try decodeStreamEvent(data), receivedAsset == asset else { return nil }
        return quote
    }
    private static func number(_ value: Any?) -> Double? {
        let value = (value as? String).flatMap(Double.init) ?? (value as? NSNumber)?.doubleValue
        guard let value, value.isFinite else { return nil }
        return value
    }

    static let streamEndpoint = URL(string: "wss://fstream.binance.com/market/stream")!
    static let catalogEndpoint = URL(string: "https://fapi.binance.com/fapi/v1/exchangeInfo")!
    static let tickerEndpoint = URL(string: "https://fapi.binance.com/fapi/v1/ticker/24hr")!

    static func decodeTicker(_ data: Data, asset: MarketAsset, now: Date = Date()) throws -> MarketQuote {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["symbol"] as? String == asset.symbol,
              let price = number(json["lastPrice"]), price > 0, let change = number(json["priceChangePercent"]),
              let close = number(json["closeTime"]), close > 0, close / 1000 <= now.timeIntervalSince1970 + 300 else {
            throw MarketDataError.invalidResponse
        }
        return MarketQuote(price: price, changePercent: change, time: Date(timeIntervalSince1970: close / 1000))
    }

    func price(for asset: MarketAsset) async throws -> MarketQuote {
        var url = URLComponents(url: Self.tickerEndpoint, resolvingAgainstBaseURL: false)!
        url.queryItems = [URLQueryItem(name: "symbol", value: asset.symbol)]
        let request = URLRequest(url: url.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw MarketDataError.invalidResponse }
        if http.statusCode == 429 || http.statusCode == 418 {
            throw MarketDataError.throttled(status: http.statusCode, until: MarketRetryPolicy.cooldown(status: http.statusCode, retryAfter: http.value(forHTTPHeaderField: "Retry-After")))
        }
        guard http.statusCode == 200 else { throw MarketDataError.unavailable(http.statusCode) }
        return try Self.decodeTicker(data, asset: asset)
    }

    static func streamURL(assets: [MarketAsset]) -> URL {
        var url = URLComponents(url: streamEndpoint, resolvingAgainstBaseURL: false)!
        url.queryItems = [URLQueryItem(name: "streams", value: assets.map { $0.symbol.lowercased() + "@ticker" }.joined(separator: "/"))]
        return url.url!
    }

    static func decodeContracts(_ data: Data) throws -> [MarketAsset] {
        struct Catalog: Decodable {
            struct Contract: Decodable { let symbol, status, contractType, quoteAsset: String }
            let symbols: [Contract]
        }
        let catalog = try JSONDecoder().decode(Catalog.self, from: data)
        let assets = catalog.symbols.compactMap { item -> MarketAsset? in
            guard item.status == "TRADING", item.quoteAsset == "USDT",
                  item.contractType == "PERPETUAL" || item.contractType == "TRADIFI_PERPETUAL" else { return nil }
            return MarketAsset(symbol: item.symbol)
        }
        return Set(assets).sorted { $0.rawValue < $1.rawValue }
    }

    func artwork(for asset: MarketAsset) async -> CGImage? {
        guard !Task.isCancelled else { return nil }
        if let image = await TradingViewMarketArtwork.load(asset, session: session) { return image }
        guard !Task.isCancelled else { return nil }
        return await BinanceMarketArtwork.load(asset, session: session)
    }

    func contracts() async throws -> [MarketAsset] {
        let request = URLRequest(url: Self.catalogEndpoint, timeoutInterval: 12)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw MarketDataError.invalidResponse }
        if http.statusCode == 429 || http.statusCode == 418 {
            throw MarketDataError.throttled(status: http.statusCode, until: MarketRetryPolicy.cooldown(status: http.statusCode, retryAfter: http.value(forHTTPHeaderField: "Retry-After")))
        }
        guard http.statusCode == 200 else { throw MarketDataError.unavailable(http.statusCode) }
        return try Self.decodeContracts(data)
    }

    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        let subscribed = Set(assets)
        let socket = session.webSocketTask(with: Self.streamURL(assets: assets))
        socket.maximumMessageSize = 64 * 1024
        try await withTaskCancellationHandler(operation: {
            socket.resume()
            // Pings also break a stalled receive when connectivity is lost.
            let heartbeat = Task {
                while !Task.isCancelled {
                    do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { return }
                    socket.sendPing { error in
                        if error != nil { socket.cancel(with: .goingAway, reason: nil) }
                    }
                }
            }
            defer { heartbeat.cancel(); socket.cancel(with: .goingAway, reason: nil) }
            while !Task.isCancelled {
                let message: URLSessionWebSocketTask.Message
                do { message = try await socket.receive() }
                catch {
                    if let http = socket.response as? HTTPURLResponse, http.statusCode == 429 || http.statusCode == 418 {
                        throw MarketDataError.throttled(status: http.statusCode, until: MarketRetryPolicy.cooldown(status: http.statusCode, retryAfter: http.value(forHTTPHeaderField: "Retry-After")))
                    }
                    throw error
                }
                let data: Data
                switch message {
                case .data(let value): data = value
                case .string(let value): data = Data(value.utf8)
                @unknown default: continue
                }
                if let (asset, quote) = try Self.decodeStreamEvent(data), subscribed.contains(asset) { receive(asset, quote) }
            }
            try Task.checkCancellation()
        }, onCancel: { socket.cancel(with: .goingAway, reason: nil) })
    }
}

enum MarketFormat {
    static func price(_ value: Double, asset: MarketAsset) -> String {
        guard value.isFinite else { return "—" }
        let precision = MarketAsset.presets.contains(asset) || value >= 1
            ? asset.precision : min(12, max(3, 2 - Int(floor(log10(max(value, 0.000000000001))))))
        return value.formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(precision)))
    }
    static func change(_ value: Double) -> String {
        String(format: "%@%.2f%%", locale: Locale(identifier: "en_US_POSIX"), value > 0 ? "+" : "", value == 0 ? 0 : value)
    }
}


struct MarketPriceSample: Equatable {
    let asset: MarketAsset
    let price: Double?
}

enum MarketPriceDirection { case unchanged, up, down }

/// Compare only consecutive prices of the same contract, never its 24h change.
struct MarketPriceTracker {
    private var previous: MarketPriceSample?
    mutating func update(_ sample: MarketPriceSample) -> MarketPriceDirection {
        defer { previous = sample }
        guard let price = sample.price, price.isFinite, price > 0,
              let previous, previous.asset == sample.asset,
              let old = previous.price, old.isFinite, old > 0 else { return .unchanged }
        return price == old ? .unchanged : price > old ? .up : .down
    }
}
