import AppKit
import ApplicationServices

/// Run in a disposable, Sparkle-enabled app bundle against a signed test feed.
@main struct AppUpdateSettingsProbe {
    @MainActor static func main() throws {
        let bundle = Bundle.main
        let directory = bundle.bundleURL.deletingLastPathComponent()
        if bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String == "2" {
            try Data("2".utf8).write(to: directory.appendingPathComponent("relaunched"))
            return
        }
        let application = NSApplication.shared
        application.setActivationPolicy(.regular)
        Task { @MainActor in
            do { try await exercise(application, directory: directory) }
            catch { fatalError("Update probe failed: \(error)") }
        }
        // Sparkle quits through AppKit; the app must be receiving native events.
        application.run()
    }

    @MainActor private static func exercise(_ application: NSApplication, directory: URL) async throws {
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let settings = PreferencesController(
            store: NoteStore(directory: directory.appendingPathComponent("notes")), model: ClockModel(), market: nil, frameAutosaveName: nil
        )
        settings.show(page: .general)
        guard let window = application.windows.first(where: { $0.title == "灯仔设置" }) else { fatalError("Missing settings window") }
        let frame = window.frame
        precondition(frame.width == 800 && frame.height == 620)
        precondition(!window.styleMask.contains(.resizable), "Settings is resizable")
        precondition(window.standardWindowButton(.zoomButton)?.isEnabled != true)
        window.performZoom(nil)
        precondition(frame == window.frame)
        settings.show(page: .plugins)
        settings.show(page: .general)
        precondition(frame == window.frame)

        func attribute(_ object: NSObject, _ name: String) -> Any? {
            object.responds(to: NSSelectorFromString(name)) ? object.value(forKey: name) : nil
        }
        func nodes(_ object: NSObject) -> [NSObject] {
            [object] + ((attribute(object, "accessibilityChildren") as? [NSObject]) ?? []).flatMap(nodes)
        }
        func label(_ object: NSObject) -> String {
            (attribute(object,"accessibilityLabel") as? String) ?? (attribute(object,"accessibilityTitle") as? String) ?? ""
        }
        func wait(_ description: String, _ condition: () -> Bool) async throws {
            let deadline = Date().addingTimeInterval(15)
            while !condition() && Date() < deadline {
                try await Task.sleep(for: .milliseconds(30)); window.displayIfNeeded()
            }
            precondition(condition(), "Missing \(description); state: \(AppUpdates.shared.state); labels: \(nodes(window).map(label))")
        }
        func press(_ text: String, in target: NSWindow? = nil) async throws {
            let find = { nodes(target ?? window).first { attribute($0, "accessibilityRole") as? String == "AXButton" && label($0) == text } }
            try await wait(text) { find() != nil }
            let button = find()!, selector = NSSelectorFromString("accessibilityPerformPress")
            typealias Press = @convention(c) (AnyObject, Selector) -> Bool
            precondition(unsafeBitCast(button.method(for: selector), to: Press.self)(button, selector))
        }
        func containsText(_ text: String) -> Bool {
            nodes(window).contains { label($0) == text || attribute($0, "accessibilityValue") as? String == text }
        }
        try await wait("application icons in General") { containsText("应用图标") }
        precondition(!containsText("检查更新") && !containsText("查看新手引导") && !containsText("感谢开源"))
        try await wait("version under About in the sidebar") {
            nodes(window).contains { label($0) == "关于灯仔" && attribute($0,"accessibilityValue") as? String == "版本 1.0.0" }
        }
        try await wait("background update badge") { containsText("有新版本") && AppUpdates.shared.state == .available("1.0.1") }
        try await press("关于灯仔")
        try await wait("version and guide in About") {
            settings.selectedPage == .about && containsText("版本 1.0.0") && containsText("查看新手引导")
        }
        precondition(!containsText("应用图标") && window.frame == frame)
        try await press("Glint")
        try await wait("license sheet") { window.attachedSheet != nil }
        let sheet = window.attachedSheet!
        try await wait("MIT notice") {
            nodes(sheet).contains {
                (attribute($0,"accessibilityValue") as? String)?.contains("MIT License") == true || label($0).contains("MIT License")
            }
        }
        try await press("完成", in: sheet)
        try await wait("license closed") { window.attachedSheet == nil }
        print("PASS: versioned footer opens About with compact credits and readable licenses; application icons stay in General")
        let updates = AppUpdates.shared
        try await press("下载更新")
        try await wait("download progress") { updates.state == .downloading && updates.progress.map { $0 > 0 && $0 < 1 } == true }
        try await wait("ready to restart with sidebar badge") { updates.state == .ready && containsText("等待重启更新") }
        precondition(application.windows.filter(\.isVisible) == [window], "An updater window appeared")
        settings.dismiss()
        try await wait("settings closed") { !settings.isVisible }
        settings.show(page: .general)
        try await press("关于灯仔")
        precondition(window.frame == frame && updates.state == .ready)
        FileHandle.standardOutput.write(Data("PASS: fixed settings window; inline check, download progress and restart action; no Sparkle window\n".utf8))
        try await press("重启更新")
        try await Task.sleep(for: .seconds(15))
        fatalError("Sparkle did not quit the old fixture")
    }
}
