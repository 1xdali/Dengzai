import Foundation
import CoreFoundation
import Combine

enum ForeignExchangeEndpoints {
    static let openER = "https://open.er-api.com/v6/latest/USD"
    static let frankfurter = "https://api.frankfurter.dev/v1/latest?base=USD"
    static let currencyAPI = "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json"
    static let currencyAPIMirror = "https://latest.currency-api.pages.dev/v1/currencies/usd.min.json"
    static let ecb = "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml"

    static let hosts = [openER, frankfurter, currencyAPI, currencyAPIMirror, ecb]
        .compactMap { URL(string: $0)?.host }
}

struct ForeignExchangeQuote: Codable, Equatable, Sendable {
    /// CNY per one USD; kept separately so older caches and plugin replies stay decodable.
    let rate: Double
    let timestamp: Date
    var reference: Bool? = nil
    /// CNY per one unit of each currency code.
    var rates: [String: Double]? = nil
    var source: String? = nil
    var isReference: Bool { reference == true }
    var valid: Bool { rate.isFinite && rate > 0 && rate < 100 }
    var formattedRate: String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), rate) }
    func cnyPerUnit(_ code: String) -> Double? {
        if code == "USD" { return rate }
        guard let value = rates?[code], value.isFinite, value > 0 else { return nil }
        return value
    }
}

struct ForeignExchangeCurrency: Identifiable, Hashable, Sendable {
    let code: String
    let name: String
    let symbol: String
    /// Small-unit currencies are shown per 100/1000 so the CNY figure stays readable.
    let unit: Double
    var id: String { code }
    static let all: [ForeignExchangeCurrency] = [
        .init(code: "USD", name: "美元", symbol: "$", unit: 1),
        .init(code: "EUR", name: "欧元", symbol: "€", unit: 1),
        .init(code: "JPY", name: "日元", symbol: "JP¥", unit: 100),
        .init(code: "GBP", name: "英镑", symbol: "£", unit: 1),
        .init(code: "HKD", name: "港币", symbol: "HK$", unit: 1),
        .init(code: "KRW", name: "韩元", symbol: "₩", unit: 1000),
        .init(code: "TWD", name: "新台币", symbol: "NT$", unit: 1),
        .init(code: "SGD", name: "新加坡元", symbol: "S$", unit: 1),
        .init(code: "AUD", name: "澳元", symbol: "A$", unit: 1),
        .init(code: "CAD", name: "加元", symbol: "C$", unit: 1),
        .init(code: "CHF", name: "瑞士法郎", symbol: "CHF ", unit: 1),
        .init(code: "THB", name: "泰铢", symbol: "฿", unit: 1),
        .init(code: "MOP", name: "澳门元", symbol: "MOP$", unit: 1),
        .init(code: "NZD", name: "新西兰元", symbol: "NZ$", unit: 1),
        .init(code: "MYR", name: "林吉特", symbol: "RM", unit: 1),
        .init(code: "RUB", name: "卢布", symbol: "₽", unit: 1),
    ]
    static var codes: [String] { all.map(\.code) }
    static func find(_ code: String) -> ForeignExchangeCurrency? { all.first { $0.code == code } }
    static let selectionKey = "foreignExchangeCurrencies"
    static let maximumSelection = 1
    static func selection(_ raw: String) -> [ForeignExchangeCurrency] {
        let picked = raw.split(separator: ",").compactMap { find(String($0)) }
        return picked.isEmpty ? [all[0]] : Array(picked.prefix(maximumSelection))
    }
    func label(_ quote: ForeignExchangeQuote?) -> String {
        let unitText = unit == 1 ? "1" : String(Int(unit))
        guard let value = quote?.cnyPerUnit(code) else { return "\(symbol)\(unitText) ≈ ¥—" }
        let total = value * unit
        return "\(symbol)\(unitText) ≈ ¥" + String(format: total < 1 ? "%.3f" : "%.2f", locale: Locale(identifier: "en_US_POSIX"), total)
    }
}

enum ForeignExchangeError: Error {
    case invalidResponse, unavailable(Int), throttled(Date)
}

protocol ForeignExchangeProviding: Sendable {
    var dailyReference:Bool { get }
    func fetch() async throws -> ForeignExchangeQuote
}

enum ForeignExchangeRetry {
    static func cooldown(status: Int, retryAfter: String?, now: Date = Date()) -> Date {
        let fallback: Double = status == 429 ? 300 : 1800
        return now.addingTimeInterval(max(fallback, HTTPRetryAfter.delay(retryAfter, fallback: fallback, now: now)))
    }
}


extension ForeignExchangeProviding { var dailyReference:Bool { false } }

struct ExchangePluginReply:Codable {
    var quote:ForeignExchangeQuote?
    var retryAt:Date?
    var error:String?
}
