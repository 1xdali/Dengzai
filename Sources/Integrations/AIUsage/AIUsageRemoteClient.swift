import Foundation

/// Direct device-to-provider usage fetchers aligned with Orca's rate-limit providers.
/// Credentials are read strictly in memory from local CLI session files and never persisted or logged.
enum AIUsageRemoteClient {
    private static let codexUsageURL = URL(string: "https://chatgpt.com/backend-api/wham/usage")!
    private static let claudeUsageURL = URL(string: "https://api.anthropic.com/api/oauth/usage")!
    private static let grokBillingURL = URL(string: "https://cli-chat-proxy.grok.com/v1/billing?format=credits")!

    private static func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 10
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }

    // MARK: - Codex (`https://chatgpt.com/backend-api/wham/usage`)

    static func fetchCodexUsage(authFile: URL) async -> [AIUsageWindow]? {
        guard let data = try? Data(contentsOf: authFile),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tokens = root["tokens"] as? [String: Any],
              let accessToken = tokens["access_token"] as? String,
              !accessToken.isEmpty else {
            return nil
        }
        var request = URLRequest(url: codexUsageURL)
        request.httpMethod = "GET"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let accountId = tokens["account_id"] as? String, !accountId.isEmpty {
            request.setValue(accountId, forHTTPHeaderField: "ChatGPT-Account-Id")
        }

        let session = makeSession()
        defer { session.finishTasksAndInvalidate() }
        guard let (body, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            return nil
        }
        let windows = parseCodexUsageResponse(body)
        return windows.isEmpty ? nil : windows
    }

    static func parseCodexUsageResponse(_ data: Data) -> [AIUsageWindow] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rateLimit = root["rate_limit"] as? [String: Any] else {
            return []
        }
        var windows: [AIUsageWindow] = []
        if let primary = rateLimit["primary_window"] as? [String: Any],
           let w = decodeCodexWindow(primary, id: "codex-primary", fallbackLabel: "5h") {
            windows.append(w)
        }
        if let secondary = rateLimit["secondary_window"] as? [String: Any],
           let w = decodeCodexWindow(secondary, id: "codex-secondary", fallbackLabel: L("每周")) {
            windows.append(w)
        }
        return windows
    }

    private static func decodeCodexWindow(_ dict: [String: Any], id: String, fallbackLabel: String) -> AIUsageWindow? {
        guard let used = doubleValue(dict["used_percent"]) else { return nil }
        let usedInt = max(0, min(100, Int(used.rounded())))
        let label: String = {
            if let sec = doubleValue(dict["limit_window_seconds"]), sec > 0 {
                let mins = Int(ceil(sec / 60.0))
                if mins >= 10_080 { return L("每周") }
                if mins >= 1_440 { return "\(mins / 1_440)d" }
                return "\(max(1, mins / 60))h"
            }
            return fallbackLabel
        }()
        let resetsAt = parseTimestamp(dict["reset_at"])
        return AIUsageWindow(id: id, label: label, usedPercent: usedInt, resetsAt: resetsAt)
    }

    // MARK: - Claude (`https://api.anthropic.com/api/oauth/usage`)

    static func fetchClaudeUsage(credentialsFile: URL) async -> [AIUsageWindow]? {
        guard let data = try? Data(contentsOf: credentialsFile),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = root["claudeAiOauth"] as? [String: Any],
              let accessToken = oauth["accessToken"] as? String,
              !accessToken.isEmpty else {
            return nil
        }
        var request = URLRequest(url: claudeUsageURL)
        request.httpMethod = "GET"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let session = makeSession()
        defer { session.finishTasksAndInvalidate() }
        guard let (body, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            return nil
        }
        let windows = parseClaudeUsageResponse(body)
        return windows.isEmpty ? nil : windows
    }

    static func parseClaudeUsageResponse(_ data: Data) -> [AIUsageWindow] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        var windows: [AIUsageWindow] = []
        if let fiveHour = root["five_hour"] as? [String: Any],
           let w = decodeClaudeWindow(fiveHour, id: "claude-5h", label: "5h") {
            windows.append(w)
        }
        if let sevenDay = root["seven_day"] as? [String: Any],
           let w = decodeClaudeWindow(sevenDay, id: "claude-weekly", label: L("每周")) {
            windows.append(w)
        }
        return windows
    }

    private static func decodeClaudeWindow(_ dict: [String: Any], id: String, label: String) -> AIUsageWindow? {
        guard let used = doubleValue(dict["utilization"]) ?? doubleValue(dict["used_percentage"]) else {
            return nil
        }
        let usedInt = max(0, min(100, Int(used.rounded())))
        let resetsAt = parseTimestamp(dict["resets_at"])
        return AIUsageWindow(id: id, label: label, usedPercent: usedInt, resetsAt: resetsAt)
    }

    // MARK: - Grok (`https://cli-chat-proxy.grok.com/v1/billing?format=credits`)

    static func fetchGrokUsage(authFile: URL) async -> [AIUsageWindow]? {
        guard let data = try? Data(contentsOf: authFile),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let accessToken = (root["access_token"] as? String) ?? (root["accessToken"] as? String)
        guard let accessToken, !accessToken.isEmpty else { return nil }

        var request = URLRequest(url: grokBillingURL)
        request.httpMethod = "GET"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("xai-grok-cli", forHTTPHeaderField: "X-XAI-Token-Auth")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let userId = (root["user_id"] as? String) ?? (root["userId"] as? String), !userId.isEmpty {
            request.setValue(userId, forHTTPHeaderField: "x-userid")
        }

        let session = makeSession()
        defer { session.finishTasksAndInvalidate() }
        guard let (body, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            return nil
        }
        let windows = parseGrokBillingResponse(body)
        return windows.isEmpty ? nil : windows
    }

    static func parseGrokBillingResponse(_ data: Data) -> [AIUsageWindow] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        let cfg = (root["config"] as? [String: Any]) ?? root
        guard let pct = doubleValue(cfg["creditUsagePercent"]) else {
            return []
        }
        let usedInt = max(0, min(100, Int(pct.rounded())))
        let periodEnd = (cfg["currentPeriod"] as? [String: Any])?["end"] ?? cfg["billingPeriodEnd"]
        let resetsAt = parseTimestamp(periodEnd)
        return [AIUsageWindow(id: "grok-weekly", label: L("每周"), usedPercent: usedInt, resetsAt: resetsAt)]
    }

    // MARK: - Helpers

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let d = raw as? Double, d.isFinite { return d }
        if let i = raw as? Int { return Double(i) }
        if let s = raw as? String, let d = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)), d.isFinite {
            return d
        }
        return nil
    }

    private static func parseTimestamp(_ raw: Any?) -> Date? {
        if let num = doubleValue(raw) {
            let seconds = num > 10_000_000_000 ? num / 1000.0 : num
            return Date(timeIntervalSince1970: seconds)
        }
        if let str = raw as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            let isoFrac = ISO8601DateFormatter()
            isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = isoFrac.date(from: trimmed) { return d }
            let isoPlain = ISO8601DateFormatter()
            isoPlain.formatOptions = [.withInternetDateTime]
            return isoPlain.date(from: trimmed)
        }
        return nil
    }
}
