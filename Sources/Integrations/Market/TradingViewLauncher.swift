import AppKit

@MainActor enum TradingViewLauncher {
    static let bundleID = "com.tradingview.tradingviewapp.desktop"

    static func open() async -> String? {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first { !$0.isTerminated }
        guard let appURL = running?.bundleURL
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            ?? fallbackInstalledURL()
        else {
            return L("未找到 TradingView 桌面版")
        }

        running?.unhide()
        if await launchViaOpen(at: appURL) {
            return nil
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.createsNewApplicationInstance = false
        var cleanEnv = ProcessInfo.processInfo.environment
        cleanEnv.removeValue(forKey: "ELECTRON_RUN_AS_NODE")
        configuration.environment = cleanEnv
        do {
            let application = try await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
            application.unhide()
            if #available(macOS 14, *) {
                _ = application.activate(options: [.activateAllWindows])
            } else {
                _ = application.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
            }
            return nil
        } catch {
            return L("无法打开 TradingView，请重试")
        }
    }

    private static func fallbackInstalledURL() -> URL? {
        let candidates = [
            URL(fileURLWithPath: "/Applications/TradingView.app"),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/TradingView.app")
        ]
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    private static func launchViaOpen(at appURL: URL) async -> Bool {
        await withCheckedContinuation { continuation in
            let opener = Process()
            opener.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            opener.arguments = ["-a", appURL.path]
            var env = ProcessInfo.processInfo.environment
            env.removeValue(forKey: "ELECTRON_RUN_AS_NODE")
            opener.environment = env
            opener.terminationHandler = { process in
                continuation.resume(returning: process.terminationStatus == 0)
            }
            do {
                try opener.run()
            } catch {
                continuation.resume(returning: false)
            }
        }
    }
}
