import AppKit

/// Open/reopen the desktop app, then explicitly make it the foreground app.
/// No chart arguments, clipboard changes or extra application instances.
@MainActor enum TradingViewLauncher {
    static let bundleID = "com.tradingview.tradingviewapp.desktop"
    static func open() async -> String? {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
        guard let appURL = running?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return "未找到 TradingView 桌面版"
        }
        running?.unhide()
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
            if !activated {
                return "无法将 TradingView 切到前台，请重试"
            }
            return nil
        } catch { return "无法打开 TradingView，请重试" }
    }
}
