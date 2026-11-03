import Foundation
import CoreFoundation
import Combine

struct ForeignExchangeQuote: Codable, Equatable, Sendable {
    let rate: Double
    let timestamp: Date
    var valid: Bool { rate.isFinite && rate > 0 && rate < 100 }
    var formattedRate: String { String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), rate) }
}

enum ForeignExchangeError: Error {
    case invalidResponse, unavailable(Int), throttled(Date)
}

protocol ForeignExchangeProviding: Sendable {
    func fetch() async throws -> ForeignExchangeQuote
}

/// Sina's public onshore USD/CNY intraday quote, not CNH, USDT or a daily fixing.
struct SinaForeignExchange: ForeignExchangeProviding {
    let session: URLSession
    init(session: URLSession = .shared) { self.session = session }
    func fetch() async throws -> ForeignExchangeQuote {
        var request = URLRequest(url: URL(string: "https://hq.sinajs.cn/list=fx_susdcny")!)
        request.setValue("https://finance.sina.com.cn/money/forex/hq/USDCNY.shtml", forHTTPHeaderField: "Referer")
        request.setValue("Dengzai/3.0 (macOS)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 12
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ForeignExchangeError.invalidResponse }
        guard http.statusCode == 200 else {
            if [403, 418, 429].contains(http.statusCode) {
                throw ForeignExchangeError.throttled(Self.cooldown(status: http.statusCode, retryAfter: http.value(forHTTPHeaderField: "Retry-After")))
            }
            throw ForeignExchangeError.unavailable(http.statusCode)
        }
        return try Self.decode(data)
    }
    static func cooldown(status: Int, retryAfter: String?, now: Date = Date()) -> Date {
        let fallback: Double = status == 429 ? 300 : 1800
        return now.addingTimeInterval(max(fallback, HTTPRetryAfter.delay(retryAfter, fallback: fallback, now: now)))
    }
    static func decode(_ data: Data, now: Date = Date()) throws -> ForeignExchangeQuote {
        let gb = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        guard let text = String(data: data, encoding: gb) ?? String(data: data, encoding: .utf8),
              text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("var hq_str_fx_susdcny="),
              let first = text.firstIndex(of: "\""), let last = text.lastIndex(of: "\""), first < last else {
            throw ForeignExchangeError.invalidResponse
        }
        let fields = text[text.index(after: first)..<last].split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        guard fields.count >= 18, fields[9] == "USDCNY", let rate = Double(fields[8]),
              fields[0].range(of: #"^\d{2}:\d{2}:\d{2}$"#, options: .regularExpression) != nil,
              fields[17].range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { throw ForeignExchangeError.invalidResponse }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.isLenient = false
        guard let timestamp = formatter.date(from: fields[17] + " " + fields[0]), timestamp <= now.addingTimeInterval(300) else {
            throw ForeignExchangeError.invalidResponse
        }
        let quote = ForeignExchangeQuote(rate: rate, timestamp: timestamp)
        guard quote.valid else { throw ForeignExchangeError.invalidResponse }
        return quote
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
    private var limitedUntil: Date
    private var lastFetchFailed: Bool

    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.ForeignExchange")!, provider: any ForeignExchangeProviding = SinaForeignExchange()) {
        self.defaults = defaults; self.provider = provider
        lastFetchFailed = defaults.bool(forKey: "lastFetchFailed")
        nextRequestAt = Date(timeIntervalSince1970: defaults.double(forKey: "nextRequestAfter"))
        limitedUntil = Date(timeIntervalSince1970: defaults.double(forKey: "limitedUntil"))
        if let data = defaults.data(forKey: "quote"), let cached = try? JSONDecoder().decode(ForeignExchangeQuote.self, from: data), cached.valid,
           cached.timestamp <= Date().addingTimeInterval(300) {
            quote = cached
        }
    }
    deinit { task?.cancel() }
    func setVisible(_ value: Bool) {
        guard value != visible else { return }
        visible = value
        task?.cancel(); task = nil
        generation = UUID()
        guard value else { status = .paused; return }
        status = limitedUntil > Date() ? .limited : lastFetchFailed ? .offline : quote == nil ? .updating : .available
        let token = generation, provider = provider
        task = Task { [weak self] in
            var failures = 0
            while !Task.isCancelled {
                guard self?.generation == token, let delay = self?.nextRequestAt.timeIntervalSinceNow else { return }
                if delay > 0 {
                    do { try await Task.sleep(nanoseconds: UInt64(min(60, delay) * 1_000_000_000)) } catch { return }
                    continue
                }
                self?.reserve(until: Date().addingTimeInterval(60))
                self?.status = .updating
                do {
                    let quote = try await provider.fetch()
                    guard let self, self.generation == token, !Task.isCancelled else { return }
                    guard quote.valid else { throw ForeignExchangeError.invalidResponse }
                    self.quote = quote; self.status = .available; failures = 0
                    self.lastFetchFailed = false
                    self.defaults.set(false, forKey: "lastFetchFailed")
                    if let data = try? JSONEncoder().encode(quote) { self.defaults.set(data, forKey: "quote") }
                } catch {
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
