import Combine
import Foundation
#if canImport(Sparkle)
import Sparkle
#endif

@MainActor final class AppUpdates: NSObject, ObservableObject {
    enum State: Equatable {
        case idle, checking, current, available(String), downloading, preparing, ready, restarting, retryRestart, failure(String)
    }

    static let shared = AppUpdates()
    static let automaticCheckKey = "automaticallyChecksForDengzaiUpdates"
    @Published private(set) var state: State = .idle
    @Published private(set) var progress: Double?
    @Published private(set) var isProbing = false

    enum Badge: Equatable {
        case available, restart
        var text: String { self == .available ? L("有新版本") : L("等待重启更新") }
        var symbol: String { self == .available ? "arrow.down.circle.fill" : "arrow.clockwise.circle.fill" }
    }

    let isEnabled: Bool
    #if canImport(Sparkle)
    private var updater: SPUUpdater?
    private var choice: ((SPUUserUpdateChoice) -> Void)?
    private var retryTermination: (() -> Void)?
    private var retryTask: Task<Void, Never>?
    private var didProbe = false
    private var probedVersion: String?
    private var downloadAfterCheck = false
    private var expectedBytes: UInt64 = 0
    private var receivedBytes: UInt64 = 0
    #endif

    override private init() {
        #if canImport(Sparkle)
        isEnabled = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil
        #else
        isEnabled = false
        #endif
        super.init()
    }

    func probeOnce() {
        #if canImport(Sparkle)
        guard isEnabled, UserDefaults.standard.object(forKey: Self.automaticCheckKey) as? Bool != false,
              !didProbe, state == .idle else { return }
        didProbe = true
        guard let updater = try? startUpdater(), !updater.sessionInProgress else { return }
        isProbing = true
        updater.checkForUpdateInformation()
        #endif
    }

    func check() {
        #if canImport(Sparkle)
        guard isEnabled, !isProbing, state == .idle || state == .current || isFailure else { return }
        runInteractiveCheck()
        #endif
    }

    func download() {
        #if canImport(Sparkle)
        guard case .available = state else { return }
        if let choice {
            self.choice = nil
            state = .downloading
            choice(.install)
        } else {
            // A silent check only discovers the version. Sparkle rechecks before actually downloading.
            runInteractiveCheck(downloadIfFound: true)
        }
        #endif
    }

    #if canImport(Sparkle)
    private func startUpdater() throws -> SPUUpdater {
        if let updater { return updater }
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: self)
        try updater.start()
        updater.automaticallyChecksForUpdates = false
        self.updater = updater
        return updater
    }

    private func runInteractiveCheck(downloadIfFound: Bool = false) {
        do {
            let updater = try startUpdater()
            guard updater.canCheckForUpdates else { return }
            downloadAfterCheck = downloadIfFound
            state = .checking
            updater.checkForUpdates()
        } catch { state = .failure(L("无法启动更新，请重试。")) }
    }
    #endif

    func restart() {
        #if canImport(Sparkle)
        if state == .ready, let choice {
            self.choice = nil
            state = .restarting
            choice(.install)
        } else if state == .retryRestart, let retryTermination {
            state = .restarting
            retryTermination()
            offerRestartRetry()
        }
        #endif
    }

    private var isFailure: Bool { if case .failure = state { return true }; return false }
}

extension AppUpdates.State {
    var badge: AppUpdates.Badge? {
        switch self {
        case .available: return .available
        case .ready, .retryRestart: return .restart
        default: return nil
        }
    }
}

#if canImport(Sparkle)
extension AppUpdates: SPUUpdaterDelegate {
    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        if isProbing && !item.isInformationOnlyUpdate { probedVersion = item.displayVersionString }
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        guard isProbing else { return }
        // Let Sparkle finish tearing down the probe before exposing the download button.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let probedVersion = self.probedVersion, error == nil { self.state = .available(probedVersion) }
            self.probedVersion = nil
            self.isProbing = false
        }
    }

    func updater(_ updater: SPUUpdater, shouldDownloadReleaseNotesForUpdate item: SUAppcastItem) -> Bool { false }
}

extension AppUpdates: SPUUserDriver {
    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        state = .checking
    }

    func showUpdateFound(with item: SUAppcastItem, state updateState: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        if item.isInformationOnlyUpdate {
            state = .failure(L("该版本无法在应用内安装。"))
            reply(.dismiss)
            return
        }
        choice = reply
        let shouldDownload = downloadAfterCheck
        downloadAfterCheck = false
        state = updateState.stage == .installing ? .ready : .available(item.displayVersionString)
        if shouldDownload && updateState.stage != .installing { download() }
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}

    func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
        let reason = (error as NSError).userInfo[SPUNoUpdateFoundReasonKey] as? NSNumber
        switch reason?.intValue {
        case Int(SPUNoUpdateFoundReason.systemIsTooOld.rawValue), Int(SPUNoUpdateFoundReason.systemIsTooNew.rawValue),
             Int(SPUNoUpdateFoundReason.hardwareDoesNotSupportARM64.rawValue):
            state = .failure(L("暂无适用于这台 Mac 的新版。"))
        default:
            state = .current
        }
        acknowledgement()
    }

    func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
        NSLog("灯仔更新失败：%@", String(describing: error))
        state = .failure(L("更新失败，请重试。"))
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        expectedBytes = 0
        receivedBytes = 0
        progress = nil
        state = .downloading
    }

    func showDownloadDidReceiveExpectedContentLength(_ length: UInt64) {
        expectedBytes = length
        updateProgress()
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        let (total, overflow) = receivedBytes.addingReportingOverflow(length)
        receivedBytes = overflow ? .max : total
        updateProgress()
    }

    private func updateProgress() {
        let fraction = expectedBytes > 0 ? Double(min(receivedBytes, expectedBytes)) / Double(expectedBytes) : nil
        // Publish percentage changes rather than updating the view for every network chunk.
        let rounded = fraction.map { ($0 * 100).rounded(.down) / 100 }
        if progress != rounded { progress = rounded }
    }

    func showDownloadDidStartExtractingUpdate() {
        progress = nil
        state = .preparing
    }

    func showExtractionReceivedProgress(_ progress: Double) {}

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        choice = reply
        state = .ready
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        state = .restarting
        if applicationTerminated {
            retryTask?.cancel()
            retryTermination = nil
        } else {
            retryTermination = retryTerminatingApplication
            offerRestartRetry()
        }
    }

    private func offerRestartRetry() {
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, let self, state == .restarting else { return }
            state = .retryRestart
        }
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        state = .current
        acknowledgement()
    }

    func dismissUpdateInstallation() {
        choice = nil
        downloadAfterCheck = false
        retryTask?.cancel()
        retryTermination = nil
        progress = nil
        if state != .current && !isFailure { state = .idle }
    }
}
#endif
