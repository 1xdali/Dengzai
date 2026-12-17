import Combine
import Foundation

// MARK: - Shared Lightweight Networking Helper (Reuses Ephemeral TLS Pool)

private enum CompanionMetricsHTTP {
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    static func fetchData(url: URL, userAgent: String? = nil) async -> Data? {
        var req = URLRequest(url: url, timeoutInterval: 10)
        if let userAgent { req.setValue(userAgent, forHTTPHeaderField: "User-Agent") }
        guard let (data, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else { return nil }
        return data
    }

    static func number(_ raw: Any?) -> Double? {
        if let d = raw as? Double, d.isFinite { return d }
        if let i = raw as? Int { return Double(i) }
        return nil
    }
}

// MARK: - 1. Countdown / Count-Up Timer (100% Local)

enum CompanionCountdownDirection: String, CaseIterable, Identifiable, Codable, Sendable {
    case countdown, countup
    var id: String { rawValue }
    var title: String { self == .countdown ? L("倒数") : L("正数") }
}

enum CompanionCountdownMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case dailyTime, targetDate
    var id: String { rawValue }
    var title: String { self == .dailyTime ? L("时间") : L("日期") }
}

@MainActor
final class CompanionCountdownStore: ObservableObject {
    static let shared = CompanionCountdownStore()
    private let defaults: UserDefaults

    @Published var direction: CompanionCountdownDirection { didSet { defaults.set(direction.rawValue, forKey: "companionCountdownDirection") } }
    @Published var mode: CompanionCountdownMode { didSet { defaults.set(mode.rawValue, forKey: "companionCountdownMode") } }
    @Published var label: String { didSet { defaults.set(label, forKey: "companionCountdownLabel") } }
    @Published var dailyMinutes: Int { didSet { defaults.set(dailyMinutes, forKey: "companionCountdownDailyMinutes") } }
    @Published var targetDate: Date { didSet { defaults.set(targetDate.timeIntervalSince1970, forKey: "companionCountdownTargetDate") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        direction = defaults.string(forKey: "companionCountdownDirection").flatMap(CompanionCountdownDirection.init(rawValue:)) ?? .countdown
        mode = defaults.string(forKey: "companionCountdownMode").flatMap(CompanionCountdownMode.init(rawValue:)) ?? .dailyTime
        let saved = defaults.string(forKey: "companionCountdownLabel")?.trimmingCharacters(in: .whitespacesAndNewlines)
        label = (saved?.isEmpty == false) ? saved! : L("下班")
        dailyMinutes = max(0, min(23 * 60 + 59, (defaults.object(forKey: "companionCountdownDailyMinutes") as? Int) ?? 18 * 60))
        if let ts = defaults.object(forKey: "companionCountdownTargetDate") as? TimeInterval, ts > 0 {
            targetDate = Date(timeIntervalSince1970: ts)
        } else {
            targetDate = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
        }
    }

    var displayLabel: String {
        let t = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? direction.title : t
    }

    func readout(at now: Date = Date(), calendar: Calendar = .current) -> (title: String, value: String, reached: Bool) {
        let title = displayLabel
        switch (direction, mode) {
        case (.countdown, .dailyTime), (.countup, .dailyTime):
            let c = calendar.dateComponents([.hour, .minute], from: now)
            let nowMin = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            let diff = direction == .countdown ? dailyMinutes - nowMin : nowMin - dailyMinutes
            if direction == .countdown {
                return diff <= 0 ? (title, L("已到"), true) : (title, Self.formatMinutes(diff), false)
            }
            return diff < 0 ? (title, L("未到"), false) : (title, Self.formatMinutes(diff), diff > 0)
        case (.countdown, .targetDate), (.countup, .targetDate):
            let today = calendar.startOfDay(for: now)
            let target = calendar.startOfDay(for: targetDate)
            let days = calendar.dateComponents([.day], from: direction == .countdown ? today : target, to: direction == .countdown ? target : today).day ?? 0
            if direction == .countdown {
                if days < 0 { return (title, L("已过"), true) }
                return days == 0 ? (title, L("今天"), true) : (title, "\(days)d", false)
            }
            if days < 0 { return (title, L("未到"), false) }
            return days == 0 ? (title, L("第1天"), true) : (title, "\(days)d", true)
        }
    }

    private static func formatMinutes(_ total: Int) -> String {
        let h = total / 60, m = total % 60
        return h > 0 ? "\(h)h\(String(format: "%02d", m))m" : "\(m)m"
    }

    nonisolated static func parseTimeInput(_ raw: String) -> Int? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "：", with: ":").replacingOccurrences(of: ".", with: ":")
        guard !s.isEmpty else { return nil }
        let hm: (Int, Int)? = {
            if s.contains(":") {
                let p = s.split(separator: ":", omittingEmptySubsequences: false)
                guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]) else { return nil }
                return (h, m)
            }
            if (3...4).contains(s.count), let n = Int(s) { return (n / 100, n % 100) }
            if let h = Int(s) { return (h, 0) }
            return nil
        }()
        guard let (h, m) = hm, (0...23).contains(h), (0...59).contains(m) else { return nil }
        return h * 60 + m
    }

    nonisolated static func parseDateInput(_ raw: String, reference: Date = Date(), calendar: Calendar = .current) -> Date? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ".", with: "-")
        guard !s.isEmpty else { return nil }
        let ymd: (Int, Int, Int)? = {
            if s.count == 8, s.allSatisfy(\.isNumber),
               let y = Int(s.prefix(4)), let m = Int(s.dropFirst(4).prefix(2)), let d = Int(s.suffix(2)) { return (y, m, d) }
            let p = s.split(separator: "-")
            if p.count == 3, let y = Int(p[0]), let m = Int(p[1]), let d = Int(p[2]) { return (y < 100 ? 2000 + y : y, m, d) }
            if p.count == 2, let m = Int(p[0]), let d = Int(p[1]) { return (calendar.component(.year, from: reference), m, d) }
            return nil
        }()
        guard let (y, m, d) = ymd, (1900...2100).contains(y), (1...12).contains(m), (1...31).contains(d),
              let date = calendar.date(from: DateComponents(year: y, month: m, day: d)),
              calendar.component(.year, from: date) == y,
              calendar.component(.month, from: date) == m,
              calendar.component(.day, from: date) == d else { return nil }
        return date
    }
}

// MARK: - 2. Real-Time FX Rates (Frankfurter Public API, On-Demand)

enum CompanionFXPair: String, CaseIterable, Identifiable, Codable, Sendable {
    case usdCny = "USD", hkdCny = "HKD", eurCny = "EUR", gbpCny = "GBP", jpy100Cny = "JPY"
    var id: String { rawValue }
    var shortCode: String { rawValue }
    var displayName: String {
        switch self {
        case .usdCny: return L("美元")
        case .hkdCny: return L("港币")
        case .eurCny: return L("欧元")
        case .gbpCny: return L("英镑")
        case .jpy100Cny: return L("日元")
        }
    }
    var fullTitle: String { "\(displayName) · \(self == .jpy100Cny ? "100 JPY" : rawValue)/CNY" }
    var next: CompanionFXPair {
        let all = Self.allCases
        return all[((all.firstIndex(of: self) ?? 0) + 1) % all.count]
    }
}

@MainActor
final class CompanionFXStore: ObservableObject {
    static let shared = CompanionFXStore()
    static let host = "api.frankfurter.dev"
    private static let endpoint = URL(string: "https://api.frankfurter.dev/v1/latest?base=USD&symbols=CNY,HKD,JPY,EUR,GBP")!

    private let defaults: UserDefaults
    private var lastFetchedAt: Date = .distantPast
    private var inFlight = false

    @Published var selectedPair: CompanionFXPair { didSet { defaults.set(selectedPair.rawValue, forKey: "companionFXPair") } }
    @Published private(set) var ratesToCNY: [CompanionFXPair: Double] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        selectedPair = defaults.string(forKey: "companionFXPair").flatMap(CompanionFXPair.init(rawValue:)) ?? .usdCny
    }

    func cyclePair() { selectedPair = selectedPair.next; refreshIfNeeded() }

    var formattedRate: String {
        guard let rate = ratesToCNY[selectedPair], rate.isFinite else { return "--" }
        return String(format: "%.2f", rate)
    }

    func refreshIfNeeded(force: Bool = false) {
        guard !inFlight, force || Date().timeIntervalSince(lastFetchedAt) >= 1800 || ratesToCNY.isEmpty else { return }
        inFlight = true
        Task {
            defer { inFlight = false }
            guard let data = await CompanionMetricsHTTP.fetchData(url: Self.endpoint),
                  let parsed = Self.parseFrankfurterJSON(data), !parsed.isEmpty else { return }
            ratesToCNY = parsed
            lastFetchedAt = Date()
        }
    }

    nonisolated static func parseFrankfurterJSON(_ data: Data) -> [CompanionFXPair: Double]? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rates = root["rates"] as? [String: Any],
              let cny = CompanionMetricsHTTP.number(rates["CNY"]), cny > 0 else { return nil }
        var out: [CompanionFXPair: Double] = [.usdCny: cny]
        for (key, pair, scale) in [("HKD", CompanionFXPair.hkdCny, 1.0), ("EUR", .eurCny, 1.0), ("GBP", .gbpCny, 1.0), ("JPY", .jpy100Cny, 100.0)] {
            if let v = CompanionMetricsHTTP.number(rates[key]), v > 0 { out[pair] = (cny / v) * scale }
        }
        return out
    }
}

// MARK: - 3. Stocks & Indices (Yahoo Finance Public Chart API, On-Demand)

enum CompanionStockSymbol: String, CaseIterable, Identifiable, Codable, Sendable {
    case nvda = "NVDA", aapl = "AAPL", tsla = "TSLA", qqq = "QQQ", spy = "SPY", gold = "GC=F", sse = "000001.SS"
    var id: String { rawValue }
    var displayLabel: String {
        switch self {
        case .gold: return L("黄金")
        case .sse: return L("上证")
        default: return rawValue
        }
    }
    var next: CompanionStockSymbol {
        let all = Self.allCases
        return all[((all.firstIndex(of: self) ?? 0) + 1) % all.count]
    }
}

struct CompanionStockQuote: Equatable, Sendable {
    let price: Double
    let changePercent: Double
    let fetchedAt: Date
}

@MainActor
final class CompanionStockStore: ObservableObject {
    static let shared = CompanionStockStore()
    static let host = "query1.finance.yahoo.com"

    private let defaults: UserDefaults
    private var inFlightSymbols: Set<CompanionStockSymbol> = []

    @Published var selectedSymbol: CompanionStockSymbol { didSet { defaults.set(selectedSymbol.rawValue, forKey: "companionStockSymbol") } }
    @Published private(set) var quotes: [CompanionStockSymbol: CompanionStockQuote] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        selectedSymbol = defaults.string(forKey: "companionStockSymbol").flatMap(CompanionStockSymbol.init(rawValue:)) ?? .nvda
    }

    var currentQuote: CompanionStockQuote? { quotes[selectedSymbol] }

    func cycleSymbol() { selectedSymbol = selectedSymbol.next; refreshIfNeeded(symbol: selectedSymbol) }

    func refreshIfNeeded(symbol: CompanionStockSymbol? = nil, force: Bool = false) {
        let target = symbol ?? selectedSymbol
        guard !inFlightSymbols.contains(target) else { return }
        if !force, let existing = quotes[target], Date().timeIntervalSince(existing.fetchedAt) < 300 { return }
        inFlightSymbols.insert(target)
        Task {
            defer { inFlightSymbols.remove(target) }
            guard let encoded = target.rawValue.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let url = URL(string: "https://\(Self.host)/v8/finance/chart/\(encoded)?interval=1d&range=1d"),
                  let data = await CompanionMetricsHTTP.fetchData(url: url, userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)"),
                  let quote = Self.parseYahooChartJSON(data) else { return }
            quotes[target] = quote
        }
    }

    nonisolated static func parseYahooChartJSON(_ data: Data, now: Date = Date()) -> CompanionStockQuote? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let meta = ((root["chart"] as? [String: Any])?["result"] as? [[String: Any]])?.first?["meta"] as? [String: Any],
              let price = CompanionMetricsHTTP.number(meta["regularMarketPrice"]), price > 0 else { return nil }
        let pct = CompanionMetricsHTTP.number(meta["regularMarketChangePercent"])
            ?? CompanionMetricsHTTP.number(meta["chartPreviousClose"]).flatMap { $0 > 0 ? ((price - $0) / $0) * 100 : nil } ?? 0
        return CompanionStockQuote(price: price, changePercent: pct, fetchedAt: now)
    }
}
