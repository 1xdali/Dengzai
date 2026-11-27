import Foundation
import Combine
import CoreGraphics

enum MarketConnection: Equatable {
    case paused, connecting, live, reconnecting, delayed, limited
    var label: String {
        switch self {
        case .paused: return L("已暂停")
        case .connecting: return L("连接中")
        case .live: return L("实时")
        case .reconnecting: return L("重连中")
        case .delayed: return L("更新延迟")
        case .limited: return L("限流暂停")
        }
    }
}

/// One stream for the contracts shown on the active surface.
@MainActor final class MarketStore: ObservableObject {
    static let maxClockAssets = 6
    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: "enabled"); if enabled != oldValue { restart() } } }
    @Published var networkAllowed: Bool {
        didSet {
            guard networkAllowed != oldValue else { return }
            defaults.set(networkAllowed, forKey: "networkAllowed")
            if !networkAllowed {
                catalogRequest?.task.cancel()
                catalogRequest = nil
                priceRequest?.task.cancel()
                priceRequest = nil
                lastLookup = nil
            }
            syncArtwork()
            restart()
        }
    }
    @Published private(set) var clockAssets: [MarketAsset]
    @Published var asset: MarketAsset {
        didSet {
            defaults.set(asset.rawValue, forKey: "asset")
            quote = quotes[asset]
            lastReceived = received[asset]
            refreshFreshness()
        }
    }
    var companionAsset: MarketAsset = .btc {
        didSet {
            guard oldValue != companionAsset else { return }
            pruneQuotes()
            syncArtwork()
            if visible && overrideEnabled { restart() }
        }
    }
    @Published private(set) var artworks: [MarketAsset: CGImage] = [:]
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
    private var artworkTasks: [MarketAsset: (id: UUID, task: Task<Void, Never>)] = [:]
    private var artworkAttempted: Set<MarketAsset> = []
    private var catalog: [MarketAsset] = []
    private var catalogFetchedAt = Date.distantPast
    private var catalogRequest: (id: UUID, task: Task<[MarketAsset], Error>)?
    private var priceRequest: (id: UUID, asset: MarketAsset, task: Task<MarketQuote, Error>)?
    private var lastLookup: (asset: MarketAsset, quote: MarketQuote)?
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
        let saved = Self.normalizedAssets((defaults.stringArray(forKey: "clockAssets") ?? []).compactMap(MarketAsset.init(rawValue:)))
        clockAssets = saved.isEmpty ? MarketAsset.presets : saved
        nextConnectionAt = Date(timeIntervalSince1970: defaults.double(forKey: "nextConnectAfter"))
        limitedUntil = Date(timeIntervalSince1970: defaults.double(forKey: "limitedUntil"))
        syncArtwork()
    }
    deinit {
        task?.cancel()
        freshnessTask?.cancel()
        artworkTasks.values.forEach { $0.task.cancel() }
        catalogRequest?.task.cancel()
        priceRequest?.task.cancel()
    }
    func step(_ offset: Int) {
        let index = clockAssets.firstIndex(of: asset) ?? 0
        let count = clockAssets.count
        asset = clockAssets[(index + offset % count + count) % count]
    }
    func setClockAssets(_ assets: [MarketAsset]) {
        let next = Self.normalizedAssets(assets)
        guard !next.isEmpty, next != clockAssets else { return }
        let changedSubscription = Set(next) != Set(clockAssets)
        clockAssets = next
        defaults.set(next.map(\.rawValue), forKey: "clockAssets")
        if !next.contains(asset) { asset = next[0] }
        pruneQuotes()
        syncArtwork()
        if visible && !overrideEnabled && changedSubscription { restart() }
    }
    private static func normalizedAssets(_ assets: [MarketAsset]) -> [MarketAsset] {
        var seen = Set<MarketAsset>()
        return Array(assets.filter { seen.insert($0).inserted }.prefix(maxClockAssets))
    }
    private func syncArtwork() {
        let selected = Set(clockAssets + [companionAsset]).subtracting(MarketAsset.catalogShortcuts)
        let retained = artworks.filter { selected.contains($0.key) }
        if retained.count != artworks.count { artworks = retained }
        artworkAttempted.formIntersection(selected)
        for asset in Array(artworkTasks.keys) where !networkAllowed || !selected.contains(asset) {
            artworkTasks.removeValue(forKey: asset)?.task.cancel()
        }
        guard networkAllowed else { return }
        for asset in selected where artworks[asset] == nil && artworkTasks[asset] == nil && !artworkAttempted.contains(asset) {
            let id = UUID()
            let task = Task { [weak self, provider] in
                let image = await provider.artwork(for: asset)
                guard let self, self.artworkTasks[asset]?.id == id else { return }
                self.artworkTasks[asset] = nil
                self.artworkAttempted.insert(asset)
                if let image { self.artworks[asset] = image }
            }
            artworkTasks[asset] = (id, task)
        }
    }

    private func pruneQuotes() {
        let retained = Set(clockAssets + [companionAsset])
        let next = quotes.filter { retained.contains($0.key) }
        if next.count != quotes.count { quotes = next }
        received = received.filter { retained.contains($0.key) }
        let delayed = delayedAssets.intersection(retained)
        if delayedAssets != delayed { delayedAssets = delayed }
    }

    func loadContracts() async throws -> [MarketAsset] {
        try Task.checkCancellation()
        guard networkAllowed else { throw CancellationError() }
        let now = Date()
        if now.timeIntervalSince(catalogFetchedAt) < 6 * 3600 { return catalog }
        if catalogRequest == nil {
            let nextLookup = Date(timeIntervalSince1970: defaults.double(forKey: "nextCatalogLookup"))
            guard max(limitedUntil, nextLookup) <= now else { throw MarketDataError.unavailable(429) }
            defaults.set(now.addingTimeInterval(15).timeIntervalSince1970, forKey: "nextCatalogLookup")
            let id = UUID()
            let request = Task { [weak self, provider] in
                defer {
                    if self?.catalogRequest?.id == id { self?.catalogRequest = nil }
                }
                do {
                    try Task.checkCancellation()
                    let contracts = try await provider.contracts()
                    try Task.checkCancellation()
                    guard let self, self.catalogRequest?.id == id else { throw CancellationError() }
                    self.catalog = contracts
                    self.catalogFetchedAt = Date()
                    return contracts
                } catch {
                    if case MarketDataError.throttled(_, let until) = error { self?.recordCooldown(until) }
                    throw error
                }
            }
            catalogRequest = (id, request)
        }
        guard let request = catalogRequest else { throw CancellationError() }
        let contracts = try await request.task.value
        try Task.checkCancellation()
        guard networkAllowed else { throw CancellationError() }
        return contracts
    }

    /// Reuse a fresh stream value; otherwise request only the specified contract, without altering the UI subscription.
    func priceForQuery(_ asset: MarketAsset) async throws -> MarketQuote {
        guard networkAllowed else { throw CancellationError() }
        let now = Date()
        if let quote = quotes[asset], quote.isFresh(at: now) { return quote }
        if let lastLookup, lastLookup.asset == asset, lastLookup.quote.isFresh(at: now) { return lastLookup.quote }
        if let priceRequest {
            guard priceRequest.asset == asset else { throw MarketDataError.unavailable(429) }
            return try await priceRequest.task.value
        }
        let nextLookup = Date(timeIntervalSince1970: defaults.double(forKey: "nextPriceLookup"))
        guard max(limitedUntil, nextLookup) <= now else { throw MarketDataError.unavailable(429) }
        defaults.set(now.addingTimeInterval(3).timeIntervalSince1970, forKey: "nextPriceLookup")
        let id = UUID()
        let request = Task { [weak self, provider] in
            defer { if self?.priceRequest?.id == id { self?.priceRequest = nil } }
            do {
                let quote = try await provider.price(for: asset)
                try Task.checkCancellation()
                guard let self, self.networkAllowed else { throw CancellationError() }
                self.lastLookup = (asset, quote)
                return quote
            } catch {
                if case MarketDataError.throttled(_, let until) = error { self?.recordCooldown(until) }
                throw error
            }
        }
        priceRequest = (id, asset, request)
        return try await request.value
    }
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
    private func recordCooldown(_ until: Date) {
        limitedUntil = max(limitedUntil, until)
        defaults.set(limitedUntil.timeIntervalSince1970, forKey: "limitedUntil")
        reserve(until: until)
    }
    private var visibleAssets: [MarketAsset] { overrideEnabled ? [companionAsset] : clockAssets }
    private var focusedAsset: MarketAsset {
        if overrideEnabled { return companionAsset }
        return clockAssets.contains(asset) ? asset : clockAssets[0]
    }
    private func restart() {
        task?.cancel(); task = nil
        freshnessTask?.cancel(); freshnessTask = nil
        generation = UUID()
        guard networkAllowed && visible && (enabled || overrideEnabled) else { connection = .paused; return }
        connection = limitedUntil > Date() ? .limited : .connecting
        let token = generation, provider = provider, subscribed = visibleAssets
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
                    try await provider.stream(assets: subscribed) { [weak self] asset, quote in
                        Task { @MainActor [weak self] in
                            guard let self, self.generation == token, subscribed.contains(asset) else { return }
                            self.receive(asset, quote)
                        }
                    }
                } catch {
                    guard let self else { return }
                    // A retiring connection can still receive a limit response.
                    // Preserve that shared cooldown even after a surface switch.
                    if case MarketDataError.throttled(_, let until) = error {
                        self.recordCooldown(until)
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
        let fresh = received[focusedAsset] != nil && !delayed.contains(focusedAsset)
        let state: MarketConnection = fresh ? .live : .delayed
        if connection != state { connection = state }
    }
    private func receive(_ asset: MarketAsset, _ next: MarketQuote) {
        guard quotes[asset] == nil || next.time >= quotes[asset]!.time else { return }
        if quotes[asset] != next { quotes[asset] = next }
        received[asset] = Date()
        if delayedAssets.contains(asset) { delayedAssets.remove(asset) }
        if asset == self.asset {
            if quote != next { quote = next }
            lastReceived = received[asset]
        }
        let state: MarketConnection = received[focusedAsset] != nil && !delayedAssets.contains(focusedAsset) ? .live : .delayed
        if connection != state { connection = state }
    }
}
