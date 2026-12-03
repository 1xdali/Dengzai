import Foundation
import SwiftUI

enum SpecimenHighlightKind: Equatable { case normal, positiveEmotion, negativeEmotion, tradingTerm }
struct SpecimenTextSegment: Equatable { let text: String; let kind: SpecimenHighlightKind }

/// 可持久化的卡片语义高亮词库（积极情绪 / 消极情绪 / 交易词）。
@MainActor
final class SpecimenLexiconStore: ObservableObject {
    static let shared = SpecimenLexiconStore()

    static let defaultPositiveTerms = [
        "执行到位", "严格执行", "保持冷静", "心态稳", "方向没错", "没有错", "拿住了", "拿住", "看对了", "做对了", "顺势而为",
        "成功", "优势", "冷静", "克制", "耐心", "坚定", "果断", "从容", "自信", "清醒", "稳健", "舒服", "顺手", "满意",
        "开心", "轻松", "安心", "踏实", "纪律", "盈利", "赚了", "收获", "进步", "成长", "机会"
    ]
    static let defaultNegativeTerms = [
        "手动扛单", "情绪失控", "心态崩", "被洗出去", "洗出去", "追涨杀跌", "折磨", "担心", "害怕", "恐惧", "焦虑", "恐慌",
        "犹豫", "冲动", "贪婪", "侥幸", "后悔", "懊悔", "煎熬", "崩溃", "难受", "郁闷", "烦躁", "浮躁", "心慌", "手痒",
        "上头", "失控", "失败", "踏空", "卖飞", "扛单", "套牢", "亏损", "亏了", "爆仓", "割肉", "被洗", "动摇", "怀疑",
        "急躁", "慌了", "乱了", "纠结", "紧张", "不安", "盲目"
    ]
    static let defaultTradingTerms = [
        "手动平仓", "止损位", "止盈位", "支撑位", "阻力位", "压力位", "假突破", "真突破", "盈亏比", "平掉了", "开了空单", "开了多单",
        "开空单", "开多单", "止损", "止盈", "插针", "空单", "多单", "开空", "开多", "平仓", "平掉", "拿单", "持仓", "加仓",
        "减仓", "建仓", "清仓", "重仓", "轻仓", "仓位", "反弹", "反攻", "回调", "回踩", "突破", "跌破", "支撑", "阻力", "压力",
        "趋势", "震荡", "横盘", "放量", "缩量", "背离", "均线", "K线", "盘口", "流动性", "胜率", "利润", "回撤", "成本", "杠杆",
        "合约", "现货", "挂单", "市价", "限价", "入场", "离场", "进场", "出场", "点位", "结构", "周期", "日线", "小时线", "顺势",
        "逆势", "右侧", "左侧", "追高", "抄底", "做空", "做多", "诱多", "诱空", "扫损", "打损", "洗盘", "筹码", "浮盈", "浮亏",
        "单子", "方向"
    ]

    private enum Keys {
        static let positive = "Dengzai.Card.PositiveTerms"
        static let negative = "Dengzai.Card.NegativeTerms"
        static let trading = "Dengzai.Card.TradingTerms"
    }

    private let defaults: UserDefaults
    @Published private(set) var positiveTerms: [String]
    @Published private(set) var negativeTerms: [String]
    @Published private(set) var tradingTerms: [String]
    @Published private(set) var revision: Int = 0

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        positiveTerms = defaults.stringArray(forKey: Keys.positive) ?? Self.defaultPositiveTerms
        negativeTerms = defaults.stringArray(forKey: Keys.negative) ?? Self.defaultNegativeTerms
        tradingTerms = defaults.stringArray(forKey: Keys.trading) ?? Self.defaultTradingTerms
    }

    func terms(for kind: SpecimenHighlightKind) -> [String] {
        switch kind {
        case .positiveEmotion: return positiveTerms
        case .negativeEmotion: return negativeTerms
        case .tradingTerm: return tradingTerms
        case .normal: return []
        }
    }

    @discardableResult
    func addTerms(from rawInput: String, to kind: SpecimenHighlightKind) -> Int {
        guard kind != .normal else { return 0 }
        let parsed = rawInput.components(separatedBy: CharacterSet(charactersIn: ",，、;；\n\r\t "))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !parsed.isEmpty else { return 0 }
        var added = 0
        for word in parsed {
            if kind != .positiveEmotion { positiveTerms.removeAll { $0 == word } }
            if kind != .negativeEmotion { negativeTerms.removeAll { $0 == word } }
            if kind != .tradingTerm { tradingTerms.removeAll { $0 == word } }
            switch kind {
            case .positiveEmotion where !positiveTerms.contains(word): positiveTerms.insert(word, at: 0); added += 1
            case .negativeEmotion where !negativeTerms.contains(word): negativeTerms.insert(word, at: 0); added += 1
            case .tradingTerm where !tradingTerms.contains(word): tradingTerms.insert(word, at: 0); added += 1
            default: break
            }
        }
        persistAndNotify()
        return added
    }

    func removeTerm(_ word: String, from kind: SpecimenHighlightKind) {
        switch kind {
        case .positiveEmotion: positiveTerms.removeAll { $0 == word }
        case .negativeEmotion: negativeTerms.removeAll { $0 == word }
        case .tradingTerm: tradingTerms.removeAll { $0 == word }
        case .normal: return
        }
        persistAndNotify()
    }

    func resetToDefaults(kind: SpecimenHighlightKind? = nil) {
        if kind == nil || kind == .normal || kind == .positiveEmotion { positiveTerms = Self.defaultPositiveTerms }
        if kind == nil || kind == .normal || kind == .negativeEmotion { negativeTerms = Self.defaultNegativeTerms }
        if kind == nil || kind == .normal || kind == .tradingTerm { tradingTerms = Self.defaultTradingTerms }
        persistAndNotify()
    }

    func isDefault(for kind: SpecimenHighlightKind) -> Bool {
        switch kind {
        case .positiveEmotion: return positiveTerms == Self.defaultPositiveTerms
        case .negativeEmotion: return negativeTerms == Self.defaultNegativeTerms
        case .tradingTerm: return tradingTerms == Self.defaultTradingTerms
        case .normal: return true
        }
    }

    private func persistAndNotify() {
        defaults.set(positiveTerms, forKey: Keys.positive)
        defaults.set(negativeTerms, forKey: Keys.negative)
        defaults.set(tradingTerms, forKey: Keys.trading)
        revision &+= 1
        SpecimenTextHighlighter.invalidateCache()
    }
}

enum SpecimenTextHighlighter {
    static let positiveGreen = Color(hex: 0x15803D)
    static let negativeRed = Color(hex: 0xCE2828)
    static let tradingBlack = Color(hex: 0x0A0A0C)
    static let normalBody = Color(hex: 0x525257)
    static let darkPositiveGreen = Color(hex: 0x34D399)
    static let darkNegativeRed = Color(hex: 0xF87171)
    static let darkTradingInk = Color(hex: 0xFFFFFF)
    static let darkNormalBody = Color(hex: 0xC8CBD2)

    @MainActor static var positiveTerms: [String] { SpecimenLexiconStore.shared.positiveTerms }
    @MainActor static var negativeTerms: [String] { SpecimenLexiconStore.shared.negativeTerms }
    @MainActor static var tradingTerms: [String] { SpecimenLexiconStore.shared.tradingTerms }

    private struct TermRule { let word: String; let kind: SpecimenHighlightKind }
    private struct CacheKey: Hashable { let text: String; let fontSizeTenths: Int; let revision: Int; let darkSurface: Bool }

    @MainActor private static var cachedRulesRevision = -1
    @MainActor private static var cachedRulesByFirstChar: [Character: [TermRule]] = [:]
    @MainActor private static var attributedCache: [CacheKey: AttributedString] = [:]

    @MainActor static func invalidateCache() {
        cachedRulesRevision = -1
        cachedRulesByFirstChar.removeAll(keepingCapacity: true)
        attributedCache.removeAll(keepingCapacity: true)
    }

    private static func buildRules(positive: [String], negative: [String], trading: [String]) -> [Character: [TermRule]] {
        var all = negative.map { TermRule(word: $0, kind: .negativeEmotion) }
            + positive.map { TermRule(word: $0, kind: .positiveEmotion) }
            + trading.map { TermRule(word: $0, kind: .tradingTerm) }
        all.sort { $0.word.count != $1.word.count ? $0.word.count > $1.word.count : $0.word < $1.word }
        var grouped: [Character: [TermRule]] = [:]
        for rule in all { if let first = rule.word.first { grouped[first, default: []].append(rule) } }
        return grouped
    }

    @MainActor private static func activeRules(from store: SpecimenLexiconStore) -> [Character: [TermRule]] {
        if store === SpecimenLexiconStore.shared {
            if cachedRulesRevision == store.revision && !cachedRulesByFirstChar.isEmpty { return cachedRulesByFirstChar }
            let rules = buildRules(positive: store.positiveTerms, negative: store.negativeTerms, trading: store.tradingTerms)
            cachedRulesByFirstChar = rules
            cachedRulesRevision = store.revision
            return rules
        }
        return buildRules(positive: store.positiveTerms, negative: store.negativeTerms, trading: store.tradingTerms)
    }

    /// 零拷贝索引切片分词，避免逐字符拼接临时字符串
    @MainActor
    static func segments(for text: String, store: SpecimenLexiconStore? = nil) -> [SpecimenTextSegment] {
        guard !text.isEmpty else { return [] }
        let rulesByFirstChar = activeRules(from: store ?? .shared)
        var result: [SpecimenTextSegment] = []
        var normalStart = text.startIndex
        var cursor = text.startIndex

        while cursor < text.endIndex {
            let remaining = text[cursor...]
            if let rule = rulesByFirstChar[text[cursor]]?.first(where: { remaining.hasPrefix($0.word) }) {
                if normalStart < cursor {
                    result.append(SpecimenTextSegment(text: String(text[normalStart..<cursor]), kind: .normal))
                }
                result.append(SpecimenTextSegment(text: rule.word, kind: rule.kind))
                cursor = text.index(cursor, offsetBy: rule.word.count)
                normalStart = cursor
            } else {
                cursor = text.index(after: cursor)
            }
        }
        if normalStart < cursor {
            result.append(SpecimenTextSegment(text: String(text[normalStart..<cursor]), kind: .normal))
        }
        return result
    }

    @MainActor
    static func attributedString(for text: String, fontSize: CGFloat, darkSurface: Bool = false, store: SpecimenLexiconStore? = nil) -> AttributedString {
        let store = store ?? .shared
        let useShared = (store === SpecimenLexiconStore.shared)
        let key = CacheKey(text: text, fontSizeTenths: Int((fontSize * 10).rounded()), revision: store.revision, darkSurface: darkSurface)
        if useShared, let cached = attributedCache[key] { return cached }
        var output = AttributedString()
        for segment in segments(for: text, store: store) {
            var part = AttributedString(segment.text)
            switch segment.kind {
            case .normal:
                part.foregroundColor = darkSurface ? darkNormalBody : normalBody
                part.font = .system(size: fontSize, weight: .regular)
            case .positiveEmotion:
                part.foregroundColor = darkSurface ? darkPositiveGreen : positiveGreen
                part.font = .system(size: fontSize, weight: .semibold)
            case .negativeEmotion:
                part.foregroundColor = darkSurface ? darkNegativeRed : negativeRed
                part.font = .system(size: fontSize, weight: .semibold)
            case .tradingTerm:
                part.foregroundColor = darkSurface ? darkTradingInk : tradingBlack
                part.font = .system(size: fontSize, weight: .bold)
            }
            output.append(part)
        }
        if useShared {
            if attributedCache.count >= 64 { attributedCache.removeAll() }
            attributedCache[key] = output
        }
        return output
    }
}
