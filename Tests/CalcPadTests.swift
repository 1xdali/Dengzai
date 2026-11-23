import Foundation

private func assertApprox(_ a: Double?, _ b: Double, tol: Double = 1e-4, file: StaticString = #filePath, line: UInt = #line) {
    guard let a, abs(a - b) <= tol else {
        fatalError("Expected \(String(describing: a)) ≈ \(b) (tol \(tol)) at \(file):\(line)")
    }
}

func testCalcPadAPRAndAPYConversions() {
    let sheet = """
    # APR <-> APY
    12% APR to APY
    12% APR to APY monthly
    12.7475% APY to APR
    12% APR in month
    12% APR in day
    0.05% 日化 to APR
    0.05% 日化 to APY
    1% month to APR
    1% month to APY
    酒店 $60
    """
    let result = CalcPadEngine.evaluate(text: sheet)
    XCTAssertEqual(result.lines[0].kind, .header)

    // 12% APR -> APY daily: (1 + 0.12/365)^365 - 1 ≈ 0.1274746
    assertApprox(result.lines[1].value, pow(1 + 0.12 / 365.0, 365.0) - 1.0, tol: 1e-6)
    XCTAssertEqual(result.lines[1].valueKind, .apy)
    XCTAssertFalse(result.lines[1].details.isEmpty)

    // 12% APR -> APY monthly: (1 + 0.12/12)^12 - 1 ≈ 0.126825
    assertApprox(result.lines[2].value, pow(1 + 0.12 / 12.0, 12.0) - 1.0, tol: 1e-6)

    // 12.7475% APY -> APR daily ≈ 0.12
    assertApprox(result.lines[3].value, 0.12, tol: 1e-4)
    XCTAssertEqual(result.lines[3].valueKind, .apr)

    // 12% APR in month = 1%
    assertApprox(result.lines[4].value, 0.01, tol: 1e-6)
    XCTAssertEqual(result.lines[4].valueKind, .monthlyRate)

    // 12% APR in day = 0.12 / 365
    assertApprox(result.lines[5].value, 0.12 / 365.0, tol: 1e-7)
    XCTAssertEqual(result.lines[5].valueKind, .dailyRate)

    // 0.05% daily -> APR = 18.25%
    assertApprox(result.lines[6].value, 0.1825, tol: 1e-6)
    // 0.05% daily -> APY = (1.0005)^365 - 1
    assertApprox(result.lines[7].value, pow(1.0005, 365.0) - 1.0, tol: 1e-6)

    // 1% month -> APR = 12%, APY = (1.01)^12 - 1
    assertApprox(result.lines[8].value, 0.12, tol: 1e-6)
    assertApprox(result.lines[9].value, pow(1.01, 12.0) - 1.0, tol: 1e-6)

    // Currency symbol preserved in answer display
    assertApprox(result.lines[10].value, 60.0, tol: 1e-6)
    XCTAssertEqual(result.lines[10].displayText, "$60")

    // Live fiat & crypto conversions + (1BTC + 40%) to usd + {{L1}} pill reference
    let fxRates = CalcRateContext(usdPerUnit: ["USD": 1.0, "CNY": 1.0 / 7.2, "BTC": 95_000.0])
    let fxSheet = """
    100 usd to cny
    (1BTC + 40%) to usd
    {{L1}} + 80
    """
    let fxResult = CalcPadEngine.evaluate(text: fxSheet, rates: fxRates)
    assertApprox(fxResult.lines[0].value, 720.0, tol: 1e-4)
    XCTAssertEqual(fxResult.lines[0].displayText, "¥720")
    assertApprox(fxResult.lines[1].value, 1.4 * 95_000.0, tol: 1e-4)
    XCTAssertEqual(fxResult.lines[1].displayText, "$133,000")
    assertApprox(fxResult.lines[2].value, 800.0, tol: 1e-4)

    // Multi-word variables, percentage change, and pure blank-line subtotals (matching Soulver screenshots)
    let soulverSheet = """
    # 每日零食
    每日 零食费 = $10
    每日 零食费 × 7 天 每周

    上季度 $42k
    本季度 $48.3k
    {{L5}} 到 {{L6}} 是百分之多少
    """
    let sr = CalcPadEngine.evaluate(text: soulverSheet, rates: fxRates, subtotalLines: [3])
    XCTAssertEqual(sr.definedVariables, ["每日 零食费"])
    assertApprox(sr.lines[1].value, 10.0, tol: 1e-6)
    assertApprox(sr.lines[2].value, 70.0, tol: 1e-6)
    XCTAssertEqual(sr.lines[3].kind, .subtotal)
    assertApprox(sr.lines[3].value, 80.0, tol: 1e-6)
    XCTAssertEqual(sr.lines[3].displayText, "$80")
    assertApprox(sr.lines[6].value, 0.15, tol: 1e-6)
    XCTAssertEqual(sr.lines[6].displayText, "15.00%")
}

func testCalcPadYieldDCAAndPyramid() {
    let sheet = """
    本金 = 10万
    本金 存 30天 12% APR
    年化(10万, 11.5万, 90)
    dca(10000, 5, 5%, 100)
    均价(2000@100, 3000@75)
    建仓均价 = 金字塔(100, 80, 10000, 5)
    目标价 = 建仓均价 + 10%
    """
    let result = CalcPadEngine.evaluate(text: sheet)

    assertApprox(result.lines[0].value, 100_000, tol: 1e-6)
    XCTAssertEqual(result.lines[0].assignedVariable, "本金")

    assertApprox(result.lines[1].value, 100_000 * 0.12 * (30.0 / 365.0), tol: 1e-4)
    assertApprox(result.lines[2].value, pow(1.15, 365.0 / 90.0) - 1.0, tol: 1e-6)

    let ladder = [100.0, 95.0, 90.0, 85.0, 80.0]
    assertApprox(result.lines[3].value, 10000.0 / ladder.reduce(0.0) { $0 + 2000.0 / $1 }, tol: 1e-4)
    XCTAssertFalse(result.lines[3].details.isEmpty)

    assertApprox(result.lines[4].value, 5000.0 / 60.0, tol: 1e-4)

    let qty = zip(ladder, 1...5).reduce(0.0) { $0 + 10000.0 * Double($1.1) / 15.0 / $1.0 }
    let expectedAvg = 10000.0 / qty
    assertApprox(result.lines[5].value, expectedAvg, tol: 1e-4)
    XCTAssertEqual(result.lines[5].details.count, 7)

    assertApprox(result.lines[6].value, expectedAvg * 1.1, tol: 1e-4)

    // Partial take-profit R-multiple calculations + R arithmetic
    let tpSheet = """
    止盈(1R, 50%, 2R)
    止盈(1R, 50%, 2R, 50%)
    止盈(1R, 30%, 2R, 30%, 3R)
    止盈(50%@1R, 50%@3R)
    100 * 1.75R
    100 * L1
    """
    let tp = CalcPadEngine.evaluate(text: tpSheet)
    assertApprox(tp.lines[0].value, 1.5, tol: 1e-6)
    XCTAssertEqual(tp.lines[0].displayText, "1.5R")
    assertApprox(tp.lines[1].value, 1.5, tol: 1e-6)
    assertApprox(tp.lines[2].value, 2.1, tol: 1e-6)
    XCTAssertEqual(tp.lines[2].displayText, "2.1R")
    assertApprox(tp.lines[3].value, 2.0, tol: 1e-6)
    assertApprox(tp.lines[4].value, 175.0, tol: 1e-6)
    assertApprox(tp.lines[5].value, 150.0, tol: 1e-6)

    // Ladder plans: 金字塔(最高价, 最低价, 总金额, 订单数量) and dca(总金额, 次数, 间隔, 入场价)
    let ladderPrices = [100.0, 95.0, 90.0, 85.0, 80.0]
    let pyramidQty = zip(ladderPrices, 1...5).reduce(0.0) { $0 + 10000.0 * Double($1.1) / 15.0 / $1.0 }
    let pyramidAvg = 10000.0 / pyramidQty
    let dcaAvg = 10000.0 / ladderPrices.reduce(0.0) { $0 + 2000.0 / $1 }
    let plans = CalcPadEngine.evaluate(text: """
    金字塔(100, 80, 10000, 5)
    dca(10000, 5, 5%, 100)
    dca(1万, 5, 5, 100)
    dca(1000, 100, 92, 85, 78)
    金字塔(100, 80, 10000, 5) 到 90 是百分之多少
    金字塔(80, 100, 1万, 1)
    dca(1000, 30, 5%, 100)
    """)
    assertApprox(plans.lines[0].value, pyramidAvg, tol: 1e-6)
    XCTAssertEqual(plans.lines[0].details.count, 7)
    assertApprox(plans.lines[1].value, dcaAvg, tol: 1e-6)
    assertApprox(plans.lines[2].value, dcaAvg, tol: 1e-6)
    XCTAssertTrue(plans.lines[3].value == nil)
    assertApprox(plans.lines[4].value, 90.0 / pyramidAvg - 1.0, tol: 1e-6)
    assertApprox(plans.lines[5].value, 100.0, tol: 1e-6)
    XCTAssertTrue(plans.lines[6].value == nil)

    // Natural-language plans match the function forms
    let natural = CalcPadEngine.evaluate(text: """
    预算 = 10000
    金字塔 100 到 80 投 10000 分 5 单
    金字塔 100 到 80 投 预算 分 5 单
    dca 1万 从 100 每跌 5% 分 5 次
    从 100 开始 每跌 5% 加仓 5 次 共 1万
    均价 2000@100 3000@75
    均价 2000 @ 100, 3000 @ 75
    金字塔 100 到 80 分 5 单
    """)
    assertApprox(natural.lines[1].value, pyramidAvg, tol: 1e-6)
    assertApprox(natural.lines[2].value, pyramidAvg, tol: 1e-6)
    assertApprox(natural.lines[3].value, dcaAvg, tol: 1e-6)
    assertApprox(natural.lines[4].value, dcaAvg, tol: 1e-6)
    assertApprox(natural.lines[5].value, 5000.0 / 60.0, tol: 1e-6)
    assertApprox(natural.lines[6].value, 5000.0 / 60.0, tol: 1e-6)
    XCTAssertTrue(natural.lines[7].value == nil)

    // A natural plan on the left of "到 X 是百分之多少" uses its average, like the function form.
    let planChange = CalcPadEngine.evaluate(text: "金字塔 100 到 80 投 10000 分 5 单 到 90 是百分之多少")
    assertApprox(planChange.lines[0].value, 90.0 / pyramidAvg - 1.0, tol: 1e-6)
    XCTAssertEqual(natural.lines[1].details[0].value, "666.67")
    XCTAssertEqual(natural.lines[1].details[0].label, "第 1 单 · 100")
    // Holding periods in years / months, natural CAGR, "as %"
    let periods = CalcPadEngine.evaluate(text: """
    1万 存 3年 3%
    10000 存 3月 100%
    年化(10万, 11.5万, 3年)
    年化(10万, 11.5万, 3 月)
    10万 到 11.5万 按三年 年化
    100 to 120 as %
    10000 存 半年 10% APY
    """)
    assertApprox(periods.lines[0].value, 900.0, tol: 1e-6)
    assertApprox(periods.lines[1].value, 2500.0, tol: 1e-6)
    assertApprox(periods.lines[2].value, pow(1.15, 1.0 / 3.0) - 1.0, tol: 1e-6)
    assertApprox(periods.lines[3].value, pow(1.15, 4.0) - 1.0, tol: 1e-6)
    assertApprox(periods.lines[4].value, pow(1.15, 1.0 / 3.0) - 1.0, tol: 1e-6)
    assertApprox(periods.lines[5].value, 0.2, tol: 1e-9)
    XCTAssertEqual(periods.lines[5].displayText, "20.00%")
    assertApprox(periods.lines[6].value, 10000.0 * (pow(1.1, 0.5) - 1.0), tol: 1e-6)

    // Win rate × reward:risk and loss recovery
    let odds = CalcPadEngine.evaluate(text: """
    胜率 40% 盈亏比 2:1
    胜率 50% 盈亏比 1:1
    胜率 20% 盈亏比 3:1
    盈亏比 3:1 保本胜率
    胜率(40%, 2:1)
    胜率 40% 保本盈亏比
    亏损 30% 回本
    回本(-50%)
    亏损 100% 回本
    """)
    assertApprox(odds.lines[0].value, 0.2, tol: 1e-9)
    XCTAssertEqual(odds.lines[0].displayText, "获利 +0.2R")
    XCTAssertEqual(odds.lines[1].displayText, "打平 0R")
    XCTAssertEqual(odds.lines[2].displayText, "亏损 -0.2R")
    assertApprox(odds.lines[3].value, 0.25, tol: 1e-9)
    assertApprox(odds.lines[4].value, 0.2, tol: 1e-9)
    assertApprox(odds.lines[5].value, 1.5, tol: 1e-9)
    assertApprox(odds.lines[6].value, 1.0 / 0.7 - 1.0, tol: 1e-9)
    XCTAssertEqual(odds.lines[6].displayText, "+42.86%")
    assertApprox(odds.lines[7].value, 1.0, tol: 1e-9)
    XCTAssertTrue(odds.lines[8].value == nil)
    XCTAssertTrue(odds.numericSum == nil)

    // "盈亏比 2" means 2:1; a number we cannot read must never turn into a different answer.
    let bare = CalcPadEngine.evaluate(text: "胜率 40% 盈亏比 2\n胜率 40% 盈亏比 0\n胜率 40% rr 3\n胜率 40% 盈亏比 abc 7")
    assertApprox(bare.lines[0].value, 0.2, tol: 1e-9)
    XCTAssertEqual(bare.lines[0].displayText, "获利 +0.2R")
    XCTAssertTrue(bare.lines[1].value == nil)
    assertApprox(bare.lines[2].value, 0.6, tol: 1e-9)
    XCTAssertTrue(bare.lines[3].value == nil)

    // Amount side notes keep cents.
    let money = CalcPadEngine.evaluate(text: "1万 存 3年 3%")
    XCTAssertEqual(money.lines[0].subtitle?.hasPrefix("本息 10,900.00"), true)

    // Rates say whether they are live, cached or the built-in fallback.
    var live = CalcRateContext.fallback
    let offline = CalcPadEngine.evaluate(text: "100 usd to cny", rates: live)
    XCTAssertEqual(offline.lines[0].details[1].note, "离线参考价")
    XCTAssertEqual(offline.lines[0].subtitle?.hasSuffix("离线参考价"), true)
    live.liveCodes = ["CNY"]
    let fresh = CalcPadEngine.evaluate(text: "100 usd to cny", rates: live)
    XCTAssertEqual(fresh.lines[0].details[1].note, "实时")
    XCTAssertEqual(fresh.lines[0].subtitle?.contains("离线"), false)

    XCTAssertEqual(CalcPadSuggestion.match(linePrefix: "dca")?.isNatural, true)
    XCTAssertEqual(CalcPadSuggestion.match(linePrefix: "止盈")?.isNatural, false)
}

func testCalcPadParserProgressAndVariableMatching() {
    let cache = CalcEvaluationCache()
    let sheet = "capital = 100\ncapital cost = 200\ncapital cost + 1\ncapitalization + 1\n1 , + 2\n% , ;"
    for _ in 0..<2 {
        let lines = CalcPadEngine.evaluate(text: sheet, cache: cache).lines
        XCTAssertEqual(lines[2].value, 201)
        XCTAssertTrue(lines[3].value == nil)
        XCTAssertEqual(lines[4].value, 3)
        XCTAssertTrue(lines[5].value == nil)
    }
    XCTAssertEqual(CalcPadEngine.splitArguments("1,234,567, (1,234 + 2), 999,100"), ["1,234,567", "(1,234 + 2)", "999,100"])
    XCTAssertEqual(CalcPadEngine.splitArguments("1000,123,456, 7"), ["1000", "123", "456", "7"])
    XCTAssertEqual(CalcPadEngine.splitArguments("1,234"), ["1", "234"])
    let grouped = "1" + String(repeating: ",234", count: 3_000)
    XCTAssertEqual(CalcPadEngine.splitArguments(grouped + ", 2"), [grouped, "2"])
    let nested = String(repeating: "(", count: 256) + "1" + String(repeating: ")", count: 256)
    let powers = String(repeating: "1^", count: 256) + "1"
    let of = String(repeating: "10% of ", count: 256) + "100"
    let unary = String(repeating: "-", count: 2_001) + "2"
    let lines = CalcPadEngine.evaluate(text: [nested, powers, of, unary, "(2^3)^2", "2^3^2"].joined(separator: "\n")).lines
    for line in lines.prefix(3) { XCTAssertTrue(line.value == nil) }
    XCTAssertEqual(lines[3].value, -2)
    XCTAssertEqual(lines[4].value, 64)
    XCTAssertEqual(lines[5].value, 512)
    let frequent = CalcPadEngine.evaluate(text: "apy(12, 100000000000000000000)\napr(12, 100000000000000000000)").lines
    assertApprox(frequent[0].value, expm1(0.12), tol: 1e-12)
    assertApprox(frequent[1].value, log1p(0.12), tol: 1e-12)
}

func testCalcPadSilentErrorsTotalsAndFormatting() {
    // Unknown words, undefined variables, invalid line refs and unsupported mixes must not produce numbers.
    let bad = CalcPadEngine.evaluate(text: "本金x + 100\nL9 + 100\napple + 1\n1 DOT to usd\n-本金x\nhttp tp")
    for line in bad.lines { XCTAssertTrue(line.value == nil) }

    // Percent arithmetic stays a percent; bare apy() argument is a percent; thousands separators in arguments.
    let sheet = """
    12% * 2
    apy(12)
    dca(2,000, 4, 5, 100)
    均价(2,000@100, 3,000@75)
    1,000 + 10%
    0.05% 日化 to 月化
    1% 周化 to 日化
    10000 * 12% APR 30d
    我的 本金 = 1000
    我的 本金 + 1
    """
    let r = CalcPadEngine.evaluate(text: sheet)
    assertApprox(r.lines[0].value, 0.24, tol: 1e-9)
    XCTAssertEqual(r.lines[0].displayText, "24.00%")
    assertApprox(r.lines[1].value, pow(1 + 0.12 / 365.0, 365.0) - 1.0, tol: 1e-6)
    assertApprox(r.lines[2].value, 2000.0 / [100.0, 95.0, 90.0, 85.0].reduce(0.0) { $0 + 500.0 / $1 }, tol: 1e-4)
    XCTAssertEqual(r.lines[2].valueKind, .price)
    assertApprox(r.lines[3].value, 5000.0 / 60.0, tol: 1e-4)
    assertApprox(r.lines[4].value, 1100, tol: 1e-9)
    assertApprox(r.lines[5].value, 0.0005 * 365.0 / 12.0, tol: 1e-9)
    assertApprox(r.lines[6].value, 0.01 * 52.0 / 365.0, tol: 1e-9)
    assertApprox(r.lines[7].value, 10000 * 0.12 * 30.0 / 365.0, tol: 1e-4)
    assertApprox(r.lines[9].value, 1001, tol: 1e-9)
    XCTAssertEqual(r.definedVariables, ["我的 本金"])

    // Prices, R multiples and rates stay out of the total; plain amounts are summed.
    let totals = CalcPadEngine.evaluate(text: "均价(2万@100, 3万@86)\n止盈(1R, 50%, 2R)\n12% APR to APY\n300\n200")
    assertApprox(totals.numericSum, 500, tol: 1e-9)
    XCTAssertEqual(totals.numericCount, 2)

    // Mixed currencies convert into one total; a missing rate shows a dash instead of a wrong sum.
    let fx = CalcRateContext(usdPerUnit: ["USD": 1.0, "CNY": 1.0 / 7.0])
    let mixed = CalcPadEngine.evaluate(text: "¥70\n$10", rates: fx)
    assertApprox(mixed.numericSum, 140, tol: 1e-6)
    XCTAssertEqual(mixed.numericSumText, "¥140")
    let inline = CalcPadEngine.evaluate(text: "100 usd + 70 cny\n100 usd + 1 eur", rates: fx).lines
    assertApprox(inline[0].value, 110, tol: 1e-6)
    XCTAssertEqual(inline[0].displayText, "$110")
    XCTAssertTrue(inline[1].value == nil)
    let missing = CalcPadEngine.evaluate(text: "¥70\n€10", rates: fx)
    XCTAssertEqual(missing.numericSumText, "—")

    // Formatting is independent of the user's locale.
    XCTAssertEqual(CalcPadEngine.formatNumber(1234.56), "1,234.56")
    XCTAssertEqual(CalcPadEngine.formatNumber(-0.5), "-0.5")
    XCTAssertEqual(CalcPadEngine.splitArguments("2,000, 100, 80"), ["2,000", "100", "80"])
}

@MainActor func testCalcPadLineTrackingAndSuggestions() throws {
    // The reuse cache must give exactly what a fresh evaluation gives after every kind of edit.
    let cache = CalcEvaluationCache()
    let fx = CalcRateContext(usdPerUnit: ["USD": 1.0, "CNY": 1.0 / 7.0])
    let steps: [(String, CalcRateContext)] = [
        ("本金 = 1000\n本金 + 1\n本金 存 30天 12% APR\nL2 * 2\n第2行 + {{L3}}\n100 usd to cny", .fallback),
        ("本金 = 2000\n本金 + 1\n本金 存 30天 12% APR\nL2 * 2\n第2行 + {{L3}}\n100 usd to cny", .fallback),
        ("本金 = 2000\n本金 + 1\n本金 存 30天 12% APR\nL2 * 2\n第2行 + {{L3}}\n100 usd to cny", fx),
        ("本金 = 2000\n我的 本金 = 5\n我的 本金 + 1\n本金 + 1\nL2 * 2\n第2行 + {{L3}}\n本金 + 1", fx),
        ("本金 = 2000\n我的 本金 + 1\n本金 + 1\nL9 * 2\n第2行 + {{L3}}\n本金 + 1", fx),
        ("x = 1\nx + 1\nx = 5\nx + 1\nL1 + L3", fx),
    ]
    for (text, rates) in steps {
        XCTAssertEqual(CalcPadEngine.evaluate(text: text, rates: rates, cache: cache), CalcPadEngine.evaluate(text: text, rates: rates))
    }
    // Line refs and subtotals follow inserted or removed lines.
    XCTAssertEqual(CalcPadLineMap.map(old: ["a", "b", "c"], new: ["new", "a", "b", "c"]), [1, 2, 3])
    XCTAssertEqual(CalcPadLineMap.map(old: ["a", "b", "c"], new: ["a", "c"]), [0, nil, 1])
    XCTAssertEqual(CalcPadLineMap.map(old: ["{{L1}} + 1", "x"], new: ["{{L2}} + 1", "x"]), [0, 1])

    XCTAssertEqual(CalcPadSuggestion.match(linePrefix: "金字塔")?.trigger, "金字塔")
    XCTAssertEqual(CalcPadSuggestion.match(linePrefix: "建仓 = dca")?.trigger, "dca")
    XCTAssertTrue(CalcPadSuggestion.match(linePrefix: "我的定投") == nil)
    XCTAssertTrue(CalcPadSuggestion.match(linePrefix: "academic avg") == nil)

    let root = FileManager.default.temporaryDirectory.appendingPathComponent("calcpad-test-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let id = UUID()
    let archive = CalcPadArchive(activeSheetID: id, sheets: [CalcPadSheet(id: id, title: "t", content: "1\n2\n\n3", updatedAt: Date(), subtotalLines: [2])])
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try JSONEncoder().encode(archive).write(to: root.appendingPathComponent("sheets.json"))

    let store = CalcPadStore(root: root)
    store.saveNow()
    let untouched = try JSONDecoder().decode(CalcPadArchive.self, from: Data(contentsOf: root.appendingPathComponent("sheets.json")))
    XCTAssertEqual(untouched.sheets.map(\.content), ["1\n2\n\n3"])

    store.prepare()
    XCTAssertEqual(store.evaluation.lines[2].kind, .subtotal)
    store.updateContent("0\n1\n2\n\n3")
    XCTAssertEqual(store.activeSheet?.subtotalLines, [3])
    assertApprox(store.evaluation.lines[3].value, 3, tol: 1e-9)
    store.updateContent("0\n1\n2\n3")
    XCTAssertEqual(store.activeSheet?.subtotalLines, [])
    store.shutdown()
    let saved = try JSONDecoder().decode(CalcPadArchive.self, from: Data(contentsOf: root.appendingPathComponent("sheets.json")))
    XCTAssertEqual(saved.sheets.first?.content, "0\n1\n2\n3")
}

@MainActor func testCalcPadExamplesAndUnreadableArchive() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("calcpad-recovery-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appendingPathComponent("sheets.json")
    let initial = CalcPadStore(root: root)
    initial.prepare()
    XCTAssertTrue(!initial.archiveUnreadable)
    XCTAssertEqual(initial.sheets.count, 2)
    let personal = initial.addSheet(title: "私人算稿", content: "本金 = 10000")
    initial.addExamples()
    initial.addExamples()
    XCTAssertEqual(initial.sheets.count, 3)
    XCTAssertEqual(initial.sheets.first(where: { $0.id == personal.id })?.content, personal.content)
    initial.shutdown()

    let damaged = Data("incomplete archive".utf8)
    try damaged.write(to: file, options: .atomic)
    let recovered = CalcPadStore(root: root)
    recovered.prepare()
    XCTAssertTrue(recovered.archiveUnreadable)
    recovered.addExamples()
    recovered.shutdown()
    XCTAssertEqual(try Data(contentsOf: file), damaged)
}

private actor CalcPadMarketProbe: MarketDataProviding {
    private(set) var requests: [MarketAsset] = []

    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {}

    func price(for asset: MarketAsset) async throws -> MarketQuote {
        requests.append(asset)
        return MarketQuote(price: 75_000, changePercent: 0, time: Date())
    }
}

@MainActor func testCalcPadRespectsMarketPrivacy() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("calcpad-network-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let domain = "calcpad-network-\(UUID())"
    let defaults = UserDefaults(suiteName: domain)!
    defer { defaults.removePersistentDomain(forName: domain) }
    let provider = CalcPadMarketProbe()
    let market = MarketStore(defaults: defaults, provider: provider)
    let store = CalcPadStore(root: root)
    store.prepare()
    _ = store.addSheet(title: "币价", content: "1 BTC to USDT")
    XCTAssertEqual(CalcPadEngine.referencesFiatConversion(in: "1 BTC to USDT"), false)
    XCTAssertEqual(CalcPadEngine.referencesFiatConversion(in: "1 USD to JPY"), true)
    market.networkAllowed = false
    store.resumeRates(market: market)
    for _ in 0..<5 { await Task.yield() }
    XCTAssertEqual(await provider.requests, [])
    market.networkAllowed = true
    store.resumeRates(market: market)
    for _ in 0..<50 {
        if store.evaluation.lines.first?.value == 75_000 { break }
        try await Task.sleep(nanoseconds: 10_000_000)
    }
    XCTAssertEqual(await provider.requests, [.btc])
    assertApprox(store.evaluation.lines.first?.value, 75_000)
    store.shutdown()
}
