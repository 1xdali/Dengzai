import AppKit
import ApplicationServices
import Darwin
import WebKit

@main
@MainActor
final class FitnessCollectionPreview: NSObject, NSApplicationDelegate {
    private struct ProbeError: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    private static let samples: [(id: String, title: String, areas: Set<FitnessBodyArea>)] = [
        ("7712004351228775714", "腋下与肩背拉伸", [.shoulders, .back]),
        ("7711876554741621681", "深蹲基本功", [.hips, .legs]),
        ("7712703472819217314", "下肢力量与稳定", [.hips, .legs, .core]),
        ("7701547761258937331", "下肢与背部力量训练", [.legs, .back]),
        ("7703942029289867110", "臀腿训练记录", [.hips, .legs])
    ]
    private static let shareText = "复制打开抖音，看看【叔贵的作品】拉伸腋下 脊柱健康 https://v.douyin.com/VVrMOs41T1c/ 11/28"
    private let controller = FitnessWindow.shared
    private let root = DengzaiData.current.directory(.fitnessCollection)
    private var settings: PreferencesController?
    private var frameProgress = [String: (time: Double, frames: Int, muted: Bool)]()
    private var retired: (String, WKWebView)?

    static func main() {
        setbuf(stdout, nil)
        let app = NSApplication.shared
        let delegate = FitnessCollectionPreview()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()),
            "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let plugins = PluginManager.shared
        plugins.registerRemoval(for: .fitnessCollection) { await FitnessWindow.shared.unload() }
        makeMenu()
        Task {
            do {
                try await wait("plugin catalog") { !plugins.scanning }
                if CommandLine.arguments.contains("--verify") {
                    try await verify(plugins)
                    NSApp.terminate(nil)
                } else if CommandLine.arguments.contains("--check-relaunch") {
                    try checkRelaunch(plugins)
                    NSApp.terminate(nil)
                } else {
                    try await installIfNeeded(plugins)
                    let library = FitnessLibrary(root: root)
                    if !FileManager.default.fileExists(atPath: root.appendingPathComponent("collection.json").path) {
                        try seed(library)
                        library.toggleTraining(Self.samples[0].id, on: .now)
                    }
                    controller.show()
                }
            } catch {
                FileHandle.standardError.write(Data("FAIL: \(error.localizedDescription)\n".utf8))
                exit(1)
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { openFitness() }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        controller.collapse()
        return .terminateNow
    }

    private func makeMenu() {
        let main = NSMenu()
        let anchor = NSMenuItem()
        let menu = NSMenu()
        menu.addItem(withTitle: "打开健身收藏", action: #selector(openFitness), keyEquivalent: "o").target = self
        menu.addItem(withTitle: "设置", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出健身收藏预览", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        anchor.submenu = menu
        main.addItem(anchor)
        NSApp.mainMenu = main
    }

    @objc private func openFitness() {
        if PluginManager.shared.isInstalled(.fitnessCollection) { controller.show() } else { openSettings() }
    }

    @objc private func openSettings() {
        if settings == nil {
            settings = PreferencesController(store: NoteStore(directory: DengzaiData.current.directory(.drafts), readToken: { "" }),
                                             model: ClockModel(), market: nil, frameAutosaveName: nil)
        }
        settings?.show(page: .plugins)
    }

    private func installIfNeeded(_ plugins: PluginManager) async throws {
        guard let listing = plugins.catalog.first(where: { $0.id == FeaturePluginID.fitnessCollection.rawValue }) else {
            throw ProbeError("bundled fitness package missing")
        }
        if !plugins.isInstalled(.fitnessCollection) { await plugins.install(listing) }
        try require(plugins.isInstalled(.fitnessCollection), "signed fitness installation")
    }

    private func seed(_ library: FitnessLibrary, skipFirst: Bool = false) throws {
        let origin = library.video(Self.samples[0].id)?.addedAt ?? Date.now
        for (index, sample) in Self.samples.enumerated() where !skipFirst || index > 0 {
            if library.video(sample.id) == nil {
                try require(library.add(sample.id, title: sample.title, areas: sample.areas,
                                        now: origin.addingTimeInterval(-Double(index))), "seed \(sample.id)")
            }
        }
    }

    private func verify(_ plugins: PluginManager) async throws {
        try require(!plugins.isInstalled(.fitnessCollection), "fresh plugin is disabled")
        try await installIfNeeded(plugins)
        openSettings()
        guard let settings, let settingsWindow = NSApp.windows.first(where: { $0.title == L("灯仔设置") }) else {
            throw ProbeError("settings window")
        }
        try await press("健身收藏", window: settingsWindow)
        try await wait("fitness settings page") { settings.selectedPage == .fitnessCollection }
        try await press("打开", window: settingsWindow)
        guard let window = controller.window, let session = controller.session else { throw ProbeError("plugin window") }
        settings.dismiss()
        window.appearance = NSAppearance(named: .aqua)
        try await wait("empty page") { labels(window).contains("还没有可推荐的视频") }
        try await press("添加", window: window)
        try await capture("08-添加-粘贴", window: window)
        session.share = "https://www.douyin.com.example.org/video/7712004351228775714"
        try await press("解析链接", window: window)
        try await wait("lookalike rejection") { session.feedback != nil && !session.resolving }
        try require(session.pendingID == nil && session.share.contains("example.org"), "invalid link preserved")
        session.share = "https://www.douyin.com/video/1"
        try await press("解析链接", window: window)
        try await wait("unavailable submission", seconds: 26) { session.feedback?.contains("无法解析") == true && !session.resolving }
        try require(session.pendingID == nil && session.share.hasSuffix("/1"), "invalid public video link preserved")
        session.share = Self.shareText
        try await press("解析链接", window: window)
        try await wait("Douyin share resolution", seconds: 28) { session.pendingID == Self.samples[0].id }
        try require(session.title.isEmpty, "title is left for manual entry")
        session.title = Self.samples[0].title
        try await press("肩颈", window: window)
        try await press("背部", window: window)
        try await capture("02-添加", window: window)
        try await press("保存收藏", window: window)
        try await wait("saved text") { session.saved && session.library.video(Self.samples[0].id)?.areas == [.shoulders, .back] }
        for duplicate in ["https://www.douyin.com/video/\(Self.samples[0].id)", "https://v.douyin.com/VVrMOs41T1c/"] {
            session.share = duplicate
            try await press("解析链接", window: window)
            try await wait("duplicate \(duplicate)", seconds: 28) { session.feedback?.contains("已经") == true && !session.resolving }
        }
        for sample in Self.samples.dropFirst() {
            let resolved = try await FitnessLink.resolve("https://www.douyin.com/video/\(sample.id)")
            try require(resolved == sample.id, "full official link \(sample.id)")
        }
        try seed(session.library, skipFirst: true)
        print("PASS: bundled install, settings open, empty state, invalid/domain rejection, real share, manual title, multi-area save and short/long deduplication")

        let player = controller.player
        player.onMediaObservation = { [weak self] id, event, time, frames, muted in
            if event == "frame" { self?.frameProgress[id] = (time, frames, muted) }
            if event != "frame" { print("\(event) \(id)") }
        }
        player.onRetirement = { [weak self] id, old in
            self?.retired = (id, old)
            self?.frameProgress[id] = nil
        }
        try await press("推荐", window: window)
        for (index, sample) in Self.samples.enumerated() {
            try await waitForPlayback(sample.id)
            if index == 0 {
                try require(window.isOpaque && !(window.contentView is NSVisualEffectView), "the panel has a matte backdrop")
                try await verifyPlaybackControl(window: window)
                try await waitForCount("练过", count: 0, window: window)
                try await press("练过", window: window)
                try require(session.library.training(on: .now).contains { $0.id == sample.id }, "training recorded")
                try await waitForCount("练过", count: 1, window: window)
                try await press("练过", window: window)
                try require(session.library.training(on: .now).isEmpty, "training can be undone")
                try await waitForCount("练过", count: 0, window: window)
                try await press("练过", window: window)
                try await press("点赞", window: window)
                try await waitForCount("点赞", count: 1, window: window)
                try await waitForCount("点踩", count: 0, window: window)
                try await capture("01-推荐", window: window)
            }
            if index == 0 || index == Self.samples.count - 1 {
                if index != 0 { try await capture("06-推荐-去除两侧模糊条", window: window) }
                try seekNearEnd(window: window)
                try await wait("official ended event for \(sample.id)", seconds: 12) { retired?.0 == sample.id }
            } else {
                postKey(125, to: window)
            }
            try await requireRetirement(of: sample.id)
        }
        try await wait("feed end") { labels(window).contains("已看完收藏") && player.webView == nil }
        postKey(126, to: window)
        try await waitForPlayback(Self.samples[4].id)
        try await press("添加", window: window)
        try await requireRetirement(of: Self.samples[4].id)
        try require(player.surface.subviews.isEmpty, "add has no web view")
        try await press("推荐", window: window)
        try await waitForPlayback(Self.samples[0].id)
        try await press("我的", window: window)
        try await requireRetirement(of: Self.samples[0].id)
        try require(player.surface.subviews.isEmpty, "mine has no web view")
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: .now)!.start
        let expectedDays = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
            .map { $0.formatted(date: .complete, time: .omitted) }
        try await wait("all seven dates of the current week") { Set(expectedDays).isSubset(of: Set(labels(window))) }
        try require(!labels(window).contains("上个月") && !labels(window).contains("下个月"), "no month navigation")
        try require(Self.samples.allSatisfy { session.library.video($0.id)?.poster != nil }, "official posters for all five samples")
        let today = Date.now.formatted(date: .complete, time: .omitted)
        try await press(today, window: window)
        try await capture("03-我的", window: window)
        try await press(Self.samples[0].title, window: window)
        try await waitForPlayback(Self.samples[0].id)
        window.appearance = NSAppearance(named: .darkAqua)
        try await capture("05-推荐-深色", window: window)
        window.appearance = NSAppearance(named: .aqua)
        try await press("收起", window: window)
        try await requireRetirement(of: Self.samples[0].id)
        try require(!window.isVisible && player.surface.subviews.isEmpty, "collapse removed playback")
        print("PASS: five official videos, autoplay on media end, keyboard down/up, final media end, both tabs and collapse")

        try await verifyReactions(plugins)
    }

    private func verifyReactions(_ plugins: PluginManager) async throws {
        controller.previewReducedEffects = true
        controller.show()
        guard let window = controller.window, let session = controller.session else { throw ProbeError("reopened window") }
        window.appearance = NSAppearance(named: .darkAqua)
        let target = Self.samples[1].id
        try await waitForPlayback(Self.samples[0].id)
        postKey(125, to: window)
        try await waitForPlayback(target)
        try await capture("04-推荐-深色减少透明度与动态效果", window: window)
        try await press("点赞", window: window)
        try require(session.library.video(target)?.reaction == .like, "like")
        let newest = Self.samples[0].id
        _ = session.library.toggleReaction(.like, for: newest)
        try require(session.library.recommendations.first?.id == target, "like takes priority across groups")
        _ = session.library.toggleReaction(.like, for: newest)
        try require(session.library.recommendations.prefix(2).map(\.id) == [newest, target], "like group uses newest first")
        let web = controller.player.webView
        try await press("点踩", window: window)
        try await waitForCount("点踩", count: 1, window: window)
        try await waitForCount("点赞", count: 0, window: window)
        try require(session.current?.id == target && controller.player.webView === web &&
                    session.library.recommendations.contains { $0.id == target }, "dislike does not hide or interrupt playback")
        try await press("点踩", window: window)
        try await waitForCount("点踩", count: 0, window: window)
        try await press("点踩", window: window)
        try await press("我的", window: window)
        try await capture("07-我的-深色", window: window)
        try require(session.library.videos.contains { $0.id == target && $0.areas.contains(.legs) },
                    "disliked video remains in its collection")
        try require(session.library.edit(target, title: "深蹲 · 修改后", areas: [.legs, .core]), "edit title and areas")
        session.library.remove(Self.samples[4].id)
        try require(session.library.videos.count == 4, "remove")
        try await press("推荐", window: window)
        try await waitForPlayback(Self.samples[0].id)
        try require(session.queue.contains(target), "reopening recommendations retains disliked videos")
        await plugins.uninstall(FeaturePluginID.fitnessCollection.rawValue)
        try await requireRetirement(of: Self.samples[0].id)
        try require(!plugins.isInstalled(.fitnessCollection) && controller.window == nil, "uninstall shuts the panel and embed")
        try await installIfNeeded(plugins)
        print("PASS: dislike counts and undo without hiding or interrupting playback, edit and removal, dark reduced effects, and uninstall/reinstall during playback")
    }

    private func checkRelaunch(_ plugins: PluginManager) throws {
        let library = FitnessLibrary(root: root)
        try require(plugins.isInstalled(.fitnessCollection), "installation persisted across process restart")
        try require(library.videos.count == 4 && library.recommendations.first?.reaction == .like, "library and likes persisted")
        try require(library.video(Self.samples[0].id)?.poster != nil, "poster URL persisted")
        try require(library.recommendations.contains { $0.id == Self.samples[1].id && $0.reaction == .dislike },
                    "dislike persisted without hiding the video")
        try require(library.training(on: .now).map(\.id) == [Self.samples[0].id], "single same-day training persisted")
        try require(library.video(Self.samples[1].id)?.title == "深蹲 · 修改后" &&
                    library.video(Self.samples[1].id)?.areas == [.legs, .core], "edited metadata persisted")
        print("PASS: new App process confirms installation, feedback, edits and calendar")
    }

    private func waitForPlayback(_ id: String) async throws {
        try await wait("live frames for \(id)", seconds: 29) {
            guard let frame = frameProgress[id] else { return false }
            return controller.player.id == id && frame.time > 1.1 && frame.frames >= 24
        }
        let frame = frameProgress[id]!
        let state = await controller.player.webView?.requestMediaPlaybackState()
        try require(state == .playing && !frame.muted && controller.player.surface.subviews.count == 1, "single audible active player \(id)")
        print("PLAY \(id) \(frame.frames) frames, \(String(format: "%.2f", frame.time)) s, unmuted, one web view")
    }

    private func verifyPlaybackControl(window: NSWindow) async throws {
        guard let web = controller.player.webView else { throw ProbeError("missing playback control surface") }
        let bottom = web.isFlipped ? web.bounds.maxY - 16 : web.bounds.minY + 16
        let point = web.convert(NSPoint(x: 24, y: bottom), to: nil)
        for expected in [WKMediaPlaybackState.paused, .playing] {
            var matched = false
            for target in [point, web.convert(NSPoint(x: web.bounds.midX, y: web.bounds.midY), to: nil)] {
                try click(target, window: window)
                for _ in 0..<30 {
                    if await web.requestMediaPlaybackState() == expected { matched = true; break }
                    try await Task.sleep(for: .milliseconds(50))
                }
                if matched { break }
            }
            try require(matched, "official control state \(expected.rawValue) after clicking at \(point)")
        }
        print("PASS: official player accepts native window clicks to pause and resume")
    }

    private func seekNearEnd(window: NSWindow) throws {
        guard let web = controller.player.webView else { throw ProbeError("missing seek bar") }
        let progressHeight: CGFloat = 35
        let y = web.isFlipped ? web.bounds.maxY - progressHeight : web.bounds.minY + progressHeight
        try click(web.convert(NSPoint(x: web.bounds.maxX - 9, y: y), to: nil), window: window)
    }

    private func click(_ point: NSPoint, window: NSWindow) throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)
            else { throw ProbeError("could not send playback control click") }
            window.sendEvent(event)
        }
    }

    private func requireRetirement(of id: String) async throws {
        try await wait("retirement of \(id)") { retired?.0 == id }
        guard let web = retired?.1 else { throw ProbeError("retired web view") }
        let state = await web.requestMediaPlaybackState()
        try require((state == .none || state == .suspended) && web.superview == nil && frameProgress[id] == nil,
                    "old frame and audio stopped \(id), state \(state.rawValue)")
        print("STOP \(id) disconnected, no frame callbacks, WebKit state \(state.rawValue)")
    }

    private func capture(_ name: String, window: NSWindow) async throws {
        try await Task.sleep(for: .milliseconds(350))
        let directory = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("screenshots")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-o", "-l", String(window.windowNumber), directory.appendingPathComponent("\(name).png").path]
        try process.run()
        process.waitUntilExit()
        try require(process.terminationStatus == 0, "capture \(name)")
    }

    private func wait(_ what: String, seconds: Int = 6, until: () -> Bool) async throws {
        for _ in 0..<(seconds * 20) {
            if until() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw ProbeError("Timed out waiting for \(what); labels: \(controller.window.map(labels) ?? [])")
    }

    private func require(_ success: Bool, _ what: String) throws {
        if !success { throw ProbeError(what) }
    }

    private func postKey(_ keyCode: UInt16, to window: NSWindow) {
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                          context: nil, characters: "", charactersIgnoringModifiers: "",
                                          isARepeat: false, keyCode: keyCode) else { return }
        NSApp.postEvent(event, atStart: false)
    }

    private func nodes(_ object: NSObject) -> [NSObject] {
        let selector = NSSelectorFromString("accessibilityChildren")
        return [object] + ((object.responds(to: selector) ? object.value(forKey: "accessibilityChildren") : nil)
                           as? [NSObject] ?? []).flatMap(nodes)
    }

    private func attribute(_ object: NSObject, _ name: String) -> String? {
        object.responds(to: NSSelectorFromString(name)) ? object.value(forKey: name) as? String : nil
    }

    private func label(_ object: NSObject) -> String? {
        attribute(object, "accessibilityLabel") ?? attribute(object, "accessibilityTitle")
    }

    private func labels(_ window: NSWindow) -> [String] {
        nodes(window).flatMap { [label($0), attribute($0, "accessibilityValue")].compactMap { $0 } }
    }

    private func waitForCount(_ name: String, count: Int, window: NSWindow) async throws {
        try await wait("\(name) count \(count)") {
            nodes(window).contains {
                label($0) == name && attribute($0, "accessibilityValue") == count.formatted()
            }
        }
    }

    private func press(_ name: String, window: NSWindow) async throws {
        let selector = NSSelectorFromString("accessibilityPerformPress")
        typealias Press = @convention(c) (AnyObject, Selector) -> Bool
        try await wait(name) {
            guard let button = nodes(window).first(where: { $0.responds(to: selector) && label($0) == name }) else { return false }
            let perform = unsafeBitCast(button.method(for: selector), to: Press.self)
            return perform(button, selector)
        }
    }
}
