import Foundation
import SwiftUI

enum SpecimenHighlightKind: Equatable { case normal, positiveEmotion, negativeEmotion, tradingTerm }
struct SpecimenTextSegment: Equatable { let text: String; let kind: SpecimenHighlightKind }

enum HighlightPreset: String, Codable {
    case everydayChinese, everydayEnglish, tradingChinese, tradingEnglish

    static let builtInGroups: [Self] = [.everydayChinese, .everydayEnglish, .tradingChinese, .tradingEnglish]

    var title: String {
        switch self {
        case .everydayChinese: return L("日常组 · 中文")
        case .everydayEnglish: return L("日常组 · 英文")
        case .tradingChinese: return L("交易组 · 中文")
        case .tradingEnglish: return L("交易组 · 英文")
        }
    }

    var isEnglish: Bool { self == .everydayEnglish || self == .tradingEnglish }
    var isTrading: Bool { self == .tradingChinese || self == .tradingEnglish }
}

private struct HighlightWords: Codable, Equatable {
    var positive: [String]
    var negative: [String]
    var keywords: [String]

    subscript(kind: SpecimenHighlightKind) -> [String] {
        get {
            switch kind {
            case .positiveEmotion: return positive
            case .negativeEmotion: return negative
            case .tradingTerm: return keywords
            case .normal: return []
            }
        }
        set {
            switch kind {
            case .positiveEmotion: positive = newValue
            case .negativeEmotion: negative = newValue
            case .tradingTerm: keywords = newValue
            case .normal: break
            }
        }
    }
}

/// Each preset can keep its own edited copy while the other groups stay available.
@MainActor
final class SpecimenLexiconStore: ObservableObject {
    static let shared = SpecimenLexiconStore()
    private static let categories: [SpecimenHighlightKind] = [.positiveEmotion, .negativeEmotion, .tradingTerm]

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
        static let library = "Dengzai.Card.HighlightLibrary.v1"
        static let positive = "Dengzai.Card.PositiveTerms"
        static let negative = "Dengzai.Card.NegativeTerms"
        static let trading = "Dengzai.Card.TradingTerms"
    }

    struct SavedGroup: Codable, Equatable, Identifiable {
        let id: UUID
        var name: String
        fileprivate let preset: HighlightPreset
        fileprivate var words: HighlightWords
    }

    enum Selection: Hashable {
        case preset(HighlightPreset)
        case saved(UUID)
    }

    private struct Library: Codable, Equatable {
        var preset: HighlightPreset
        var custom: [HighlightPreset: HighlightWords] = [:]
        var savedGroups: [SavedGroup]?
        var selectedGroupID: UUID?

        var selectedGroup: SavedGroup? {
            guard let selectedGroupID else { return nil }
            return savedGroups?.first { $0.id == selectedGroupID }
        }
    }

    private let defaults: UserDefaults
    @Published private var library: Library
    private(set) var revision: Int = 0

    var preset: HighlightPreset { library.preset }
    var savedGroups: [SavedGroup] { library.savedGroups ?? [] }
    var selectedGroup: SavedGroup? { library.selectedGroup }
    var selection: Selection { selectedGroup.map { .saved($0.id) } ?? .preset(preset) }
    var isCustom: Bool { selectedGroup != nil || library.custom[preset] != nil }
    private var activeWords: HighlightWords { Self.words(in: library) }
    var positiveTerms: [String] { activeWords.positive }
    var negativeTerms: [String] { activeWords.negative }
    var tradingTerms: [String] { activeWords.keywords }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Keys.library),
           let saved = try? JSONDecoder().decode(Library.self, from: data) {
            library = saved
        } else {
            let positive = defaults.stringArray(forKey: Keys.positive)
            let negative = defaults.stringArray(forKey: Keys.negative)
            let keywords = defaults.stringArray(forKey: Keys.trading)
            if positive != nil || negative != nil || keywords != nil {
                let baseline = Self.words(for: .tradingChinese)
                let saved = HighlightWords(positive: positive ?? baseline.positive,
                                           negative: negative ?? baseline.negative,
                                           keywords: keywords ?? baseline.keywords)
                var migrated = Library(preset: .tradingChinese)
                if saved != baseline { migrated.custom[.tradingChinese] = saved }
                library = migrated
            } else {
                library = Library(preset: AppLocalization.shared.current == .english ? .everydayEnglish : .everydayChinese)
            }
            persist()
        }
    }

    func select(_ preset: HighlightPreset) {
        select(.preset(preset))
    }

    func select(_ selection: Selection) {
        var next = library
        switch selection {
        case .preset(let preset):
            next.preset = preset
            next.selectedGroupID = nil
        case .saved(let id):
            guard let group = savedGroups.first(where: { $0.id == id }) else { return }
            next.preset = group.preset
            next.selectedGroupID = id
        }
        update(next)
    }

    func presetTitle(_ preset: HighlightPreset) -> String {
        library.custom[preset] == nil ? preset.title : LF("%@（未命名）", preset.title)
    }

    func isValidGroupName(_ name: String, excluding id: UUID? = nil) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && !savedGroups.contains {
            $0.id != id && $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame
        }
    }

    @discardableResult
    func saveGroup(named name: String) -> Bool {
        guard isValidGroupName(name) else { return false }
        let group = SavedGroup(id: UUID(), name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                               preset: preset, words: activeWords)
        var next = library
        next.savedGroups = savedGroups + [group]
        next.selectedGroupID = group.id
        if selectedGroup == nil { next.custom[preset] = nil }
        update(next)
        return true
    }

    @discardableResult
    func renameGroup(_ id: UUID, to name: String) -> Bool {
        guard isValidGroupName(name, excluding: id),
              let index = savedGroups.firstIndex(where: { $0.id == id }) else { return false }
        var next = library
        next.savedGroups?[index].name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        update(next)
        return true
    }

    func terms(for kind: SpecimenHighlightKind) -> [String] { activeWords[kind] }

    @discardableResult
    func addTerms(from rawInput: String, to kind: SpecimenHighlightKind) -> Int {
        guard kind != .normal else { return 0 }
        var separators = CharacterSet(charactersIn: ",，、;；").union(.newlines)
        if !preset.isEnglish { separators.formUnion(.whitespaces) }
        let parsed = rawInput.components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var words = activeWords
        let previous = words
        var added = 0
        for word in parsed {
            for other in Self.categories where other != kind {
                words[other].removeAll { $0.caseInsensitiveCompare(word) == .orderedSame }
            }
            if !words[kind].contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) {
                words[kind].insert(word, at: 0)
                added += 1
            }
        }
        if words != previous { save(words) }
        return added
    }

    func removeTerm(_ word: String, from kind: SpecimenHighlightKind) {
        var words = activeWords
        guard words[kind].contains(word) else { return }
        words[kind].removeAll { $0 == word }
        save(words)
    }

    func resetToDefaults(kind: SpecimenHighlightKind? = nil) {
        let baseline = Self.words(for: preset)
        guard let kind, kind != .normal else { save(baseline); return }
        var words = activeWords
        words[kind] = baseline[kind]
        let restored = Set(baseline[kind].map { $0.lowercased() })
        for other in Self.categories where other != kind {
            words[other].removeAll { restored.contains($0.lowercased()) }
        }
        save(words)
    }

    func isDefault(for kind: SpecimenHighlightKind) -> Bool {
        activeWords[kind] == Self.words(for: preset)[kind]
    }

    private func save(_ words: HighlightWords) {
        var next = library
        if let id = selectedGroup?.id, let index = savedGroups.firstIndex(where: { $0.id == id }) {
            next.savedGroups?[index].words = words
        } else {
            next.custom[preset] = words == Self.words(for: preset) ? nil : words
        }
        update(next)
    }

    private func update(_ next: Library) {
        guard next != library else { return }
        if Self.words(in: next) != activeWords {
            revision &+= 1
            SpecimenTextHighlighter.invalidateCache()
        }
        library = next
        persist()
    }

    private static func words(in library: Library) -> HighlightWords {
        library.selectedGroup?.words ?? library.custom[library.preset] ?? words(for: library.preset)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(library) { defaults.set(data, forKey: Keys.library) }
    }

    private static let tradingChineseWords = HighlightWords(
        positive: defaultPositiveTerms,
        negative: defaultNegativeTerms,
        keywords: defaultTradingTerms
    )

    private static let tradingEnglishWords = HighlightWords(
        positive: ["stuck to the plan", "stayed calm", "well executed", "disciplined", "patient", "confident", "composed", "in control", "focused", "satisfied", "relieved", "clear-headed", "steady", "consistent"],
        negative: ["revenge trading", "panic selling", "chasing the move", "fear of missing out", "FOMO", "anxious", "worried", "frustrated", "impulsive", "greedy", "hesitant", "regret", "overconfident", "tilted", "overwhelmed"],
        keywords: ["stop-loss", "stop loss", "take profit", "profit target", "risk-reward", "position size", "entry", "exit", "support", "resistance", "trend", "breakout", "false breakout", "pullback", "retest", "drawdown", "margin", "leverage", "liquidity", "volatility", "volume", "long position", "short position", "limit order", "market order", "moving average", "range", "watchlist"]
    )

    private static let everydayChineseWords = HighlightWords(
        positive: ["开心", "快乐", "高兴", "欣慰", "轻松", "踏实", "安心", "感激", "期待", "满足", "自豪", "从容", "平静", "充实", "惊喜", "温暖", "有信心", "松了一口气"],
        negative: ["焦虑", "担心", "难过", "失落", "沮丧", "烦躁", "生气", "后悔", "内疚", "害怕", "疲惫", "紧张", "不安", "孤独", "委屈", "失望", "压力大", "心烦"],
        keywords: ["待办", "计划", "目标", "优先事项", "下一步", "截止日期", "提醒", "复盘", "决定", "会议", "承诺", "进度", "习惯", "睡眠", "运动", "散步", "休息", "学习", "家人", "朋友", "预算", "预约", "截止时间", "重要", "灵感"]
    )

    private static let everydayEnglishWords = HighlightWords(
        positive: ["happy", "excited", "grateful", "calm", "relieved", "proud", "hopeful", "relaxed", "content", "confident", "inspired", "energized", "cheerful", "encouraged", "at peace", "looking forward"],
        negative: ["anxious", "worried", "sad", "upset", "frustrated", "angry", "tired", "stressed", "overwhelmed", "lonely", "disappointed", "nervous", "guilty", "exhausted", "discouraged", "worn out"],
        keywords: ["to-do", "next step", "priority", "deadline", "reminder", "plan", "goal", "meeting", "appointment", "decision", "progress", "habit", "sleep", "exercise", "walk", "break", "study", "family", "friend", "budget", "follow up", "reflection", "idea"]
    )

    private static func words(for preset: HighlightPreset) -> HighlightWords {
        switch preset {
        case .everydayChinese: return everydayChineseWords
        case .everydayEnglish: return everydayEnglishWords
        case .tradingChinese: return tradingChineseWords
        case .tradingEnglish: return tradingEnglishWords
        }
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

    enum Appearance: Hashable {
        case standard, dark, eink, stamp

        func ink(for kind: SpecimenHighlightKind) -> Color {
            switch (self, kind) {
            case (.eink, .normal): return SpecimenPalette.einkBody
            case (.eink, .positiveEmotion): return Color(hex: 0x454742)
            case (.eink, .negativeEmotion): return Color(hex: 0x50514D)
            case (.eink, .tradingTerm): return SpecimenPalette.einkInk
            case (.stamp, .normal): return Color(hex: 0x26211D)
            case (.stamp, .positiveEmotion): return Color(hex: 0x126045)
            case (.stamp, .negativeEmotion): return Color(hex: 0xB32B21)
            case (.stamp, .tradingTerm): return Color(hex: 0x8C480F)
            case (.dark, .normal): return darkNormalBody
            case (.dark, .positiveEmotion): return darkPositiveGreen
            case (.dark, .negativeEmotion): return darkNegativeRed
            case (.dark, .tradingTerm): return darkTradingInk
            case (.standard, .normal): return normalBody
            case (.standard, .positiveEmotion): return positiveGreen
            case (.standard, .negativeEmotion): return negativeRed
            case (.standard, .tradingTerm): return tradingBlack
            }
        }
    }

    private struct TermRule {
        let word: String
        let kind: SpecimenHighlightKind
        let length: Int
        let usesCaseFolding: Bool
        let requiresLeadingBoundary: Bool
        let requiresTrailingBoundary: Bool

        init(word: String, kind: SpecimenHighlightKind) {
            self.word = word
            self.kind = kind
            length = word.count
            usesCaseFolding = word.unicodeScalars.contains { $0.properties.isCased }
            requiresLeadingBoundary = word.first.map(Self.isWordCharacter) ?? false
            requiresTrailingBoundary = word.last.map(Self.isWordCharacter) ?? false
        }

        static func isWordCharacter(_ character: Character) -> Bool {
            character.isASCII && (character.isLetter || character.isNumber || character == "_")
        }

        func matchEnd(in text: String, at start: String.Index) -> String.Index? {
            if !usesCaseFolding {
                guard text[start...].hasPrefix(word) else { return nil }
            }
            guard let end = text.index(start, offsetBy: length, limitedBy: text.endIndex) else { return nil }
            if requiresLeadingBoundary && start > text.startIndex && Self.isWordCharacter(text[text.index(before: start)]) { return nil }
            if requiresTrailingBoundary && end < text.endIndex && Self.isWordCharacter(text[end]) { return nil }
            return !usesCaseFolding || text[start..<end].caseInsensitiveCompare(word) == .orderedSame ? end : nil
        }
    }
    private struct CacheKey: Hashable { let text: String; let fontSizeTenths: Int; let revision: Int; let appearance: Appearance }

    @MainActor private static var cachedRulesRevision = -1
    @MainActor private static var cachedRulesByFirstChar: [Character: [TermRule]] = [:]
    @MainActor private static var attributedCache: [CacheKey: AttributedString] = [:]

    @MainActor static func invalidateCache() {
        cachedRulesRevision = -1
        cachedRulesByFirstChar.removeAll(keepingCapacity: true)
        attributedCache.removeAll(keepingCapacity: true)
    }

    private static func ruleKey(for character: Character) -> Character {
        guard character.unicodeScalars.first?.properties.isUppercase == true else { return character }
        return character.lowercased().first ?? character
    }

    private static func buildRules(positive: [String], negative: [String], trading: [String]) -> [Character: [TermRule]] {
        var all = negative.map { TermRule(word: $0, kind: .negativeEmotion) }
            + positive.map { TermRule(word: $0, kind: .positiveEmotion) }
            + trading.map { TermRule(word: $0, kind: .tradingTerm) }
        all.sort { $0.length != $1.length ? $0.length > $1.length : $0.word < $1.word }
        var grouped: [Character: [TermRule]] = [:]
        for rule in all { if let first = rule.word.first { grouped[ruleKey(for: first), default: []].append(rule) } }
        return grouped
    }

    @MainActor private static func activeRules(from store: SpecimenLexiconStore) -> [Character: [TermRule]] {
        if store === SpecimenLexiconStore.shared {
            if cachedRulesRevision == store.revision { return cachedRulesByFirstChar }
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
            let matches = rulesByFirstChar[ruleKey(for: text[cursor])] ?? []
            var matched = false
            for rule in matches {
                guard let end = rule.matchEnd(in: text, at: cursor) else { continue }
                if normalStart < cursor {
                    result.append(SpecimenTextSegment(text: String(text[normalStart..<cursor]), kind: .normal))
                }
                result.append(SpecimenTextSegment(text: String(text[cursor..<end]), kind: rule.kind))
                cursor = end
                normalStart = end
                matched = true
                break
            }
            if !matched { cursor = text.index(after: cursor) }
        }
        if normalStart < cursor {
            result.append(SpecimenTextSegment(text: String(text[normalStart..<cursor]), kind: .normal))
        }
        return result
    }

    @MainActor
    static func attributedString(for text: String, fontSize: CGFloat, darkSurface: Bool = false, store: SpecimenLexiconStore? = nil) -> AttributedString {
        attributedString(for: text, fontSize: fontSize, appearance: darkSurface ? .dark : .standard, store: store)
    }

    @MainActor
    static func attributedString(for text: String, fontSize: CGFloat, appearance: Appearance, store: SpecimenLexiconStore? = nil) -> AttributedString {
        let store = store ?? .shared
        let useShared = (store === SpecimenLexiconStore.shared)
        let key = CacheKey(text: text, fontSizeTenths: Int((fontSize * 10).rounded()), revision: store.revision, appearance: appearance)
        if useShared, let cached = attributedCache[key] { return cached }
        var output = AttributedString()
        for segment in segments(for: text, store: store) {
            var part = AttributedString(segment.text)
            part.foregroundColor = appearance.ink(for: segment.kind)
            let weight: Font.Weight
            switch segment.kind {
            case .normal: weight = .regular
            case .positiveEmotion, .negativeEmotion: weight = appearance == .eink ? .regular : .semibold
            case .tradingTerm: weight = .bold
            }
            let design: Font.Design = appearance == .eink || appearance == .stamp ? .serif : .default
            let font = Font.system(size: fontSize, weight: weight, design: design)
            part.font = appearance == .eink && segment.kind == .positiveEmotion ? font.italic() : font
            if appearance == .eink && segment.kind == .negativeEmotion {
                part.underlineStyle = .single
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
