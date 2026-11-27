import AppKit

/// Open/reopen the desktop app, then explicitly make it the foreground app.
/// No chart arguments, clipboard changes or extra application instances.
@MainActor enum TradingViewLauncher {
    static let bundleID = "com.tradingview.tradingviewapp.desktop"
    static func open() async -> String? {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first { !$0.isTerminated }
        guard let appURL = running?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return L("未找到 TradingView 桌面版")
        }
        guard let running else { return await launch(at: appURL) }
        running.unhide()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.createsNewApplicationInstance = false
        do {
            // Reopen also lets TradingView restore its existing window when it
            // was minimized; activation alone can leave its Dock icon active.
            let application = try await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
            application.unhide()
            let activated: Bool
            if #available(macOS 14, *) { activated = application.activate(options: [.activateAllWindows]) }
            else { activated = application.activate(options: [.activateAllWindows, .activateIgnoringOtherApps]) }
            if activated && !application.isTerminated { return nil }
        } catch {}
        return await launch(at: appURL)
    }

    private static func launch(at appURL: URL) async -> String? {
        await withCheckedContinuation { continuation in
            let opener = Process()
            opener.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            opener.arguments = ["-a", appURL.path]
            opener.terminationHandler = { process in
                continuation.resume(returning: process.terminationStatus == 0 ? nil : L("无法打开 TradingView，请重试"))
            }
            do { try opener.run() }
            catch { continuation.resume(returning: L("无法打开 TradingView，请重试")) }
        }
    }
}
