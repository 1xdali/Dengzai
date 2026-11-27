import Foundation

// MARK: - Result Models

enum CalcValueKind: Equatable, Sendable {
    case number
    case percent
    case apr
    case apy
    case monthlyRate
    case dailyRate
    case weeklyRate
    /// Unit price from DCA / average / pyramid plans. Not an amount, so it never enters totals.
    case price
    /// R multiple from take-profit plans. Not an amount, so it never enters totals.
    case multiple

    var isRate: Bool {
        switch self {
        case .apr, .apy, .monthlyRate, .dailyRate, .weeklyRate: return true
        default: return false
        }
    }
}

struct CalcDetailRow: Equatable, Identifiable, Sendable {
    var id: String { "\(label)-\(value)" }
    var label: String
    var value: String
    var note: String?
}

struct CalcLineResult: Equatable, Identifiable, Sendable {
    var id: Int { lineIndex }
    var lineIndex: Int
    var rawText: String
    var kind: LineKind
    var value: Double?
    var valueKind: CalcValueKind
    var displayText: String
    var copyText: String
    var subtitle: String?
    var details: [CalcDetailRow]
    var assignedVariable: String?
    var currency: String? = nil

    enum LineKind: Equatable, Sendable {
        case empty
        case header
        case comment
        case computed
        case subtotal
        case error(String)
    }

    static func blank(index: Int, raw: String, kind: LineKind = .empty) -> CalcLineResult {
        CalcLineResult(lineIndex: index, rawText: raw, kind: kind, value: nil, valueKind: .number,
                       displayText: "", copyText: "", subtitle: nil, details: [], assignedVariable: nil)
    }
}

struct CalcRateContext: Equatable, Sendable {
    /// USD value per 1 unit of each currency or crypto code (uppercase, e.g. "USD": 1, "CNY": 0.138, "BTC": 95000).
    var usdPerUnit: [String: Double]

    static let fallback = CalcRateContext(usdPerUnit: [
        "USD": 1.0, "USDT": 1.0, "USDC": 1.0,
        "CNY": 1.0 / 7.25, "RMB": 1.0 / 7.25,
        "HKD": 1.0 / 7.78, "EUR": 1.08, "GBP": 1.27,
        "JPY": 1.0 / 154.0, "KRW": 1.0 / 1390.0, "TWD": 1.0 / 32.4,
        "SGD": 1.0 / 1.34, "AUD": 0.65, "CAD": 1.0 / 1.39, "CHF": 1.13,
        "BTC": 90_000.0, "ETH": 3_200.0, "SOL": 210.0, "BNB": 620.0,
        "HYPE": 25.0, "XAU": 2_650.0, "DOGE": 0.35, "XRP": 1.2
    ])

    /// Codes refreshed from Binance / open.er-api during this session, and codes read from the exchange plugin's cache.
    /// Anything else still comes from `fallback`.
    var liveCodes: Set<String> = []
    var cachedCodes: Set<String> = []
    static let usdPeggedCodes: Set<String> = ["USD", "USDT", "USDC"]

    func freshness(_ codes: String...) -> String {
        let upper = codes.map { $0.uppercased() }
        if upper.allSatisfy({ Self.usdPeggedCodes.contains($0) || liveCodes.contains($0) }) { return L("实时") }
        if upper.allSatisfy({ Self.usdPeggedCodes.contains($0) || liveCodes.contains($0) || cachedCodes.contains($0) }) { return L("缓存汇率") }
        return L("离线参考价")
    }

    func rate(from: String, to: String) -> Double? {
        guard let fromUSD = usdPerUnit[from.uppercased()],
              let toUSD = usdPerUnit[to.uppercased()],
              fromUSD > 0, toUSD > 0 else { return nil }
        return fromUSD / toUSD
    }
}

struct CalcSheetEvaluation: Equatable, Sendable {
    var lines: [CalcLineResult]
    /// Sum of amount lines (prices, R multiples, rates and percentages excluded), in `numericSumCurrency` when set.
    var numericSum: Double?
    /// Formatted total; "—" when amounts mix currencies that cannot be converted.
    var numericSumText: String?
    var numericSumCopy: String?
    var numericSumCurrency: String?
    var numericCount: Int
    var computedCount: Int
    /// All variable names defined in the sheet (including multi-word variables) for green syntax highlighting.
    var definedVariables: [String]
}

// MARK: - Engine

enum CalcPadEngine {
    static func evaluate(text: String, rates: CalcRateContext = .fallback, subtotalLines: Set<Int> = [],
                         cache: CalcEvaluationCache? = nil) -> CalcSheetEvaluation {
        let rawLines = text.components(separatedBy: "\n")
        var scope = Scope()
        scope.rates = rates
        cache?.begin(rates: rates)
        var results: [CalcLineResult] = []
        results.reserveCapacity(rawLines.count)

        var total = AmountTotal()
        var block = AmountTotal()
        var computedCount = 0

        for (idx, raw) in rawLines.enumerated() {
            let lineNo = idx + 1
            let prepared = cache?.prepared(raw) ?? prepare(raw)

            func appendSubtotal() {
                if block.count > 0 {
                    if let text = block.display {
                        let value = CalcValue(value: block.sum, kind: .number, currency: block.currency)
                        scope.lineValues[lineNo] = value
                        computedCount += 1
                        results.append(CalcLineResult(
                            lineIndex: idx, rawText: raw, kind: .subtotal, value: block.sum, valueKind: .number,
                            displayText: text, copyText: formatNumber(block.sum),
                            subtitle: LF("小计 (%d 项)", block.count), details: [], assignedVariable: nil,
                            currency: block.currency
                        ))
                    } else {
                        results.append(CalcLineResult(
                            lineIndex: idx, rawText: raw, kind: .subtotal, value: nil, valueKind: .number,
                            displayText: "—", copyText: "", subtitle: L("币种无法合并"), details: [], assignedVariable: nil
                        ))
                    }
                } else {
                    results.append(.blank(index: idx, raw: raw, kind: .empty))
                }
                block = AmountTotal()
            }

            let varName: String?
            let exprText: String
            switch prepared {
            case .blank:
                if subtotalLines.contains(idx) { appendSubtotal() } else { results.append(.blank(index: idx, raw: raw, kind: .empty)) }
                continue
            case .subtotal:
                appendSubtotal()
                continue
            case .header:
                block = AmountTotal()
                results.append(.blank(index: idx, raw: raw, kind: .header))
                continue
            case .comment:
                results.append(.blank(index: idx, raw: raw, kind: .comment))
                continue
            case .code(let name, let expr):
                varName = name
                exprText = expr
            }

            let evaluated = cache.map { $0.outcome(for: exprText, scope: scope) { evaluateExpression(exprText, scope: $0, rates: rates) } }
                ?? evaluateExpression(exprText, scope: scope, rates: rates)
            guard let outcome = evaluated else {
                results.append(.blank(index: idx, raw: raw, kind: .empty))
                continue
            }
            let value = CalcValue(value: outcome.value, kind: outcome.valueKind, currency: outcome.currency)
            if let name = varName { scope.define(name, value) }
            scope.lineValues[lineNo] = value
            computedCount += 1
            if outcome.valueKind == .number {
                total.add(outcome.value, currency: outcome.currency, rates: rates)
                block.add(outcome.value, currency: outcome.currency, rates: rates)
            }
            results.append(CalcLineResult(
                lineIndex: idx, rawText: raw, kind: .computed, value: outcome.value, valueKind: outcome.valueKind,
                displayText: outcome.displayText, copyText: outcome.copyText, subtitle: outcome.subtitle,
                details: outcome.details, assignedVariable: varName, currency: outcome.currency
            ))
        }

        return CalcSheetEvaluation(
            lines: results,
            numericSum: total.count > 0 && !total.unconvertible ? total.sum : nil,
            numericSumText: total.count > 0 ? (total.display ?? "—") : nil,
            numericSumCopy: total.count > 0 && !total.unconvertible ? formatNumber(total.sum) : nil,
            numericSumCurrency: total.currency,
            numericCount: total.count,
            computedCount: computedCount,
            definedVariables: scope.order
        )
    }

    // MARK: - Formatting

    /// Fixed-point digits without Foundation/ICU formatters, which dominated evaluation time.
    private static func fixedDigits(_ absVal: Double, digits: Int) -> (integer: String, fraction: String) {
        let scale = pow(10.0, Double(digits))
        let scaled = (absVal * scale).rounded()
        guard scaled < 9e15 else {
            let fixed = String(format: "%.\(digits)f", absVal)
            guard let dot = fixed.firstIndex(of: ".") else { return (fixed, "") }
            return (String(fixed[..<dot]), String(fixed[fixed.index(after: dot)...]))
        }
        let n = UInt64(scaled)
        let unit = UInt64(scale)
        let integer = String(n / unit)
        guard digits > 0 else { return (integer, "") }
        var fraction = String(n % unit)
        if fraction.count < digits { fraction = String(repeating: "0", count: digits - fraction.count) + fraction }
        return (integer, fraction)
    }

    /// Locale-independent grouping ("1,234.56") so results read the same on every system region.
    static func formatNumber(_ value: Double, maxDecimals: Int = 2) -> String {
        guard value.isFinite else { return "—" }
        let absVal = abs(value)
        let digits: Int
        if absVal > 0 && absVal < 0.01 {
            digits = max(maxDecimals, 6)
        } else if absVal > 0 && absVal < 1 {
            digits = max(maxDecimals, 4)
        } else {
            digits = maxDecimals
        }
        var (integer, fraction) = fixedDigits(absVal, digits: digits)
        while fraction.hasSuffix("0") { fraction.removeLast() }
        var grouped = ""
        grouped.reserveCapacity(integer.count + integer.count / 3)
        let count = integer.count
        for (offset, ch) in integer.enumerated() {
            if offset > 0 && (count - offset) % 3 == 0 { grouped.append(",") }
            grouped.append(ch)
        }
        let isZero = grouped == "0" && fraction.isEmpty
        return (value < 0 && !isZero ? "-" : "") + grouped + (fraction.isEmpty ? "" : "." + fraction)
    }

    /// Amounts in subtitles and details always show cents ("+941.70"), unlike answers which trim zeros.
    static func formatMoney(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let (integer, fraction) = fixedDigits(abs(value), digits: 2)
        var grouped = ""
        let count = integer.count
        for (offset, ch) in integer.enumerated() {
            if offset > 0 && (count - offset) % 3 == 0 { grouped.append(",") }
            grouped.append(ch)
        }
        let isZero = integer.allSatisfy { $0 == "0" } && fraction == "00"
        return (value < 0 && !isZero ? "-" : "") + grouped + "." + fraction
    }

    static func formatPercent(_ ratio: Double, decimals: Int = 2, signed: Bool = false) -> String {
        guard ratio.isFinite else { return "—" }
        let pct = ratio * 100.0
        let sign = (signed && pct > 0) ? "+" : ""
        let digits: Int
        if abs(pct) > 0 && abs(pct) < 0.1 {
            digits = max(decimals, 4)
        } else if abs(pct) > 0 && abs(pct) < 1 {
            digits = max(decimals, 3)
        } else {
            digits = decimals
        }
        let (integer, fraction) = fixedDigits(abs(pct), digits: digits)
        let isZero = integer.allSatisfy { $0 == "0" } && fraction.allSatisfy { $0 == "0" }
        let minus = pct < 0 && !isZero ? "-" : ""
        return sign + minus + integer + (fraction.isEmpty ? "" : "." + fraction) + "%"
    }

    // MARK: - Internal Values

    fileprivate struct CalcValue: Equatable {
        var value: Double
        var kind: CalcValueKind
        var currency: String?
        /// Set when an operand in another currency was converted at the sheet's rates.
        var converted = false
    }

    private struct VariableNames {
        private struct Node {
            var children: [Character: Int] = [:]
            var name: String?
        }

        private var nodes = [Node()]

        mutating func insert(_ name: String) {
            var index = 0
            for char in name {
                if let child = nodes[index].children[char] {
                    index = child
                } else {
                    let child = nodes.count
                    nodes[index].children[char] = child
                    nodes.append(Node())
                    index = child
                }
            }
            nodes[index].name = name
        }

        func longestMatch(in chars: [Character], from start: Int) -> (name: String, end: Int)? {
            var index = 0
            var end = start
            var match: (String, Int)?
            while end < chars.count, let child = nodes[index].children[chars[end]] {
                let char = chars[end]
                index = child
                end += 1
                if let name = nodes[index].name,
                   end == chars.count || !char.isASCIILetterOrDigit || !chars[end].isASCIILetterOrDigit {
                    match = (name, end)
                }
            }
            return match
        }
    }

    fileprivate struct Scope {
        var rates: CalcRateContext = .fallback
        /// Changes whenever a new variable name is defined; longest-name matching depends on the whole set.
        var namesSignature = 0
        /// Collects the values a line reads, so its cached result can be reused while they stay the same.
        var reads: CalcEvaluationCache.Reads?
        var variables: [String: CalcValue] = [:]
        private var names = VariableNames()
        var order: [String] = []
        var lineValues: [Int: CalcValue] = [:]

        mutating func define(_ name: String, _ value: CalcValue) {
            if variables[name] == nil {
                order.append(name)
                var hasher = Hasher()
                hasher.combine(namesSignature)
                hasher.combine(name)
                namesSignature = hasher.finalize()
                names.insert(name)
            }
            variables[name] = value
        }

        func matchVariable(in chars: [Character], from start: Int) -> (CalcValue, Int)? {
            guard let match = names.longestMatch(in: chars, from: start),
                  let value = variables[match.name] else { return nil }
            reads?.variables.append((match.name, value))
            return (value, match.end)
        }

        func lineValue(_ lineNo: Int) -> CalcValue? {
            let value = lineValues[lineNo]
            reads?.lines.append((lineNo, value))
            return value
        }
    }

    private struct AmountTotal {
        var sum = 0.0
        var count = 0
        var currency: String?
        var unconvertible = false

        /// Plain numbers are read in the block's currency; other currencies convert at the sheet's rates.
        mutating func add(_ value: Double, currency code: String?, rates: CalcRateContext) {
            count += 1
            guard let code else { sum += value; return }
            guard let base = currency else { currency = code; sum += value; return }
            if code == base {
                sum += value
            } else if let rate = rates.rate(from: code, to: base) {
                sum += value * rate
            } else {
                unconvertible = true
            }
        }

        var display: String? {
            guard !unconvertible else { return nil }
            return currency.map { CalcPadEngine.formatCurrencyAmount(sum, code: $0) } ?? CalcPadEngine.formatNumber(sum)
        }
    }

    fileprivate struct EvalOutcome {
        var value: Double
        var valueKind: CalcValueKind
        var displayText: String
        var copyText: String
        var subtitle: String?
        var details: [CalcDetailRow] = []
        var currency: String? = nil
    }

    /// Each recognizer either does not apply (`skip`), claims the line but cannot produce a trustworthy
    /// answer (`fail`, which stops later recognizers from guessing), or returns a value.
    private enum Attempt {
        case skip
        case fail
        case value(EvalOutcome)
    }

    fileprivate enum PreparedLine {
        case blank
        case header
        case comment
        case subtotal
        case code(variable: String?, expression: String)
    }

    /// Classifies a line by its text alone, so the result can be reused while the line is unchanged.
    fileprivate static func prepare(_ raw: String) -> PreparedLine {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .blank }
        if trimmed.hasPrefix("#") { return .header }
        if trimmed.hasPrefix("//") { return .comment }
        let code = stripInlineComment(trimmed)
        let lower = code.lowercased()
        if lower == "小计" || lower == "subtotal" { return .subtotal }
        if code.isEmpty { return .comment }
        let (name, expr) = splitAssignment(code)
        return .code(variable: name, expression: expr)
    }

    private static func stripInlineComment(_ line: String) -> String {
        if let range = line.range(of: "//") {
            return String(line[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        return line
    }

    private static func splitAssignment(_ line: String) -> (String?, String) {
        guard line.utf8.contains(UInt8(ascii: "=")), let eq = line.firstIndex(of: "=") else { return (nil, line) }
        let beforeEq = line[..<eq]
        let afterIdx = line.index(after: eq)
        if afterIdx < line.endIndex && line[afterIdx] == "=" { return (nil, line) }
        if beforeEq.hasSuffix("!") || beforeEq.hasSuffix("<") || beforeEq.hasSuffix(">") { return (nil, line) }
        let lhs = beforeEq.trimmingCharacters(in: .whitespaces)
        let rhs = String(line[afterIdx...]).trimmingCharacters(in: .whitespaces)
        guard !lhs.isEmpty, !rhs.isEmpty, isValidVariableName(lhs) else { return (nil, line) }
        return (lhs, rhs)
    }

    private static let forbiddenNameScalars = CharacterSet(charactersIn: "+-*/^()[]{},:@%$#!=<>\t")

    private static func isValidVariableName(_ s: String) -> Bool {
        guard let first = s.unicodeScalars.first, !CharacterSet.decimalDigits.contains(first) else { return false }
        return s.unicodeScalars.allSatisfy { !forbiddenNameScalars.contains($0) }
    }

    // MARK: - Expression Dispatch

    private static func evaluateExpression(_ rawExpr: String, scope: Scope, rates: CalcRateContext) -> EvalOutcome? {
        let expr = normalizePunctuation(rawExpr)
        let sides = splitConversion(expr)
        let attempts: [() -> Attempt] = [
            { evaluatePercentageChange(expr, scope: scope, explicitOnly: true) },
            { evaluateFinancialFunction(expr, scope: scope) },
            { evaluateRecovery(expr) },
            { evaluateWinRate(expr) },
            { evaluateNaturalCAGR(expr, scope: scope) },
            { evaluateNaturalPlan(expr, scope: scope) },
            { evaluateRateConversion(expr, sides: sides, scope: scope) },
            { evaluateCurrencyConversion(sides: sides, scope: scope, rates: rates) },
            { evaluatePrincipalYield(expr, scope: scope) },
            { evaluatePercentageChange(expr, scope: scope) }
        ]
        for attempt in attempts {
            switch attempt() {
            case .value(let outcome): return outcome
            case .fail: return nil
            case .skip: continue
            }
        }
        return evaluateArithmetic(expr, scope: scope)
    }

    private static func evaluatePercentageChange(_ expr: String, scope: Scope, explicitOnly: Bool = false) -> Attempt {
        let lower = expr.lowercased()
        let asPercentTail = ["as a percent", "as percent", "as %", "as%", "in percent", "in %"].first { lower.hasSuffix($0) }
        let explicit = asPercentTail != nil || expr.contains("百分之多少") || expr.contains("涨多少") || expr.contains("跌多少") || expr.contains("涨跌")
        guard explicit || (!explicitOnly && expr.hasSuffix("%")) else { return .skip }
        var cleaned = expr
        if let tail = asPercentTail { cleaned = String(cleaned.dropLast(tail.count)) }
        for tail in ["是百分之多少", "百分之多少", "涨了多少", "跌了多少", "涨多少", "跌多少", "涨跌幅", "涨跌"] {
            cleaned = cleaned.replacingOccurrences(of: tail, with: "")
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespaces)
        if cleaned.hasSuffix("%") { cleaned = String(cleaned.dropLast()) }
        var sides: (String, String)?
        // The last "到" splits, so a plan that itself says "100 到 80" can sit on the left.
        for splitter in [" 到 ", "到", " to "] {
            if let range = cleaned.range(of: splitter, options: [.caseInsensitive, .backwards]) {
                sides = (String(cleaned[..<range.lowerBound]).trimmingCharacters(in: .whitespaces),
                         String(cleaned[range.upperBound...]).trimmingCharacters(in: .whitespaces))
                break
            }
        }
        guard let (l, r) = sides, !l.isEmpty, !r.isEmpty else { return .skip }
        // A plan on the left ("金字塔(...) 到 85") compares the target price against the plan's average.
        func operand(_ s: String) -> CalcValue? {
            for attempt in [evaluateFinancialFunction(s, scope: scope), evaluateNaturalPlan(s, scope: scope)] {
                if case .value(let o) = attempt { return CalcValue(value: o.value, kind: o.valueKind, currency: o.currency) }
            }
            return evaluateValue(s, scope: scope)
        }
        guard let a = operand(l)?.value, let b = operand(r)?.value else { return .skip }
        guard abs(a) > 1e-12 else { return .fail }
        let change = (b - a) / a
        let formatted = formatPercent(change, decimals: 2)
        return .value(EvalOutcome(value: change, valueKind: .percent, displayText: formatted, copyText: formatted,
                                  subtitle: "\(formatNumber(a, maxDecimals: 4)) → \(formatNumber(b, maxDecimals: 4))"))
    }

    // MARK: - Trading Odds (win rate × reward:risk, loss recovery)

    private static let ratioRegex = try! NSRegularExpression(pattern: #"([0-9]+(?:\.[0-9]+)?)\s*:\s*([0-9]+(?:\.[0-9]+)?)"#)
    private static let rMultipleRegex = try! NSRegularExpression(pattern: #"([0-9]+(?:\.[0-9]+)?)\s*R(?![A-Za-z])"#, options: .caseInsensitive)
    private static let bareRatioRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:盈亏比|风险回报比|回报比|风报比|赔率|(?<![A-Za-z])rr(?![A-Za-z]))\s*(?:是|为|=)?\s*([0-9]+(?:\.[0-9]+)?)(?!\s*[%0-9.:])"#)
    private static let numberRegex = try! NSRegularExpression(pattern: #"[0-9]+(?:\.[0-9]+)?"#)
    private static let riskRewardWordRegex = try! NSRegularExpression(pattern: #"(?i)(?<![A-Za-z])(rr|r:r|r/r|risk ?reward)(?![A-Za-z])"#)

    private static func ratioLabel(_ r: Double) -> String { "\(formatNumber(r, maxDecimals: 2)):1" }

    private static func signedR(_ v: Double) -> String {
        (v > 1e-9 ? "+" : "") + formatNumber(abs(v) < 1e-9 ? 0 : v, maxDecimals: 2) + "R"
    }

    /// "胜率 40% 盈亏比 2:1", "盈亏比 3:1 保本胜率", "胜率 40% 保本盈亏比".
    private static func evaluateWinRate(_ expr: String) -> Attempt {
        guard !expr.contains("(") else { return .skip }
        let lower = expr.lowercased()
        let ns = expr as NSString
        let full = NSRange(location: 0, length: ns.length)
        let hasWin = lower.contains("胜率") || lower.contains("winrate") || lower.contains("win rate")
        let riskFirst = lower.contains("风险回报比") || riskRewardWordRegex.firstMatch(in: expr, range: full) != nil
        let hasRatio = riskFirst || ["盈亏比", "回报比", "风报比", "赔率"].contains { lower.contains($0) }
        guard hasWin || hasRatio else { return .skip }

        var reward: Double?
        if let m = ratioRegex.firstMatch(in: expr, range: full),
           let a = Double(ns.substring(with: m.range(at: 1))), let b = Double(ns.substring(with: m.range(at: 2))), a > 0, b > 0 {
            // Reward comes first ("2:1"), except a risk-first wording written small-to-large ("风险回报比 1:3").
            reward = riskFirst && a < b ? b / a : a / b
        } else if let m = rMultipleRegex.firstMatch(in: expr, range: full), let r = Double(ns.substring(with: m.range(at: 1))), r > 0 {
            reward = r
        } else if let m = bareRatioRegex.firstMatch(in: expr, range: full), let r = Double(ns.substring(with: m.range(at: 1))) {
            // "盈亏比 2" means 2:1.
            guard r > 0 else { return .fail }
            reward = r
        }
        var winRate: Double?
        if let m = percentRegex.firstMatch(in: expr, range: full), let p = Double(ns.substring(with: m.range(at: 1))) {
            winRate = p / 100.0
        }
        switch (winRate, reward) {
        case let (p?, r?):
            guard p >= 0, p <= 1 else { return .fail }
            return .value(makeExpectancyOutcome(winRate: p, reward: r))
        case let (nil, r?):
            guard hasWin else { return .skip }
            let need = 1.0 / (1.0 + r)
            return .value(EvalOutcome(
                value: need, valueKind: .percent,
                displayText: formatPercent(need, decimals: 2), copyText: formatPercent(need, decimals: 2),
                subtitle: LF("盈亏比 %@ 的保本胜率", ratioLabel(r)),
                details: [
                    .init(label: L("盈亏比"), value: ratioLabel(r)),
                    .init(label: L("保本胜率"), value: formatPercent(need, decimals: 2), note: L("高于此胜率才有正期望"))
                ]
            ))
        case let (p?, nil):
            // Any number besides the win rate is an input we could not read; never answer a different question.
            let numbers = numberRegex.numberOfMatches(in: expr, range: full)
            guard numbers == 1 else { return .fail }
            guard hasRatio, p > 0, p <= 1 else { return .skip }
            let need = (1.0 - p) / p
            return .value(EvalOutcome(
                value: need, valueKind: .multiple,
                displayText: ratioLabel(need), copyText: ratioLabel(need),
                subtitle: LF("胜率 %@ 的保本盈亏比", formatPercent(p, decimals: 0)),
                details: [
                    .init(label: L("胜率"), value: formatPercent(p, decimals: 2)),
                    .init(label: L("保本盈亏比"), value: ratioLabel(need), note: L("高于此盈亏比才有正期望"))
                ]
            ))
        default:
            return .skip
        }
    }

    private static func makeExpectancyOutcome(winRate p: Double, reward r: Double) -> EvalOutcome {
        let ev = p * r - (1.0 - p)
        let verdict = ev > 1e-9 ? L("获利") : (ev < -1e-9 ? L("亏损") : L("打平"))
        let breakeven = 1.0 / (1.0 + r)
        var details: [CalcDetailRow] = [
            .init(label: L("胜率"), value: formatPercent(p, decimals: 2)),
            .init(label: L("盈亏比"), value: ratioLabel(r)),
            .init(label: L("每笔期望"), value: signedR(ev), note: verdict),
            .init(label: L("保本胜率"), value: formatPercent(breakeven, decimals: 2))
        ]
        if p > 0 { details.append(.init(label: L("保本盈亏比"), value: ratioLabel((1.0 - p) / p))) }
        details.append(.init(label: L("100 笔期望"), value: signedR(ev * 100)))
        return EvalOutcome(
            value: ev, valueKind: .multiple,
            displayText: "\(verdict) \(signedR(ev))", copyText: signedR(ev),
            subtitle: LF("每笔期望 %@ · 保本胜率 %@", signedR(ev), formatPercent(breakeven, decimals: 2)),
            details: details
        )
    }

    /// "亏损 30% 回本", "-50% 回本需要涨多少", "弥补 20% 亏损".
    private static func evaluateRecovery(_ expr: String) -> Attempt {
        guard !expr.contains("(") else { return .skip }
        let lower = expr.lowercased()
        guard ["回本", "弥补", "recover", "break even", "breakeven"].contains(where: { lower.contains($0) }) else { return .skip }
        let ns = expr as NSString
        let matches = percentRegex.matches(in: expr, range: NSRange(location: 0, length: ns.length))
        guard matches.count == 1, let pct = Double(ns.substring(with: matches[0].range(at: 1))) else { return .skip }
        let loss = pct / 100.0
        guard loss > 0, loss < 1 else { return .fail }
        return .value(makeRecoveryOutcome(loss: loss))
    }

    private static func makeRecoveryOutcome(loss: Double) -> EvalOutcome {
        let need = 1.0 / (1.0 - loss) - 1.0
        let text = formatPercent(need, decimals: 2, signed: true)
        return EvalOutcome(
            value: need, valueKind: .percent,
            displayText: text, copyText: text,
            subtitle: LF("亏损 %@ 后需涨 %@ 回本", formatPercent(loss, decimals: 2), text),
            details: [
                .init(label: L("初始损失"), value: formatPercent(-loss, decimals: 2)),
                .init(label: L("回本盈利"), value: text),
                .init(label: L("示例"), value: "100 → \(formatNumber(100 * (1 - loss))) → 100")
            ]
        )
    }

    // MARK: - Holding Period (CAGR)

    private struct HoldingPeriod {
        var days: Double
        var label: String
        var isDays: Bool = false
    }

    private static let durationRegex = try! NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9.])([0-9]+(?:\.[0-9]+)?|[一二两三四五六七八九十半]+)\s*(个月|个星期|星期|天|日|周|月|年|days?|d|weeks?|wks?|months?|mos?|years?|yrs?|y)(?![A-Za-z化利复率份])"#,
        options: .caseInsensitive)

    private static func chineseNumeral(_ s: String) -> Double? {
        if s == "半" { return 0.5 }
        let digits: [Character: Double] = ["一": 1, "二": 2, "两": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
        let chars = Array(s)
        if let ten = chars.firstIndex(of: "十") {
            guard chars.filter({ $0 == "十" }).count == 1, ten <= 1, chars.count - ten <= 2 else { return nil }
            guard let tens = ten == 0 ? 1 : digits[chars[0]],
                  let ones = ten + 1 < chars.count ? digits[chars[ten + 1]] : 0 else { return nil }
            return tens * 10 + ones
        }
        guard chars.count == 1 else { return nil }
        return digits[chars[0]]
    }

    private static func holdingPeriod(_ match: NSTextCheckingResult, in ns: NSString) -> HoldingPeriod? {
        let raw = ns.substring(with: match.range(at: 1))
        guard let n = Double(raw) ?? chineseNumeral(raw), n > 0 else { return nil }
        let count = formatNumber(n, maxDecimals: 2)
        switch ns.substring(with: match.range(at: 2)).lowercased() {
        case "年", "y", "yr", "yrs", "year", "years": return HoldingPeriod(days: n * 365, label: LF("%@ 年", count))
        case "月", "个月", "mo", "mos", "month", "months": return HoldingPeriod(days: n * 365 / 12, label: LF("%@ 个月", count))
        case "周", "星期", "个星期", "wk", "wks", "week", "weeks": return HoldingPeriod(days: n * 7, label: LF("%@ 周", count))
        default: return HoldingPeriod(days: n, label: LF("%@ 天", count), isDays: true)
        }
    }

    /// A whole argument written as a period ("3年", "6 个月"); a bare number stays in days.
    private static func holdingPeriodArgument(_ arg: String) -> HoldingPeriod? {
        let s = arg.trimmingCharacters(in: .whitespaces)
        let ns = s as NSString
        let full = NSRange(location: 0, length: ns.length)
        guard let m = durationRegex.firstMatch(in: s, range: full), m.range == full else { return nil }
        return holdingPeriod(m, in: ns)
    }

    private static func periodText(_ p: HoldingPeriod) -> String {
        p.isDays ? p.label : LF("%@ · %@ 天", p.label, formatNumber(p.days, maxDecimals: 1))
    }

    private static func makeCAGROutcome(cost: Double, current: Double, period: HoldingPeriod) -> EvalOutcome {
        let days = period.days
        let totalReturn = (current - cost) / cost
        let cagr = pow(current / cost, 365.0 / days) - 1.0
        let simpleAPR = totalReturn * (365.0 / days)
        let dailyRate = pow(current / cost, 1.0 / days) - 1.0
        return EvalOutcome(
            value: cagr,
            valueKind: .apy,
            displayText: "\(formatPercent(cagr, decimals: 2)) APY",
            copyText: formatPercent(cagr, decimals: 2),
            subtitle: LF("总收益 %@ · 单利 %@ APR", formatPercent(totalReturn, decimals: 2, signed: true), formatPercent(simpleAPR, decimals: 2)),
            details: [
                CalcDetailRow(label: L("投入成本"), value: formatMoney(cost)),
                CalcDetailRow(label: L("当前价值"), value: formatMoney(current), note: formatMoney(current - cost)),
                CalcDetailRow(label: L("持有期"), value: periodText(period)),
                CalcDetailRow(label: L("总收益率"), value: formatPercent(totalReturn, decimals: 2, signed: true)),
                CalcDetailRow(label: L("复利年化 (APY)"), value: formatPercent(cagr, decimals: 2)),
                CalcDetailRow(label: L("单利年化 (APR)"), value: formatPercent(simpleAPR, decimals: 2)),
                CalcDetailRow(label: L("等效日化"), value: formatPercent(dailyRate, decimals: 4))
            ]
        )
    }

    /// "10万 到 11.5万 按三年 年化", "100 to 150 over 3 years cagr".
    private static func evaluateNaturalCAGR(_ expr: String, scope: Scope) -> Attempt {
        let lower = expr.lowercased()
        guard lower.contains("年化") || lower.contains("cagr"), !expr.contains("%"), !expr.contains("(") else { return .skip }
        let ns = expr as NSString
        guard let m = durationRegex.firstMatch(in: expr, range: NSRange(location: 0, length: ns.length)),
              let period = holdingPeriod(m, in: ns) else { return .skip }
        var rest = ns.replacingCharacters(in: m.range, with: " ")
        for word in ["年化收益率", "年化收益", "年化率", "年化", "cagr", "来算", "计算", "是多少", "多少", "持有", "按", "算"] {
            rest = rest.replacingOccurrences(of: word, with: " ", options: .caseInsensitive)
        }
        rest = rest.replacingOccurrences(of: #"(?i)(?<![A-Za-z])(over|for|in)(?![A-Za-z])"#, with: " ", options: .regularExpression)
        var sides: (String, String)?
        for splitter in [" to ", "到"] {
            if let range = rest.range(of: splitter, options: .caseInsensitive) {
                sides = (String(rest[..<range.lowerBound]).trimmingCharacters(in: .whitespaces),
                         String(rest[range.upperBound...]).trimmingCharacters(in: .whitespaces))
                break
            }
        }
        guard let (l, r) = sides, !l.isEmpty, !r.isEmpty,
              let cost = evaluateValue(l, scope: scope)?.value, let current = evaluateValue(r, scope: scope)?.value else { return .skip }
        guard cost > 0, current > 0 else { return .fail }
        return .value(makeCAGROutcome(cost: cost, current: current, period: period))
    }

    /// 金字塔: even price steps from high to low, weights 1…n growing toward the low end.
    private static func makePyramidOutcome(top a: Double, bottom b: Double, total: Double, count n: Double) -> EvalOutcome? {
        guard a > 0, b > 0, total > 0, n >= 1, n <= 500, n == n.rounded() else { return nil }
        let count = Int(n)
        let high = max(a, b)
        let low = min(a, b)
        let step = count > 1 ? (high - low) / Double(count - 1) : 0
        let totalWeight = Double(count * (count + 1)) / 2
        let orders: [(price: Double, amount: Double)] = (0..<count).map { index in
            let price = high - Double(index) * step
            let weight = Double(index + 1)
            let amount = total * weight / totalWeight
            return (price, amount)
        }
        return makeLadderOutcome(orders, unit: L("单"),
                                 summary: LF("%d 单 · %@ → %@", count, formatNumber(high, maxDecimals: 4), formatNumber(low, maxDecimals: 4)))
    }

    /// DCA: equal amounts, each order `interval` lower than the entry price than the one before.
    private static func makeDCAOutcome(total: Double, count n: Double, interval step: Double, entry: Double) -> EvalOutcome? {
        guard total > 0, entry > 0, n >= 1, n <= 500, n == n.rounded() else { return nil }
        let count = Int(n)
        let interval = abs(step)
        guard Double(count - 1) * interval < 1 else { return nil }
        let amount = total / Double(count)
        let orders: [(price: Double, amount: Double)] = (0..<count).map { index in
            let discount = Double(index) * interval
            let price = entry * (1 - discount)
            return (price, amount)
        }
        return makeLadderOutcome(orders, unit: L("次"),
                                 summary: LF("总投 %@ · %d 次 · 每跌 %@", formatMoney(total), count, "\(formatNumber(interval * 100, maxDecimals: 2))%"))
    }

    // MARK: - Natural-Language Plans ("金字塔 100 到 80 投 10万 分 5 单")

    private static let plainNumber = #"[0-9][0-9,]*(?:\.[0-9]+)?\s*(?:万|千|k|K)?"#
    private static let orderCountRegex = try! NSRegularExpression(pattern: #"([0-9]+)\s*(?:单|笔|档|层|次|期|orders?)(?![A-Za-z])"#, options: .caseInsensitive)
    private static let priceRangeRegex = try! NSRegularExpression(pattern: "(\(plainNumber))\\s*(?:到|至|~|～|-|—| to )\\s*(\(plainNumber))", options: .caseInsensitive)
    private static let entryPriceRegex = try! NSRegularExpression(
        pattern: "(?:从|入场价?|起始价?|首单价?|开仓价?|@)\\s*(\(plainNumber))|(\(plainNumber))\\s*(?:开始|起)")
    private static let percentTokenRegex = try! NSRegularExpression(pattern: #"[0-9]+(?:\.[0-9]+)?\s*%"#)

    private static func takeMatch(_ regex: NSRegularExpression, from s: inout String) -> [String]? {
        let ns = s as NSString
        guard let m = regex.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let groups = (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
        s = ns.replacingCharacters(in: m.range, with: " ")
        return groups
    }

    /// What is left once the parsed parts and filler words are gone: the total amount (a number or a variable).
    private static func leftoverAmount(_ s: String, fillers: [String], scope: Scope) -> Double? {
        var rest = s
        for word in fillers { rest = rest.replacingOccurrences(of: word, with: " ", options: .caseInsensitive) }
        rest = rest.replacingOccurrences(of: ",", with: " ").trimmingCharacters(in: .whitespaces)
        guard !rest.isEmpty, let v = evaluateValue(rest, scope: scope), v.kind == .number || v.kind == .price else { return nil }
        return v.value
    }

    private static let amountFillers = ["总金额", "总投入", "总资金", "投入", "总额", "资金", "金额", "一共", "共", "总共", "投", "用"]

    private static func evaluateNaturalPlan(_ expr: String, scope: Scope) -> Attempt {
        guard !expr.contains("(") else { return .skip }
        let lower = expr.lowercased()
        if lower.contains("金字塔") || lower.contains("pyramid") {
            var rest = expr
            guard let count = takeMatch(orderCountRegex, from: &rest).flatMap({ Double($0[1]) }),
                  let range = takeMatch(priceRangeRegex, from: &rest),
                  let a = evaluateValue(range[1], scope: scope)?.value, let b = evaluateValue(range[2], scope: scope)?.value,
                  let total = leftoverAmount(rest, fillers: ["金字塔", "pyramid", "建仓", "挂单", "分成", "分", "挂", "买", "价格", "区间"] + amountFillers, scope: scope)
            else { return .skip }
            return makePyramidOutcome(top: a, bottom: b, total: total, count: count).map(Attempt.value) ?? .fail
        }
        if lower.contains("dca") || lower.contains("定投") || lower.contains("加仓") {
            var rest = expr
            guard let count = takeMatch(orderCountRegex, from: &rest).flatMap({ Double($0[1]) }),
                  let pct = takeMatch(percentTokenRegex, from: &rest), let interval = evaluateValue(pct[0], scope: scope)?.value,
                  let entryGroups = takeMatch(entryPriceRegex, from: &rest),
                  let entry = evaluateValue(entryGroups[1].isEmpty ? entryGroups[2] : entryGroups[1], scope: scope)?.value,
                  let total = leftoverAmount(rest, fillers: ["dca", "定投", "加仓", "每下跌", "每跌", "下跌", "跌", "触发间隔", "间隔", "触发", "每",
                                                             "分成", "分", "买"] + amountFillers, scope: scope)
            else { return .skip }
            return makeDCAOutcome(total: total, count: count, interval: interval, entry: entry).map(Attempt.value) ?? .fail
        }
        if (lower.hasPrefix("均价") || lower.hasPrefix("补仓") || lower.hasPrefix("avg")), expr.contains("@") {
            var body = expr.replacingOccurrences(of: #"\s*@\s*"#, with: "@", options: .regularExpression)
            for word in ["均价", "补仓", "avg"] where body.lowercased().hasPrefix(word) {
                body = String(body.dropFirst(word.count))
                break
            }
            let items = body.split(whereSeparator: { $0 == "," || $0.isWhitespace }).map(String.init)
            guard !items.isEmpty, items.allSatisfy({ $0.contains("@") }) else { return .skip }
            return financialOutcome("均价", args: items, scope: scope).map(Attempt.value) ?? .fail
        }
        return .skip
    }

    // MARK: - Position Ladders

    /// Shared by pyramid and DCA plans: each order buys `amount` at `price`, top to bottom.
    private static func makeLadderOutcome(_ orders: [(price: Double, amount: Double)], unit: String, summary: String) -> EvalOutcome? {
        guard !orders.isEmpty else { return nil }
        var cumCost = 0.0
        var cumQty = 0.0
        var rows: [CalcDetailRow] = []
        for (i, order) in orders.enumerated() {
            guard order.price > 0, order.amount > 0 else { return nil }
            cumCost += order.amount
            cumQty += order.amount / order.price
            rows.append(.init(
                label: LF("第 %d %@ · %@", i + 1, unit, formatNumber(order.price, maxDecimals: 4)),
                value: formatMoney(order.amount),
                note: LF("累计均价 %@", formatNumber(cumCost / cumQty, maxDecimals: 4))
            ))
        }
        let finalAvg = cumCost / cumQty
        let last = orders[orders.count - 1].price
        let rebound = last < finalAvg ? (finalAvg - last) / last : 0
        rows.append(.init(label: L("满仓均价"), value: formatNumber(finalAvg, maxDecimals: 4),
                          note: LF("总投 %@ · 份额 %@", formatMoney(cumCost), formatNumber(cumQty, maxDecimals: 4))))
        if rebound > 0 {
            rows.append(.init(label: LF("末%@反弹回本", unit), value: formatPercent(rebound, decimals: 2, signed: true)))
        }
        return EvalOutcome(
            value: finalAvg,
            valueKind: .price,
            displayText: LF("均价 %@", formatNumber(finalAvg, maxDecimals: 4)),
            copyText: formatNumber(finalAvg, maxDecimals: 4),
            subtitle: rebound > 0 ? LF("%@ · 反弹 %@ 回本", summary, formatPercent(rebound, decimals: 2, signed: true)) : summary,
            details: rows
        )
    }
    // MARK: - Currency & Crypto Conversion

    private static let cryptoCodes: Set<String> = [
        "BTC", "ETH", "SOL", "BNB", "HYPE", "DOGE", "XRP", "ADA", "AVAX", "DOT", "LINK", "LTC", "TON", "SUI", "ARB", "OP", "XAU"
    ]
    private static let fiatCodes: Set<String> = [
        "USD", "USDT", "USDC", "CNY", "RMB", "HKD", "EUR", "GBP", "JPY", "KRW", "TWD", "SGD", "AUD", "CAD", "CHF", "THB", "MOP", "NZD", "MYR", "RUB"
    ]
    /// Codes that may tag a bare number as a unit word ("100 usd", "3500元"); excludes tickers that are also common words.
    private static let unitWordCodes: Set<String> = fiatCodes.union(["BTC", "ETH", "SOL", "BNB", "DOGE", "XRP", "XAU", "HYPE"])
    private static let currencyAliases: [String: String] = [
        "$": "USD", "美元": "USD", "美金": "USD", "刀": "USD", "u": "USDT",
        "¥": "CNY", "￥": "CNY", "人民币": "CNY", "元": "CNY",
        "€": "EUR", "欧元": "EUR", "£": "GBP", "英镑": "GBP",
        "港币": "HKD", "港元": "HKD", "日元": "JPY", "韩元": "KRW", "新台币": "TWD",
        "比特币": "BTC", "以太坊": "ETH", "黄金": "XAU"
    ]
    private static let symbolCurrencies: [Character: String] = ["$": "USD", "¥": "CNY", "￥": "CNY", "€": "EUR", "£": "GBP"]

    private static let cryptoSymbolRegex = try! NSRegularExpression(
        pattern: #"(?<![A-Z])("# + cryptoCodes.sorted { $0.count > $1.count }.joined(separator: "|") + #")(?![A-Z])"#)
    private static let codeRegex = try! NSRegularExpression(
        pattern: "(?i)(?<![A-Za-z])(" + Array(cryptoCodes.union(fiatCodes)).sorted { $0.count > $1.count }.joined(separator: "|") + ")(?![A-Za-z])")

    static func referencedCryptoSymbols(in text: String) -> [String] {
        let upper = text.uppercased()
        let ns = upper as NSString
        var found = Set<String>()
        for match in cryptoSymbolRegex.matches(in: upper, range: NSRange(location: 0, length: ns.length)) {
            found.insert(ns.substring(with: match.range(at: 1)))
        }
        return found.sorted()
    }

    static func referencesFiatConversion(in text: String) -> Bool {
        let lower = text.lowercased()
        guard lower.contains(" to ") || lower.contains(" in ") || lower.contains("转") || lower.contains("→") || lower.contains("->") else { return false }
        let textRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let source = text as NSString
        if codeRegex.matches(in: text, range: textRange).contains(where: {
            let code = source.substring(with: $0.range(at: 1)).uppercased()
            return !CalcRateContext.usdPeggedCodes.contains(code) && fiatCodes.contains(code)
        }) { return true }
        return ["人民币", "欧元", "英镑", "港币", "港元", "日元", "韩元", "新台币", "¥", "￥", "€", "£"]
            .contains { text.contains($0) }
    }

    private static func normalizedCode(_ code: String) -> String {
        code == "RMB" ? "CNY" : code
    }

    private static func resolveCurrencyCode(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        if let mapped = currencyAliases[trimmed.lowercased()] ?? currencyAliases[trimmed] { return mapped }
        let upper = trimmed.uppercased()
        if fiatCodes.contains(upper) || cryptoCodes.contains(upper) { return normalizedCode(upper) }
        return nil
    }

    static func formatCurrencyAmount(_ value: Double, code: String, maxDecimals: Int? = nil) -> String {
        let decimals = maxDecimals ?? (cryptoCodes.contains(code) ? (abs(value) < 1 ? 6 : 4) : 2)
        let num = formatNumber(value, maxDecimals: decimals)
        switch code {
        case "USD": return "$\(num)"
        case "CNY", "RMB": return "¥\(num)"
        case "EUR": return "€\(num)"
        case "GBP": return "£\(num)"
        case "JPY": return "JP¥\(num)"
        case "HKD": return "HK$\(num)"
        default: return "\(num) \(code)"
        }
    }

    private static let conversionSplitters = ["换算为", "换算成", "换算", "转为", "转成", "转", " to ", " into ", " in ", " as "]

    private static func splitConversion(_ expr: String) -> (String, String)? {
        let lower = expr.lowercased()
        // Plain search on the lowercased copy is much cheaper than case-insensitive search; offsets carry
        // over whenever lowercasing kept the UTF-8 length, which holds for ASCII and CJK.
        guard lower.utf8.count == expr.utf8.count else {
            for splitter in conversionSplitters {
                if let range = expr.range(of: splitter, options: .caseInsensitive) {
                    return (String(expr[..<range.lowerBound]).trimmingCharacters(in: .whitespaces),
                            String(expr[range.upperBound...]).trimmingCharacters(in: .whitespaces))
                }
            }
            return nil
        }
        for splitter in conversionSplitters {
            guard let range = lower.range(of: splitter) else { continue }
            let lo = lower.utf8.distance(from: lower.startIndex, to: range.lowerBound)
            let hi = lower.utf8.distance(from: lower.startIndex, to: range.upperBound)
            let start = expr.utf8.index(expr.startIndex, offsetBy: lo)
            let end = expr.utf8.index(expr.startIndex, offsetBy: hi)
            return (String(expr[..<start]).trimmingCharacters(in: .whitespaces),
                    String(expr[end...]).trimmingCharacters(in: .whitespaces))
        }
        return nil
    }

    private static func evaluateCurrencyConversion(sides: (String, String)?, scope: Scope, rates: CalcRateContext) -> Attempt {
        guard let (leftPart, rightPart) = sides, !leftPart.isEmpty, !rightPart.isEmpty else { return .skip }

        let rhsTokens = rightPart.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let targetToken = rhsTokens.first, let toCode = resolveCurrencyCode(targetToken) else { return .skip }
        // "100 usd to cny + 1" is ambiguous; refuse rather than silently dropping the tail.
        guard rhsTokens.count == 1 else { return .fail }

        var fromCode: String?
        var numericExpr = leftPart
        let ns = leftPart as NSString
        if let match = codeRegex.firstMatch(in: leftPart, range: NSRange(location: 0, length: ns.length)),
           let swiftRange = Range(match.range, in: leftPart) {
            fromCode = normalizedCode(String(leftPart[swiftRange]).uppercased())
            numericExpr.replaceSubrange(swiftRange, with: " ")
        } else {
            let aliasOrder: [(String, String)] = [
                ("比特币", "BTC"), ("以太坊", "ETH"), ("人民币", "CNY"), ("美元", "USD"), ("美金", "USD"),
                ("欧元", "EUR"), ("英镑", "GBP"), ("港币", "HKD"), ("日元", "JPY"),
                ("$", "USD"), ("¥", "CNY"), ("￥", "CNY"), ("€", "EUR"), ("£", "GBP")
            ]
            for (sym, code) in aliasOrder where leftPart.contains(sym) {
                fromCode = code
                numericExpr = leftPart.replacingOccurrences(of: sym, with: " ")
                break
            }
        }
        guard let amountValue = evaluateValue(numericExpr, scope: scope) else { return .fail }
        guard let sourceCode = fromCode ?? amountValue.currency else { return .fail }
        guard let rate = rates.rate(from: sourceCode, to: toCode) else { return .fail }
        let amount = amountValue.value

        let converted = amount * rate
        let freshness = rates.freshness(sourceCode, toCode)
        let display = formatCurrencyAmount(converted, code: toCode)
        let copy = formatNumber(converted, maxDecimals: cryptoCodes.contains(toCode) ? 6 : 2)
        return .value(EvalOutcome(
            value: converted,
            valueKind: .number,
            displayText: display,
            copyText: copy,
            subtitle: "1 \(sourceCode) ≈ \(formatCurrencyAmount(rate, code: toCode))\(freshness == L("实时") ? "" : " · \(freshness)")",
            details: [
                CalcDetailRow(label: L("输入"), value: "\(formatNumber(amount, maxDecimals: 4)) \(sourceCode)"),
                CalcDetailRow(label: L("参考汇率"), value: "1 \(sourceCode) = \(formatNumber(rate, maxDecimals: 4)) \(toCode)", note: freshness),
                CalcDetailRow(label: L("换算结果"), value: display)
            ],
            currency: toCode
        ))
    }

    private static let punctuationToNormalize = CharacterSet(charactersIn: "（），：×÷％→")

    private static func normalizePunctuation(_ s: String) -> String {
        guard s.rangeOfCharacter(from: punctuationToNormalize) != nil || s.contains("->") else { return s }
        return s.replacingOccurrences(of: "（", with: "(")
            .replacingOccurrences(of: "）", with: ")")
            .replacingOccurrences(of: "，", with: ", ")
            .replacingOccurrences(of: "：", with: ":")
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "％", with: "%")
            .replacingOccurrences(of: "→", with: " to ")
            .replacingOccurrences(of: "->", with: " to ")
    }

    // MARK: - 1. Financial Functions

    /// Splits function arguments on top-level commas. When the user separates arguments with ", ",
    /// a comma inside a well-formed digit group ("2,000") is kept as a thousands separator.
    static func splitArguments(_ inner: String) -> [String] {
        let chars = Array(inner)
        var spaced = false
        for i in 0..<max(0, chars.count - 1) where chars[i] == "," && chars[i + 1].isWhitespace {
            spaced = true
            break
        }
        var args: [String] = []
        var current = ""
        var depth = 0
        var digitRun = 0
        var followsComma = false
        var previousThousandsComma = false
        for (i, c) in chars.enumerated() {
            if c == "(" { depth += 1 } else if c == ")" { depth -= 1 }
            if c == "," {
                let validPrefix = followsComma ? digitRun == 3 && previousThousandsComma : (1...3).contains(digitRun)
                previousThousandsComma = spaced && validPrefix
                    && i + 3 < chars.count && chars[i + 1].isASCIIDigit
                    && chars[i + 2].isASCIIDigit && chars[i + 3].isASCIIDigit
                    && (i + 4 == chars.count || !chars[i + 4].isASCIIDigit)
                digitRun = 0
                followsComma = true
                if depth == 0, !previousThousandsComma {
                    args.append(current)
                    current = ""
                    continue
                }
            } else if c.isASCIIDigit {
                digitRun += 1
            } else {
                digitRun = 0
                followsComma = false
            }
            current.append(c)
        }
        args.append(current)
        return args.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func evaluateFinancialFunction(_ expr: String, scope: Scope) -> Attempt {
        guard let openParen = expr.firstIndex(of: "("), expr.hasSuffix(")") else { return .skip }
        let nameRaw = String(expr[..<openParen]).trimmingCharacters(in: .whitespaces)
        let fnName = (nameRaw.split(whereSeparator: { $0.isWhitespace || $0 == ":" }).last.map(String.init) ?? nameRaw).lowercased()
        guard ["apy", "apr", "年化", "cagr", "收益", "利息", "yield", "dca", "定投", "均价", "补仓", "avg", "金字塔", "pyramid", "止盈", "tp", "胜率", "winrate", "回本", "recover"].contains(fnName) else {
            return .skip
        }
        let inner = String(expr[expr.index(after: openParen)..<expr.index(before: expr.endIndex)])
        let args = splitArguments(inner)
        guard let outcome = financialOutcome(fnName, args: args, scope: scope) else { return .fail }
        return .value(outcome)
    }

    private static func financialOutcome(_ fnName: String, args: [String], scope: Scope) -> EvalOutcome? {
        func num(_ arg: String) -> Double? {
            evaluateValue(arg, scope: scope)?.value
        }
        /// Same reading as the natural-language form: a bare "12" means 12%.
        func rateArg(_ arg: String) -> Double? {
            guard let v = evaluateValue(arg, scope: scope) else { return nil }
            return v.kind == .number && !arg.contains("%") ? v.value / 100.0 : v.value
        }

        switch fnName {
        case "apy":
            guard args.count >= 1, let apr = rateArg(args[0]) else { return nil }
            let periods = args.count >= 2 ? (parseCompoundingPeriods(args[1]) ?? num(args[1]) ?? 365) : 365
            guard periods > 0 else { return nil }
            return makeAPRToAPYOutcome(apr: apr, periods: periods)

        case "apr":
            guard args.count >= 1, let apy = rateArg(args[0]) else { return nil }
            let periods = args.count >= 2 ? (parseCompoundingPeriods(args[1]) ?? num(args[1]) ?? 365) : 365
            guard periods > 0 else { return nil }
            return makeAPYToAPROutcome(apy: apy, periods: periods)

        case "年化", "cagr":
            guard args.count == 3, let cost = num(args[0]), let current = num(args[1]), cost > 0, current > 0 else { return nil }
            let period: HoldingPeriod
            if let p = holdingPeriodArgument(args[2]) {
                period = p
            } else if let days = num(args[2]), days > 0 {
                period = HoldingPeriod(days: days, label: LF("%@ 天", formatNumber(days, maxDecimals: 1)), isDays: true)
            } else {
                return nil
            }
            return makeCAGROutcome(cost: cost, current: current, period: period)

        case "收益", "利息", "yield":
            guard args.count == 3, let principal = evaluateValue(args[0], scope: scope), let rate = rateArg(args[1]),
                  let days = holdingPeriodArgument(args[2])?.days ?? num(args[2]), principal.value >= 0, days >= 0 else { return nil }
            return makePrincipalYieldOutcome(principal: principal.value, apr: rate, days: days, currency: principal.currency)

        case "胜率", "winrate":
            guard args.count == 2, let p = rateArg(args[0]), p >= 0, p <= 1 else { return nil }
            let rawRatio = args[1].trimmingCharacters(in: .whitespaces)
            let reward: Double?
            let parts = rawRatio.split(separator: ":").map { String($0).trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, let a = num(parts[0]), let b = num(parts[1]), b > 0 {
                reward = a / b
            } else {
                reward = num(rawRatio.uppercased().hasSuffix("R") ? String(rawRatio.dropLast()) : rawRatio)
            }
            guard let reward, reward > 0 else { return nil }
            return makeExpectancyOutcome(winRate: p, reward: reward)

        case "回本", "recover":
            guard args.count == 1, let v = rateArg(args[0]), abs(v) > 0, abs(v) < 1 else { return nil }
            return makeRecoveryOutcome(loss: abs(v))

        case "dca", "定投":
            // dca(总金额, 总加仓次数, 触发间隔, 入场价格); a bare interval reads as a percent.
            guard args.count == 4, let total = num(args[0]), let n = num(args[1]), let step = rateArg(args[2]), let entry = num(args[3]) else { return nil }
            return makeDCAOutcome(total: total, count: n, interval: step, entry: entry)

        case "金字塔", "pyramid":
            guard args.count == 4, let a = num(args[0]), let b = num(args[1]), let total = num(args[2]), let n = num(args[3]) else { return nil }
            return makePyramidOutcome(top: a, bottom: b, total: total, count: n)

        case "均价", "补仓", "avg":
            guard !args.isEmpty else { return nil }
            var totalCost = 0.0
            var totalQty = 0.0
            var lastPrice = 0.0
            var rows: [CalcDetailRow] = []
            for (i, item) in args.enumerated() {
                let parts = item.split(separator: "@", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
                guard parts.count == 2, let cost = num(parts[0]), let price = num(parts[1]), cost > 0, price > 0 else { return nil }
                let qty = cost / price
                totalCost += cost
                totalQty += qty
                lastPrice = price
                let cumAvg = totalCost / totalQty
                rows.append(.init(
                    label: LF("第 %d 笔 %@ @ %@", i + 1, formatMoney(cost), formatNumber(price, maxDecimals: 4)),
                    value: LF("均价 %@", formatNumber(cumAvg, maxDecimals: 4)),
                    note: LF("份额 %@", formatNumber(qty, maxDecimals: 4))
                ))
            }
            guard totalQty > 0 else { return nil }
            let avgPrice = totalCost / totalQty
            let breakeven = lastPrice < avgPrice ? (avgPrice - lastPrice) / lastPrice : 0
            rows.append(.init(label: L("总投入 / 总份额"), value: "\(formatMoney(totalCost)) / \(formatNumber(totalQty, maxDecimals: 4))"))
            if breakeven > 0 {
                rows.append(.init(label: L("距末笔回本需涨"), value: formatPercent(breakeven, decimals: 2, signed: true)))
            }
            return EvalOutcome(
                value: avgPrice,
                valueKind: .price,
                displayText: LF("均价 %@", formatNumber(avgPrice, maxDecimals: 4)),
                copyText: formatNumber(avgPrice, maxDecimals: 4),
                subtitle: breakeven > 0 ? LF("总投 %@ · 回本 %@", formatMoney(totalCost), formatPercent(breakeven, decimals: 2, signed: true)) : LF("总投 %@", formatMoney(totalCost)),
                details: rows
            )
        case "止盈", "tp":
            //   止盈(1R, 50%, 2R) -> 50% @ 1R + remaining 50% @ 2R = 1.5R
            //   止盈(1R, 30%, 2R, 30%, 3R) -> 2.1R
            //   止盈(50%@1R, 50%@2R) -> 1.5R
            guard !args.isEmpty else { return nil }
            func parseR(_ raw: String) -> Double? {
                let trimmed = raw.trimmingCharacters(in: .whitespaces)
                let cleaned = trimmed.uppercased().hasSuffix("R") ? String(trimmed.dropLast()) : trimmed
                return num(cleaned)
            }
            func share(_ raw: String) -> Double? {
                guard let v = evaluateValue(raw, scope: scope) else { return nil }
                return v.kind == .number && !raw.contains("%") && v.value > 1 ? v.value / 100.0 : v.value
            }
            var tranches: [(r: Double, share: Double)] = []
            if args.allSatisfy({ $0.contains("@") }) {
                for item in args {
                    let parts = item.split(separator: "@", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
                    guard parts.count == 2 else { return nil }
                    if parts[1].uppercased().hasSuffix("R"), let s = share(parts[0]), let rVal = parseR(parts[1]), s > 0 {
                        tranches.append((rVal, s))
                    } else if parts[0].uppercased().hasSuffix("R"), let rVal = parseR(parts[0]), let s = share(parts[1]), s > 0 {
                        tranches.append((rVal, s))
                    } else {
                        return nil
                    }
                }
            } else {
                var idx = 0
                var remaining = 1.0
                while idx < args.count {
                    guard let rVal = parseR(args[idx]) else { return nil }
                    if idx + 1 < args.count {
                        guard let s = share(args[idx + 1]), s > 0 else { return nil }
                        let clamped = min(s, max(0, remaining))
                        tranches.append((rVal, clamped))
                        remaining = max(0, remaining - clamped)
                        idx += 2
                    } else {
                        guard remaining > 0 else { return nil }
                        tranches.append((rVal, remaining))
                        remaining = 0
                        idx += 1
                    }
                }
            }
            let totalShare = tranches.reduce(0.0) { $0 + $1.share }
            guard totalShare > 0 else { return nil }
            var blendedR = 0.0
            var rows: [CalcDetailRow] = []
            for (i, t) in tranches.enumerated() {
                let normShare = t.share / totalShare
                let contrib = t.r * normShare
                blendedR += contrib
                rows.append(CalcDetailRow(
                    label: LF("第 %d 批 %@ @ %@R", i + 1, formatPercent(normShare, decimals: 0), formatNumber(t.r, maxDecimals: 2)),
                    value: "+\(formatNumber(contrib, maxDecimals: 2))R"
                ))
            }
            let breakevenWinRate = blendedR > 0 ? 1.0 / (1.0 + blendedR) : 1.0
            rows.append(CalcDetailRow(label: L("综合盈亏比"), value: "\(formatNumber(blendedR, maxDecimals: 2))R"))
            rows.append(CalcDetailRow(label: L("保本胜率"), value: formatPercent(breakevenWinRate, decimals: 1)))
            let display = "\(formatNumber(blendedR, maxDecimals: 2))R"
            return EvalOutcome(
                value: blendedR,
                valueKind: .multiple,
                displayText: display,
                copyText: display,
                subtitle: LF("%d 批止盈 · 保本胜率 %@", tranches.count, formatPercent(breakevenWinRate, decimals: 1)),
                details: rows
            )

        default:
            return nil
        }
    }

    // MARK: - 2. Natural-Language Rate Conversions (APR <-> APY, Monthly / Daily / Weekly)

    private enum RateUnit {
        case apr, apy, monthly, daily, weekly

        var periodsPerYear: Double? {
            switch self {
            case .monthly: return 12
            case .weekly: return 52
            case .daily: return 365
            case .apr, .apy: return nil
            }
        }

        var kind: CalcValueKind {
            switch self {
            case .apr: return .apr
            case .apy: return .apy
            case .monthly: return .monthlyRate
            case .daily: return .dailyRate
            case .weekly: return .weeklyRate
            }
        }

        var suffix: String {
            switch self {
            case .apr: return "APR"
            case .apy: return "APY"
            case .monthly: return L("/月")
            case .daily: return L("/天")
            case .weekly: return L("/周")
            }
        }

        var label: String {
            switch self {
            case .apr: return "APR"
            case .apy: return "APY"
            case .monthly: return L("月化")
            case .daily: return L("日化")
            case .weekly: return L("周化")
            }
        }
    }

    /// Words allowed on the target side of a rate conversion; anything else ("+ 1", a typo) refuses the line.
    private static let rateTargetWords = ["复利年化", "单利年化", "月复利", "日复利", "周复利", "季复利", "复利", "apr", "apy", "月化", "月利率", "月利",
                                          "日化", "日利率", "日利", "周化", "周利率", "周利", "monthly", "month", "daily", "day",
                                          "weekly", "week", "quarterly", "quarter", "hourly", "hour", "continuous", "compounding", "compound",
                                          "按日", "按月", "按周", "按季", "按小时", "小时", "连续", "每天", "每周", "每月"]

    private static func evaluateRateConversion(_ expr: String, sides splitSides: (String, String)?, scope: Scope) -> Attempt {
        var sides = splitSides

        // Shorthand like "12% APR 月化" without a conversion word.
        if sides == nil {
            let shortTargets: [(String, RateUnit)] = [("月化", .monthly), ("日化", .daily), ("周化", .weekly)]
            for (kw, target) in shortTargets where expr.hasSuffix(kw) {
                let prefix = String(expr.dropLast(kw.count)).trimmingCharacters(in: .whitespaces)
                if let source = detectRateUnit(prefix), source != target {
                    sides = (prefix, kw)
                    break
                }
            }
        }

        guard let (leftPart, rightPart) = sides, !leftPart.isEmpty, !rightPart.isEmpty else { return .skip }
        guard let targetUnit = detectRateUnit(rightPart) else { return .skip }
        var leftover = rightPart.lowercased()
        for word in rateTargetWords where leftover.contains(word) { leftover = leftover.replacingOccurrences(of: word, with: " ") }
        guard leftover.trimmingCharacters(in: .whitespaces).isEmpty else { return .fail }

        let cleanedLeft = stripRateKeywords(leftPart)
        guard let evalLeft = evaluateValue(cleanedLeft, scope: scope) else { return .fail }
        let rawVal = evalLeft.value

        let sourceUnit: RateUnit
        if let explicit = detectRateUnit(leftPart) {
            sourceUnit = explicit
        } else {
            switch evalLeft.kind {
            case .apy: sourceUnit = .apy
            case .monthlyRate: sourceUnit = .monthly
            case .dailyRate: sourceUnit = .daily
            case .weeklyRate: sourceUnit = .weekly
            default: sourceUnit = .apr
            }
        }

        // A bare "12 APR to APY" means 12%; values that already carry % or a rate kind are ratios.
        let isAlreadyRatio = leftPart.contains("%") || evalLeft.kind != .number
        let rate = isAlreadyRatio ? rawVal : (rawVal / 100.0)

        let periods = parseCompoundingPeriods(rightPart) ?? parseCompoundingPeriods(leftPart) ?? 365.0
        guard let outcome = rateOutcome(rate: rate, from: sourceUnit, to: targetUnit, periods: periods) else { return .fail }
        return .value(outcome)
    }

    private static func rateOutcome(rate: Double, from sourceUnit: RateUnit, to targetUnit: RateUnit, periods: Double) -> EvalOutcome? {
        switch (sourceUnit, targetUnit) {
        case (.apr, .apy):
            return makeAPRToAPYOutcome(apr: rate, periods: periods)
        case (.apy, .apr):
            return makeAPYToAPROutcome(apy: rate, periods: periods)
        case (.apr, .monthly):
            let m = rate / 12.0
            let dailyAPY = pow(1.0 + rate / 365.0, 365.0) - 1.0
            return makePeriodicRateOutcome(rate: m, kind: .monthlyRate, suffix: L("/月"),
                                           subtitle: "APR \(formatPercent(rate)) ÷ 12",
                                           extra: [
                                            CalcDetailRow(label: L("年化 (APR)"), value: formatPercent(rate)),
                                            CalcDetailRow(label: L("月化 (APR/12)"), value: formatPercent(m, decimals: 3)),
                                            CalcDetailRow(label: L("周化 (APR/52)"), value: formatPercent(rate / 52.0, decimals: 4)),
                                            CalcDetailRow(label: L("日化 (APR/365)"), value: formatPercent(rate / 365.0, decimals: 4)),
                                            CalcDetailRow(label: L("日复利 APY"), value: formatPercent(dailyAPY))
                                           ])
        case (.apr, .daily):
            let d = rate / 365.0
            let dailyAPY = pow(1.0 + d, 365.0) - 1.0
            return makePeriodicRateOutcome(rate: d, kind: .dailyRate, suffix: L("/天"),
                                           subtitle: "APR \(formatPercent(rate)) ÷ 365",
                                           extra: [
                                            CalcDetailRow(label: L("年化 (APR)"), value: formatPercent(rate)),
                                            CalcDetailRow(label: L("日化 (APR/365)"), value: formatPercent(d, decimals: 4)),
                                            CalcDetailRow(label: L("月化 (APR/12)"), value: formatPercent(rate / 12.0, decimals: 3)),
                                            CalcDetailRow(label: L("每万元日收益"), value: formatNumber(10_000.0 * d, maxDecimals: 2)),
                                            CalcDetailRow(label: L("日复利 APY"), value: formatPercent(dailyAPY))
                                           ])
        case (.apr, .weekly):
            let w = rate / 52.0
            return makePeriodicRateOutcome(rate: w, kind: .weeklyRate, suffix: L("/周"),
                                           subtitle: "APR \(formatPercent(rate)) ÷ 52",
                                           extra: [
                                            CalcDetailRow(label: L("年化 (APR)"), value: formatPercent(rate)),
                                            CalcDetailRow(label: L("周化 (APR/52)"), value: formatPercent(w, decimals: 4)),
                                            CalcDetailRow(label: L("月化 (APR/12)"), value: formatPercent(rate / 12.0, decimals: 3)),
                                            CalcDetailRow(label: L("日化 (APR/365)"), value: formatPercent(rate / 365.0, decimals: 4))
                                           ])
        case (.apy, .monthly):
            guard rate > -1.0 else { return nil }
            let m = pow(1.0 + rate, 1.0 / 12.0) - 1.0
            let d = pow(1.0 + rate, 1.0 / 365.0) - 1.0
            return makePeriodicRateOutcome(rate: m, kind: .monthlyRate, suffix: L("/月"),
                                           subtitle: LF("APY %@ 等效月复利", formatPercent(rate)),
                                           extra: [
                                            CalcDetailRow(label: L("复利年化 (APY)"), value: formatPercent(rate)),
                                            CalcDetailRow(label: L("等效月化"), value: formatPercent(m, decimals: 3)),
                                            CalcDetailRow(label: L("等效日化"), value: formatPercent(d, decimals: 4)),
                                            CalcDetailRow(label: L("对应日复利 APR"), value: formatPercent(365.0 * d))
                                           ])
        case (.apy, .daily):
            guard rate > -1.0 else { return nil }
            let d = pow(1.0 + rate, 1.0 / 365.0) - 1.0
            let m = pow(1.0 + rate, 1.0 / 12.0) - 1.0
            return makePeriodicRateOutcome(rate: d, kind: .dailyRate, suffix: L("/天"),
                                           subtitle: LF("APY %@ 等效日复利", formatPercent(rate)),
                                           extra: [
                                            CalcDetailRow(label: L("复利年化 (APY)"), value: formatPercent(rate)),
                                            CalcDetailRow(label: L("等效日化"), value: formatPercent(d, decimals: 4)),
                                            CalcDetailRow(label: L("每万元首日收益"), value: formatNumber(10_000.0 * d, maxDecimals: 2)),
                                            CalcDetailRow(label: L("等效月化"), value: formatPercent(m, decimals: 3))
                                           ])
        case (.apy, .weekly):
            guard rate > -1.0 else { return nil }
            let w = pow(1.0 + rate, 1.0 / 52.0) - 1.0
            let d = pow(1.0 + rate, 1.0 / 365.0) - 1.0
            return makePeriodicRateOutcome(rate: w, kind: .weeklyRate, suffix: L("/周"),
                                           subtitle: LF("APY %@ 等效周复利", formatPercent(rate)),
                                           extra: [
                                            CalcDetailRow(label: L("复利年化 (APY)"), value: formatPercent(rate)),
                                            CalcDetailRow(label: L("等效周化"), value: formatPercent(w, decimals: 4)),
                                            CalcDetailRow(label: L("等效日化"), value: formatPercent(d, decimals: 4))
                                           ])
        case (.daily, .apr):
            let apr = rate * 365.0
            let apy = pow(1.0 + rate, 365.0) - 1.0
            return EvalOutcome(
                value: apr, valueKind: .apr,
                displayText: "\(formatPercent(apr)) APR",
                copyText: formatPercent(apr),
                subtitle: LF("日化 %@ × 365 · 复利 %@ APY", formatPercent(rate, decimals: 4), formatPercent(apy)),
                details: [
                    CalcDetailRow(label: L("日化收益率"), value: formatPercent(rate, decimals: 4)),
                    CalcDetailRow(label: L("单利年化 (APR)"), value: formatPercent(apr)),
                    CalcDetailRow(label: L("日复利年化 (APY)"), value: formatPercent(apy)),
                    CalcDetailRow(label: L("月化 (APR/12)"), value: formatPercent(apr / 12.0, decimals: 3))
                ]
            )
        case (.daily, .apy):
            let apy = pow(1.0 + rate, 365.0) - 1.0
            let apr = rate * 365.0
            return EvalOutcome(
                value: apy, valueKind: .apy,
                displayText: "\(formatPercent(apy)) APY",
                copyText: formatPercent(apy),
                subtitle: LF("日化 %@ 日复利 · 单利 %@ APR", formatPercent(rate, decimals: 4), formatPercent(apr)),
                details: [
                    CalcDetailRow(label: L("日化收益率"), value: formatPercent(rate, decimals: 4)),
                    CalcDetailRow(label: L("日复利年化 (APY)"), value: formatPercent(apy)),
                    CalcDetailRow(label: L("单利年化 (APR)"), value: formatPercent(apr))
                ]
            )
        case (.monthly, .apr):
            let apr = rate * 12.0
            let apy = pow(1.0 + rate, 12.0) - 1.0
            return EvalOutcome(
                value: apr, valueKind: .apr,
                displayText: "\(formatPercent(apr)) APR",
                copyText: formatPercent(apr),
                subtitle: LF("月化 %@ × 12 · 复利 %@ APY", formatPercent(rate, decimals: 3), formatPercent(apy)),
                details: [
                    CalcDetailRow(label: L("月化收益率"), value: formatPercent(rate, decimals: 3)),
                    CalcDetailRow(label: L("单利年化 (APR)"), value: formatPercent(apr)),
                    CalcDetailRow(label: L("月复利年化 (APY)"), value: formatPercent(apy)),
                    CalcDetailRow(label: L("等效日化"), value: formatPercent(apr / 365.0, decimals: 4))
                ]
            )
        case (.monthly, .apy):
            let apy = pow(1.0 + rate, 12.0) - 1.0
            let apr = rate * 12.0
            return EvalOutcome(
                value: apy, valueKind: .apy,
                displayText: "\(formatPercent(apy)) APY",
                copyText: formatPercent(apy),
                subtitle: LF("月化 %@ 月复利 · 单利 %@ APR", formatPercent(rate, decimals: 3), formatPercent(apr)),
                details: [
                    CalcDetailRow(label: L("月化收益率"), value: formatPercent(rate, decimals: 3)),
                    CalcDetailRow(label: L("月复利年化 (APY)"), value: formatPercent(apy)),
                    CalcDetailRow(label: L("单利年化 (APR)"), value: formatPercent(apr))
                ]
            )
        case (.weekly, .apr):
            let apr = rate * 52.0
            let apy = pow(1.0 + rate, 52.0) - 1.0
            return EvalOutcome(
                value: apr, valueKind: .apr,
                displayText: "\(formatPercent(apr)) APR",
                copyText: formatPercent(apr),
                subtitle: LF("周化 %@ × 52 · 复利 %@ APY", formatPercent(rate, decimals: 4), formatPercent(apy))
            )
        case (.weekly, .apy):
            let apy = pow(1.0 + rate, 52.0) - 1.0
            let apr = rate * 52.0
            return EvalOutcome(
                value: apy, valueKind: .apy,
                displayText: "\(formatPercent(apy)) APY",
                copyText: formatPercent(apy),
                subtitle: LF("周化 %@ 周复利 · 单利 %@ APR", formatPercent(rate, decimals: 4), formatPercent(apr))
            )
        default:
            if sourceUnit == targetUnit {
                let decimals = targetUnit == .daily || targetUnit == .weekly ? 4 : (targetUnit == .monthly ? 3 : 2)
                let formatted = formatPercent(rate, decimals: decimals)
                return EvalOutcome(value: rate, valueKind: targetUnit.kind,
                                   displayText: "\(formatted) \(targetUnit.suffix)", copyText: formatted)
            }
            // Periodic to periodic goes through the simple annual rate, matching APR ÷ 12 / ÷ 52 / ÷ 365.
            guard let ps = sourceUnit.periodsPerYear, let pt = targetUnit.periodsPerYear else { return nil }
            let converted = rate * ps / pt
            let compound = pow(1.0 + rate, ps / pt) - 1.0
            let factor = "×\(Int(ps))/\(Int(pt))"
            return makePeriodicRateOutcome(
                rate: converted, kind: targetUnit.kind, suffix: targetUnit.suffix,
                subtitle: LF("按年化折算 (%@) · 复利 %@", factor, formatPercent(compound, decimals: 3)),
                extra: [
                    CalcDetailRow(label: LF("%@收益率", sourceUnit.label), value: formatPercent(rate, decimals: 4)),
                    CalcDetailRow(label: L("单利年化 (APR)"), value: formatPercent(rate * ps)),
                    CalcDetailRow(label: LF("%@ (单利 %@)", targetUnit.label, factor), value: formatPercent(converted, decimals: 4)),
                    CalcDetailRow(label: LF("%@ (复利)", targetUnit.label), value: formatPercent(compound, decimals: 4))
                ]
            )
        }
    }

    private static func makeAPRToAPYOutcome(apr: Double, periods: Double) -> EvalOutcome {
        let apy: Double
        let label: String
        if periods.isInfinite {
            apy = expm1(apr)
            label = L("连续复利")
        } else {
            let periodicRate = apr / periods
            apy = periodicRate > -1 ? expm1(periods * log1p(periodicRate)) : pow(1.0 + periodicRate, periods) - 1.0
            label = periodName(periods)
        }
        return EvalOutcome(
            value: apy,
            valueKind: .apy,
            displayText: "\(formatPercent(apy, decimals: 2)) APY",
            copyText: formatPercent(apy, decimals: 2),
            subtitle: LF("%@ · 复利增益 %@", label, formatPercent(apy - apr, decimals: 2, signed: true)),
            details: [
                CalcDetailRow(label: L("输入 APR"), value: formatPercent(apr, decimals: 2)),
                CalcDetailRow(label: L("复利方式"), value: label),
                CalcDetailRow(label: L("折合 APY"), value: formatPercent(apy, decimals: 3)),
                CalcDetailRow(label: L("月化 (APR/12)"), value: formatPercent(apr / 12.0, decimals: 3)),
                CalcDetailRow(label: L("日化 (APR/365)"), value: formatPercent(apr / 365.0, decimals: 4)),
                CalcDetailRow(label: L("按月复利 APY"), value: formatPercent(pow(1.0 + apr / 12.0, 12.0) - 1.0, decimals: 3)),
                CalcDetailRow(label: L("按日复利 APY"), value: formatPercent(pow(1.0 + apr / 365.0, 365.0) - 1.0, decimals: 3))
            ]
        )
    }

    private static func makeAPYToAPROutcome(apy: Double, periods: Double) -> EvalOutcome? {
        guard apy > -1.0 else { return nil }
        let apr: Double
        let label: String
        if periods.isInfinite {
            apr = log1p(apy)
            label = L("连续复利")
        } else {
            apr = periods * expm1(log1p(apy) / periods)
            label = periodName(periods)
        }
        return EvalOutcome(
            value: apr,
            valueKind: .apr,
            displayText: "\(formatPercent(apr, decimals: 2)) APR",
            copyText: formatPercent(apr, decimals: 2),
            subtitle: LF("%@反推 · 日化 %@", label, formatPercent(apr / 365.0, decimals: 4)),
            details: [
                .init(label: L("输入 APY"), value: formatPercent(apy, decimals: 2)),
                .init(label: L("复利方式"), value: label),
                .init(label: L("折合 APR"), value: formatPercent(apr, decimals: 3)),
                .init(label: L("月化 (APR/12)"), value: formatPercent(apr / 12.0, decimals: 3)),
                .init(label: L("日化 (APR/365)"), value: formatPercent(apr / 365.0, decimals: 4))
            ]
        )
    }

    private static func makePeriodicRateOutcome(rate: Double, kind: CalcValueKind, suffix: String,
                                                subtitle: String, extra: [CalcDetailRow]) -> EvalOutcome {
        let formatted = formatPercent(rate, decimals: kind == .monthlyRate ? 3 : 4)
        return EvalOutcome(
            value: rate,
            valueKind: kind,
            displayText: "\(formatted) \(suffix)",
            copyText: formatted,
            subtitle: subtitle,
            details: extra
        )
    }

    private static func detectRateUnit(_ s: String) -> RateUnit? {
        let l = s.lowercased()
        if l.contains("apy") || l.contains("复利年化") { return .apy }
        if l.contains("apr") || l.contains("单利年化") { return .apr }
        if l.contains("月化") || l.contains("月利") || l.contains("monthly") || l.contains("month") { return .monthly }
        if l.contains("日化") || l.contains("日利") || l.contains("daily") || l.contains("day") { return .daily }
        if l.contains("周化") || l.contains("周利") || l.contains("weekly") || l.contains("week") { return .weekly }
        return nil
    }

    private static func stripRateKeywords(_ s: String) -> String {
        let keywords = ["复利年化", "单利年化", "apr", "apy", "月化", "月利率", "月利", "日化", "日利率", "日利",
                        "周化", "周利率", "周利", "monthly", "month", "daily", "day", "weekly", "week",
                        "按日", "按月", "按周", "按季", "连续"]
        var out = s
        let lower = s.lowercased()
        for kw in keywords where lower.contains(kw) { out = out.replacingOccurrences(of: kw, with: " ", options: .caseInsensitive) }
        return out.trimmingCharacters(in: .whitespaces)
    }

    private static func parseCompoundingPeriods(_ s: String) -> Double? {
        let l = s.lowercased()
        if l.contains("连续") || l.contains("continuous") { return .infinity }
        if l.contains("小时") || l.contains("hourly") || l.contains("hour") { return 8760 }
        if l.contains("按日") || l.contains("日复利") || l.contains("每天") || l.contains("daily") || l.contains("day") { return 365 }
        if l.contains("按周") || l.contains("周复利") || l.contains("每周") || l.contains("weekly") || l.contains("week") { return 52 }
        if l.contains("按月") || l.contains("月复利") || l.contains("每月") || l.contains("monthly") || l.contains("month") { return 12 }
        if l.contains("按季") || l.contains("季复利") || l.contains("quarterly") || l.contains("quarter") { return 4 }
        return nil
    }

    private static func periodName(_ n: Double) -> String {
        switch n.rounded() {
        case 365: return L("按日复利 (365)")
        case 52: return L("按周复利 (52)")
        case 12: return L("按月复利 (12)")
        case 4: return L("按季复利 (4)")
        case 8760: return L("按小时复利")
        default: return LF("复利 %@ 次/年", formatNumber(n.rounded(.towardZero), maxDecimals: 0))
        }
    }

    // MARK: - 3. Natural-Language Principal Yield ("10000 存 30天 12% APR")

    private static let percentRegex = try! NSRegularExpression(pattern: #"([0-9]+(?:\.[0-9]+)?)\s*%"#)

    private static func evaluatePrincipalYield(_ expr: String, scope: Scope) -> Attempt {
        let lower = expr.lowercased()
        guard expr.contains("%") || lower.contains("apr") || lower.contains("apy") else { return .skip }
        let ns = expr as NSString
        let full = NSRange(location: 0, length: ns.length)
        guard let dayMatch = durationRegex.firstMatch(in: expr, range: full),
              let period = holdingPeriod(dayMatch, in: ns) else { return .skip }
        let days = period.days
        // The annual rate is the last percentage on the line ("本金 + 10% 存 30天 12% APR").
        guard let rateMatch = percentRegex.matches(in: expr, range: full).last,
              let ratePct = Double(ns.substring(with: rateMatch.range(at: 1))) else { return .skip }

        var remainder = expr
        let ranges = [dayMatch.range, rateMatch.range].sorted { $0.location > $1.location }
        for r in ranges {
            if let swiftRange = Range(r, in: remainder) {
                remainder.replaceSubrange(swiftRange, with: " ")
            }
        }
        remainder = stripRateKeywords(remainder)
            .replacingOccurrences(of: "存", with: " ")
            .replacingOccurrences(of: "放", with: " ")
            .replacingOccurrences(of: "买", with: " ")
            .trimmingCharacters(in: .whitespaces)
        while let last = remainder.last, last == "*" { remainder = String(remainder.dropLast()).trimmingCharacters(in: .whitespaces) }
        while let first = remainder.first, first == "*" { remainder = String(remainder.dropFirst()).trimmingCharacters(in: .whitespaces) }
        // "0.05% 日化 * 30天" has no principal: leave it to plain arithmetic.
        guard !remainder.isEmpty else { return .skip }
        guard let principalValue = evaluateValue(remainder, scope: scope), principalValue.kind == .number || principalValue.kind == .price else { return .skip }
        let principal = principalValue.value
        guard principal > 0 else { return .fail }
        let currency = principalValue.currency

        if lower.contains("apy") {
            let apy = ratePct / 100.0
            let profit = principal * (pow(1.0 + apy, days / 365.0) - 1.0)
            let total = principal + profit
            return .value(EvalOutcome(
                value: profit, valueKind: .number,
                displayText: "+\(formatAmount(profit, currency: currency))",
                copyText: formatNumber(profit),
                subtitle: LF("本息 %@ · 日均 %@", formatMoney(total), formatMoney(profit / days)),
                details: [
                    .init(label: L("本金"), value: formatMoney(principal)),
                    .init(label: L("复利年化 (APY)"), value: formatPercent(apy)),
                    .init(label: L("持有期"), value: periodText(period)),
                    .init(label: L("预期收益"), value: "+\(formatMoney(profit))"),
                    .init(label: L("到期本息"), value: formatMoney(total)),
                    .init(label: L("平均每日收益"), value: formatMoney(profit / days))
                ],
                currency: currency
            ))
        }
        return .value(makePrincipalYieldOutcome(principal: principal, apr: ratePct / 100.0, days: days, currency: currency, period: period))
    }

    private static func formatAmount(_ value: Double, currency: String?, maxDecimals: Int? = nil) -> String {
        if let currency { return formatCurrencyAmount(value, code: currency, maxDecimals: maxDecimals) }
        return formatNumber(value, maxDecimals: maxDecimals ?? 2)
    }

    private static func makePrincipalYieldOutcome(principal: Double, apr: Double, days: Double, currency: String?, period: HoldingPeriod? = nil) -> EvalOutcome {
        let simpleProfit = principal * apr * (days / 365.0)
        let compoundProfit = principal * (pow(1.0 + apr / 365.0, days) - 1.0)
        let total = principal + simpleProfit
        return EvalOutcome(
            value: simpleProfit,
            valueKind: .number,
            displayText: "+\(formatAmount(simpleProfit, currency: currency))",
            copyText: formatNumber(simpleProfit),
            subtitle: LF("本息 %@ · 日复利 +%@", formatMoney(total), formatMoney(compoundProfit)),
            details: [
                .init(label: L("本金"), value: formatMoney(principal)),
                .init(label: L("单利年化 (APR)"), value: formatPercent(apr)),
                .init(label: L("持有期"), value: period.map(periodText) ?? LF("%@ 天", formatNumber(days, maxDecimals: 1))),
                .init(label: L("单利收益"), value: "+\(formatMoney(simpleProfit))"),
                .init(label: L("日复利收益"), value: "+\(formatMoney(compoundProfit))"),
                .init(label: L("到期本息 (单利)"), value: formatMoney(total)),
                .init(label: L("每日收益"), value: formatMoney(simpleProfit / max(1, days)))
            ],
            currency: currency
        )
    }

    // MARK: - 4. Arithmetic & Soulver-Style Tokenizer/Parser

    private enum Token {
        case value(CalcValue)
        case op(Character)
        case lparen, rparen
        case word(String)
    }

    private static func evaluateArithmetic(_ expr: String, scope: Scope) -> EvalOutcome? {
        guard let v = evaluateValue(expr, scope: scope) else { return nil }
        var result = outcome(for: v)
        if v.converted, let code = v.currency { result.subtitle = LF("按汇率合并为 %@", code) }
        return result
    }

    private static func outcome(for v: CalcValue) -> EvalOutcome {
        let val = v.value
        let display: String
        let copy: String
        switch v.kind {
        case .percent:
            display = formatPercent(val, decimals: 2)
            copy = display
        case .apr:
            display = "\(formatPercent(val, decimals: 2)) APR"
            copy = formatPercent(val, decimals: 2)
        case .apy:
            display = "\(formatPercent(val, decimals: 2)) APY"
            copy = formatPercent(val, decimals: 2)
        case .monthlyRate:
            display = "\(formatPercent(val, decimals: 3)) \(L("/月"))"
            copy = formatPercent(val, decimals: 3)
        case .dailyRate:
            display = "\(formatPercent(val, decimals: 4)) \(L("/天"))"
            copy = formatPercent(val, decimals: 4)
        case .weeklyRate:
            display = "\(formatPercent(val, decimals: 4)) \(L("/周"))"
            copy = formatPercent(val, decimals: 4)
        case .number:
            display = formatAmount(val, currency: v.currency)
            copy = formatNumber(val)
        case .price:
            display = formatAmount(val, currency: v.currency, maxDecimals: 4)
            copy = formatNumber(val, maxDecimals: 4)
        case .multiple:
            display = "\(formatNumber(val, maxDecimals: 2))R"
            copy = display
        }
        return EvalOutcome(value: val, valueKind: v.kind, displayText: display, copyText: copy, currency: v.currency)
    }

    private static let maxExpressionDepth = 128

    private static func evaluateValue(_ expr: String, scope: Scope) -> CalcValue? {
        var splitsRemaining = 512
        return evaluateValue(expr, scope: scope, depth: 0, splitsRemaining: &splitsRemaining)
    }

    private static func evaluateValue(_ expr: String, scope: Scope, depth: Int, splitsRemaining: inout Int) -> CalcValue? {
        guard depth <= maxExpressionDepth, splitsRemaining > 0 else { return nil }
        // "X% of Y" / "Y 的 X%"
        for (splitter, options) in [(" of ", String.CompareOptions.caseInsensitive), ("的", [])] {
            if let range = expr.range(of: splitter, options: options) {
                splitsRemaining -= 1
                let lhs = String(expr[..<range.lowerBound])
                let rhs = String(expr[range.upperBound...])
                if let a = evaluateValue(lhs, scope: scope, depth: depth + 1, splitsRemaining: &splitsRemaining),
                   let b = evaluateValue(rhs, scope: scope, depth: depth + 1, splitsRemaining: &splitsRemaining) {
                    let currency = b.currency ?? a.currency
                    let kind: CalcValueKind = (a.kind == .percent && b.kind == .price) || (b.kind == .percent && a.kind == .price) ? .price : .number
                    return CalcValue(value: a.value * b.value, kind: kind, currency: currency)
                }
            }
        }

        guard let tokens = tokenize(expr, scope: scope), isWellFormed(tokens) else { return nil }
        let math = tokens.filter { if case .word = $0 { return false }; return true }
        guard math.contains(where: { if case .value = $0 { return true }; return false }) else { return nil }

        var parser = MathParser(tokens: math, rates: scope.rates)
        guard let result = parser.parseExpression(), parser.atEnd, result.value.isFinite else { return nil }
        return result
    }

    private static let conversionWords: Set<String> = ["to", "into", "as", "换算", "换算为", "换算成", "转为", "转成"]

    /// Prose is fine beside a number ("房租 3500 + 水电 200"), but a word standing alone as an operand
    /// ("本金x + 100", a typo or an undefined variable) must not silently become nothing.
    private static func isWellFormed(_ tokens: [Token]) -> Bool {
        var segmentHasValue = false
        var segmentHasWord = false
        var previousWasOperator = false
        func segmentOK(nextIsOperator: Bool) -> Bool {
            !(segmentHasWord && !segmentHasValue && (previousWasOperator || nextIsOperator))
        }
        for token in tokens {
            switch token {
            case .value:
                segmentHasValue = true
            case .word(let word):
                if conversionWords.contains(word.lowercased()) { return false }
                segmentHasWord = true
            case .op, .lparen, .rparen:
                let isOperator: Bool
                if case .op = token { isOperator = true } else { isOperator = false }
                guard segmentOK(nextIsOperator: isOperator) else { return false }
                segmentHasValue = false
                segmentHasWord = false
                previousWasOperator = isOperator
            }
        }
        return segmentOK(nextIsOperator: false)
    }

    private static let rateUnitWords: [String: CalcValueKind] = [
        "apr": .apr, "apy": .apy, "月化": .monthlyRate, "日化": .dailyRate, "周化": .weeklyRate
    ]

    /// Returns nil when a line reference points at a line without a value.
    private static func tokenize(_ s: String, scope: Scope) -> [Token]? {
        var tokens: [Token] = []
        let chars = Array(s)
        var i = 0
        var pendingCurrency: String?

        func appendValue(_ value: CalcValue) {
            var v = value
            if v.currency == nil, let pending = pendingCurrency { v.currency = pending }
            pendingCurrency = nil
            tokens.append(.value(v))
        }

        while i < chars.count {
            let c = chars[i]
            if c.isWhitespace || c == ":" { i += 1; continue }
            if let code = symbolCurrencies[c] { pendingCurrency = code; i += 1; continue }

            // Serialized live line reference chip: {{L2}}
            if c == "{" && i + 4 < chars.count && chars[i + 1] == "{" && (chars[i + 2] == "L" || chars[i + 2] == "l") {
                var j = i + 3
                while j < chars.count && chars[j].isASCIIDigit { j += 1 }
                if j + 1 < chars.count && chars[j] == "}" && chars[j + 1] == "}" {
                    guard let lineNo = Int(String(chars[(i + 3)..<j])), let found = scope.lineValue(lineNo) else { return nil }
                    appendValue(found)
                    i = j + 2
                    continue
                }
            }

            if "+-*/^".contains(c) {
                tokens.append(.op(c))
                i += 1
                continue
            }
            if c == "(" { tokens.append(.lparen); i += 1; continue }
            if c == ")" { tokens.append(.rparen); i += 1; continue }

            // Number literal (with commas, decimals, Chinese/SI scale suffix, optional %)
            if c.isASCIIDigit || (c == "." && i + 1 < chars.count && chars[i + 1].isASCIIDigit) {
                var j = i
                var numStr = ""
                var hasDot = false
                while j < chars.count {
                    let ch = chars[j]
                    if ch.isASCIIDigit { numStr.append(ch); j += 1 }
                    else if ch == "," && j + 1 < chars.count && chars[j + 1].isASCIIDigit { j += 1 }
                    else if ch == "." && !hasDot && j + 1 < chars.count && chars[j + 1].isASCIIDigit { hasDot = true; numStr.append(ch); j += 1 }
                    else { break }
                }
                if var val = Double(numStr) {
                    var kind: CalcValueKind = .number
                    if j < chars.count {
                        let suffix = chars[j]
                        let nextIsLetter = j + 1 < chars.count && chars[j + 1].isASCIILetter
                        switch suffix {
                        case "万": val *= 10_000; j += 1
                        case "千": val *= 1_000; j += 1
                        case "亿": val *= 100_000_000; j += 1
                        case "%": val /= 100.0; kind = .percent; j += 1
                        case "k", "K":
                            if !nextIsLetter { val *= 1_000; j += 1 }
                        case "m", "M":
                            if !nextIsLetter { val *= 1_000_000; j += 1 }
                        default: break
                        }
                    }
                    if kind == .number, j < chars.count, chars[j] == "%" { val /= 100.0; kind = .percent; j += 1 }
                    appendValue(CalcValue(value: val, kind: kind, currency: nil))
                }
                i = j
                continue
            }

            // Longest-match multi-word variable lookup (e.g. "每日 零食费"); ASCII names need a word boundary.
            if let (value, end) = scope.matchVariable(in: chars, from: i) {
                appendValue(value)
                i = end
                continue
            }

            // Word / prose token
            var j = i
            while j < chars.count {
                let ch = chars[j]
                if ch.isWhitespace || "+-*/^():,%$¥￥€£".contains(ch) { break }
                j += 1
            }
            if j == i { i += 1; continue }
            let word = String(chars[i..<j])
            let lower = word.lowercased()
            i = j

            if word.hasPrefix("第") && word.hasSuffix("行") && word.count > 2 {
                guard let lineNo = Int(String(word.dropFirst().dropLast())), let found = scope.lineValue(lineNo) else { return nil }
                appendValue(found)
                continue
            }
            if lower.count >= 2, lower.hasPrefix("l"), lower.dropFirst().allSatisfy(\.isASCIIDigit) {
                guard let lineNo = Int(lower.dropFirst()), let found = scope.lineValue(lineNo) else { return nil }
                appendValue(found)
                continue
            }

            // Unit words that qualify the number right before them.
            if case .value(var last)? = tokens.last {
                if last.currency == nil, last.kind == .number || last.kind == .price, word != "u",
                   let code = resolveCurrencyCode(word), unitWordCodes.contains(code) {
                    last.currency = code
                    tokens[tokens.count - 1] = .value(last)
                    continue
                }
                if last.kind == .percent, let kind = rateUnitWords[lower] {
                    last.kind = kind
                    tokens[tokens.count - 1] = .value(last)
                    continue
                }
                if last.kind == .number, word == "R" || word == "r" {
                    last.kind = .multiple
                    tokens[tokens.count - 1] = .value(last)
                    continue
                }
            }
            tokens.append(.word(word))
        }

        return tokens
    }

    private static func mergeCurrency(_ a: String?, _ b: String?) -> (ok: Bool, currency: String?) {
        switch (a, b) {
        case let (x?, y?): return (x == y, x)
        case let (x?, nil): return (true, x)
        case let (nil, y?): return (true, y)
        default: return (true, nil)
        }
    }

    private static func add(_ l: CalcValue, _ r: CalcValue, subtract: Bool, rates: CalcRateContext) -> CalcValue? {
        let sign = subtract ? -1.0 : 1.0
        // "100 usd + 100 cny": the right operand is converted into the left operand's currency.
        if let lc = l.currency, let rc = r.currency, lc != rc, l.kind == .number || l.kind == .price, r.kind == l.kind {
            guard let rate = rates.rate(from: rc, to: lc) else { return nil }
            return CalcValue(value: l.value + sign * r.value * rate, kind: l.kind, currency: lc, converted: true)
        }
        // Soulver percentage markup: "10000 + 15%" -> 11500
        if r.kind == .percent && (l.kind == .number || l.kind == .price) {
            return CalcValue(value: l.value * (1.0 + sign * r.value), kind: l.kind, currency: l.currency)
        }
        let merged = mergeCurrency(l.currency, r.currency)
        guard merged.ok else { return nil }
        let kind: CalcValueKind
        switch (l.kind, r.kind) {
        case let (a, b) where a == b: kind = a
        case (.number, .price), (.price, .number): kind = .price
        case (.number, .multiple), (.multiple, .number): kind = .multiple
        case let (a, .percent) where a.isRate: kind = a
        case let (.percent, b) where b.isRate: kind = b
        case (.percent, .number): kind = .number
        default: return nil
        }
        return CalcValue(value: l.value + sign * r.value, kind: kind, currency: merged.currency, converted: l.converted || r.converted)
    }

    private static func multiply(_ l: CalcValue, _ r: CalcValue) -> CalcValue {
        let kind: CalcValueKind
        switch (l.kind, r.kind) {
        case (.percent, .number), (.percent, .percent): kind = .percent
        case let (a, .number) where a.isRate: kind = .percent
        case (.percent, .price), (.price, .percent): kind = .price
        default: kind = .number
        }
        return CalcValue(value: l.value * r.value, kind: kind, currency: l.currency ?? r.currency)
    }

    private static func divide(_ l: CalcValue, _ r: CalcValue) -> CalcValue? {
        guard abs(r.value) > 1e-15 else { return nil }
        let kind: CalcValueKind
        var currency = l.currency
        switch (l.kind, r.kind) {
        case (.percent, .number): kind = .percent
        case let (a, .number) where a.isRate: kind = .percent
        case (.price, .number): kind = .price
        case (.number, .price): kind = .number; currency = nil
        default:
            kind = .number
            if l.currency != nil, l.currency == r.currency { currency = nil }
        }
        return CalcValue(value: l.value / r.value, kind: kind, currency: currency)
    }

    private struct MathParser {
        let tokens: [Token]
        let rates: CalcRateContext
        var pos = 0
        var atEnd: Bool { pos >= tokens.count }

        private func op(at index: Int) -> Character? {
            guard index < tokens.count, case .op(let c) = tokens[index] else { return nil }
            return c
        }

        mutating func parseExpression(depth: Int = 0) -> CalcValue? {
            guard var left = parseTerm(depth: depth) else { return nil }
            while let o = op(at: pos), o == "+" || o == "-" {
                pos += 1
                guard let right = parseTerm(depth: depth), let combined = CalcPadEngine.add(left, right, subtract: o == "-", rates: rates) else { return nil }
                left = combined
            }
            return left
        }

        mutating func parseTerm(depth: Int) -> CalcValue? {
            guard var left = parsePower(depth: depth) else { return nil }
            while let o = op(at: pos), o == "*" || o == "/" {
                pos += 1
                guard let right = parsePower(depth: depth) else { return nil }
                if o == "/" {
                    guard let q = CalcPadEngine.divide(left, right) else { return nil }
                    left = q
                } else {
                    left = CalcPadEngine.multiply(left, right)
                }
            }
            return left
        }

        mutating func parsePower(depth: Int) -> CalcValue? {
            guard depth <= CalcPadEngine.maxExpressionDepth, var base = parseUnary(depth: depth) else { return nil }
            if op(at: pos) == "^" {
                pos += 1
                guard let exp = parsePower(depth: depth + 1) else { return nil }
                base = CalcValue(value: pow(base.value, exp.value), kind: .number, currency: base.currency)
            }
            return base
        }

        mutating func parseUnary(depth: Int) -> CalcValue? {
            var negate = false
            while let o = op(at: pos), o == "+" || o == "-" {
                pos += 1
                if o == "-" { negate.toggle() }
            }
            guard var value = parsePrimary(depth: depth) else { return nil }
            if negate { value.value = -value.value }
            return value
        }

        mutating func parsePrimary(depth: Int) -> CalcValue? {
            guard pos < tokens.count else { return nil }
            switch tokens[pos] {
            case .value(let v):
                pos += 1
                return v
            case .lparen:
                pos += 1
                guard let inner = parseExpression(depth: depth + 1) else { return nil }
                guard pos < tokens.count, case .rparen = tokens[pos] else { return nil }
                pos += 1
                return inner
            default:
                return nil
            }
        }
    }
}

// MARK: - Line Remapping

/// Reuses line results between evaluations of the same sheet. A line is evaluated again only when its
/// text, the set of variable names above it, or a variable or line value it read has changed.
final class CalcEvaluationCache {
    fileprivate final class Reads {
        var variables: [(String, CalcPadEngine.CalcValue)] = []
        var lines: [(Int, CalcPadEngine.CalcValue?)] = []
    }

    fileprivate struct Entry {
        var namesSignature: Int
        var variables: [(String, CalcPadEngine.CalcValue)]
        var lines: [(Int, CalcPadEngine.CalcValue?)]
        var outcome: CalcPadEngine.EvalOutcome?

        func matches(_ scope: CalcPadEngine.Scope) -> Bool {
            namesSignature == scope.namesSignature
                && variables.allSatisfy { scope.variables[$0.0] == $0.1 }
                && lines.allSatisfy { scope.lineValues[$0.0] == $0.1 }
        }
    }

    private var rates: CalcRateContext?
    private var language: AppLanguage?
    private var previous: [String: [Entry]] = [:]
    private var current: [String: [Entry]] = [:]
    private var previousPrepared: [String: CalcPadEngine.PreparedLine] = [:]
    private var currentPrepared: [String: CalcPadEngine.PreparedLine] = [:]

    init() {}

    /// Starts a pass; only entries used by the last pass survive, so the cache never outgrows one sheet.
    fileprivate func begin(rates: CalcRateContext) {
        let activeLang = AppLocalization.shared.current
        previous = (self.rates == rates && self.language == activeLang) ? current : [:]
        self.rates = rates
        self.language = activeLang
        current = [:]
        current.reserveCapacity(previous.count)
        previousPrepared = currentPrepared
        currentPrepared = [:]
        currentPrepared.reserveCapacity(previousPrepared.count)
    }

    fileprivate func prepared(_ raw: String) -> CalcPadEngine.PreparedLine {
        if let hit = currentPrepared[raw] ?? previousPrepared[raw] {
            currentPrepared[raw] = hit
            return hit
        }
        let line = CalcPadEngine.prepare(raw)
        currentPrepared[raw] = line
        return line
    }

    fileprivate func outcome(for expr: String, scope: CalcPadEngine.Scope,
                             compute: (CalcPadEngine.Scope) -> CalcPadEngine.EvalOutcome?) -> CalcPadEngine.EvalOutcome? {
        if let hit = current[expr]?.first(where: { $0.matches(scope) }) { return hit.outcome }
        if let hit = previous[expr]?.first(where: { $0.matches(scope) }) {
            keep(hit, for: expr)
            return hit.outcome
        }
        let reads = Reads()
        var recording = scope
        recording.reads = reads
        let result = compute(recording)
        keep(Entry(namesSignature: scope.namesSignature, variables: reads.variables, lines: reads.lines, outcome: result), for: expr)
        return result
    }

    private func keep(_ entry: Entry, for expr: String) {
        var list = current[expr] ?? []
        guard list.count < 8 else { return }
        list.append(entry)
        current[expr] = list
    }
}

enum CalcPadLineMap {
    private static let pillRegex = try! NSRegularExpression(pattern: #"\{\{[Ll][0-9]+\}\}"#)

    /// Treats serialized pills and live attachments alike, so renumbering a pill is not seen as an edit.
    private static func normalize(_ line: String) -> String {
        guard line.contains("{{") else { return line }
        let ns = line as NSString
        return pillRegex.stringByReplacingMatches(in: line, range: NSRange(location: 0, length: ns.length), withTemplate: "\u{FFFC}")
    }

    /// For each old 0-based line index, its index after the edit, or nil when that line was removed.
    static func map(old: [String], new: [String]) -> [Int?] {
        let o = old.map(normalize)
        let n = new.map(normalize)
        var prefix = 0
        while prefix < o.count && prefix < n.count && o[prefix] == n[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < o.count - prefix && suffix < n.count - prefix && o[o.count - 1 - suffix] == n[n.count - 1 - suffix] { suffix += 1 }
        let oldMiddle = o.count - prefix - suffix
        let newMiddle = n.count - prefix - suffix
        var out = [Int?](repeating: nil, count: o.count)
        for i in 0..<prefix { out[i] = i }
        for k in 0..<oldMiddle where k < newMiddle { out[prefix + k] = prefix + k }
        for k in 0..<suffix { out[o.count - suffix + k] = n.count - suffix + k }
        return out
    }
}

// MARK: - Predictive Parameter Hints

struct CalcPadSuggestion: Equatable, Sendable {
    let trigger: String
    let ghostSuffix: String
    let templateParams: [String]

    static let all: [CalcPadSuggestion] = [
        .init(trigger: "金字塔", ghostSuffix: " 最高价 到 最低价 投 总金额 分 订单数量 单", templateParams: ["最高价", "最低价", "总金额", "订单数量"]),
        .init(trigger: "pyramid", ghostSuffix: " 最高价 到 最低价 投 总金额 分 订单数量 单", templateParams: ["最高价", "最低价", "总金额", "订单数量"]),
        .init(trigger: "dca", ghostSuffix: " 总金额 分 加仓次数 次 每跌 间隔% 从 入场价", templateParams: ["总金额", "加仓次数", "间隔", "入场价"]),
        .init(trigger: "定投", ghostSuffix: " 总金额 分 加仓次数 次 每跌 间隔% 从 入场价", templateParams: ["总金额", "加仓次数", "间隔", "入场价"]),
        .init(trigger: "均价", ghostSuffix: " 金额1@价格1 金额2@价格2", templateParams: ["金额1", "价格1", "金额2", "价格2"]),
        .init(trigger: "补仓", ghostSuffix: " 金额1@价格1 金额2@价格2", templateParams: ["金额1", "价格1", "金额2", "价格2"]),
        .init(trigger: "avg", ghostSuffix: " 金额1@价格1 金额2@价格2", templateParams: ["金额1", "价格1", "金额2", "价格2"]),
        .init(trigger: "止盈", ghostSuffix: "(1R, 50%, 2R)", templateParams: ["1R", "50%", "2R"]),
        .init(trigger: "tp", ghostSuffix: "(1R, 50%, 2R)", templateParams: ["1R", "50%", "2R"]),
        .init(trigger: "年化", ghostSuffix: "(成本, 现值, 天数或3年)", templateParams: ["成本", "现值", "持有期"]),
        .init(trigger: "cagr", ghostSuffix: "(成本, 现值, 天数或3年)", templateParams: ["成本", "现值", "持有期"]),
        .init(trigger: "胜率", ghostSuffix: "(胜率, 盈亏比)", templateParams: ["胜率", "盈亏比"]),
        .init(trigger: "回本", ghostSuffix: "(亏损%)", templateParams: ["亏损%"])
    ]

    /// Natural templates are inserted as written; their placeholders are what Tab jumps between.
    var isNatural: Bool { !ghostSuffix.hasPrefix("(") }

    static let naturalPlaceholders: [String] = {
        var seen: [String] = []
        for item in all where item.isNatural {
            for p in item.templateParams where !seen.contains(p) { seen.append(p) }
        }
        return seen
    }()

    /// Only offers a hint when the trigger is the whole expression ("dca", "均线 = 均价"), not the tail of a word or sentence.
    static func match(linePrefix: String) -> CalcPadSuggestion? {
        let lower = linePrefix.lowercased()
        for item in all {
            let trigger = item.trigger.lowercased()
            guard lower.hasSuffix(trigger) else { continue }
            let head = String(lower.dropLast(trigger.count)).trimmingCharacters(in: .whitespaces)
            if head.isEmpty || head.hasSuffix("=") { return item }
        }
        return nil
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
    var isASCIILetter: Bool { isASCII && isLetter }
    var isASCIILetterOrDigit: Bool { isASCII && (isLetter || isNumber || self == "_") }
}
