import Foundation

/// Independent ECB daily reference rate. It is explicitly distinguished from intraday CNY.
struct ReferenceForeignExchange: ForeignExchangeProviding {
    let session: URLSession
    init(session: URLSession = .shared) { self.session = session }
    func fetch() async throws -> ForeignExchangeQuote {
        var request = URLRequest(url: URL(string: "https://api.frankfurter.dev/v2/rate/USD/CNY?providers=ecb")!)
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
        return try Self.decode(data)
    }
    static func decode(_ data: Data, now: Date = Date()) throws -> ForeignExchangeQuote {
        struct Payload: Decodable { let date: String; let base: String; let quote: String; let rate: Double }
        let p = try JSONDecoder().decode(Payload.self, from: data)
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(secondsFromGMT: 0); f.dateFormat = "yyyy-MM-dd"; f.isLenient = false
        guard p.base == "USD", p.quote == "CNY", p.date.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil,
              let date = f.date(from: p.date), date <= now.addingTimeInterval(300), now.timeIntervalSince(date) <= 10 * 86400 else { throw ForeignExchangeError.invalidResponse }
        let result = ForeignExchangeQuote(rate: p.rate, timestamp: date, reference: true)
        guard result.valid else { throw ForeignExchangeError.invalidResponse }
        return result
    }
}

/// Independent services retain their own cooldowns and a shared six-hour daily-rate cache.
actor ResilientForeignExchange: ForeignExchangeProviding {
    private let primary: any ForeignExchangeProviding
    private let reference: any ForeignExchangeProviding
    private let defaults: UserDefaults
    private let now: @Sendable () -> Date
    private var primaryAfter: Date
    private var referenceAfter: Date
    private var referenceFetched: Date
    private var cachedReference: ForeignExchangeQuote?
    private var failures = 0
    init(defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.ForeignExchange.v4")!, primary: any ForeignExchangeProviding = ReferenceForeignExchange(), reference: any ForeignExchangeProviding = ECBForeignExchange(), now: @escaping @Sendable () -> Date = { Date() }) {
        self.defaults = defaults; self.primary = primary; self.reference = reference; self.now = now
        primaryAfter = Date(timeIntervalSince1970: defaults.double(forKey: "primaryAfter"))
        referenceAfter = Date(timeIntervalSince1970: defaults.double(forKey: "referenceAfter"))
        referenceFetched = Date(timeIntervalSince1970: defaults.double(forKey: "referenceFetched"))
        if let data = defaults.data(forKey: "referenceQuote"), let q = try? JSONDecoder().decode(ForeignExchangeQuote.self, from: data), q.valid, q.isReference { cachedReference = q }
    }
    func fetch() async throws -> ForeignExchangeQuote {
        try Task.checkCancellation()
        let time = now()
        primaryAfter = max(primaryAfter, Date(timeIntervalSince1970: defaults.double(forKey: "primaryAfter")))
        if let cachedReference, time.timeIntervalSince(referenceFetched) < 6 * 3600,
           cachedReference.timestamp <= time.addingTimeInterval(300), time.timeIntervalSince(cachedReference.timestamp) <= 10 * 86400 { return cachedReference }
        if time >= primaryAfter {
            // Reserve even if the view disappears during an in-flight request.
            primaryAfter = time.addingTimeInterval(60); defaults.set(primaryAfter.timeIntervalSince1970, forKey: "primaryAfter")
            do {
                let q = try await primary.fetch()
                try Task.checkCancellation()
                guard q.valid, q.isReference, q.timestamp <= time.addingTimeInterval(300), time.timeIntervalSince(q.timestamp) <= 10 * 86400 else { throw ForeignExchangeError.invalidResponse }
                failures = 0
                cachedReference = q; referenceFetched = time
                defaults.set(try JSONEncoder().encode(q), forKey: "referenceQuote"); defaults.set(time.timeIntervalSince1970, forKey: "referenceFetched")
                return q
            } catch {
                if error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
                failures = min(4, failures + 1)
                if case ForeignExchangeError.throttled(let until) = error { primaryAfter = max(primaryAfter, until) }
                else { primaryAfter = time.addingTimeInterval(min(900, 60 * pow(2, Double(failures)))) }
                defaults.set(primaryAfter.timeIntervalSince1970, forKey: "primaryAfter")
            }
        }
        try Task.checkCancellation()
        let usable = cachedReference.flatMap { q in
            q.timestamp <= time.addingTimeInterval(300) && time.timeIntervalSince(q.timestamp) <= 10 * 86400 ? q : nil
        }
        if let usable, time.timeIntervalSince(referenceFetched) < 6 * 3600 { return usable }
        guard time >= referenceAfter else {
            if let usable { return usable }
            throw ForeignExchangeError.throttled(referenceAfter)
        }
        referenceAfter = time.addingTimeInterval(300); defaults.set(referenceAfter.timeIntervalSince1970, forKey: "referenceAfter")
        do {
            var q = try await reference.fetch(); try Task.checkCancellation()
            guard q.valid, q.timestamp <= time.addingTimeInterval(300), time.timeIntervalSince(q.timestamp) <= 10 * 86400 else { throw ForeignExchangeError.invalidResponse }
            q.reference = true; cachedReference = q; referenceFetched = time
            defaults.set(try JSONEncoder().encode(q), forKey: "referenceQuote"); defaults.set(time.timeIntervalSince1970, forKey: "referenceFetched")
            return q
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            if case ForeignExchangeError.throttled(let until) = error {
                referenceAfter = max(referenceAfter, until); defaults.set(referenceAfter.timeIntervalSince1970, forKey: "referenceAfter")
            }
            if let usable { return usable }
            throw error
        }
    }
}

/// ECB publishes EUR base rates. CNY per USD is (CNY per EUR) / (USD per EUR).
struct ECBForeignExchange: ForeignExchangeProviding {
    let session: URLSession
    init(session: URLSession = .shared) { self.session = session }
    func fetch() async throws -> ForeignExchangeQuote {
        var request = URLRequest(url: URL(string: "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml")!)
        request.timeoutInterval = 8
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ForeignExchangeError.invalidResponse }
        guard http.statusCode == 200 else {
            if [403, 418, 429].contains(http.statusCode) { throw ForeignExchangeError.throttled(ForeignExchangeRetry.cooldown(status: http.statusCode, retryAfter: http.value(forHTTPHeaderField: "Retry-After"))) }
            throw ForeignExchangeError.unavailable(http.statusCode)
        }
        return try Self.decode(data)
    }
    static func decode(_ data: Data, now: Date = Date()) throws -> ForeignExchangeQuote {
        guard data.count < 1_048_576 else { throw ForeignExchangeError.invalidResponse }
        let delegate = RatesParser(), parser = XMLParser(data: data)
        parser.delegate = delegate; parser.shouldResolveExternalEntities = false
        guard parser.parse(), let date = delegate.date, let usd = delegate.rates["USD"], let cny = delegate.rates["CNY"], usd.isFinite, cny.isFinite, usd > 0, cny > 0 else { throw ForeignExchangeError.invalidResponse }
        let payload: [String: Any] = ["date": date, "base": "USD", "quote": "CNY", "rate": cny / usd]
        return try ReferenceForeignExchange.decode(JSONSerialization.data(withJSONObject: payload), now: now)
    }
    private final class RatesParser: NSObject, XMLParserDelegate {
        var date: String?
        var rates: [String: Double] = [:]
        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            guard elementName == "Cube" else { return }
            if let day = attributes["time"] { guard date == nil else { parser.abortParsing(); return }; date = day }
            if let currency = attributes["currency"], ["USD", "CNY"].contains(currency) {
                guard rates[currency] == nil, let raw = attributes["rate"], let value = Double(raw) else { parser.abortParsing(); return }
                rates[currency] = value
            }
        }
    }
}
