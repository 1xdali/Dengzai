import Foundation

/// Normalises any provider's rate table (units of currency per one `base`) into CNY per one unit.
enum ForeignExchangeTable {
    static func day(_ text: String, now: Date) throws -> Date {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(secondsFromGMT: 0); f.dateFormat = "yyyy-MM-dd"; f.isLenient = false
        guard text.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil, let date = f.date(from: text) else { throw ForeignExchangeError.invalidResponse }
        return try fresh(date, now: now)
    }
    static func fresh(_ date: Date, now: Date) throws -> Date {
        guard date <= now.addingTimeInterval(300), now.timeIntervalSince(date) <= 10 * 86400 else { throw ForeignExchangeError.invalidResponse }
        return date
    }
    static func quote(base: String, table: [String: Double], date: Date, source: String) throws -> ForeignExchangeQuote {
        var t = table.reduce(into: [String: Double]()) { $0[$1.key.uppercased()] = $1.value }
        t[base.uppercased()] = 1
        guard let cny = t["CNY"], let usd = t["USD"], cny.isFinite, usd.isFinite, cny > 0, usd > 0 else { throw ForeignExchangeError.invalidResponse }
        var rates: [String: Double] = [:]
        for code in ForeignExchangeCurrency.codes where code != "USD" {
            if let x = t[code], x.isFinite, x > 0 { rates[code] = cny / x }
        }
        let result = ForeignExchangeQuote(rate: cny / usd, timestamp: date, reference: true, rates: rates, source: source)
        guard result.valid else { throw ForeignExchangeError.invalidResponse }
        return result
    }
    static func get(_ url: String, session: URLSession) async throws -> Data {
        var request = URLRequest(url: URL(string: url)!)
        request.timeoutInterval = 8
        request.setValue("Dengzai/4.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ForeignExchangeError.invalidResponse }
        guard http.statusCode == 200 else {
            if [403, 418, 429].contains(http.statusCode) {
                throw ForeignExchangeError.throttled(ForeignExchangeRetry.cooldown(status: http.statusCode, retryAfter: http.value(forHTTPHeaderField: "Retry-After")))
            }
            throw ForeignExchangeError.unavailable(http.statusCode)
        }
        guard data.count < 1_048_576 else { throw ForeignExchangeError.invalidResponse }
        return data
    }
}

/// open.er-api.com: free, keyless, daily-updated table that includes TWD and MOP.
struct OpenERForeignExchange: ForeignExchangeProviding {
    let session: URLSession
    init(session: URLSession = .shared) { self.session = session }
    func fetch() async throws -> ForeignExchangeQuote { try Self.decode(try await ForeignExchangeTable.get("https://open.er-api.com/v6/latest/USD", session: session)) }
    static func decode(_ data: Data, now: Date = Date()) throws -> ForeignExchangeQuote {
        struct Payload: Decodable { let result: String; let base_code: String; let time_last_update_unix: Double; let rates: [String: Double] }
        let p = try JSONDecoder().decode(Payload.self, from: data)
        guard p.result == "success" else { throw ForeignExchangeError.invalidResponse }
        let date = try ForeignExchangeTable.fresh(Date(timeIntervalSince1970: p.time_last_update_unix), now: now)
        return try ForeignExchangeTable.quote(base: p.base_code, table: p.rates, date: date, source: "open.er-api.com")
    }
}

/// Frankfurter (ECB reference). Accepts the table payload and the older single-pair payload.
struct ReferenceForeignExchange: ForeignExchangeProviding {
    let session: URLSession
    init(session: URLSession = .shared) { self.session = session }
    func fetch() async throws -> ForeignExchangeQuote { try Self.decode(try await ForeignExchangeTable.get("https://api.frankfurter.dev/v1/latest?base=USD", session: session)) }
    static func decode(_ data: Data, now: Date = Date()) throws -> ForeignExchangeQuote {
        struct Table: Decodable { let base: String; let date: String; let rates: [String: Double] }
        struct Pair: Decodable { let date: String; let base: String; let quote: String; let rate: Double }
        if let t = try? JSONDecoder().decode(Table.self, from: data) {
            return try ForeignExchangeTable.quote(base: t.base, table: t.rates, date: try ForeignExchangeTable.day(t.date, now: now), source: "Frankfurter")
        }
        let p = try JSONDecoder().decode(Pair.self, from: data)
        guard p.base == "USD", p.quote == "CNY" else { throw ForeignExchangeError.invalidResponse }
        return try ForeignExchangeTable.quote(base: "USD", table: ["CNY": p.rate], date: try ForeignExchangeTable.day(p.date, now: now), source: "Frankfurter")
    }
}

/// fawazahmed0 currency-api on jsDelivr, with the project's own Cloudflare mirror as documented upstream.
struct CurrencyAPIForeignExchange: ForeignExchangeProviding {
    let session: URLSession
    init(session: URLSession = .shared) { self.session = session }
    func fetch() async throws -> ForeignExchangeQuote {
        do { return try Self.decode(try await ForeignExchangeTable.get("https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json", session: session)) }
        catch ForeignExchangeError.throttled(let until) { throw ForeignExchangeError.throttled(until) }
        catch is CancellationError { throw CancellationError() }
        catch { return try Self.decode(try await ForeignExchangeTable.get("https://latest.currency-api.pages.dev/v1/currencies/usd.min.json", session: session)) }
    }
    static func decode(_ data: Data, now: Date = Date()) throws -> ForeignExchangeQuote {
        struct Payload: Decodable { let date: String; let usd: [String: Double] }
        let p = try JSONDecoder().decode(Payload.self, from: data)
        return try ForeignExchangeTable.quote(base: "USD", table: p.usd, date: try ForeignExchangeTable.day(p.date, now: now), source: "currency-api")
    }
}

/// Ordered keyless sources; each keeps its own persisted cooldown, and the last good table is reused on failure.
actor ResilientForeignExchange: ForeignExchangeProviding {
    nonisolated var dailyReference:Bool { true }
    private let sources: [(name: String, provider: any ForeignExchangeProviding)]
    private let defaults: UserDefaults
    private let now: @Sendable () -> Date
    private var after: [String: Date] = [:]
    private var fetched: Date
    private var cached: ForeignExchangeQuote?
    static let cacheVersion = 2
    static let defaultSources: [(name: String, provider: any ForeignExchangeProviding)] = [
        ("openER", OpenERForeignExchange()), ("primary", ReferenceForeignExchange()),
        ("currencyAPI", CurrencyAPIForeignExchange()), ("reference", ECBForeignExchange()),
    ]
    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.ForeignExchange.v4")!, sources: [(name: String, provider: any ForeignExchangeProviding)] = ResilientForeignExchange.defaultSources, now: @escaping @Sendable () -> Date = { Date() }) {
        self.defaults = defaults; self.sources = sources; self.now = now
        for s in sources { after[s.name] = Date(timeIntervalSince1970: defaults.double(forKey: s.name + "After")) }
        fetched = Date(timeIntervalSince1970: defaults.double(forKey: "referenceFetched"))
        if defaults.integer(forKey: "tableVersion") >= Self.cacheVersion, let data = defaults.data(forKey: "referenceQuote"),
           let q = try? JSONDecoder().decode(ForeignExchangeQuote.self, from: data), q.valid, q.isReference { cached = q }
    }
    init(defaults: UserDefaults, primary: any ForeignExchangeProviding, reference: any ForeignExchangeProviding, now: @escaping @Sendable () -> Date = { Date() }) {
        self.init(defaults: defaults, sources: [("primary", primary), ("reference", reference)], now: now)
    }
    private func setAfter(_ name: String, _ date: Date) {
        after[name] = date; defaults.set(date.timeIntervalSince1970, forKey: name + "After")
    }
    func fetch() async throws -> ForeignExchangeQuote {
        try Task.checkCancellation()
        let time = now()
        let usable = cached.flatMap { q in q.timestamp <= time.addingTimeInterval(300) && time.timeIntervalSince(q.timestamp) <= 10 * 86400 ? q : nil }
        if let usable, time.timeIntervalSince(fetched) < 6 * 3600 { return usable }
        var lastError: Error?
        for s in sources {
            after[s.name] = max(after[s.name] ?? .distantPast, Date(timeIntervalSince1970: defaults.double(forKey: s.name + "After")))
            guard time >= after[s.name]! else { continue }
            // Reserve before awaiting so a disappearing view cannot cause an immediate retry.
            setAfter(s.name, time.addingTimeInterval(60))
            do {
                var q = try await s.provider.fetch(); try Task.checkCancellation()
                guard q.valid, q.timestamp <= time.addingTimeInterval(300), time.timeIntervalSince(q.timestamp) <= 10 * 86400 else { throw ForeignExchangeError.invalidResponse }
                q.reference = true
                cached = q; fetched = time
                defaults.set(try JSONEncoder().encode(q), forKey: "referenceQuote"); defaults.set(time.timeIntervalSince1970, forKey: "referenceFetched")
                defaults.set(Self.cacheVersion, forKey: "tableVersion")
                return q
            } catch {
                if error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
                if case ForeignExchangeError.throttled(let until) = error { setAfter(s.name, max(after[s.name]!, until)) }
                else { setAfter(s.name, time.addingTimeInterval(300)) }
                lastError = error
            }
        }
        if let usable { return usable }
        if let lastError { throw lastError }
        throw ForeignExchangeError.throttled(sources.compactMap { after[$0.name] }.min() ?? time.addingTimeInterval(300))
    }
}

/// ECB publishes EUR base rates; every other currency is cross-converted through USD.
struct ECBForeignExchange: ForeignExchangeProviding {
    let session: URLSession
    init(session: URLSession = .shared) { self.session = session }
    func fetch() async throws -> ForeignExchangeQuote { try Self.decode(try await ForeignExchangeTable.get("https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml", session: session)) }
    static func decode(_ data: Data, now: Date = Date()) throws -> ForeignExchangeQuote {
        guard data.count < 1_048_576 else { throw ForeignExchangeError.invalidResponse }
        let delegate = RatesParser(), parser = XMLParser(data: data)
        parser.delegate = delegate; parser.shouldResolveExternalEntities = false
        guard parser.parse(), let day = delegate.date else { throw ForeignExchangeError.invalidResponse }
        return try ForeignExchangeTable.quote(base: "EUR", table: delegate.rates, date: try ForeignExchangeTable.day(day, now: now), source: "ECB")
    }
    private final class RatesParser: NSObject, XMLParserDelegate {
        var date: String?
        var rates: [String: Double] = [:]
        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            guard elementName == "Cube" else { return }
            if let day = attributes["time"] { guard date == nil else { parser.abortParsing(); return }; date = day }
            if let currency = attributes["currency"] {
                guard rates[currency] == nil, let raw = attributes["rate"], let value = Double(raw) else { parser.abortParsing(); return }
                rates[currency] = value
            }
        }
    }
}
