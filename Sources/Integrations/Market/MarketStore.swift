import Foundation
import Combine

enum MarketConnection: Equatable {
    case paused, connecting, live, reconnecting, delayed, limited
    var label: String {
        switch self {
        case .paused: return "已暂停"
        case .connecting: return "连接中"
        case .live: return "实时"
        case .reconnecting: return "重连中"
        case .delayed: return "更新延迟"
        case .limited: return "限流暂停"
        }
    }
}

/// A single multiplexed stream for four contracts. Selection is local only.
@MainActor final class MarketStore: ObservableObject {
    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: "enabled"); if enabled != oldValue { restart() } } }
    @Published var networkAllowed: Bool {
        didSet {
            guard networkAllowed != oldValue else { return }
            defaults.set(networkAllowed, forKey: "networkAllowed")
            restart()
        }
    }
    @Published var asset: MarketAsset {
        didSet {
            defaults.set(asset.rawValue, forKey: "asset")
            quote = quotes[asset]
            lastReceived = received[asset]
            refreshFreshness()
        }
    }
    @Published private(set) var companionQuote:MarketQuote?
    var companionAsset:MarketAsset = .btc {
        didSet { guard oldValue != companionAsset else { return };companionQuote=quotes[companionAsset] }
    }
    @Published private(set) var btcQuote: MarketQuote?
    @Published private(set) var quote: MarketQuote?
    @Published private(set) var connection: MarketConnection = .paused
    @Published private(set) var lastReceived: Date?
    @Published private(set) var nextConnectionAt: Date
    private let defaults: UserDefaults
    private let provider: any MarketDataProviding
    private var limitedUntil: Date
    private var visible = false
    private var overrideEnabled = false
    private var task: Task<Void, Never>?
    private var freshnessTask: Task<Void, Never>?
    private var generation = UUID()
    @Published private(set) var quotes: [MarketAsset: MarketQuote] = [:]
    @Published private(set) var delayedAssets: Set<MarketAsset> = []
    private var received: [MarketAsset: Date] = [:]

    var staleAssets: Set<MarketAsset> {
        switch connection {
        case .live, .delayed: return delayedAssets
        default: return Set(quotes.keys)
        }
    }

    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.Markets")!, provider: any MarketDataProviding = BinanceMarketData()) {
        self.defaults = defaults; self.provider = provider
        enabled = defaults.object(forKey: "enabled") as? Bool ?? true
        networkAllowed = defaults.object(forKey: "networkAllowed") as? Bool ?? true
        asset = MarketAsset(rawValue: defaults.string(forKey: "asset") ?? "") ?? .btc
        nextConnectionAt = Date(timeIntervalSince1970: defaults.double(forKey: "nextConnectAfter"))
        limitedUntil = Date(timeIntervalSince1970: defaults.double(forKey: "limitedUntil"))
    }
    deinit { task?.cancel(); freshnessTask?.cancel() }
    func step(_ offset: Int) { asset = asset.shifted(by: offset) }
    func setVisible(_ value: Bool, overrideEnabled: Bool = false) {
        guard visible != value || self.overrideEnabled != overrideEnabled else { return }
        self.overrideEnabled = overrideEnabled
        visible = value
        restart()
    }
    /// Manual retry never clears the connection budget or server cooldown.
    func retry() { restart() }
    private func reserve(until date: Date) {
        nextConnectionAt = max(nextConnectionAt, date)
        defaults.set(nextConnectionAt.timeIntervalSince1970, forKey: "nextConnectAfter")
    }
    private func restart() {
        task?.cancel(); task = nil
        freshnessTask?.cancel(); freshnessTask = nil
        generation = UUID()
        guard networkAllowed && visible && (enabled || overrideEnabled) else { connection = .paused; return }
        connection = limitedUntil > Date() ? .limited : .connecting
        let token = generation, provider = provider
        task = Task { [weak self] in
            var attempt = 0
            while !Task.isCancelled {
                guard self?.generation == token, let wait = self?.nextConnectionAt.timeIntervalSinceNow else { return }
                if wait > 0 {
                    // Chunk long server cooldowns without shortening the deadline.
                    do { try await Task.sleep(nanoseconds: UInt64(min(60, wait) * 1_000_000_000)) }
                    catch { return }
                    continue
                }
                self?.reserve(until: Date().addingTimeInterval(MarketRetryPolicy.minimumSpacing))
                self?.connection = .connecting
                let started = Date()
                do {
                    try await provider.stream { [weak self] asset, quote in
                        Task { @MainActor [weak self] in
                            guard let self, self.generation == token else { return }
                            self.receive(asset, quote)
                        }
                    }
                } catch {
                    guard let self else { return }
                    // A retiring connection can still receive a limit response.
                    // Preserve that shared cooldown even after a surface switch.
                    if case MarketDataError.throttled(_, let until) = error {
                        self.limitedUntil = max(self.limitedUntil, until)
                        self.defaults.set(self.limitedUntil.timeIntervalSince1970, forKey: "limitedUntil")
                        self.reserve(until: until)
                    }
                    guard self.generation == token, !Task.isCancelled else { return }
                    if case MarketDataError.throttled = error {
                        self.connection = .limited
                    } else {
                        self.connection = .reconnecting
                        if Date().timeIntervalSince(started) > 30 { attempt = 0 }
                        self.reserve(until: Date().addingTimeInterval(MarketRetryPolicy.delay(attempt: attempt)))
                    }
                }
                attempt = min(attempt + 1, 5)
            }
        }
        freshnessTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 10_000_000_000) } catch { return }
                guard let self, self.generation == token else { return }
                self.refreshFreshness()
            }
        }
    }
    func refreshFreshness(at now: Date = Date()) {
        let delayed = Set(received.keys.filter { asset in
            received[asset].map { now.timeIntervalSince($0) > 20 } ?? false
        })
        if delayedAssets != delayed { delayedAssets = delayed }
        guard connection == .live || connection == .delayed else { return }
        let fresh = lastReceived != nil && !delayed.contains(asset)
        let state: MarketConnection = fresh ? .live : .delayed
        if connection != state { connection = state }
    }
    private func receive(_ asset: MarketAsset, _ next: MarketQuote) {
        guard quotes[asset] == nil || next.time >= quotes[asset]!.time else { return }
        if quotes[asset] != next { quotes[asset] = next }
        received[asset] = Date()
        if delayedAssets.contains(asset) { delayedAssets.remove(asset) }
        if asset == .btc, btcQuote != next { btcQuote = next }
        if asset == companionAsset,companionQuote != next { companionQuote=next }
        if asset == self.asset {
            if quote != next { quote = next }
            lastReceived = received[asset]
        }
        let state: MarketConnection = lastReceived != nil && !delayedAssets.contains(self.asset) ? .live : .delayed
        if connection != state { connection = state }
    }
}
