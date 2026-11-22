import AppKit

extension DengzaiMCP {
    struct DayRange {
        let start: Date
        let end: Date
        let days: [Date]
        let timeZone: String

        init?(from: String, through: String, calendar: Calendar = .current, now: Date = Date()) {
            var gregorian = Calendar(identifier: .gregorian)
            gregorian.timeZone = calendar.timeZone
            func date(_ value: String) -> Date? {
                guard value.utf8.count == 10, value.utf8.enumerated().allSatisfy({
                    [4, 7].contains($0.offset) ? $0.element == 45 : (48...57).contains($0.element)
                }) else { return nil }
                let parts = value.split(separator: "-").compactMap { Int($0) }
                guard parts.count == 3, parts[0] >= 1,
                      let result = gregorian.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
                let check = gregorian.dateComponents([.year, .month, .day], from: result)
                return [check.year, check.month, check.day] == parts.map(Optional.some) ? gregorian.startOfDay(for: result) : nil
            }
            guard let start = date(from), let last = date(through), last >= start,
                  last <= gregorian.startOfDay(for: now),
                  let end = gregorian.date(byAdding: .day, value: 1, to: last),
                  let count = gregorian.dateComponents([.day], from: start, to: last).day, (0..<31).contains(count) else { return nil }
            self.start = start
            self.end = end
            self.days = (0...count).compactMap { gregorian.date(byAdding: .day, value: $0, to: start) }
            self.timeZone = gregorian.timeZone.identifier
        }
    }

    static func focusResult(date: String, range: DayRange, tickets: [FocusFlight]) -> Result {
        let completed = tickets.filter { $0.endedAt >= range.start && $0.endedAt < range.end }
        return Result(status: completed.isEmpty ? "no_records" : "ok",
                      message: completed.isEmpty ? "该日没有已完成的航程机票。" : "按机票结束日汇总；不含进行中或未出票的专注。",
                      date: date, seconds: completed.isEmpty ? nil : seconds(completed.map(\.duration)), timeZone: range.timeZone)
    }

    static func appResult(app: String, from: String, through: String, range: DayRange, sessions: (Date) -> [HissorySession]) -> Result {
        var daysWithRecords = 0
        var totals: [String: TimeInterval] = [:]
        var matchingNames = Set<String>()
        let searched = app.trimmingCharacters(in: .whitespacesAndNewlines)
        for day in range.days {
            let records = HissoryDayFilter(sessions: sessions(day), bundle: nil).visible
            if !records.isEmpty { daysWithRecords += 1 }
            for record in records {
                let bundle = record.bundle.lowercased()
                totals[bundle, default: 0] += record.duration
                if record.app.caseInsensitiveCompare(searched) == .orderedSame { matchingNames.insert(bundle) }
            }
        }
        let exact = totals[searched.lowercased()]
        guard exact != nil || matchingNames.count < 2 else {
            return .init(status: "ambiguous_app", message: "这个名称对应多个 App，请用 bundle identifier 查询。")
        }
        return Result(status: daysWithRecords == 0 ? "no_records" : "ok",
                      message: daysWithRecords == 0 ? "这段时间没有使用记录。" : "只统计有采样的日期；未采样的日期不视为零。",
                      startDate: from, endDate: through,
                      seconds: daysWithRecords == 0 ? nil : seconds([exact ?? matchingNames.first.flatMap { totals[$0] } ?? 0]),
                      daysWithRecords: daysWithRecords, timeZone: range.timeZone)
    }

    static func appRankingResult(date: String, range: DayRange, limit: Int, sessions: [HissorySession]) -> Result {
        let apps = HissoryDayFilter(sessions: sessions, bundle: nil).apps.prefix(limit).map {
            AppUsageReading(name: $0.name, bundle: $0.bundle, seconds: seconds([$0.duration]))
        }
        return .init(status: apps.isEmpty ? "no_records" : "ok",
                     message: apps.isEmpty ? "该日没有 App 使用记录。" : "按时间小蛇记录的前台使用时长降序排列。",
                     date: date, timeZone: range.timeZone, apps: apps)
    }

    static func hydrationResult(date: String, records: [DrinkRecord]) -> Result {
        let summary = HydrationStats.summary(records, dateKeys: [date])
        guard summary.count > 0 else {
            return .init(status: "no_records", message: "该日没有饮水记录。", date: date)
        }
        return .init(status: "ok", message: "按水滴星球记入的日期统计，不含沙盒。", date: date,
                     hydration: .init(waterML: summary.waterML, totalML: summary.totalML))
    }

    private static func seconds(_ durations: [TimeInterval]) -> Int {
        let total = durations.filter { $0.isFinite && $0 > 0 }.reduce(0, +)
        return Int(min(Double(Int32.max), total))
    }

    static func exchangeResult(_ quote: ForeignExchangeQuote?, base: String, target: String,
                               stale: Bool, limited: Bool, now: Date = Date()) -> Result {
        guard let quote, quote.isReference, now.timeIntervalSince(quote.timestamp) <= 10 * 86_400,
              quote.timestamp <= now.addingTimeInterval(300) else {
            return .init(status: limited ? "rate_limited" : "no_data", message: "暂时没有可用的日参考汇率。")
        }
        func cny(_ code: String) -> Double? { code == "CNY" ? 1 : quote.cnyPerUnit(code) }
        guard let from = cny(base), let to = cny(target), (from / to).isFinite else {
            return .init(status: "no_data", message: "当前汇率来源没有提供这个货币对。")
        }
        let delayed = stale || now.timeIntervalSince(quote.timestamp) > 7 * 86_400
        return .init(status: "ok", message: delayed ? "最近可用的日参考汇率，可能已过时。" : "日参考汇率，非实时成交价。",
                     exchange: .init(base: base, quote: target, rate: from / to, asOf: quote.timestamp.ISO8601Format(),
                                     source: quote.source, stale: delayed))
    }

    static func marketResult(_ quote: MarketQuote, asset: MarketAsset, now: Date = Date()) -> Result {
        let stale = !quote.isFresh(at: now)
        return .init(status: "ok", message: stale ? "币安 USDT 永续合约报价已延迟。" : "币安 USDT 永续合约最新成交价，非现货。",
                     market: .init(symbol: asset.symbol, currency: "USDT", source: "Binance USDⓈ-M perpetual",
                                   price: quote.price, asOf: quote.time.ISO8601Format(), stale: stale))
    }
}

@MainActor extension AppDelegate {
    func handleMCP(_ call: DengzaiMCP.Call) async -> DengzaiMCP.Result {
        let invalid = DengzaiMCP.Result(status: "invalid_arguments", message: "参数无效，请按工具定义提供参数。")
        guard let tool = call.tool else { return invalid }
        guard !isStoppingMCP else { return .init(status: "unavailable", message: "灯仔正在退出。") }
        let args = call.arguments
        switch tool {
        case .mode:
            guard onboarding == nil else { return .init(status: "onboarding_required", message: "请先完成灯仔的新手引导。") }
            guard let mode = args["mode"], ["writing", "companion", "clock"].contains(mode) else { return invalid }
            if NSApp.isHidden { NSApp.unhide(nil) }
            if mode == "writing" {
                show()
            } else {
                NotchPreferences.shared.enabled = mode == "companion"
                window.makeFirstResponder(nil)
                window.deminiaturize(nil)
                modes.showClock(store)
                applyMode()
                window.orderFrontRegardless()
            }
            return .init(status: "ok", message: "已切换显示模式。", mode: mode)
        case .theme:
            guard let surface = args["surface"], let theme = args["theme"] else { return invalid }
            let id: String
            switch surface {
            case "clock":
                guard let index = clockThemes.firstIndex(where: { $0.id == theme || $0.name == theme }) else { return invalid }
                glint.model.themeIndex = index
                id = clockThemes[index].id
            case "writing":
                guard let preset = ThemePresets.all.first(where: { $0.id == theme || $0.name == theme }) else { return invalid }
                ThemeStore.shared.applyPreset(preset)
                id = preset.id
            default: return invalid
            }
            return .init(status: "ok", message: "已切换主题。", surface: surface, theme: id)
        case .themes:
            let themes: [DengzaiMCP.ThemeReading]
            switch args["surface"] {
            case "clock": themes = clockThemes.map { .init(id: $0.id, name: $0.name) }
            case "writing": themes = ThemePresets.all.map { .init(id: $0.id, name: $0.name) }
            default: return invalid
            }
            return .init(status: "ok", message: "灯仔的内置主题。", surface: args["surface"], themes: themes)
        case .hydration:
            guard let date = args["date"], DengzaiMCP.DayRange(from: date, through: date) != nil else { return invalid }
            guard PluginManager.shared.installed.contains("water-drop") else { return .init(status: "plugin_missing", message: "未安装水滴星球。") }
            let planet = PlanetStore.shared
            if !planet.loaded { planet.prepare() }
            if !planet.loaded || planet.storageError != nil { return mcpRecordsUnavailable(loading: !planet.loaded) }
            return DengzaiMCP.hydrationResult(date: date, records: planet.archive.records)
        case .focus:
            guard let date = args["date"], let range = DengzaiMCP.DayRange(from: date, through: date) else { return invalid }
            guard PluginManager.shared.installed.contains("flight") else { return .init(status: "plugin_missing", message: "未安装专注航程。") }
            let flights = FlightStore.shared
            if flights.isLoading || flights.storageError != nil { return mcpRecordsUnavailable(loading: flights.isLoading) }
            return DengzaiMCP.focusResult(date: date, range: range, tickets: flights.ledger.tickets)
        case .app, .appRanking:
            guard PluginManager.shared.installed.contains("hissory") else { return .init(status: "plugin_missing", message: "未安装时间小蛇。") }
            let tracker = hissory.tracker
            if tracker.isLoading || tracker.storageError != nil { return mcpRecordsUnavailable(loading: tracker.isLoading) }
            if tool == .appRanking {
                guard let date = args["date"], let range = DengzaiMCP.DayRange(from: date, through: date),
                      let limit = Int(args["limit"] ?? "1"), (1...20).contains(limit) else { return invalid }
                return DengzaiMCP.appRankingResult(date: date, range: range, limit: limit, sessions: tracker.sessions(on: range.start))
            }
            guard let app = args["app"], !app.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let from = args["start_date"] else { return invalid }
            let through = args["end_date"] ?? from
            guard let range = DengzaiMCP.DayRange(from: from, through: through) else { return invalid }
            return DengzaiMCP.appResult(app: app, from: from, through: through, range: range, sessions: tracker.sessions(on:))
        case .exchange:
            let supported = Set(["CNY"] + ForeignExchangeCurrency.codes)
            let base = args["base"]?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
            let target = args["quote"]?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? "CNY"
            guard supported.contains(base), supported.contains(target) else { return invalid }
            guard let foreignExchange, PluginManager.shared.installed.contains("exchange") else {
                return .init(status: "plugin_missing", message: "请先安装实时汇率插件。")
            }
            await foreignExchange.refreshForQuery()
            return DengzaiMCP.exchangeResult(foreignExchange.quote, base: base, target: target,
                                             stale: foreignExchange.lastRefreshFailed, limited: foreignExchange.queryLimited)
        case .flight:
            guard PluginManager.shared.installed.contains("flight") else { return .init(status: "plugin_missing", message: "未安装专注航程。") }
            let flights = FlightStore.shared
            if flights.isLoading || flights.storageError != nil { return mcpRecordsUnavailable(loading: flights.isLoading) }
            guard flights.flying else {
                return .init(status: "no_active_flight", message: flights.resting ? "专注航程正在休息，当前没有在飞的航程。" : "专注航程当前没有在飞的航程。")
            }
            let from = flights.departure, to = flights.destination
            return .init(status: "ok", message: "专注航程的虚拟路线。", flight: .init(from: .init(code: from.id, name: from.name),
                         to: .init(code: to.id, name: to.name), state: flights.title))
        case .music:
            do {
                guard let (player, snapshot) = try await AppleMusicStore.shared.currentTrackForQuery() else {
                    return .init(status: "player_not_connected", message: "请先在灯仔的陪伴栏连接播放器。")
                }
                guard snapshot.running, snapshot.playing, !snapshot.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return .init(status: "not_playing", message: "\(player.name) 当前没有可报告的正在播放曲目。")
                }
                return .init(status: "ok", message: "正在播放。", track: .init(provider: player.name, title: snapshot.title, artist: snapshot.artist))
            } catch {
                return .init(status: "player_unavailable", message: "无法读取播放器状态，请检查桌面播放器及所需的 macOS 权限。")
            }
        case .crypto:
            guard let symbol = args["symbol"]?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
                  let asset = symbol.hasSuffix("USDT") ? MarketAsset(symbol: symbol) : MarketAsset(rawValue: symbol) else { return invalid }
            guard let market, market.networkAllowed else {
                return .init(status: "network_disabled", message: "灯仔的合约行情联网已关闭。")
            }
            do { return DengzaiMCP.marketResult(try await market.priceForQuery(asset), asset: asset) }
            catch is CancellationError { return .init(status: "network_disabled", message: "行情联网已关闭，查询已取消。") }
            catch MarketDataError.throttled, MarketDataError.unavailable(429) {
                return .init(status: "rate_limited", message: "行情请求暂时受限，请稍后再查。")
            } catch { return .init(status: "no_data", message: "币安暂未返回该 USDT 永续合约的报价，请检查符号或稍后再试。") }
        case .answer:
            guard PluginManager.shared.installed.contains("answer-book") else { return .init(status: "plugin_missing", message: "请先安装答案之书插件。") }
            do {
                if let answer = try await AnswerBookPluginRunner.answers().randomElement() {
                    return .init(status: "ok", message: answer.text, answer: .init(text: answer.text, english: answer.english))
                }
            } catch { }
            return .init(status: "no_data", message: "暂时无法从答案之书抽取答案。")
        }
    }

    private func mcpRecordsUnavailable(loading: Bool) -> DengzaiMCP.Result {
        .init(status: loading ? "loading" : "records_unavailable", message: loading ? "统计正在加载，稍后重试。" : "无法读取统计，请在灯仔内检查插件状态。")
    }
}
