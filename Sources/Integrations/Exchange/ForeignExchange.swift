import Foundation
import Combine

enum ForeignExchangeStatus { case paused, updating, available, offline, limited }

/// Text-only observation. A timestamped cache and persisted request budget prevent
/// every editor appearance or settings round-trip from issuing a new request.
@MainActor final class ForeignExchangeStore: ObservableObject {
    @Published private(set) var quote: ForeignExchangeQuote?
    @Published private(set) var status: ForeignExchangeStatus = .paused
    private(set) var nextRequestAt: Date
    private let defaults: UserDefaults
    private let provider: any ForeignExchangeProviding
    private var task: Task<Void, Never>?
    private var visible = false
    private var request: Task<Void, Never>?
    private var failures = 0
    private var limitedUntil: Date
    private var lastFetchFailed: Bool

    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.ForeignExchange")!, provider: any ForeignExchangeProviding = PluginForeignExchangeProvider()) {
        self.defaults = defaults; self.provider = provider
        lastFetchFailed = defaults.bool(forKey: "lastFetchFailed")
        nextRequestAt = Date(timeIntervalSince1970: defaults.double(forKey: "nextRequestAfter"))
        limitedUntil = Date(timeIntervalSince1970: defaults.double(forKey: "limitedUntil"))
        if provider.dailyReference, defaults.integer(forKey: "reliabilityVersion") < 2 {
            // Retiring the old provider must not carry its global cooldown into the new service.
            limitedUntil = .distantPast; nextRequestAt = .distantPast
            defaults.removeObject(forKey: "limitedUntil"); defaults.removeObject(forKey: "nextRequestAfter")
            defaults.set(2, forKey: "reliabilityVersion")
        }
        if provider.dailyReference, defaults.integer(forKey: "reliabilityVersion") < 3 {
            // Older caches only hold USD/CNY; fetch the multi-currency table once instead of waiting six hours.
            nextRequestAt = .distantPast
            defaults.removeObject(forKey: "nextRequestAfter")
            defaults.set(3, forKey: "reliabilityVersion")
        }

        if let data = defaults.data(forKey: "quote"), let cached = try? JSONDecoder().decode(ForeignExchangeQuote.self, from: data), cached.valid, (!(provider.dailyReference) || cached.isReference),
           cached.timestamp <= Date().addingTimeInterval(300) {
            quote = cached
        }
    }
    deinit { task?.cancel(); request?.cancel() }
    func setVisible(_ value: Bool) {
        guard value != visible else { return }
        visible = value
        task?.cancel(); task = nil
        guard value else { status = .paused; return }
        status = restingStatus
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let delay = self?.nextRequestAt.timeIntervalSinceNow else { return }
                if let request = self?.request ?? self?.startRefreshIfDue() {
                    await request.value
                } else if delay > 0 {
                    do { try await Task.sleep(nanoseconds: UInt64(min(60, delay) * 1_000_000_000)) } catch { return }
                }
            }
        }
    }

    /// A single refresh, shared with the visible capsule and guarded by the same persisted budget.
    func refreshForQuery() async {
        await (request ?? startRefreshIfDue())?.value
    }

    var lastRefreshFailed: Bool { lastFetchFailed }
    var queryLimited: Bool { limitedUntil > Date() }

    private var restingStatus: ForeignExchangeStatus {
        if !visible { return .paused }
        if queryLimited { return .limited }
        if request != nil { return .updating }
        if lastFetchFailed { return .offline }
        return quote == nil ? .updating : .available
    }

    private func startRefreshIfDue() -> Task<Void, Never>? {
        guard nextRequestAt <= Date() else { return nil }
        reserve(until: Date().addingTimeInterval(60))
        if visible { status = .updating }
        let work = Task { [weak self, provider] in
            do {
                let quote = try await provider.fetch()
                try Task.checkCancellation()
                guard quote.valid else { throw ForeignExchangeError.invalidResponse }
                guard let self else { return }
                if self.quote != quote { self.quote = quote }
                self.failures = 0
                if quote.isReference { self.reserve(until: Date().addingTimeInterval(6 * 3600)) }
                self.lastFetchFailed = false
                self.defaults.set(false, forKey: "lastFetchFailed")
                if let data = try? JSONEncoder().encode(quote) { self.defaults.set(data, forKey: "quote") }
                self.defaults.set(Date().timeIntervalSince1970, forKey: "lastSuccessAt")
            } catch {
                guard let self, !Task.isCancelled else { return }
                if case ForeignExchangeError.throttled(let until) = error {
                    self.limitedUntil = max(self.limitedUntil, until)
                    self.defaults.set(self.limitedUntil.timeIntervalSince1970, forKey: "limitedUntil")
                    self.reserve(until: until)
                }
                self.lastFetchFailed = true
                self.defaults.set(true, forKey: "lastFetchFailed")
                self.failures = min(4, self.failures + 1)
                self.reserve(until: Date().addingTimeInterval(min(900, 60 * pow(2, Double(self.failures)))))
            }
            self?.request = nil
            if let self { self.status = self.restingStatus }
        }
        request = work
        return work
    }
    private func reserve(until date: Date) {
        nextRequestAt = max(nextRequestAt, date)
        defaults.set(nextRequestAt.timeIntervalSince1970, forKey: "nextRequestAfter")
    }
}
