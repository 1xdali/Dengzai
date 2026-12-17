import AppKit
import Foundation
import Combine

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
