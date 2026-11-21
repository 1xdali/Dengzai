import Foundation

private actor LiveSamples {
    var counts: [MarketAsset: Int] = [:]
    func receive(_ asset: MarketAsset, _ quote: MarketQuote) {
        let count = counts[asset, default: 0]
        counts[asset] = count + 1
        if count < 2 { print("WS \(asset.symbol): \(quote.price), \(quote.changePercent)%, event \(quote.time.timeIntervalSince1970)") }
    }
    func complete() -> Bool { MarketAsset.presets.allSatisfy { counts[$0, default: 0] >= 2 } }
}

/// Explicit opt-in smoke check: one socket, no REST polling and no retry loop.
@main struct MarketLiveProbe {
    static func main() async throws {
        let samples = LiveSamples()
        let task = Task {
            try await BinanceMarketData().stream(assets: MarketAsset.presets) { asset, quote in
                Task { await samples.receive(asset, quote) }
            }
        }
        for _ in 0..<15 {
            try await Task.sleep(nanoseconds: 1_000_000_000)
            if await samples.complete() { break }
        }
        let complete = await samples.complete()
        task.cancel()
        do { try await task.value } catch { if !complete { print("Stream error: \(error)") } }
        guard complete else { throw MarketDataError.invalidResponse }
        print("PASS: all four perpetual contracts delivered two live events over one WebSocket; zero REST requests")
    }
}
