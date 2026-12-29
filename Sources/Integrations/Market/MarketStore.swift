import Foundation
import Combine
import CoreGraphics
enum MarketConnection: Equatable {
    case paused, connecting, live, reconnecting, delayed, limited
    var label: String { switch self {
        case .paused: return L("已暂停")
        case .connecting: return L("连接中")
        case .live: return L("实时")
        case .reconnecting: return L("重连中")
        case .delayed: return L("更新延迟")
        case .limited: return L("限流暂停") } } }
@MainActor final class MarketStore: ObservableObject { static let maxClockAssets = 6
    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: "enabled"); if enabled != oldValue { restart() } } }
    @Published var networkAllowed: Bool { didSet { guard networkAllowed != oldValue else { return }
            defaults.set(networkAllowed, forKey: "networkAllowed")
            if !networkAllowed { catalogRequest?.task.cancel()
                catalogRequest = nil }
            syncArtwork()
            restart() } }
    @Published private(set) var clockAssets: [MarketAsset]
    @Published var asset: MarketAsset { didSet { defaults.set(asset.rawValue, forKey: "asset")
            quote = quotes[asset]
            refreshFreshness() } }
    var companionAsset: MarketAsset = .btc { didSet { guard oldValue != companionAsset else { return }
            pruneQuotes(); syncArtwork()
            if visible && overrideEnabled { restart() } } }
    @Published private(set) var artworks: [MarketAsset: CGImage] = [:]
    @Published private(set) var quote: MarketQuote?
    @Published private(set) var connection: MarketConnection = .paused
    @Published private(set) var nextConnectionAt: Date
    private let defaults: UserDefaults
    private let provider: any MarketDataProviding
    private var limitedUntil: Date
    private var visible = false
    private var overrideEnabled = false
    private(set) var awaySuspended = false
    private var task: Task<Void, Never>?
    private var freshnessTask: Task<Void, Never>?
    private var quoteFlushTask: Task<Void, Never>?
    private var pendingQuotes: [MarketAsset: MarketQuote] = [:]
    private var lastQuotePublishAt: [MarketAsset: Date] = [:]
    private var generation = UUID()
    private static var quotePublishInterval: TimeInterval {
        #if UNIT_TEST
        return 0
        #else
        return 1.5
        #endif
    }
    private var streamGeneration = UUID()
    private var artworkTasks: [MarketAsset: (id: UUID, task: Task<Void, Never>)] = [:]
    private var artworkAttempted: Set<MarketAsset> = []
    private var catalog: [MarketAsset] = []
    private var catalogFetchedAt = Date.distantPast
    private var catalogRequest: (id: UUID, task: Task<[MarketAsset], Error>)?
    @Published private(set) var quotes: [MarketAsset: MarketQuote] = [:]
    @Published private(set) var delayedAssets: Set<MarketAsset> = []
    private var received: [MarketAsset: Date] = [:]
    var staleAssets: Set<MarketAsset> { switch connection {
        case .live, .delayed: return delayedAssets
        default: return Set(quotes.keys) } }
    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.Markets")!, provider: any MarketDataProviding = BinanceMarketData()) { self.defaults = defaults; self.provider = provider
        enabled = defaults.object(forKey: "enabled") as? Bool ?? true; networkAllowed = defaults.object(forKey: "networkAllowed") as? Bool ?? true; asset = MarketAsset(rawValue: defaults.string(forKey: "asset") ?? "") ?? .btc
        let saved = Self.normalizedAssets((defaults.stringArray(forKey: "clockAssets") ?? []).compactMap(MarketAsset.init(rawValue:))); clockAssets = saved.isEmpty ? MarketAsset.presets : saved
        let rawLimited = defaults.double(forKey: "limitedUntil")
        let rawNext = defaults.double(forKey: "nextConnectAfter")
        let cooldown = Date(timeIntervalSince1970: rawLimited.isFinite ? rawLimited : 0)
        limitedUntil = cooldown
        nextConnectionAt = max(cooldown, Date(timeIntervalSince1970: rawNext.isFinite ? rawNext : 0))
        syncArtwork() }
    deinit { task?.cancel()
        freshnessTask?.cancel()
        artworkTasks.values.forEach { $0.task.cancel() }
        catalogRequest?.task.cancel() }
    func step(_ offset: Int) { let index = clockAssets.firstIndex(of: asset) ?? 0
        let count = clockAssets.count
        asset = clockAssets[(index + offset % count + count) % count] }
    func setClockAssets(_ assets: [MarketAsset]) { let next = Self.normalizedAssets(assets)
        guard !next.isEmpty, next != clockAssets else { return }; let changedSubscription = Set(next) != Set(clockAssets); clockAssets = next; defaults.set(next.map(\.rawValue), forKey: "clockAssets")
        if !next.contains(asset) { asset = next[0] }
        pruneQuotes(); syncArtwork()
        if visible && !overrideEnabled && changedSubscription { restart() } }
    private static func normalizedAssets(_ assets: [MarketAsset]) -> [MarketAsset] { var seen = Set<MarketAsset>()
        return Array(assets.filter { seen.insert($0).inserted }.prefix(maxClockAssets)) }
    private func syncArtwork() { let selected = Set(clockAssets + [companionAsset]).subtracting(MarketAsset.catalogShortcuts)
        let retained = artworks.filter { selected.contains($0.key) }
        if retained.count != artworks.count { artworks = retained }
        artworkAttempted.formIntersection(selected)
        for asset in Array(artworkTasks.keys) where !networkAllowed || !selected.contains(asset) { artworkTasks.removeValue(forKey: asset)?.task.cancel() }
        guard networkAllowed else { return }
        for asset in selected where artworks[asset] == nil && artworkTasks[asset] == nil && !artworkAttempted.contains(asset) { let id = UUID()
            let task = Task { [weak self, provider] in
                let image = await provider.artwork(for: asset); guard let self, self.artworkTasks[asset]?.id == id else { return }; self.artworkTasks[asset] = nil; self.artworkAttempted.insert(asset)
                if let image { self.artworks[asset] = image } }
            artworkTasks[asset] = (id, task) } }
    private func pruneQuotes() { let retained = Set(clockAssets + [companionAsset])
        let next = quotes.filter { retained.contains($0.key) }
        if next.count != quotes.count { quotes = next }
        received = received.filter { retained.contains($0.key) }; let delayed = delayedAssets.intersection(retained)
        if delayedAssets != delayed { delayedAssets = delayed } }
    func loadContracts() async throws -> [MarketAsset] { try Task.checkCancellation()
        guard networkAllowed else { throw CancellationError() }; let now = Date()
        if now.timeIntervalSince(catalogFetchedAt) < 6 * 3600 { return catalog }
        if catalogRequest == nil { let nextLookup = Date(timeIntervalSince1970: defaults.double(forKey: "nextCatalogLookup"))
            guard max(limitedUntil, nextLookup) <= now else { throw MarketDataError.unavailable(429) }; defaults.set(now.addingTimeInterval(15).timeIntervalSince1970, forKey: "nextCatalogLookup"); let id = UUID()
            let request = Task { [weak self, provider] in
                defer { if self?.catalogRequest?.id == id { self?.catalogRequest = nil } }
                do { try Task.checkCancellation()
                    let contracts = try await provider.contracts()
                    try Task.checkCancellation()
                    guard let self, self.catalogRequest?.id == id else { throw CancellationError() }; self.catalog = contracts; self.catalogFetchedAt = Date(); return contracts
                } catch { if case MarketDataError.throttled(_, let until) = error { self?.recordCooldown(until) }
                    throw error } }
            catalogRequest = (id, request) }
        guard let request = catalogRequest else { throw CancellationError() }; let contracts = try await request.task.value
        try Task.checkCancellation()
        guard networkAllowed else { throw CancellationError() }
        return contracts }
    func setVisible(_ value: Bool, overrideEnabled: Bool = false) { guard visible != value || self.overrideEnabled != overrideEnabled else { return }
        self.overrideEnabled = overrideEnabled; visible = value
        restart() }
    func setAwaySuspended(_ suspended: Bool) { guard awaySuspended != suspended else { return }
        awaySuspended = suspended
        restart() }
    func retry() { artworkAttempted.removeAll()
        syncArtwork()
        restart() }
    private func reserve(until date: Date) { nextConnectionAt = max(nextConnectionAt, date)
        defaults.set(nextConnectionAt.timeIntervalSince1970, forKey: "nextConnectAfter") }
    private func recordCooldown(_ until: Date, reportedBy reportingGeneration: UUID? = nil) {
        let extended = until > limitedUntil
        limitedUntil = max(limitedUntil, until)
        defaults.set(limitedUntil.timeIntervalSince1970, forKey: "limitedUntil")
        reserve(until: limitedUntil)
        // The current stream handles its own failure in the reconnect loop. A
        // catalog response or an older stream can require stopping a newer stream.
        if extended, limitedUntil > Date(), reportingGeneration != generation, task != nil {
            restart()
        }
    }
    private var visibleAssets: [MarketAsset] { overrideEnabled ? [companionAsset] : clockAssets }
    private var focusedAsset: MarketAsset { if overrideEnabled { return companionAsset }
        return clockAssets.contains(asset) ? asset : clockAssets[0] }
    private func restart() { task?.cancel(); task = nil
        freshnessTask?.cancel(); freshnessTask = nil
        quoteFlushTask?.cancel(); quoteFlushTask = nil
        pendingQuotes.removeAll()
        generation = UUID(); streamGeneration = UUID(); guard networkAllowed && visible && !awaySuspended && (enabled || overrideEnabled) else { connection = .paused; return }; connection = limitedUntil > Date() ? .limited : .connecting
        let token = generation, provider = provider, subscribed = visibleAssets
        task = Task { [weak self] in
            var attempt = 0
            while !Task.isCancelled { guard self?.generation == token, let wait = self?.nextConnectionAt.timeIntervalSinceNow else { return }
                if wait > 0 { do { try await Task.sleep(nanoseconds: UInt64(min(60, wait) * 1_000_000_000)) } catch { return }
                    continue }
                let streamToken = UUID()
                self?.streamGeneration = streamToken
                self?.reserve(until: Date().addingTimeInterval(MarketRetryPolicy.minimumSpacing))
                self?.connection = .connecting
                let started = Date()
                do { try await provider.stream(assets: subscribed) { [weak self] asset, quote in
                        Task { @MainActor [weak self] in
                            guard let self, self.generation == token, self.streamGeneration == streamToken, subscribed.contains(asset) else { return }
                            self.receive(asset, quote) } }
                    if let self, self.generation == token, !Task.isCancelled {
                        if self.streamGeneration == streamToken { self.streamGeneration = UUID() }
                        self.connection = .reconnecting
                        if Date().timeIntervalSince(started) > 30 { attempt = 0 }
                        self.reserve(until: Date().addingTimeInterval(MarketRetryPolicy.delay(attempt: attempt)))
                    }
                } catch { guard let self else { return }
                    if self.streamGeneration == streamToken { self.streamGeneration = UUID() }
                    if case MarketDataError.throttled(_, let until) = error { self.recordCooldown(until, reportedBy: token) }
                    guard self.generation == token, !Task.isCancelled else { return }
                    if case MarketDataError.throttled = error { self.connection = .limited
                    } else { self.connection = .reconnecting
                        if Date().timeIntervalSince(started) > 30 { attempt = 0 }
                        self.reserve(until: Date().addingTimeInterval(MarketRetryPolicy.delay(attempt: attempt))) } }
                attempt = min(attempt + 1, 5) } }
        freshnessTask = Task { [weak self] in
            while !Task.isCancelled { do { try await Task.sleep(nanoseconds: 10_000_000_000) } catch { return }
                guard let self, self.generation == token else { return }
                self.refreshFreshness() } } }
    func refreshFreshness(at now: Date = Date()) { let delayed = Set(received.keys.filter { asset in
            received[asset].map { now.timeIntervalSince($0) > 20 } ?? false})
        if delayedAssets != delayed { delayedAssets = delayed }
        guard connection == .live || connection == .delayed else { return }; let fresh = received[focusedAsset] != nil && !delayed.contains(focusedAsset); let state: MarketConnection = fresh ? .live : .delayed
        if connection != state { connection = state } }
    private func receive(_ asset: MarketAsset, _ next: MarketQuote) { guard next.price.isFinite, next.price > 0, next.changePercent.isFinite else { return }
        let latest = pendingQuotes[asset] ?? quotes[asset]
        guard latest == nil || next.time >= latest!.time else { return }
        let now = Date()
        received[asset] = now
        if delayedAssets.contains(asset) { delayedAssets.remove(asset) }
        let focusedFresh = received[focusedAsset] != nil && !delayedAssets.contains(focusedAsset)
        let state: MarketConnection = focusedFresh ? .live : (connection == .connecting ? .connecting : .delayed)
        if connection != state { connection = state }

        let interval = Self.quotePublishInterval
        let lastPublished = lastQuotePublishAt[asset] ?? .distantPast
        if interval <= 0 || quotes[asset] == nil || now.timeIntervalSince(lastPublished) >= interval {
            pendingQuotes.removeValue(forKey: asset)
            publishQuote(asset, next, at: now)
        } else {
            pendingQuotes[asset] = next
            schedulePendingQuoteFlush(after: max(0.1, interval - now.timeIntervalSince(lastPublished)))
        }
    }

    private func publishQuote(_ asset: MarketAsset, _ next: MarketQuote, at now: Date) {
        let previous = quotes[asset]
        let visuallyChanged = previous == nil
            || MarketFormat.price(previous!.price, asset: asset) != MarketFormat.price(next.price, asset: asset)
            || previous?.changePercent != next.changePercent
        lastQuotePublishAt[asset] = now
        if visuallyChanged { quotes[asset] = next }
        if asset == self.asset && (quote == nil || visuallyChanged) { quote = next }
    }

    private func schedulePendingQuoteFlush(after delay: TimeInterval) {
        guard quoteFlushTask == nil else { return }
        let token = generation
        quoteFlushTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self, !Task.isCancelled, self.generation == token else { return }
            self.quoteFlushTask = nil
            let batch = self.pendingQuotes
            self.pendingQuotes.removeAll()
            let now = Date()
            for (asset, quote) in batch {
                self.publishQuote(asset, quote, at: now)
            }
        }
    } }
