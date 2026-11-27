import Foundation
import Combine

struct CalcPadSheet: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var title: String
    var content: String
    var updatedAt: Date
    /// 0-based line indices of blank lines that display a Soulver-style block subtotal on the right.
    var subtotalLines: Set<Int>

    init(id: UUID, title: String, content: String, updatedAt: Date, subtotalLines: Set<Int> = []) {
        self.id = id
        self.title = title
        self.content = content
        self.updatedAt = updatedAt
        self.subtotalLines = subtotalLines
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        content = try c.decode(String.self, forKey: .content)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        subtotalLines = try c.decodeIfPresent(Set<Int>.self, forKey: .subtotalLines) ?? []
    }

    static func starterSheets(now: Date = Date()) -> [CalcPadSheet] {
        [
            CalcPadSheet(
                id: UUID(),
                title: L("年化换算"),
                content: """
                # APR ↔ APY 互转
                12% APR to APY
                12% APR to APY monthly
                12.75% APY to APR

                # 月化 · 日化换算
                12% APR in month
                12% APR in day
                0.05% 日化 to APR

                # 汇率与币价换算
                100 usd to cny
                (1BTC + 40%) to usd
                """,
                updatedAt: now
            ),
            CalcPadSheet(
                id: UUID(),
                title: L("建仓算盘"),
                content: """
                # 金字塔建仓（输入「金字塔」按 Tab 逐项填写）
                预算 = 10万
                金字塔 100 到 80 投 预算 分 5 单
                {{L3}} 到 90 是百分之多少

                # DCA 加仓（输入「dca」按 Tab 逐项填写）
                dca 预算 分 5 次 每跌 5% 从 100

                # 胜率与回本
                胜率 40% 盈亏比 2:1
                亏损 30% 回本

                # 分批止盈综合 R（输入「止盈」按 Tab 填写）
                止盈(1R, 50%, 2R)

                # 自定义多笔补仓（输入「均价」按 Tab 逐项填写）
                持仓均价 = 均价 2万@100 3万@86 5万@74
                止盈价 = 持仓均价 + 20%
                """,
                updatedAt: now
            )
        ]
    }
}

struct CalcPadTemplate: Identifiable, Sendable {
    var id: String
    var title: String
    var subtitle: String
    var snippet: String

    static var all: [CalcPadTemplate] {
        [
            .init(id: "apr-apy", title: L("APR to APY"), subtitle: L("年化单利与复利互转"), snippet: """
            12% APR to APY
            12% APR to APY monthly
            12.75% APY to APR
            """),
            .init(id: "periodic", title: L("月化 / 日化"), subtitle: L("in month · in day · to APR"), snippet: """
            12% APR in month
            12% APR in day
            0.05% 日化 to APR
            """),
            .init(id: "fx", title: L("汇率与币价"), subtitle: L("USD / CNY / BTC / ETH 实时换算"), snippet: """
            100 usd to cny
            (1BTC + 40%) to usd
            """),
            .init(id: "cagr", title: L("持有期年化"), subtitle: L("本金收益与 CAGR 年化"), snippet: """
            年化(10万, 11.5万, 3年)
            10万 到 11.5万 按三年 年化
            1万 存 3年 3%
            """),
            .init(id: "change", title: L("涨跌幅"), subtitle: L("两个数之间的百分比变化"), snippet: """
            100 到 120 是百分之多少
            100 to 120 as %
            """),
            .init(id: "pyramid", title: L("金字塔建仓"), subtitle: L("最高价 · 最低价 · 总金额 · 订单数量"), snippet: """
            金字塔 100 到 80 投 10万 分 5 单
            金字塔(100, 80, 10万, 5) 到 90 是百分之多少
            """),
            .init(id: "dca", title: L("DCA 加仓"), subtitle: L("总金额 · 加仓次数 · 触发间隔 · 入场价"), snippet: """
            dca 1万 分 5 次 每跌 5% 从 100
            dca(1万, 5, 5%, 100)
            """),
            .init(id: "avg", title: L("自定义多笔补仓"), subtitle: L("金额@价格 计算持仓均价"), snippet: """
            均价 2万@100 3万@85 5万@72
            均价(2万@100, 3万@85, 5万@72)
            """),
            .init(id: "winrate", title: L("胜率与盈亏比"), subtitle: L("期望收益与保本胜率"), snippet: """
            胜率 40% 盈亏比 2:1
            盈亏比 3:1 保本胜率
            """),
            .init(id: "recover", title: L("回本涨幅"), subtitle: L("亏损后需要涨多少才能回本"), snippet: """
            亏损 30% 回本
            """),
            .init(id: "tp", title: L("分批止盈 (R)"), subtitle: L("按比例分批止盈的综合盈亏比"), snippet: """
            止盈(1R, 50%, 2R)
            """)
        ]
    }
}

struct CalcPadArchive: Codable, Equatable, Sendable {
    var schemaVersion = 2
    var activeSheetID: UUID?
    var sheets: [CalcPadSheet]
}

@MainActor final class CalcPadStore: ObservableObject {
    static let shared = CalcPadStore(root: ProcessInfo.processInfo.environment["DENGZAI_CALCPAD_ROOT"].map { URL(fileURLWithPath: $0, isDirectory: true) })

    private static let themeKey = "dengzai.calcpad.darkTheme"
    private static let lineNumbersKey = "dengzai.calcpad.lineNumbers"

    @Published private(set) var sheets: [CalcPadSheet] = []
    @Published var activeSheetID: UUID?
    @Published private(set) var evaluation: CalcSheetEvaluation = CalcPadEngine.evaluate(text: "")
    @Published var isDarkTheme: Bool {
        didSet { defaults?.set(isDarkTheme, forKey: Self.themeKey) }
    }
    @Published var showLineNumbers: Bool {
        didSet { defaults?.set(showLineNumbers, forKey: Self.lineNumbersKey) }
    }
    /// Line whose details the answer column should open next.
    @Published var inspectRequest: Int?
    /// Changes whenever inserted text should leave the caret at the end of the sheet.
    @Published private(set) var caretToEndToken: UUID?

    @Published private(set) var archiveUnreadable = false

    private let defaults: UserDefaults?
    private let fileURL: URL
    private var saveWorkItem: DispatchWorkItem?
    private var rateRefreshWorkItem: DispatchWorkItem?
    private var loaded = false
    private var lastSaved: CalcPadArchive?
    private var active = false
    private weak var market: MarketStore?
    private var cryptoRefresh: Task<Void, Never>?
    private var fxRefresh: Task<Void, Never>?
    private var rateContext: CalcRateContext = .fallback
    private var fetchedCryptoAt: [String: Date] = [:]
    private var fetchedFXAt: Date = .distantPast
    private let evaluationCache = CalcEvaluationCache()

    init(root: URL? = nil) {
        let defaults = root == nil ? UserDefaults.standard : nil
        self.defaults = defaults
        self.isDarkTheme = defaults?.bool(forKey: Self.themeKey) ?? false
        self.showLineNumbers = defaults?.bool(forKey: Self.lineNumbersKey) ?? false
        let base = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Dengzai/CalcPad", isDirectory: true)
        self.fileURL = base.appendingPathComponent("sheets.json")
    }

    var activeSheet: CalcPadSheet? {
        sheets.first { $0.id == activeSheetID } ?? sheets.first
    }

    func prepare() {
        guard !loaded else { return }
        loaded = true
        loadCachedFXRates()
        do {
            let data = try Data(contentsOf: fileURL)
            let archive = try JSONDecoder().decode(CalcPadArchive.self, from: data)
            guard let first = archive.sheets.first else { throw CocoaError(.fileReadCorruptFile) }
            sheets = archive.sheets
            activeSheetID = archive.sheets.first { $0.id == archive.activeSheetID }?.id ?? first.id
            lastSaved = archive
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            sheets = CalcPadSheet.starterSheets()
            activeSheetID = sheets.first?.id
            saveNow()
        } catch {
            archiveUnreadable = true
        }
        recompute()
    }

    func resumeRates(market: MarketStore?) {
        self.market = market
        active = true
        refreshRatesIfNeeded(for: activeSheet?.content ?? "")
    }

    func selectSheet(_ id: UUID) {
        guard sheets.contains(where: { $0.id == id }) else { return }
        activeSheetID = id
        recompute()
        refreshRatesIfNeeded(for: activeSheet?.content ?? "")
        scheduleSave()
    }

    func updateContent(_ text: String) {
        guard let idx = sheets.firstIndex(where: { $0.id == activeSheetID }) else { return }
        // Byte comparison: String == normalizes Unicode, which is slow on long CJK sheets.
        guard !sheets[idx].content.utf8.elementsEqual(text.utf8) else { return }
        if !sheets[idx].subtotalLines.isEmpty {
            let lines = text.components(separatedBy: "\n")
            let oldLines = sheets[idx].content.components(separatedBy: "\n")
            // Subtotal markers follow their blank line when lines are inserted or removed above it.
            let lineMap = oldLines.count == lines.count ? Array(0..<lines.count) : CalcPadLineMap.map(old: oldLines, new: lines)
            sheets[idx].subtotalLines = Set(sheets[idx].subtotalLines.compactMap { old in
                old >= 0 && old < lineMap.count ? lineMap[old] : nil
            }.filter { lineIdx in
                lineIdx < lines.count && lines[lineIdx].trimmingCharacters(in: .whitespaces).isEmpty
            })
        }
        sheets[idx].content = text
        sheets[idx].updatedAt = Date()
        recompute()
        scheduleRateRefresh()
        scheduleSave()
    }

    func toggleSubtotal(at lineIndex: Int) {
        guard let idx = sheets.firstIndex(where: { $0.id == activeSheetID }) else { return }
        let lines = sheets[idx].content.components(separatedBy: "\n")
        guard lineIndex >= 0 && lineIndex < lines.count,
              lines[lineIndex].trimmingCharacters(in: .whitespaces).isEmpty else { return }
        if sheets[idx].subtotalLines.contains(lineIndex) {
            sheets[idx].subtotalLines.remove(lineIndex)
        } else {
            sheets[idx].subtotalLines.insert(lineIndex)
        }
        sheets[idx].updatedAt = Date()
        recompute()
        scheduleSave()
    }

    func insertTemplate(_ template: CalcPadTemplate) {
        guard let idx = sheets.firstIndex(where: { $0.id == activeSheetID }) else { return }
        let existing = sheets[idx].content.trimmingCharacters(in: .whitespacesAndNewlines)
        let combined = existing.isEmpty ? template.snippet : existing + "\n\n" + template.snippet
        sheets[idx].content = combined
        sheets[idx].updatedAt = Date()
        caretToEndToken = UUID()
        recompute()
        refreshRatesIfNeeded(for: combined)
        scheduleSave()
    }

    @discardableResult
    func addSheet(title: String? = nil, content: String = "") -> CalcPadSheet {
        let name = title ?? LF("草稿 %d", sheets.count + 1)
        let sheet = CalcPadSheet(id: UUID(), title: name, content: content, updatedAt: Date())
        sheets.append(sheet)
        activeSheetID = sheet.id
        recompute()
        scheduleSave()
        return sheet
    }

    func renameSheet(_ id: UUID, to newTitle: String) {
        let clean = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let idx = sheets.firstIndex(where: { $0.id == id }) else { return }
        sheets[idx].title = String(clean.prefix(20))
        sheets[idx].updatedAt = Date()
        scheduleSave()
    }

    func deleteSheet(_ id: UUID) {
        guard sheets.count > 1 else { return }
        sheets.removeAll { $0.id == id }
        if activeSheetID == id {
            activeSheetID = sheets.first?.id
        }
        recompute()
        scheduleSave()
    }

    func addExamples() {
        prepare()
        guard !archiveUnreadable else { return }
        let examples = CalcPadSheet.starterSheets()
        let missing = examples.filter { example in
            !sheets.contains { $0.title == example.title && $0.content == example.content }
        }
        sheets.append(contentsOf: missing)
        if let first = missing.first ?? sheets.first(where: { sheet in
            examples.contains { $0.title == sheet.title && $0.content == sheet.content }
        }) {
            selectSheet(first.id)
        }
    }

    func recompute() {
        evaluation = CalcPadEngine.evaluate(
            text: activeSheet?.content ?? "",
            rates: rateContext,
            subtotalLines: activeSheet?.subtotalLines ?? [],
            cache: evaluationCache
        )
    }

    // MARK: - Live FX & Crypto Rates

    private func loadCachedFXRates() {
        guard let defaults = UserDefaults(suiteName: "local.dali.dengzai.ForeignExchange"),
              let data = defaults.data(forKey: "quote"),
              let quote = try? JSONDecoder().decode(ForeignExchangeQuote.self, from: data),
              quote.valid else { return }
        let cnyPerUSD = quote.rate
        rateContext.usdPerUnit["USD"] = 1.0
        rateContext.usdPerUnit["CNY"] = 1.0 / cnyPerUSD
        rateContext.usdPerUnit["RMB"] = 1.0 / cnyPerUSD
        rateContext.cachedCodes.formUnion(["CNY", "RMB"])
        if let table = quote.rates {
            for (code, cnyPerUnit) in table where cnyPerUnit > 0 {
                rateContext.usdPerUnit[code.uppercased()] = cnyPerUnit / cnyPerUSD
                rateContext.cachedCodes.insert(code.uppercased())
            }
        }
    }

    private func refreshRatesIfNeeded(for text: String) {
        guard active else { return }
        let now = Date()
        if let market, market.networkAllowed, cryptoRefresh == nil {
            let symbols = CalcPadEngine.referencedCryptoSymbols(in: text).filter {
                now.timeIntervalSince(fetchedCryptoAt[$0] ?? .distantPast) >= 30
            }
            if !symbols.isEmpty {
                cryptoRefresh = Task { [weak self, weak market] in
                    defer { if !Task.isCancelled { self?.cryptoRefresh = nil } }
                    for (index, symbol) in symbols.enumerated() {
                        if index > 0 {
                            do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { return }
                        }
                        guard !Task.isCancelled, let market, market.networkAllowed,
                              let asset = MarketAsset(rawValue: symbol) else { return }
                        guard let quote = try? await market.priceForQuery(asset) else { return }
                        guard let self, active, !Task.isCancelled else { return }
                        fetchedCryptoAt[symbol] = Date()
                        rateContext.usdPerUnit[symbol] = quote.price
                        rateContext.liveCodes.insert(symbol)
                        recompute()
                    }
                }
            }
        }

        if CalcPadEngine.referencesFiatConversion(in: text), now.timeIntervalSince(fetchedFXAt) > 1800, fxRefresh == nil {
            fetchedFXAt = now
            fxRefresh = Task { [weak self] in
                defer { if !Task.isCancelled { self?.fxRefresh = nil } }
                guard let url = URL(string: ForeignExchangeEndpoints.openER) else { return }
                let req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
                if let (data, response) = try? await URLSession.shared.data(for: req),
                   (response as? HTTPURLResponse)?.statusCode == 200,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let map = json["rates"] as? [String: Double] {
                    guard let self, active, !Task.isCancelled else { return }
                    for (code, unitsPerUSD) in map where unitsPerUSD.isFinite && unitsPerUSD > 0 {
                        self.rateContext.usdPerUnit[code.uppercased()] = 1.0 / unitsPerUSD
                        self.rateContext.cachedCodes.insert(code.uppercased())
                    }
                    if let cny = self.rateContext.usdPerUnit["CNY"] {
                        self.rateContext.usdPerUnit["RMB"] = cny
                        self.rateContext.cachedCodes.insert("RMB")
                    }
                    self.recompute()
                }
            }
        }
    }

    /// Scanning the whole sheet for currency codes on every keystroke was slower than evaluating it.
    private func scheduleRateRefresh() {
        guard active else { return }
        rateRefreshWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.refreshRatesIfNeeded(for: self.activeSheet?.content ?? "")
        }
        rateRefreshWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: item)
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    /// Saves pending edits and stops rate lookups when the editor closes.
    func shutdown() {
        active = false
        saveNow()
        rateRefreshWorkItem?.cancel()
        rateRefreshWorkItem = nil
        cryptoRefresh?.cancel()
        cryptoRefresh = nil
        if let fxRefresh {
            fxRefresh.cancel()
            self.fxRefresh = nil
            fetchedFXAt = .distantPast
        }
    }

    func saveNow() {
        saveWorkItem?.cancel()
        // Never write before loading: an empty in-memory archive would replace the user's sheets.
        saveWorkItem = nil
        guard loaded, !archiveUnreadable else { return }
        let archive = CalcPadArchive(activeSheetID: activeSheetID, sheets: sheets)
        guard archive != lastSaved else { return }
        let url = fileURL
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(archive)
            try data.write(to: url, options: .atomic)
            lastSaved = archive
        } catch {
            // Non-fatal persistence failure
        }
    }
}
