import Darwin
import Foundation

/// Deterministic SplitMix64 PRNG so every fuzz failure prints an exact replay seed.
private struct SeededRNG {
    private var state: UInt64
    init(seed: UInt64) { self.state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func int(in range: ClosedRange<Int>) -> Int {
        let span = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(next() % span)
    }

    mutating func bool(probability: Double = 0.5) -> Bool {
        Double(next() & 0xFFFF) / 65536.0 < probability
    }

    mutating func pick<T>(_ array: [T]) -> T {
        array[Int(next() % UInt64(array.count))]
    }
}

private func check(_ condition: Bool, _ message: @autoclosure () -> String, file: StaticString = #file, line: UInt = #line) {
    if !condition {
        fputs("INVARIANT VIOLATION: \(message()) at \(file):\(line)\n", stderr)
        fflush(stderr)
        exit(1)
    }
}

final class PropertyFuzzTests: XCTestCase {

    /// 1. Swarm 2,500 random steps across 50 seeds against HealthRhythmEngine invariants.
    func testHealthRhythmEngineFuzzInvariants() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!

        for seed: UInt64 in 1...50 {
            var rng = SeededRNG(seed: seed &* 0x517CC1B727220A95)
            var engine = HealthRhythmEngine(calendar: calendar)

            let baseDate = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 8, minute: 0))!
            var now = baseDate
            engine.resetSession(at: now)

            var config = HealthRhythmConfig(
                startMinute: 9 * 60,
                endMinute: 21 * 60,
                skipLunch: true,
                pausedUntil: nil,
                hydrationEnabled: true,
                hydrationIntervalMinutes: 45,
                edgeLightEnabled: true,
                lookFarEnabled: true,
                lookFarIntervalMinutes: 20,
                standUpEnabled: true,
                standUpIntervalMinutes: 45,
                deepBreathEnabled: true,
                deepBreathIntervalMinutes: 60,
                hideInFullscreen: true,
                showsToast: true,
                pace: .balanced
            )

            var lastDrinkAt: Date? = now

            for step in 0..<50 {
                let roll = rng.int(in: 0...99)
                let delta: TimeInterval
                if roll < 5 {
                    delta = -TimeInterval(rng.int(in: 1...1800))
                } else if roll < 12 {
                    delta = TimeInterval(rng.int(in: 180...5400))
                } else if roll < 16 {
                    delta = TimeInterval(rng.int(in: 18000...36000))
                } else {
                    delta = TimeInterval(rng.int(in: 5...90))
                }
                now = now.addingTimeInterval(delta)

                if rng.bool(probability: 0.08) {
                    engine.handleSleepOrLock(at: now)
                    now = now.addingTimeInterval(TimeInterval(rng.int(in: 60...1800)))
                    engine.handleWakeOrUnlock(at: now)
                }

                if rng.bool(probability: 0.1) {
                    config.pace = rng.pick(HealthReminderPace.allCases)
                    config.skipLunch = rng.bool()
                    config.hideInFullscreen = rng.bool(probability: 0.7)
                    config.pausedUntil = rng.bool(probability: 0.1) ? now.addingTimeInterval(3600) : nil
                }

                let idle = rng.bool(probability: 0.15)
                    ? TimeInterval(rng.int(in: 120...900))
                    : TimeInterval(rng.int(in: 0...25))
                let fullscreen = rng.bool(probability: 0.18)
                let locked = rng.bool(probability: 0.08)

                let input = HealthRhythmInput(
                    now: now,
                    idleSeconds: idle,
                    isFullscreen: fullscreen,
                    isLockedOrAsleep: locked,
                    lastDrinkAt: lastDrinkAt
                )

                let event = engine.tick(input: input, config: config)

                check(engine.continuousEyeSeconds >= 0 && engine.continuousEyeSeconds.isFinite, "eye timer invalid seed=\(seed) step=\(step)")
                check(engine.seatedActiveSeconds >= 0 && engine.seatedActiveSeconds.isFinite, "stand timer invalid seed=\(seed) step=\(step)")
                check(engine.breathWorkSeconds >= 0 && engine.breathWorkSeconds.isFinite, "breath timer invalid seed=\(seed) step=\(step)")

                let status = engine.status(at: now, idleSeconds: idle, isLockedOrAsleep: locked, config: config)
                if case .upcoming(_, let remaining) = status {
                    check(remaining >= 0 && remaining.isFinite, "remaining invalid seed=\(seed) step=\(step)")
                }

                if let event {
                    check(!locked, "Fired while locked seed=\(seed) step=\(step)")
                    check(idle < HealthRhythmEngine.awayIdleThreshold, "Fired while away seed=\(seed) step=\(step)")
                    if config.hideInFullscreen {
                        check(!fullscreen, "Fired during fullscreen seed=\(seed) step=\(step)")
                    }
                    if let pausedUntil = config.pausedUntil {
                        check(!(pausedUntil > now), "Fired while paused seed=\(seed) step=\(step)")
                    }
                    check(Set(event.scenes).count == event.scenes.count, "Duplicate scenes seed=\(seed) step=\(step)")
                    check(event.scenes.contains(event.primaryScene), "Primary missing seed=\(seed) step=\(step)")
                    for scene in event.scenes {
                        check(config.isSceneEnabled(scene), "Disabled scene fired seed=\(seed) step=\(step)")
                    }
                    check(event.duration > 0 && event.duration.isFinite, "Invalid duration seed=\(seed) step=\(step)")

                    let action = rng.int(in: 0...2)
                    if action == 0 {
                        engine.acknowledge(scenes: event.scenes, at: now)
                        if event.includesHydration {
                            lastDrinkAt = now
                            engine.recordDrink(at: now)
                        }
                    } else if action == 1 {
                        engine.markIgnored(scenes: event.scenes)
                    } else if event.includesHydration {
                        engine.snoozeHydration(minutes: 15, at: now)
                    }
                }
            }
        }
    }

    /// 2. Clock skew softlock regression: backward NTP jump must NOT trap engine in cooldown/buffer forever.
    func testHealthRhythmEngineRecoversFromBackwardClockSkew() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        var engine = HealthRhythmEngine(calendar: calendar)

        let config = HealthRhythmConfig(
            startMinute: 8 * 60,
            endMinute: 22 * 60,
            skipLunch: false,
            pausedUntil: nil,
            hydrationEnabled: true,
            hydrationIntervalMinutes: 30,
            edgeLightEnabled: true,
            lookFarEnabled: true,
            lookFarIntervalMinutes: 15,
            standUpEnabled: false,
            standUpIntervalMinutes: 45,
            deepBreathEnabled: false,
            deepBreathIntervalMinutes: 60,
            hideInFullscreen: false,
            showsToast: true,
            pace: .balanced
        )

        var now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 10, minute: 0))!
        engine.resetSession(at: now)

        var firedFirst = false
        for _ in 0..<35 {
            now = now.addingTimeInterval(30)
            if engine.tick(input: .init(now: now, idleSeconds: 10, isFullscreen: false, isLockedOrAsleep: false, lastDrinkAt: nil), config: config) != nil {
                firedFirst = true
                break
            }
        }
        check(firedFirst, "Expected initial lookFar reminder to fire")

        // Clock skews backward by 40 minutes (e.g. NTP/timezone adjustment)
        now = now.addingTimeInterval(-40 * 60)
        _ = engine.tick(input: .init(now: now, idleSeconds: 10, isFullscreen: false, isLockedOrAsleep: false, lastDrinkAt: nil), config: config)

        // Advance 20 minutes after skew: lookFar (15m) MUST fire again instead of staying softlocked!
        var firedAfterSkew = false
        for _ in 0..<45 {
            now = now.addingTimeInterval(30)
            if engine.tick(input: .init(now: now, idleSeconds: 10, isFullscreen: false, isLockedOrAsleep: false, lastDrinkAt: nil), config: config) != nil {
                firedAfterSkew = true
                break
            }
        }
        check(firedAfterSkew, "HealthRhythmEngine softlocked after backward clock skew!")
    }

    /// 3. Fuzz CardPaginator & SpecimenTextHighlighter over 500 random extreme Unicode inputs.
    @MainActor
    func testCardPaginatorAndHighlighterFuzzInvariants() {
        let tokens = [
            "折磨", "担心", "成功", "止损位", "止盈位", "插针", "冷静", "开空单",
            "hello", "world", "calm", "calming", "FOMO", "window", "win",
            "，", "。", "！", " ", "\n", "🚀", "👨‍👩‍👧‍👦", "🇺🇸", "e\u{0301}", "A", "1234567890"
        ]
        var rng = SeededRNG(seed: 0xDEADBEEF)
        let suite = "dengzai-fuzz-lex-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SpecimenLexiconStore(defaults: defaults)

        for i in 0..<500 {
            let count = rng.int(in: 0...40)
            let text = (0..<count).map { _ in rng.pick(tokens) }.joined()

            let segs = SpecimenTextHighlighter.segments(for: text, store: store)
            check(segs.map(\.text).joined() == text, "Highlighter dropped/duplicated text at iter \(i)")

            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.count > 1 {
                let maxChars = rng.int(in: 1...max(1, min(15, trimmed.count)))
                var remaining = trimmed
                var guardSteps = 0
                while !remaining.isEmpty {
                    guardSteps += 1
                    check(guardSteps <= trimmed.count + 2, "Paginator failed to converge at iter \(i)")
                    let (head, tail) = CardPaginator.splitParagraph(remaining) { $0.count <= maxChars }
                    check(!head.isEmpty, "Empty head at iter \(i)")
                    if tail.isEmpty { break }
                    check(tail.count < remaining.count, "Tail did not shrink at iter \(i)")
                    remaining = tail
                }
            }
        }
    }

    /// 4. Fuzz AppURLRouter with 1,000 mutated / malformed URLs: zero crashes, deterministic parsing.
    func testAppURLRouterFuzzSafety() {
        let schemes = ["dengzai", "DENGZAI", "https", "file", "javascript", ""]
        let hosts = ["note", "card", "tweet", "health", "settings", "clock", "companion", "notion-form", "unknown", "", "..", "%20"]
        let paths = ["", "/", "/new", "/draw", "/archive", "/drink", "/pause", "/resume", "/preview/stand", "/a/b/c/d", "/%ZZ"]
        let queries = [
            "", "?text=hello&append=1", "?url=https%3A%2F%2Fx.com%2Fa%2Fstatus%2F1",
            "?page=health", "?scene=deep-breath", "?action=draw&theme=kindle",
            "?text=" + String(repeating: "a", count: 500), "?=empty&=&=", "?text=%E4%B8%AD%E6%96%87"
        ]
        var rng = SeededRNG(seed: 0xCAFEBABE)

        for _ in 0..<1000 {
            let raw = "\(rng.pick(schemes))://\(rng.pick(hosts))\(rng.pick(paths))\(rng.pick(queries))"
            guard let url = URL(string: raw) else { continue }
            let a = AppURLRouter.parse(url)
            let b = AppURLRouter.parse(url)
            check(a == b, "Non-deterministic URL parse for \(raw)")
        }
    }

    /// 5. Fuzz MarketData JSON decoders & MarketFormat across 600 adversarial payloads.
    func testMarketDataAndFormatFuzzInvariants() {
        let weirdNumbers: [Double] = [
            .nan, .signalingNaN, .infinity, -.infinity,
            0, -0.0, -0.0001, -0.0049, 0.0049, -0.005, 0.005,
            -1, 1e-12, 1e12, 1e308, -1e308, Double.leastNormalMagnitude, Double.greatestFiniteMagnitude
        ]
        for v in weirdNumbers {
            let formattedPrice = MarketFormat.price(v, asset: .btc)
            let formattedChange = MarketFormat.change(v)
            let lp = formattedPrice.lowercased()
            let lc = formattedChange.lowercased()
            check(!lp.contains("nan") && !lp.contains("inf"), "MarketFormat.price leaked non-finite string: \(formattedPrice) for \(v)")
            check(!lc.contains("nan") && !lc.contains("inf"), "MarketFormat.change leaked non-finite string: \(formattedChange) for \(v)")
            check(formattedChange != "-0.00%", "MarketFormat.change formatted negative zero for \(v)")
        }

        let priceTokens = ["\"NaN\"", "\"Infinity\"", "\"-Infinity\"", "\"1e309\"", "\"-1\"", "\"0\"", "\"-0.0\"", "\"78500.25\"", "null", "true", "{}", "[]", "0", "-5", "123.45"]
        let changeTokens = ["\"NaN\"", "\"Infinity\"", "\"-Infinity\"", "\"1e309\"", "\"-0.001\"", "\"2.5\"", "null", "[]", "0.5"]
        let timeTokens = ["0", "-100", "1000000", "99999999999999999", "\"NaN\"", "null"]
        let symbolTokens = ["\"BTCUSDT\"", "\"ETHUSDT\"", "\"\"", "\"lowercaseusdt\"", "\"USDT\"", "\"A\" ", "123", "null"]
        let eventTokens = ["\"24hrTicker\"", "\"aggTrade\"", "\"\"", "null"]
        var rng = SeededRNG(seed: 0x51A7E123)

        for i in 0..<600 {
            let p = rng.pick(priceTokens)
            let ch = rng.pick(changeTokens)
            let t = rng.pick(timeTokens)
            let s = rng.pick(symbolTokens)
            let e = rng.pick(eventTokens)
            let jsonStr = rng.bool()
                ? "{\"stream\":\"btcusdt@ticker\",\"data\":{\"e\":\(e),\"s\":\(s),\"c\":\(p),\"P\":\(ch),\"E\":\(t)}}"
                : "{\"e\":\(e),\"s\":\(s),\"c\":\(p),\"P\":\(ch),\"E\":\(t)}"
            let data = Data(jsonStr.utf8)
            if let (_, quote) = try? BinanceMarketData.decodeStreamEvent(data) {
                check(quote.price.isFinite && quote.price > 0, "Decoded invalid stream price at iter \(i): \(quote.price)")
                check(quote.changePercent.isFinite, "Decoded non-finite stream change at iter \(i): \(quote.changePercent)")
            }

            let tickerStr = "{\"symbol\":\(s),\"lastPrice\":\(p),\"priceChangePercent\":\(ch),\"closeTime\":\(t)}"
            if let quote = try? BinanceMarketData.decodeTicker(Data(tickerStr.utf8), asset: .btc) {
                check(quote.price.isFinite && quote.price > 0, "Decoded invalid ticker price at iter \(i): \(quote.price)")
                check(quote.changePercent.isFinite, "Decoded non-finite ticker change at iter \(i): \(quote.changePercent)")
            }
        }

        // Truncated / garbage bytes must throw or return nil, never crash
        let garbage = ["", "{", "[]", "null", "{\"symbols\":[{\"symbol\":123}]}", "\u{0}\u{FF}"]
        for raw in garbage {
            _ = try? BinanceMarketData.decodeStreamEvent(Data(raw.utf8))
            _ = try? BinanceMarketData.decodeTicker(Data(raw.utf8), asset: .btc)
            _ = try? BinanceMarketData.decodeContracts(Data(raw.utf8))
        }
    }

    /// 6. Fuzz MarketStore concurrent stream disconnects, clean EOF, poisoned quotes, and corrupted defaults.
    @MainActor
    func testMarketStoreConcurrentDisconnectAndPoisonQuoteInvariants() async throws {
        actor ChaoticMarketProvider: MarketDataProviding {
            var mode: Int = 0
            var streamsStarted = 0
            func setMode(_ next: Int) { mode = next }
            func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
                streamsStarted += 1
                let now = Date()
                // Inject poisoned quotes that MarketStore MUST reject
                for asset in assets {
                    receive(asset, MarketQuote(price: .nan, changePercent: 1.0, time: now))
                    receive(asset, MarketQuote(price: .infinity, changePercent: 1.0, time: now))
                    receive(asset, MarketQuote(price: -100, changePercent: 1.0, time: now))
                    receive(asset, MarketQuote(price: 50000, changePercent: .nan, time: now))
                    receive(asset, MarketQuote(price: 50000, changePercent: .infinity, time: now))
                }
                if mode == 0 {
                    // Clean EOF without throwing
                    receive(.btc, MarketQuote(price: 81234.5, changePercent: 0.42, time: now))
                    try await Task.sleep(nanoseconds: 25_000_000)
                    return
                } else if mode == 1 {
                    throw MarketDataError.unavailable(503)
                } else {
                    while !Task.isCancelled { try await Task.sleep(nanoseconds: 50_000_000) }
                }
            }
        }

        let domain = "dengzai-fuzz-market-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        // Poison UserDefaults with NaN / Infinity timestamps
        defaults.set(Double.nan, forKey: "limitedUntil")
        defaults.set(Double.infinity, forKey: "nextConnectAfter")

        let provider = ChaoticMarketProvider()
        let store = MarketStore(defaults: defaults, provider: provider)
        check(store.nextConnectionAt.timeIntervalSince1970.isFinite, "Corrupted defaults produced non-finite nextConnectionAt")

        store.setVisible(true)
        defer { store.setVisible(false) }

        // Wait for clean EOF stream to emit valid quote and transition to .reconnecting
        for _ in 0..<80 {
            if store.connection == .reconnecting { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        check(store.connection == .reconnecting, "Clean stream EOF left MarketStore in \(store.connection) instead of .reconnecting")
        check(store.quote?.price == 81234.5, "Valid quote should survive poisoned quote injection")
        for (_, q) in store.quotes {
            check(q.price.isFinite && q.price > 0 && q.changePercent.isFinite, "Poisoned quote entered MarketStore.quotes")
        }

        // Rapid concurrent state thrashing
        await provider.setMode(1)
        for i in 0..<40 {
            store.step(i % 2 == 0 ? 1 : -1)
            if i % 7 == 0 { store.retry() }
            if i % 11 == 0 { store.setClockAssets([.btc, .eth, .sol]) }
            if i % 13 == 0 { store.setVisible(false); store.setVisible(true) }
        }
        store.networkAllowed = false
        check(store.connection == .paused, "networkAllowed=false must pause MarketStore")
        for (_, q) in store.quotes {
            check(q.price.isFinite && q.price > 0 && q.changePercent.isFinite, "Poisoned quote after thrashing")
        }
    }

    /// 7. Fuzz NotionFormPayload schema parsing, ordering, and page payload serialization across 500 adversarial inputs.
    func testNotionFormSchemaAndPayloadFuzzInvariants() {
        let rawTypes: [Any] = ["title", "rich_text", "number", "select", "multi_select", "status", "date", "checkbox", "url", "email", "phone_number", "files", "formula", "rollup", "unknown", 123, NSNull()]
        let propNames = ["标题", "金额", "标签", "状态", "附件", "日期", "", "   ", "\n\t", "A", "🚀字段"]
        let idCandidates: [Any] = ["ds-1", "  ds-2  ", "", "   ", 42, NSNull()]
        var rng = SeededRNG(seed: 0x90710F00)

        for i in 0..<500 {
            var props: [String: Any] = [:]
            let propCount = rng.int(in: 0...8)
            for _ in 0..<propCount {
                let name = rng.pick(propNames)
                let t = rng.pick(rawTypes)
                var propDict: [String: Any] = ["type": t]
                if rng.bool() { propDict["id"] = "id-\(rng.int(in: 0...99))" }
                if let ts = t as? String, ts == "select" || ts == "multi_select" || ts == "status" {
                    if rng.bool() {
                        propDict[ts] = ["options": [["id": "o1", "name": "OptA", "color": "blue"], ["name": ""], ["id": 123]]]
                    } else {
                        propDict[ts] = ["options": "not-an-array"]
                    }
                }
                props[name] = propDict
            }
            let obj: [String: Any] = [
                "id": rng.pick(idCandidates),
                "title": rng.bool() ? [["plain_text": "表\(i)"]] : "bad-title",
                "properties": rng.bool() ? props : "bad-props"
            ]
            if let schema = try? NotionFormPayload.parseSchema(from: obj) {
                check(!schema.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Parsed empty schema id at iter \(i)")
                for f in schema.fields {
                    check(!f.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Parsed blank field name at iter \(i)")
                }

                // Ordering invariant: exact permutation, no drops or duplicates
                let layoutOrder = (0..<rng.int(in: 0...10)).map { _ in rng.pick(propNames) }
                let ordered = NotionFormPayload.orderedFields(from: schema.fields, layout: NotionFieldLayout(order: layoutOrder, hidden: []))
                check(ordered.count == schema.fields.count, "orderedFields changed count at iter \(i)")
                check(Set(ordered.map(\.name)) == Set(schema.fields.map(\.name)), "orderedFields changed field set at iter \(i)")

                // Fuzz buildPageBody with adversarial / mismatched values
                var values: [String: NotionFieldValue] = [:]
                for f in schema.fields {
                    switch rng.int(in: 0...8) {
                    case 0: values[f.name] = .text("hello \(i)")
                    case 1: values[f.name] = .number(rng.pick(["NaN", "Infinity", "-Infinity", "1e309", "42.5", "1,234.56", "abc", ""]))
                    case 2: values[f.name] = .select(rng.bool() ? "OptA" : nil)
                    case 3: values[f.name] = .multiSelect(["", "OptA"])
                    case 4: values[f.name] = .date(Date(timeIntervalSince1970: 1_760_000_000), includeTime: rng.bool())
                    case 5: values[f.name] = .checkbox(rng.bool())
                    case 6:
                        let badURL = rng.pick(["https://", "http:", "javascript:alert(1)", "https://example.com/a.png"])
                        values[f.name] = .files([NotionFileAttachment(id: UUID(), name: "f", source: .externalURL(badURL))])
                    default: break
                    }
                }
                if let body = try? NotionFormPayload.buildPageBody(schema: schema, values: values) {
                    check((try? JSONSerialization.jsonObject(with: body)) != nil, "buildPageBody produced invalid JSON at iter \(i)")
                }
            }
        }

        // Non-JSON children (e.g. Double.nan) must throw NoteError instead of crashing with NSInvalidArgumentException
        let simpleSchema = NotionDatabaseSchema(id: "ds-json-guard", name: "Test", url: nil, fields: [
            NotionFieldSchema(id: "f1", name: "标题", type: .title),
            NotionFieldSchema(id: "f2", name: "附件", type: .files)
        ])
        var threwNonJSON = false
        do {
            _ = try NotionFormPayload.buildPageBody(
                schema: simpleSchema,
                values: ["标题": .text("OK")],
                children: [["bad": Double.nan]]
            )
        } catch {
            threwNonJSON = true
        }
        check(threwNonJSON, "Non-JSON children with NaN must throw error cleanly")

        // Hostless external URL must be rejected
        var threwHostless = false
        do {
            _ = try NotionFormPayload.buildPageBody(
                schema: simpleSchema,
                values: ["附件": .files([NotionFileAttachment(id: UUID(), name: "x", source: .externalURL("https://"))])]
            )
        } catch {
            threwHostless = true
        }
        check(threwHostless, "Hostless external URL 'https://' must be rejected")
    }

    /// 8. NotionFormStore type safety: setValue & applyRecordTemplate never inject mismatched NotionFieldValue types.
    @MainActor
    func testNotionFormStoreTypeSafetyAndTemplateMigration() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dengzai-fuzz-nf-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = NotionFormStore(directory: dir, readToken: { "tok" })
        let schema = NotionDatabaseSchema(id: "ds-types", name: "Types", url: nil, fields: [
            NotionFieldSchema(id: "f1", name: "标题", type: .title),
            NotionFieldSchema(id: "f2", name: "金额", type: .number)
        ])
        store.schema = schema
        // Apply a legacy record where "金额" used to be .select instead of .number
        let legacyRecord = NotionFormRecord(
            id: UUID(),
            databaseID: schema.id,
            databaseName: schema.name,
            title: "旧记录",
            summary: "",
            pageURL: "",
            createdAt: Date(),
            values: [
                "标题": .text("保留标题"),
                "金额": .select("旧单选值")
            ]
        )
        store.applyRecordTemplate(legacyRecord)
        check(store.values["标题"] == .text("保留标题"), "Matching title value should be applied")
        check(store.values["金额"] == .number(""), "Mismatched legacy select value must fall back to default .number(\"\")")

        // setValue must reject mismatched type
        store.setValue(.checkbox(true), for: "金额")
        check(store.values["金额"] == .number(""), "setValue must reject mismatched .checkbox for .number field")

        // toggleFieldVisibility must ignore unknown fields
        store.toggleFieldVisibility("不存在的字段")
        check(!store.isFieldHidden("不存在的字段"), "toggleFieldVisibility must ignore unknown field names")
    }
}
