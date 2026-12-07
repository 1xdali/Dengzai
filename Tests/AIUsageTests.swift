import Foundation

@MainActor
struct AIUsageTests {
    func testLocalParsersFormattingAndStorePersistence() throws {
        let now = Date()
        let dayStart = Calendar.current.startOfDay(for: now)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let ts = iso.string(from: now)
        let resetEpoch = Int(now.addingTimeInterval(3 * 3600 + 25 * 60).timeIntervalSince1970)

        let weeklyEpoch = Int(now.addingTimeInterval(5 * 86400 + 16 * 3600).timeIntervalSince1970)
        // 1. Codex JSONL parsing with primary (5h) & secondary (weekly) rate_limits
        let codexJSONL = """
        {"timestamp":"\(ts)","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":1250000}},"rate_limits":{"primary":{"used_percent":26,"window_minutes":300,"resets_at":\(resetEpoch)},"secondary":{"used_percent":40,"window_minutes":10080,"resets_at":\(weeklyEpoch)}}}}
        """
        let codexParsed = AIUsageLocalScanner.parseCodexJSONL(codexJSONL, dayStart: dayStart)
        XCTAssertEqual(codexParsed.todayTokens, 1_250_000)
        XCTAssertTrue(codexParsed.touchedToday)
        XCTAssertEqual(codexParsed.rateLimit?.remainingPercent, 74)
        XCTAssertEqual(codexParsed.rateLimit?.windowLabel, "5h")
        XCTAssertEqual(codexParsed.rateLimit?.windows.count, 2)
        XCTAssertEqual(codexParsed.rateLimit?.windows[0].displayPercent(mode: .used), 26)
        XCTAssertEqual(codexParsed.rateLimit?.windows[0].displayPercent(mode: .remaining), 74)
        XCTAssertEqual(codexParsed.rateLimit?.windows[1].displayPercent(mode: .used), 40)
        XCTAssertEqual(codexParsed.rateLimit?.windows[1].displayPercent(mode: .remaining), 60)

        // 2. Claude JSONL parsing across input/output/cache tokens
        let claudeJSONL = """
        {"timestamp":"\(ts)","message":{"model":"claude-sonnet","usage":{"input_tokens":12000,"output_tokens":3000,"cache_read_input_tokens":45000,"cache_creation_input_tokens":5000}}}
        """
        let claudeParsed = AIUsageLocalScanner.parseClaudeJSONL(claudeJSONL, dayStart: dayStart)
        XCTAssertEqual(claudeParsed.todayTokens, 65_000)
        XCTAssertTrue(claudeParsed.touchedToday)

        // 2b. Antigravity `agy usage --json` parsing
        let agyJSON = """
        {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-weekly","window":"weekly","remaining_fraction":0.59,"reset_time":"2026-12-13T03:14:27Z"},{"id":"gemini-5h","window":"5h","remaining_fraction":0.22,"reset_time":"2026-12-07T11:05:48Z"}]},{"name":"Claude and GPT models","buckets":[{"id":"3p-weekly","window":"weekly","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"},{"id":"3p-5h","window":"5h","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"}]}]}}}
        """.data(using: .utf8)!
        let agyWindows = AIUsageLocalScanner.parseAntigravityUsageJSON(agyJSON)
        XCTAssertEqual(agyWindows.count, 4)
        XCTAssertEqual(agyWindows[0].label, "Gemini · 每周")
        XCTAssertEqual(agyWindows[0].displayPercent(mode: .used), 41)
        XCTAssertEqual(agyWindows[0].displayPercent(mode: .remaining), 59)
        XCTAssertEqual(agyWindows[1].label, "Gemini · 5h")
        XCTAssertEqual(agyWindows[1].displayPercent(mode: .used), 78)
        XCTAssertEqual(agyWindows[2].label, "Claude/GPT · 每周")
        XCTAssertEqual(agyWindows[2].displayPercent(mode: .used), 0)
        XCTAssertEqual(agyWindows[2].resetText(from: now), "现在重置")

        let agySnap = AIUsageSnapshot(provider: .antigravity, windows: agyWindows, remainingPercent: 59, windowLabel: "Gemini · 每周", resetsAt: nil, todayTokens: 0, todaySessions: 0, updatedAt: now)
        XCTAssertEqual(agySnap.compactReadout(mode: .remaining, windowPreference: .fiveHour), "22%")
        XCTAssertEqual(agySnap.compactReadout(mode: .remaining, windowPreference: .weekly), "59%")

        // 2c. Account email extraction (Codex JWT & Claude oauthAccount) + Antigravity OAuth validator
        let jwtPayload = Data("{\"email\":\"codex@example.com\"}".utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let codexAuthData = Data("{\"tokens\":{\"id_token\":\"hdr.\(jwtPayload).sig\"}}".utf8)
        XCTAssertEqual(AIUsageLocalScanner.parseCodexAccountEmail(from: codexAuthData), "codex@example.com")

        let claudeConfigData = Data("{\"oauthAccount\":{\"emailAddress\":\"claude@example.com\"}}".utf8)
        XCTAssertEqual(AIUsageLocalScanner.parseClaudeAccountEmail(from: claudeConfigData), "claude@example.com")

        let grokAuthData = Data("{\"email\":\"grok@example.com\"}".utf8)
        XCTAssertEqual(AIUsageLocalScanner.parseGrokAccountEmail(from: grokAuthData), "grok@example.com")

        // 2d. Remote API response parsers (Codex wham/usage, Claude oauth/usage, Grok billing)
        let codexRemote = Data("{\"rate_limit\":{\"primary_window\":{\"used_percent\":31,\"limit_window_seconds\":18000,\"reset_at\":\(resetEpoch)},\"secondary_window\":{\"used_percent\":55,\"limit_window_seconds\":604800,\"reset_at\":\(weeklyEpoch)}}}".utf8)
        let codexRemoteWins = AIUsageRemoteClient.parseCodexUsageResponse(codexRemote)
        XCTAssertEqual(codexRemoteWins.count, 2)
        XCTAssertEqual(codexRemoteWins[0].displayPercent(mode: .used), 31)
        XCTAssertEqual(codexRemoteWins[1].displayPercent(mode: .used), 55)

        let claudeRemote = Data("{\"five_hour\":{\"utilization\":42,\"resets_at\":\"\(ts)\"},\"seven_day\":{\"utilization\":19,\"resets_at\":\"\(ts)\"}}".utf8)
        let claudeRemoteWins = AIUsageRemoteClient.parseClaudeUsageResponse(claudeRemote)
        XCTAssertEqual(claudeRemoteWins.count, 2)
        XCTAssertEqual(claudeRemoteWins[0].displayPercent(mode: .used), 42)
        XCTAssertEqual(claudeRemoteWins[1].displayPercent(mode: .used), 19)

        let grokRemote = Data("{\"config\":{\"creditUsagePercent\":28,\"billingPeriodEnd\":\"\(ts)\"}}".utf8)
        let grokRemoteWins = AIUsageRemoteClient.parseGrokBillingResponse(grokRemote)
        XCTAssertEqual(grokRemoteWins.count, 1)
        XCTAssertEqual(grokRemoteWins[0].displayPercent(mode: .used), 28)

        let validURL = "https://accounts.google.com/o/oauth2/v2/auth?response_type=code&redirect_uri=https%3A%2F%2Fantigravity.google%2Foauth-callback&state=abc123"
        XCTAssertTrue(AntigravityAuthURLValidator.validLoginURL(from: validURL) != nil)
        XCTAssertTrue(AntigravityAuthURLValidator.validLoginURL(from: "https://evil.example.com/o/oauth2/auth?response_type=code") == nil)
        XCTAssertEqual(AntigravityAuthURLValidator.validAnswer(from: " 4/0A-code-123 "), "4/0A-code-123")
        XCTAssertTrue(AntigravityAuthURLValidator.validAnswer(from: "https://antigravity.google/oauth-callback?code=xyz") != nil)
        XCTAssertTrue(AntigravityAuthURLValidator.validAnswer(from: "https://evil.example.com/callback?code=xyz") == nil)

        // 3. Formatting helpers
        XCTAssertEqual(AIUsageFormat.tokens(51_400_000), "51.4M")
        XCTAssertEqual(AIUsageFormat.tokens(480_000), "480K")
        XCTAssertEqual(AIUsageFormat.tokens(850), "850")
        XCTAssertEqual(AIUsageFormat.countdown(until: now.addingTimeInterval(2 * 3600 + 15 * 60), from: now), "2h15m")

        // 4. Store persistence, provider cycling and toggle guard (never empty)
        let suite = "ai-usage-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AIUsageStore(defaults: defaults)
        XCTAssertEqual(store.enabledProviders, AIUsageProvider.allCases)
        XCTAssertEqual(store.selectedProvider, .codex)
        store.cycleSelectedProvider()
        XCTAssertEqual(store.selectedProvider, .claude)
        store.toggleProvider(.grok)
        XCTAssertFalse(store.enabledProviders.contains(.grok))
        store.markSignedIn(.claude, signedIn: true)
        XCTAssertTrue(store.isSignedIn(.claude))
        XCTAssertEqual(store.preferredWindow, .fiveHour)
        store.preferredWindow = .weekly

        let reloaded = AIUsageStore(defaults: defaults)
        XCTAssertEqual(reloaded.preferredWindow, .weekly)
        XCTAssertEqual(reloaded.selectedProvider, .claude)
        XCTAssertEqual(reloaded.enabledProviders, [.codex, .claude, .antigravity])
        XCTAssertTrue(reloaded.isSignedIn(.claude))
        reloaded.markSignedIn(.claude, signedIn: false)
        XCTAssertFalse(AIUsageStore(defaults: defaults).isSignedIn(.claude))

        // 5. ClockTopTickerMode persistence & CompanionItem.aiUsage layout placement
        let clockSuite = "clock-ticker-test-" + UUID().uuidString
        let clockDefaults = UserDefaults(suiteName: clockSuite)!
        defer { clockDefaults.removePersistentDomain(forName: clockSuite) }
        let clock = ClockModel(defaults: clockDefaults)
        XCTAssertEqual(clock.topTickerMode, .market)
        clock.topTickerMode = .aiUsage
        XCTAssertEqual(ClockModel(defaults: clockDefaults).topTickerMode, .aiUsage)

        let placed = try CompanionLayout.compact.placing(.aiUsage, in: .left, at: 0, maxWing: 440)
        XCTAssertEqual(placed.left.first, .aiUsage)
    }
}
