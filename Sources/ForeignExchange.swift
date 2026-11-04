import Foundation
import CoreFoundation
import Combine

struct ForeignExchangeQuote: Codable, Equatable, Sendable {
    let rate: Double
    let timestamp: Date
    var reference: Bool? = nil
    var isReference: Bool { reference == true }
    var valid: Bool { rate.isFinite && rate > 0 && rate < 100 }
    var formattedRate: String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), rate) }
}

enum ForeignExchangeError: Error {
    case invalidResponse, unavailable(Int), throttled(Date)
}

protocol ForeignExchangeProviding: Sendable {
    func fetch() async throws -> ForeignExchangeQuote
}

enum ForeignExchangeRetry {
    static func cooldown(status: Int, retryAfter: String?, now: Date = Date()) -> Date {
        let fallback: Double = status == 429 ? 300 : 1800
        return now.addingTimeInterval(max(fallback, HTTPRetryAfter.delay(retryAfter, fallback: fallback, now: now)))
    }
}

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
    private var generation = UUID()
    private var visible = false
    private var requestInFlight = false
    private var limitedUntil: Date
    private var lastFetchFailed: Bool

    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.ForeignExchange")!, provider: any ForeignExchangeProviding = ResilientForeignExchange()) {
        self.defaults = defaults; self.provider = provider
        lastFetchFailed = defaults.bool(forKey: "lastFetchFailed")
        nextRequestAt = Date(timeIntervalSince1970: defaults.double(forKey: "nextRequestAfter"))
        limitedUntil = Date(timeIntervalSince1970: defaults.double(forKey: "limitedUntil"))
        if provider is ResilientForeignExchange, defaults.integer(forKey: "reliabilityVersion") < 2 {
            // Retiring the old provider must not carry its global cooldown into the new service.
            limitedUntil = .distantPast; nextRequestAt = .distantPast
            defaults.removeObject(forKey: "limitedUntil"); defaults.removeObject(forKey: "nextRequestAfter")
            defaults.set(2, forKey: "reliabilityVersion")
        }

        if let data = defaults.data(forKey: "quote"), let cached = try? JSONDecoder().decode(ForeignExchangeQuote.self, from: data), cached.valid, (!(provider is ResilientForeignExchange) || cached.isReference),
           cached.timestamp <= Date().addingTimeInterval(300) {
            quote = cached
        }
    }
    deinit { task?.cancel() }
    func setVisible(_ value: Bool) {
        guard value != visible else { return }
        visible = value
        if requestInFlight {
            status = value ? (quote == nil ? .updating : .available) : .paused
            return
        }
        task?.cancel(); task = nil
        generation = UUID()
        guard value else { status = .paused; return }
        status = limitedUntil > Date() ? .limited : lastFetchFailed ? .offline : quote == nil ? .updating : .available
        let token = generation, provider = provider
        task = Task { [weak self] in
            var failures = 0
            while !Task.isCancelled {
                guard self?.generation == token, self?.visible == true, let delay = self?.nextRequestAt.timeIntervalSinceNow else { return }
                if delay > 0 {
                    do { try await Task.sleep(nanoseconds: UInt64(min(60, delay) * 1_000_000_000)) } catch { return }
                    continue
                }
                self?.reserve(until: Date().addingTimeInterval(60))
                self?.status = .updating
                self?.requestInFlight = true
                do {
                    let quote = try await provider.fetch()
                    self?.requestInFlight = false
                    guard let self, self.generation == token, !Task.isCancelled else { return }
                    guard quote.valid else { throw ForeignExchangeError.invalidResponse }
                    if self.quote != quote { self.quote = quote }
                    self.status = self.visible ? .available : .paused; failures = 0
                    if quote.isReference { self.reserve(until: Date().addingTimeInterval(6 * 3600)) }
                    self.lastFetchFailed = false
                    self.defaults.set(false, forKey: "lastFetchFailed")
                    if let data = try? JSONEncoder().encode(quote) { self.defaults.set(data, forKey: "quote") }
                } catch {
                    self?.requestInFlight = false
                    guard let self else { return }
                    if case ForeignExchangeError.throttled(let until) = error {
                        self.limitedUntil = max(self.limitedUntil, until)
                        self.defaults.set(self.limitedUntil.timeIntervalSince1970, forKey: "limitedUntil")
                        self.reserve(until: until)
                    }
                    guard self.generation == token, !Task.isCancelled else { return }
                    self.lastFetchFailed = true
                    self.defaults.set(true, forKey: "lastFetchFailed")
                    if self.limitedUntil > Date() { self.status = .limited }
                    else { self.status = .offline }
                    if !self.visible { self.status = .paused }
                    failures = min(4, failures + 1)
                    self.reserve(until: Date().addingTimeInterval(min(900, 60 * pow(2, Double(failures)))))
                }
            }
        }
    }
    private func reserve(until date: Date) {
        nextRequestAt = max(nextRequestAt, date)
        defaults.set(nextRequestAt.timeIntervalSince1970, forKey: "nextRequestAfter")
    }
}
