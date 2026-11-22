import Foundation

func testMCPProtocolAndStatistics() throws {
    var session = DengzaiMCP.Session()
    var calls = 0
    func send(_ json: String) -> [String: Any]? {
        session.handle(Data(json.utf8), version: "1.2") { call in
            calls += 1
            XCTAssertEqual(call.tool, .theme)
            return .init(status: "ok", message: "Theme selected")
        }
    }
    let request = #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"set_theme","arguments":{"surface":"clock","theme":"pixel"}}}"#
    XCTAssertTrue(send(request)?["error"] != nil)
    let initialized = send(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26"}}"#)
    XCTAssertEqual((initialized?["result"] as? [String: Any])?["protocolVersion"] as? String, "2025-03-26")
    XCTAssertTrue(send(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
    let list = send(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)
    let result = try XCTUnwrap(list?["result"] as? [String: Any])
    let tools = try XCTUnwrap(result["tools"] as? [[String: Any]])
    XCTAssertEqual(tools.compactMap { $0["name"] as? String }, ["set_mode", "set_theme", "get_focus_duration", "get_app_usage",
                   "get_exchange_rate", "get_current_flight", "get_now_playing", "get_crypto_price", "draw_book_answer", "list_themes", "get_app_usage_ranking", "get_hydration"])
    XCTAssertTrue(send(request.replacingOccurrences(of: #""theme":"pixel""#, with: #""theme":42"#))?["error"] != nil)
    XCTAssertEqual(calls, 0)
    XCTAssertEqual((send(request)?["result"] as? [String: Any])?["isError"] as? Bool, false)
    XCTAssertEqual(calls, 1)

    let executable = URL(fileURLWithPath: "/Applications/My Apps/灯仔.app/Contents/MacOS/Dengzai")
    let prompt = try XCTUnwrap(DengzaiMCP.connectionPrompt(executable: executable))
    let json = prompt.components(separatedBy: "```").dropFirst().first?.dropFirst("json\n".count) ?? ""
    let config = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: [String: [String: Any]]])
    XCTAssertEqual(config["mcpServers"]?["dengzai"]?["command"] as? String, executable.path)
    XCTAssertEqual(config["mcpServers"]?["dengzai"]?["args"] as? [String], ["--mcp"])
    XCTAssertTrue(["把创作主题换成日落", "把时钟主题换成像素", "列出创作主题", "列出时钟主题"].allSatisfy { prompt.contains($0) })
    XCTAssertTrue(prompt.components(separatedBy: "```").enumerated().filter { $0.offset != 1 }.map(\.element).joined().count < 220)
    XCTAssertEqual(DengzaiMCP.Call(name: "draw_book_answer", arguments: ["question": "private"]).tool, nil)

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let from = "2026-03-08", through = "2026-03-09"
    typealias Range = DengzaiMCP.DayRange
    let range = try XCTUnwrap(Range(from: from, through: through, calendar: calendar, now: now))
    XCTAssertEqual(range.end.timeIntervalSince(range.start), 47 * 3600)
    XCTAssertTrue(Range(from: "2026-02-30", through: from, calendar: calendar, now: now) == nil)
    XCTAssertTrue(Range(from: "2026-02-01", through: through, calendar: calendar, now: now) == nil)
    let city = FlightCity.city("DLC")
    func ticket(_ end: Date, _ seconds: Double) -> FocusFlight {
        .init(origin: city, destination: city, startedAt: end.addingTimeInterval(-7200), endedAt: end, focusedSeconds: seconds)
    }
    let focus = DengzaiMCP.focusResult(date: from, range: range, tickets: [ticket(range.start, 1800), ticket(range.end, 2500)])
    XCTAssertEqual(focus.seconds, 1800)
    XCTAssertEqual(DengzaiMCP.focusResult(date: from, range: range, tickets: []).seconds, nil)

    let first = range.start
    let safari = HissorySession(app: "Safari", bundle: "com.apple.Safari", start: first, end: first.addingTimeInterval(120))
    let safariNamed = HissorySession(app: "Safari", bundle: "example.other", start: first, end: first.addingTimeInterval(90))
    func usage(_ name: String, records: [HissorySession]) -> DengzaiMCP.Result {
        DengzaiMCP.appResult(app: name, from: from, through: through, range: range) { $0 == first ? records : [] }
    }
    XCTAssertEqual(usage("com.apple.safari", records: [safari, safariNamed]).seconds, 120)
    XCTAssertEqual(usage("Safari", records: [safari, safariNamed]).status, "ambiguous_app")
    XCTAssertEqual(usage("Other", records: [safari]).seconds, 0)
    XCTAssertEqual(usage("Other", records: [safari]).daysWithRecords, 1)
    XCTAssertEqual(usage("Safari", records: []).status, "no_records")
    XCTAssertEqual(usage("Safari", records: []).seconds, nil)
    let renamedSafari = HissorySession(app: "Safari 新名称", bundle: safari.bundle, start: safari.end,
                                      end: safari.end.addingTimeInterval(30))
    let overlay = HissorySession(app: "系统提示", bundle: "com.apple.SecurityAgent", start: first,
                                 end: first.addingTimeInterval(500))
    let empty = HissorySession(app: "Empty", bundle: "example.empty", start: first, end: first)
    let day = try XCTUnwrap(Range(from: from, through: from, calendar: calendar, now: now))
    let records = [safariNamed, safari, renamedSafari, overlay, empty]
    XCTAssertEqual(usage(renamedSafari.app, records: records).seconds, 150)
    XCTAssertEqual(usage(overlay.bundle, records: [overlay]).status, "no_records")
    var misleadingName = safariNamed
    misleadingName.app = safari.bundle
    XCTAssertEqual(usage(safari.bundle, records: [safari, renamedSafari, misleadingName]).seconds, 150)
    let ranking = DengzaiMCP.appRankingResult(date: from, range: day, limit: 2, sessions: records)
    XCTAssertEqual(ranking.status, "ok")
    XCTAssertEqual(ranking.apps?.map(\.bundle), [safari.bundle, safariNamed.bundle])
    XCTAssertEqual(ranking.apps?.map(\.seconds), [150, 90])
    XCTAssertEqual(ranking.apps?.first?.name, renamedSafari.app)
    XCTAssertEqual(DengzaiMCP.appRankingResult(date: from, range: day, limit: 1, sessions: records).apps?.count, 1)
    let noRanking = DengzaiMCP.appRankingResult(date: from, range: day, limit: 1, sessions: [overlay, empty])
    XCTAssertEqual(noRanking.status, "no_records")
    XCTAssertEqual(noRanking.apps?.count, 0)
    XCTAssertEqual(DengzaiMCP.Call(name: "get_app_usage_ranking", arguments: ["date": from, "limit": "2"]).tool, .appRanking)
    XCTAssertEqual(DengzaiMCP.Call(name: "get_app_usage_ranking", arguments: ["app": "Safari"]).tool, nil)
    func drink(_ type: DrinkType, _ volume: Int, _ day: String) -> DrinkRecord {
        .init(id: UUID(), timestamp: range.start, volumeML: volume, drinkType: type, source: .quick,
              localDateKey: day, timeZoneIdentifier: "Asia/Shanghai")
    }
    let drinks = [drink(.water, 250, from), drink(.tea, 150, from), drink(.water, 350, through)]
    let hydration = DengzaiMCP.hydrationResult(date: from, records: drinks)
    XCTAssertEqual(hydration.hydration?.waterML, 250)
    XCTAssertEqual(hydration.hydration?.totalML, 400)
    XCTAssertEqual(DengzaiMCP.hydrationResult(date: through, records: drinks).hydration?.waterML, 350)
    XCTAssertEqual(DengzaiMCP.hydrationResult(date: "2026-03-10", records: drinks).status, "no_records")
    XCTAssertEqual(DengzaiMCP.Call(name: "get_hydration", arguments: ["date": from]).tool, .hydration)
    XCTAssertEqual(DengzaiMCP.Call(name: "get_hydration", arguments: [:]).tool, nil)
}

private actor MCPExchangeFixture: ForeignExchangeProviding {
    nonisolated var dailyReference: Bool { true }
    private(set) var requests = 0
    func fetch() async throws -> ForeignExchangeQuote {
        requests += 1
        await Task.yield()
        return .init(rate: 7, timestamp: Date(), reference: true, rates: ["JPY": 0.05], source: "fixture")
    }
}

private actor MCPPriceFixture: MarketDataProviding {
    private(set) var requests: [MarketAsset] = []
    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        fatalError("MCP must not start a stream for an explicit price lookup")
    }
    func price(for asset: MarketAsset) async throws -> MarketQuote {
        requests.append(asset)
        await Task.yield()
        return .init(price: 2_500, changePercent: 1, time: Date())
    }
}

@MainActor func testMCPQuoteQueries() async throws {
    let domain = "dengzai-mcp-\(UUID())"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let fxProvider = MCPExchangeFixture()
    let fx = ForeignExchangeStore(defaults: defaults, provider: fxProvider)
    async let first: Void = fx.refreshForQuery()
    async let second: Void = fx.refreshForQuery()
    _ = await (first, second)
    await fx.refreshForQuery()
    XCTAssertEqual(await fxProvider.requests, 1)
    XCTAssertEqual(fx.status, .paused)
    let jpy = DengzaiMCP.exchangeResult(fx.quote, base: "JPY", target: "CNY", stale: false, limited: false)
    XCTAssertEqual(jpy.exchange?.rate, 0.05)
    let cross = DengzaiMCP.exchangeResult(fx.quote, base: "USD", target: "JPY", stale: true, limited: false)
    XCTAssertEqual(cross.exchange?.rate, 140)
    XCTAssertEqual(cross.exchange?.stale, true)
    XCTAssertEqual(DengzaiMCP.exchangeResult(fx.quote, base: "CAD", target: "CNY", stale: false, limited: false).status, "no_data")

    let marketProvider = MCPPriceFixture()
    let market = MarketStore(defaults: defaults, provider: marketProvider)
    let assets = market.clockAssets
    async let price1 = market.priceForQuery(.eth)
    async let price2 = market.priceForQuery(.eth)
    let (quote, repeated) = try await (price1, price2)
    XCTAssertEqual(quote, repeated)
    XCTAssertEqual(try await market.priceForQuery(.eth), quote)
    XCTAssertEqual(await marketProvider.requests, [.eth])
    XCTAssertEqual(market.clockAssets, assets)
    XCTAssertTrue(market.quotes.isEmpty)
    market.networkAllowed = false
    do { _ = try await market.priceForQuery(.btc); fatalError("Disabled market lookup succeeded") }
    catch is CancellationError { }
    XCTAssertEqual(await marketProvider.requests, [.eth])

    let old = MarketQuote(price: 12, changePercent: 0, time: Date(timeIntervalSinceNow: -30))
    XCTAssertEqual(DengzaiMCP.marketResult(old, asset: .btc).market?.stale, true)
    let raw = Data(#"{"symbol":"ETHUSDT","lastPrice":"2500.25","priceChangePercent":"1.000","closeTime":1700000000000}"#.utf8)
    XCTAssertEqual(try BinanceMarketData.decodeTicker(raw, asset: .eth).price, 2_500.25)
    XCTAssertThrowsError(try BinanceMarketData.decodeTicker(raw, asset: .btc))
}
