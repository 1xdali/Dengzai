import AppKit
import Foundation
import Combine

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
    static func fetchAntigravityUsageCLI(timeout: TimeInterval = 8.0) -> [AIUsageWindow]? {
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

enum AntigravityAuthPhase: Equatable, Sendable {
    case idle
    case starting
    case waitingForCode(URL)
    case verifying
    case failed(String)
}

enum AntigravityAuthURLValidator {
    static let callbackPrefix = "https://antigravity.google/oauth-callback"
    private static let authPaths: Set<String> = ["/o/oauth2/auth", "/o/oauth2/v2/auth"]

    /// Validates Google's OAuth sign-in URL printed by `agy acp --login`.
    static func validLoginURL(from line: String) -> URL? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.count <= 16_384,
              trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              let components = URLComponents(string: trimmed),
              components.scheme == "https",
              components.host == "accounts.google.com",
              authPaths.contains(components.path),
              components.user == nil,
              components.password == nil,
              components.fragment == nil,
              let items = components.queryItems else {
            return nil
        }
        func singleParam(_ name: String) -> String? {
            let matches = items.filter { $0.name == name }
            return matches.count == 1 ? matches[0].value : nil
        }
        guard singleParam("response_type") == "code",
              singleParam("redirect_uri") == callbackPrefix,
              let state = singleParam("state"),
              !state.isEmpty, state.count <= 512,
              let url = components.url else {
            return nil
        }
        return url
    }

    /// Validates either a bare authorization code or the full callback URL pasted by the user.
    static func validAnswer(from pasted: String) -> String? {
        let trimmed = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 16_384 else { return nil }
        guard !trimmed.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) else {
            return nil
        }
        if let components = URLComponents(string: trimmed), components.scheme != nil {
            let base = "\(components.scheme ?? "")://\(components.host ?? "")\(components.path)"
            let hasCode = components.queryItems?.contains(where: { $0.name == "code" && !($0.value ?? "").isEmpty }) == true
            return base == callbackPrefix && hasCode ? trimmed : nil
        }
        return trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil ? trimmed : nil
    }
}

@MainActor
final class AIUsageStore: ObservableObject {
    static let shared = AIUsageStore()

    @Published private(set) var snapshots: [AIUsageProvider: AIUsageSnapshot] = Dictionary(
        uniqueKeysWithValues: AIUsageProvider.allCases.map { ($0, .empty(for: $0)) }
    )
    @Published var selectedProvider: AIUsageProvider {
        didSet { defaults.set(selectedProvider.rawValue, forKey: "selectedProvider") }
    }
    @Published var enabledProviders: [AIUsageProvider] {
        didSet {
            let clean = enabledProviders.isEmpty ? AIUsageProvider.allCases : enabledProviders
            if clean != enabledProviders { enabledProviders = clean; return }
            defaults.set(clean.map(\.rawValue), forKey: "enabledProviders")
            if !clean.contains(selectedProvider), let first = clean.first {
                selectedProvider = first
            }
        }
    }
    @Published private(set) var signedInProviders: Set<AIUsageProvider>
    @Published var displayMode: AIUsageDisplayMode {
        didSet { defaults.set(displayMode.rawValue, forKey: "displayMode") }
    }
    @Published var preferredWindow: AIUsageWindowPreference {
        didSet { defaults.set(preferredWindow.rawValue, forKey: "preferredWindow") }
    }
    @Published private(set) var isRefreshing = false
    @Published private(set) var antigravityAuthPhase: AntigravityAuthPhase = .idle

    private let defaults: UserDefaults
    private let directories: AIUsageLocalScanner.Directories
    private var pollTask: Task<Void, Never>?
    private var remoteFetchTask: Task<Void, Never>?
    private var agyAuthProcess: Process?
    private var agyAuthStdin: Pipe?
    private var agyAuthOutputBuffer = ""
    private var scanCache: [String: AIUsageLocalScanner.CachedFileSummary] = [:]
    private var cachedRemoteWindows: [AIUsageProvider: [AIUsageWindow]] = [:]
    private var lastRemoteFetchAt: Date?

    init(
        defaults: UserDefaults = UserDefaults(suiteName: "local.dali.dengzai.AIUsage")!,
        directories: AIUsageLocalScanner.Directories = .standard
    ) {
        self.defaults = defaults
        self.directories = directories
        let savedEnabled = (defaults.stringArray(forKey: "enabledProviders") ?? [])
            .compactMap(AIUsageProvider.init(rawValue:))
        let initialEnabled = savedEnabled.isEmpty ? AIUsageProvider.allCases : savedEnabled
        self.enabledProviders = initialEnabled
        let savedSelected = defaults.string(forKey: "selectedProvider").flatMap(AIUsageProvider.init(rawValue:))
        self.selectedProvider = savedSelected.flatMap { initialEnabled.contains($0) ? $0 : nil } ?? initialEnabled[0]
        let savedSignedIn = (defaults.stringArray(forKey: "signedInProviders") ?? [])
            .compactMap(AIUsageProvider.init(rawValue:))
        self.signedInProviders = Set(savedSignedIn)
        self.displayMode = defaults.string(forKey: "displayMode").flatMap(AIUsageDisplayMode.init(rawValue:)) ?? .used
        self.preferredWindow = defaults.string(forKey: "preferredWindow").flatMap(AIUsageWindowPreference.init(rawValue:)) ?? .fiveHour
    }

    func toggleDisplayMode() {
        displayMode = displayMode == .used ? .remaining : .used
    }

    func togglePreferredWindow() {
        preferredWindow = preferredWindow == .fiveHour ? .weekly : .fiveHour
    }

    func markSignedIn(_ provider: AIUsageProvider, signedIn: Bool) {
        if signedIn {
            signedInProviders.insert(provider)
        } else {
            signedInProviders.remove(provider)
        }
        defaults.set(signedInProviders.map(\.rawValue).sorted(), forKey: "signedInProviders")
        if signedIn { refresh() }
    }

    func isSignedIn(_ provider: AIUsageProvider) -> Bool {
        signedInProviders.contains(provider)
    }

    func snapshot(for provider: AIUsageProvider) -> AIUsageSnapshot {
        snapshots[provider] ?? .empty(for: provider)
    }

    func cycleSelectedProvider() {
        let list = enabledProviders.isEmpty ? AIUsageProvider.allCases : enabledProviders
        guard let idx = list.firstIndex(of: selectedProvider) else {
            selectedProvider = list[0]
            return
        }
        selectedProvider = list[(idx + 1) % list.count]
    }

    func toggleProvider(_ provider: AIUsageProvider) {
        if enabledProviders.contains(provider) {
            guard enabledProviders.count > 1 else { return }
            enabledProviders.removeAll { $0 == provider }
        } else {
            var next = enabledProviders + [provider]
            next.sort { AIUsageProvider.allCases.firstIndex(of: $0)! < AIUsageProvider.allCases.firstIndex(of: $1)! }
            enabledProviders = next
        }
    }

    private var started = false
    private(set) var awaySuspended = false

    func start() {
        started = true
        guard !awaySuspended, pollTask == nil else { return }
        startPollingLoop()
    }

    func stop() {
        started = false
        stopPollingLoop()
    }

    func setAwaySuspended(_ suspended: Bool) {
        guard awaySuspended != suspended else { return }
        awaySuspended = suspended
        if suspended {
            stopPollingLoop()
        } else if started {
            startPollingLoop()
        }
    }

    private func startPollingLoop() {
        guard pollTask == nil else { return }
        refresh()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 30_000_000_000) } catch { return }
                guard let self, !Task.isCancelled, !self.awaySuspended else { return }
                self.refresh()
            }
        }
    }

    private func stopPollingLoop() {
        pollTask?.cancel()
        pollTask = nil
        remoteFetchTask?.cancel()
        remoteFetchTask = nil
    }

    func refresh(force: Bool = false) {
        guard !isRefreshing else { return }
        isRefreshing = true
        let dirs = directories
        let existingCache = scanCache
        let existingRemote = cachedRemoteWindows
        Task.detached(priority: .utility) {
            var nextCache = existingCache
            var updated = AIUsageLocalScanner.scanAll(directories: dirs, cache: &nextCache)
            for (provider, remoteWindows) in existingRemote where !remoteWindows.isEmpty {
                if var snap = updated[provider] {
                    snap.windows = remoteWindows
                    if let first = remoteWindows.first {
                        snap.remainingPercent = max(0, min(100, 100 - first.usedPercent))
                        snap.windowLabel = first.label
                        snap.resetsAt = first.resetsAt
                    }
                    updated[provider] = snap
                }
            }
            let finalCache = nextCache
            let finalUpdated = updated
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.scanCache = finalCache
                if self.snapshots != finalUpdated {
                    self.snapshots = finalUpdated
                }
                self.isRefreshing = false
                self.maybeRefreshRemoteUsage(force: force)
            }
        }
    }

    private func maybeRefreshRemoteUsage(force: Bool) {
        guard remoteFetchTask == nil else { return }
        if !force, let last = lastRemoteFetchAt, Date().timeIntervalSince(last) < 60 {
            return
        }
        lastRemoteFetchAt = Date()
        let dirs = directories
        remoteFetchTask = Task.detached(priority: .utility) {
            async let codexTask = AIUsageRemoteClient.fetchCodexUsage(authFile: dirs.codexAuthFile)
            async let claudeTask = AIUsageRemoteClient.fetchClaudeUsage(credentialsFile: dirs.claudeCredentialsFile)
            async let grokTask = AIUsageRemoteClient.fetchGrokUsage(authFile: dirs.grokAuthFile)
            let agyWindows = AIUsageLocalScanner.fetchAntigravityUsageCLI()

            let (codexWindows, claudeWindows, grokWindows) = await (codexTask, claudeTask, grokTask)
            var fetched: [AIUsageProvider: [AIUsageWindow]] = [:]
            if let codexWindows, !codexWindows.isEmpty { fetched[.codex] = codexWindows }
            if let claudeWindows, !claudeWindows.isEmpty { fetched[.claude] = claudeWindows }
            if let grokWindows, !grokWindows.isEmpty { fetched[.grok] = grokWindows }
            if let agyWindows, !agyWindows.isEmpty { fetched[.antigravity] = agyWindows }
            let finalFetched = fetched

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.remoteFetchTask = nil
                guard !finalFetched.isEmpty else { return }
                let now = Date()
                for (provider, windows) in finalFetched {
                    self.cachedRemoteWindows[provider] = windows
                    var snap = self.snapshots[provider] ?? .empty(for: provider, at: now)
                    snap.windows = windows
                    if let first = windows.first {
                        snap.remainingPercent = max(0, min(100, 100 - first.usedPercent))
                        snap.windowLabel = first.label
                        snap.resetsAt = first.resetsAt
                    }
                    snap.updatedAt = now
                    self.snapshots[provider] = snap
                }
            }
        }
    }

    // MARK: - Antigravity `agy acp --login` Authorization Code Flow

    func startAntigravitySignIn() {
        cancelAntigravitySignIn()
        guard let executable = AIUsageLocalScanner.findAgyExecutable() else {
            antigravityAuthPhase = .failed(L("未找到 agy CLI，请先安装 Antigravity CLI"))
            return
        }

        antigravityAuthPhase = .starting
        agyAuthOutputBuffer = ""

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["acp", "--login"]
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extraPath = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        env["PATH"] = env["PATH"].map { "\($0):\(extraPath)" } ?? extraPath
        process.environment = env

        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        agyAuthProcess = process
        agyAuthStdin = stdinPipe

        let handleChunk: @Sendable (Data) -> Void = { [weak self] data in
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            Task { @MainActor [weak self] in
                guard let self, self.agyAuthProcess === process else { return }
                self.agyAuthOutputBuffer += text
                for line in self.agyAuthOutputBuffer.components(separatedBy: .newlines) {
                    if let url = AntigravityAuthURLValidator.validLoginURL(from: line) {
                        if case .starting = self.antigravityAuthPhase {
                            self.antigravityAuthPhase = .waitingForCode(url)
                            NSWorkspace.shared.open(url)
                        }
                        break
                    }
                }
            }
        }

        stdoutPipe.fileHandleForReading.readabilityHandler = { fh in
            let data = fh.availableData
            if data.isEmpty { fh.readabilityHandler = nil } else { handleChunk(data) }
        }
        stderrPipe.fileHandleForReading.readabilityHandler = { fh in
            let data = fh.availableData
            if data.isEmpty { fh.readabilityHandler = nil } else { handleChunk(data) }
        }

        process.terminationHandler = { proc in
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil
            let status = proc.terminationStatus
            Task { @MainActor [weak self] in
                guard let self, self.agyAuthProcess === proc else { return }
                self.agyAuthProcess = nil
                self.agyAuthStdin = nil
                if status == 0 {
                    self.antigravityAuthPhase = .idle
                    self.refresh(force: true)
                } else {
                    self.antigravityAuthPhase = .failed(L("授权未完成或授权码无效，请重试"))
                }
            }
        }

        do {
            try process.run()
        } catch {
            agyAuthProcess = nil
            agyAuthStdin = nil
            antigravityAuthPhase = .failed(L("无法启动 agy 登录进程"))
        }
    }

    func submitAntigravityAuthCode(_ rawCode: String) {
        guard let answer = AntigravityAuthURLValidator.validAnswer(from: rawCode) else {
            antigravityAuthPhase = .failed(L("请输入有效的授权码或回调链接"))
            return
        }
        guard let stdinPipe = agyAuthStdin, agyAuthProcess?.isRunning == true else {
            antigravityAuthPhase = .failed(L("授权会话已超时，请重新开始"))
            return
        }
        antigravityAuthPhase = .verifying
        if let data = "\(answer)\n".data(using: .utf8) {
            stdinPipe.fileHandleForWriting.write(data)
            try? stdinPipe.fileHandleForWriting.close()
        }
    }

    func cancelAntigravitySignIn() {
        if let proc = agyAuthProcess, proc.isRunning {
            proc.terminate()
        }
        agyAuthProcess = nil
        agyAuthStdin = nil
        agyAuthOutputBuffer = ""
        if antigravityAuthPhase != .idle {
            antigravityAuthPhase = .idle
        }
    }
}
