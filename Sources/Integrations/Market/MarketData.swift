import Foundation

enum MarketAsset: String, CaseIterable, Identifiable, Codable, Sendable {
    case btc = "BTC", eth = "ETH", hype = "HYPE", xau = "XAU"
    var id: String { rawValue }
    var symbol: String { rawValue + "USDT" }
    var name: String { self == .xau ? "黄金" : rawValue }
    var precision: Int { self == .hype ? 3 : 2 }
    func shifted(by offset: Int) -> MarketAsset {
        let assets = Self.allCases
        let index = assets.firstIndex(of: self)!
        return assets[((index + offset) % assets.count + assets.count) % assets.count]
    }
}

struct MarketQuote: Equatable, Sendable {
    let price: Double
    let changePercent: Double
    let time: Date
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
    func stream(receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws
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
              let asset = MarketAsset.allCases.first(where: { $0.symbol == symbol }),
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

    static var streamURL: URL {
        let streams = MarketAsset.allCases.map { $0.symbol.lowercased() + "@ticker" }.joined(separator: "/")
        return URL(string: "wss://fstream.binance.com/market/stream?streams=" + streams)!
    }
    func stream(receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        let socket = session.webSocketTask(with: Self.streamURL)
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
                if let (asset, quote) = try Self.decodeStreamEvent(data) { receive(asset, quote) }
            }
            try Task.checkCancellation()
        }, onCancel: { socket.cancel(with: .goingAway, reason: nil) })
    }
}

enum MarketFormat {
    static func price(_ value: Double, asset: MarketAsset) -> String {
        value.formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(asset.precision)))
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
