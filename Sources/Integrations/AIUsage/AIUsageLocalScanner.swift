import Foundation

/// Local-only, read-only scanner for Codex, Claude, Antigravity, and Grok client subscription usage.
enum AIUsageLocalScanner {
    struct CachedFileSummary: Sendable {
        let mtime: TimeInterval
        let size: UInt64
        let todayTokens: Int
        let latestRateLimit: RateLimitSample?
        let touchedToday: Bool
    }

    struct RateLimitSample: Sendable {
        let timestamp: Date
        let remainingPercent: Int
        let windowLabel: String?
        let resetsAt: Date?
        let windows: [AIUsageWindow]
    }

    struct Directories: Sendable {
        let codexSessions: URL
        let codexAuthFile: URL
        let claudeProjects: URL
        let claudeConfigFile: URL
        let claudeCredentialsFile: URL
        let antigravityBrain: URL
        let grokSessions: URL
        let grokAuthFile: URL

        static var standard: Self {
            let home = FileManager.default.homeDirectoryForCurrentUser
            return Self(
                codexSessions: home.appendingPathComponent(".codex/sessions", isDirectory: true),
                codexAuthFile: home.appendingPathComponent(".codex/auth.json"),
                claudeProjects: home.appendingPathComponent(".claude/projects", isDirectory: true),
                claudeConfigFile: home.appendingPathComponent(".claude.json"),
                claudeCredentialsFile: home.appendingPathComponent(".claude/.credentials.json"),
                antigravityBrain: home.appendingPathComponent(".gemini/antigravity-cli/brain", isDirectory: true),
                grokSessions: home.appendingPathComponent(".grok/sessions", isDirectory: true),
                grokAuthFile: home.appendingPathComponent(".grok/auth.json")
            )
        }
    }

    /// Extracts the signed-in email (non-secret JWT payload claim) from `~/.codex/auth.json`.
    static func parseCodexAccountEmail(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tokens = root["tokens"] as? [String: Any],
              let idToken = tokens["id_token"] as? String else { return nil }
        let parts = idToken.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var b64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = b64.count % 4
        if rem > 0 { b64 += String(repeating: "=", count: 4 - rem) }
        guard let payloadData = Data(base64Encoded: b64),
              let claims = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any],
              let email = claims["email"] as? String,
              !email.isEmpty else { return nil }
        return email
    }

    /// Extracts the signed-in email from `~/.claude.json` (`oauthAccount.emailAddress`).
    static func parseClaudeAccountEmail(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = root["oauthAccount"] as? [String: Any],
              let email = oauth["emailAddress"] as? String,
              !email.isEmpty else { return nil }
        return email
    }

    /// Extracts the signed-in email or CLI marker from `~/.grok/auth.json` without storing secrets.
    static func parseGrokAccountEmail(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let email = root["email"] as? String, !email.isEmpty { return email }
        if let user = root["user"] as? [String: Any], let email = user["email"] as? String, !email.isEmpty { return email }
        if let account = root["account"] as? [String: Any], let email = account["email"] as? String, !email.isEmpty { return email }
        if (root["access_token"] as? String)?.isEmpty == false
            || (root["refresh_token"] as? String)?.isEmpty == false
            || (root["team_id"] as? String)?.isEmpty == false {
            return "Grok CLI"
        }
        return nil
    }

    static func parseCodexJSONL(_ text: String, dayStart: Date) -> (todayTokens: Int, rateLimit: RateLimitSample?, touchedToday: Bool) {
        var maxSessionTokens = 0
        var latestLimit: RateLimitSample?
        var touchedToday = false

        let isoFrac = makeISOFormatter(fractional: true)
        let isoPlain = makeISOFormatter(fractional: false)
        for rawLine in text.split(separator: "\n") {
            guard rawLine.contains("token_count") || rawLine.contains("rate_limits") else { continue }
            guard let data = rawLine.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let payload = obj["payload"] as? [String: Any] else { continue }

            let eventDate = (obj["timestamp"] as? String).flatMap { isoFrac.date(from: $0) ?? isoPlain.date(from: $0) }
            if let eventDate, eventDate >= dayStart { touchedToday = true }

            if let info = payload["info"] as? [String: Any],
               let totalUsage = info["total_token_usage"] as? [String: Any],
               let total = totalUsage["total_tokens"] as? Int {
                if eventDate == nil || eventDate! >= dayStart {
                    maxSessionTokens = max(maxSessionTokens, total)
                }
            }

            if let limits = payload["rate_limits"] as? [String: Any] {
                func decodeWindow(_ dict: [String: Any], id: String, fallbackLabel: String) -> AIUsageWindow? {
                    guard let used = (dict["used_percent"] as? Double) ?? (dict["used_percent"] as? Int).map(Double.init) else { return nil }
                    let usedInt = max(0, min(100, Int(used.rounded())))
                    let windowMinutes = dict["window_minutes"] as? Int
                    let label: String = {
                        guard let m = windowMinutes else { return fallbackLabel }
                        if m >= 10080 { return L("每周") }
                        if m >= 1440 { return "\(m / 1440)d" }
                        return "\(max(1, m / 60))h"
                    }()
                    var resetsAt: Date?
                    if let epoch = dict["resets_at"] as? Double {
                        resetsAt = Date(timeIntervalSince1970: epoch)
                    } else if let epochInt = dict["resets_at"] as? Int {
                        resetsAt = Date(timeIntervalSince1970: TimeInterval(epochInt))
                    } else if let iso = dict["resets_at"] as? String {
                        resetsAt = isoFrac.date(from: iso) ?? isoPlain.date(from: iso)
                    }
                    return AIUsageWindow(id: id, label: label, usedPercent: usedInt, resetsAt: resetsAt)
                }

                var parsedWindows: [AIUsageWindow] = []
                if let primary = limits["primary"] as? [String: Any],
                   let w = decodeWindow(primary, id: "codex-primary", fallbackLabel: "5h") {
                    parsedWindows.append(w)
                }
                if let secondary = limits["secondary"] as? [String: Any],
                   let w = decodeWindow(secondary, id: "codex-secondary", fallbackLabel: L("每周")) {
                    parsedWindows.append(w)
                }

                if let first = parsedWindows.first {
                    let ts = eventDate ?? Date.distantPast
                    if latestLimit == nil || ts >= latestLimit!.timestamp {
                        latestLimit = RateLimitSample(
                            timestamp: ts,
                            remainingPercent: 100 - first.usedPercent,
                            windowLabel: first.label,
                            resetsAt: first.resetsAt,
                            windows: parsedWindows
                        )
                    }
                }
            }
        }
        return (maxSessionTokens, latestLimit, touchedToday)
    }

    static func parseClaudeJSONL(_ text: String, dayStart: Date) -> (todayTokens: Int, touchedToday: Bool) {
        var tokens = 0
        var touchedToday = false

        let isoFrac = makeISOFormatter(fractional: true)
        let isoPlain = makeISOFormatter(fractional: false)
        for rawLine in text.split(separator: "\n") {
            guard rawLine.contains("\"usage\"") else { continue }
            guard let data = rawLine.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            if let tsStr = obj["timestamp"] as? String, let ts = isoFrac.date(from: tsStr) ?? isoPlain.date(from: tsStr) {
                guard ts >= dayStart else { continue }
                touchedToday = true
            }
            guard let message = obj["message"] as? [String: Any],
                  let usage = message["usage"] as? [String: Any] else { continue }
            let input = usage["input_tokens"] as? Int ?? 0
            let output = usage["output_tokens"] as? Int ?? 0
            let cacheRead = usage["cache_read_input_tokens"] as? Int ?? 0
            let cacheCreate = usage["cache_creation_input_tokens"] as? Int ?? 0
            let sum = input + output + cacheRead + cacheCreate
            if sum > 0 {
                tokens += sum
                touchedToday = true
            }
        }
        return (tokens, touchedToday)
    }

    /// Parses `agy usage --json` output into multi-window quota entries (e.g. Gemini · 每周, Gemini · 5h, Claude/GPT · 每周, Claude/GPT · 5h).
    static func parseAntigravityUsageJSON(_ data: Data) -> [AIUsageWindow] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let command = root["command"] as? [String: Any],
              let cmdData = command["data"] as? [String: Any],
              let groups = cmdData["groups"] as? [[String: Any]] else {
            return []
        }

        let isoFrac = makeISOFormatter(fractional: true)
        let isoPlain = makeISOFormatter(fractional: false)
        var windows: [AIUsageWindow] = []

        for group in groups {
            let rawGroup = (group["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = rawGroup.lowercased()
            let groupLabel: String = {
                if lower.contains("gemini") { return "Gemini" }
                if lower.contains("claude") && lower.contains("gpt") { return "Claude/GPT" }
                return rawGroup.isEmpty ? "Antigravity" : rawGroup
            }()

            guard let buckets = group["buckets"] as? [[String: Any]] else { continue }
            for bucket in buckets {
                guard let remainingFraction = (bucket["remaining_fraction"] as? Double)
                    ?? (bucket["remaining_fraction"] as? Int).map(Double.init) else { continue }
                let clampedRemaining = max(0.0, min(1.0, remainingFraction))
                let usedPercent = max(0, min(100, Int(((1.0 - clampedRemaining) * 100.0).rounded())))

                let rawWindow = (bucket["window"] as? String ?? "").lowercased()
                let winLabel: String = {
                    switch rawWindow {
                    case "weekly": return L("每周")
                    case "5h": return "5h"
                    default: return rawWindow.isEmpty ? "" : rawWindow
                    }
                }()
                let label = winLabel.isEmpty ? groupLabel : "\(groupLabel) · \(winLabel)"
                let id = (bucket["id"] as? String) ?? "\(groupLabel)-\(rawWindow)-\(windows.count)"

                var resetsAt: Date?
                if let resetStr = bucket["reset_time"] as? String {
                    resetsAt = isoFrac.date(from: resetStr) ?? isoPlain.date(from: resetStr)
                }

                windows.append(AIUsageWindow(id: id, label: label, usedPercent: usedPercent, resetsAt: resetsAt))
            }
        }
        return windows
    }

    static func findAgyExecutable() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "\(home)/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
            "/usr/bin/agy"
        ]
        let fm = FileManager.default
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    /// Runs `agy usage --json` off the main thread with a bounded timeout.
    static func fetchAntigravityUsageCLI(timeout: TimeInterval = 15.0) -> [AIUsageWindow]? {
        guard let executable = findAgyExecutable() else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["usage", "--json"]
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extraPath = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        env["PATH"] = env["PATH"].map { "\($0):\(extraPath)" } ?? extraPath
        process.environment = env

        let stdoutPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = FileHandle.nullDevice

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }

        do {
            try process.run()
        } catch {
            return nil
        }

        let waitResult = finished.wait(timeout: .now() + timeout)
        if waitResult == .timedOut {
            process.terminate()
            return nil
        }

        let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        guard process.terminationStatus == 0, !data.isEmpty else { return nil }
        let parsed = parseAntigravityUsageJSON(data)
        return parsed.isEmpty ? nil : parsed
    }

    static func scanAll(
        directories: Directories = .standard,
        now: Date = Date(),
        cache: inout [String: CachedFileSummary]
    ) -> [AIUsageProvider: AIUsageSnapshot] {
        let dayStart = Calendar.current.startOfDay(for: now)
        var result: [AIUsageProvider: AIUsageSnapshot] = [:]
        result[.codex] = scanCodex(in: directories.codexSessions, authFile: directories.codexAuthFile, dayStart: dayStart, now: now, cache: &cache)
        result[.claude] = scanClaude(in: directories.claudeProjects, configFile: directories.claudeConfigFile, dayStart: dayStart, now: now, cache: &cache)
        result[.antigravity] = scanAntigravity(in: directories.antigravityBrain, dayStart: dayStart, now: now)
        result[.grok] = scanGrok(in: directories.grokSessions, authFile: directories.grokAuthFile, dayStart: dayStart, now: now)
        return result
    }

    private static func scanCodex(in dir: URL, authFile: URL, dayStart: Date, now: Date, cache: inout [String: CachedFileSummary]) -> AIUsageSnapshot {
        let account = (try? Data(contentsOf: authFile)).flatMap(parseCodexAccountEmail(from:))
        let files = recentFiles(in: dir, extension: "jsonl", since: dayStart.addingTimeInterval(-3600))
        var totalTokens = 0
        var sessions = 0
        var newestLimit: RateLimitSample?

        for file in files {
            let summary: CachedFileSummary
            if let cached = cache[file.path], cached.mtime == file.mtime, cached.size == file.size {
                summary = cached
            } else if let parsedSummary = autoreleasepool(invoking: { () -> CachedFileSummary? in
                guard let text = try? String(contentsOf: file.url, encoding: .utf8) else { return nil }
                let parsed = parseCodexJSONL(text, dayStart: dayStart)
                return CachedFileSummary(
                    mtime: file.mtime,
                    size: file.size,
                    todayTokens: parsed.todayTokens,
                    latestRateLimit: parsed.rateLimit,
                    touchedToday: parsed.touchedToday
                )
            }) {
                summary = parsedSummary
                cache[file.path] = summary
            } else {
                continue
            }

            totalTokens += summary.todayTokens
            if summary.touchedToday || summary.todayTokens > 0 { sessions += 1 }
            if let limit = summary.latestRateLimit {
                if newestLimit == nil || limit.timestamp >= newestLimit!.timestamp {
                    newestLimit = limit
                }
            }
        }

        return AIUsageSnapshot(
            provider: .codex,
            accountLabel: account,
            windows: newestLimit?.windows ?? [],
            remainingPercent: newestLimit?.remainingPercent,
            windowLabel: newestLimit?.windowLabel,
            resetsAt: newestLimit?.resetsAt,
            todayTokens: totalTokens,
            todaySessions: sessions,
            updatedAt: now
        )
    }

    private static func scanClaude(in dir: URL, configFile: URL, dayStart: Date, now: Date, cache: inout [String: CachedFileSummary]) -> AIUsageSnapshot {
        let account = (try? Data(contentsOf: configFile)).flatMap(parseClaudeAccountEmail(from:))
        let files = recentFiles(in: dir, extension: "jsonl", since: dayStart)
        var totalTokens = 0
        var sessions = 0

        for file in files {
            let summary: CachedFileSummary
            if let cached = cache[file.path], cached.mtime == file.mtime, cached.size == file.size {
                summary = cached
            } else if let parsedSummary = autoreleasepool(invoking: { () -> CachedFileSummary? in
                guard let text = try? String(contentsOf: file.url, encoding: .utf8) else { return nil }
                let parsed = parseClaudeJSONL(text, dayStart: dayStart)
                return CachedFileSummary(
                    mtime: file.mtime,
                    size: file.size,
                    todayTokens: parsed.todayTokens,
                    latestRateLimit: nil,
                    touchedToday: parsed.touchedToday
                )
            }) {
                summary = parsedSummary
                cache[file.path] = summary
            } else {
                continue
            }

            totalTokens += summary.todayTokens
            if summary.touchedToday || summary.todayTokens > 0 { sessions += 1 }
        }

        return AIUsageSnapshot(
            provider: .claude,
            accountLabel: account,
            remainingPercent: nil,
            windowLabel: nil,
            resetsAt: nil,
            todayTokens: totalTokens,
            todaySessions: sessions,
            updatedAt: now
        )
    }

    private static func scanAntigravity(in dir: URL, dayStart: Date, now: Date) -> AIUsageSnapshot {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return .empty(for: .antigravity, at: now)
        }
        var sessions = 0
        for entry in entries {
            guard let values = try? entry.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey]),
                  values.isDirectory == true,
                  let mod = values.contentModificationDate,
                  mod >= dayStart else { continue }
            sessions += 1
        }
        return AIUsageSnapshot(
            provider: .antigravity,
            remainingPercent: nil,
            windowLabel: nil,
            resetsAt: nil,
            todayTokens: 0,
            todaySessions: sessions,
            updatedAt: now
        )
    }

    private static func scanGrok(in dir: URL, authFile: URL, dayStart: Date, now: Date) -> AIUsageSnapshot {
        let account = (try? Data(contentsOf: authFile)).flatMap(parseGrokAccountEmail(from:))
        let files = recentFiles(in: dir, extension: "jsonl", since: dayStart)
        return AIUsageSnapshot(
            provider: .grok,
            accountLabel: account,
            remainingPercent: nil,
            windowLabel: nil,
            resetsAt: nil,
            todayTokens: 0,
            todaySessions: files.count,
            updatedAt: now
        )
    }

    private struct FileMeta {
        let url: URL
        let path: String
        let mtime: TimeInterval
        let size: UInt64
    }

    private static func recentFiles(in dir: URL, extension ext: String, since cutoff: Date) -> [FileMeta] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dir.path),
              let enumerator = fm.enumerator(
                at: dir,
                includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
              ) else {
            return []
        }
        var out: [FileMeta] = []
        for case let url as URL in enumerator {
            guard url.pathExtension == ext,
                  let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]),
                  values.isRegularFile == true,
                  let mod = values.contentModificationDate,
                  mod >= cutoff else { continue }
            let size = UInt64(max(0, values.fileSize ?? 0))
            // Skip unexpectedly huge log files (> 32MB) to stay fast
            guard size <= 32 * 1024 * 1024 else { continue }
            out.append(FileMeta(url: url, path: url.path, mtime: mod.timeIntervalSince1970, size: size))
        }
        return out
    }

    private static func makeISOFormatter(fractional: Bool) -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = fractional ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
        return f
    }
}
