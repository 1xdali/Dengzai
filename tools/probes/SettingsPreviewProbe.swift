import AppKit
import SwiftUI
import ApplicationServices

/// Offscreen screenshots of the independent settings window, one PNG per page.
/// Scroll content is cached separately because the window frame cache skips it.
@main struct SettingsPreviewProbe {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let checkSidebar = CommandLine.arguments.contains("--check-sidebar")
        let checkPrivacy = CommandLine.arguments.contains("--check-privacy")
        let fullSidebar = CommandLine.arguments.contains("--full-sidebar")
        if checkSidebar || checkPrivacy {
            _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }
        let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews/settings")
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dz-settings-probe-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = NoteStore(directory: folder, readToken: { "" })
        if ProcessInfo.processInfo.environment["PROBE_SERVICE"] == "apple" { try? store.setService(.appleNotes) }
        let suite = "settings-preview-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let market = checkPrivacy ? MarketStore(defaults: defaults) : nil
        let plugins = fullSidebar ? makeSidebarFixture(at: folder.appendingPathComponent("plugins")) : nil
        let controller = PreferencesController(store: store, model: ClockModel(), market: market, frameAutosaveName: nil, plugins: plugins)
        let localData = DengzaiData(support: folder.appendingPathComponent("support"))
        let files = FileManager.default
        let legacyHistory = localData.support.appendingPathComponent("HissoryPhosphor/sessions.json")
        var clearedData = false
        if checkSidebar {
            for directory in DengzaiData.Folder.allCases {
                try! files.createDirectory(at: localData.directory(directory), withIntermediateDirectories: true)
                try! Data("fixture".utf8).write(to: localData.directory(directory).appendingPathComponent("fixture"))
            }
            try! files.createDirectory(at: legacyHistory.deletingLastPathComponent(), withIntermediateDirectories: true)
            try! Data("old history".utf8).write(to: legacyHistory)
            controller.clearLocalData = {
                let trashed = try! localData.trashLocalData()
                if let trashed { try! files.removeItem(at: trashed) }
                clearedData = true
            }
        }
        if CommandLine.arguments.contains("theme") {
            let model = ThemeOrbModel()
            model.availableHeight = 2000
            let host = NSHostingView(rootView: ThemePickerPopover(theme: ThemeStore.shared, model: model))
            host.frame = NSRect(x: 0, y: 0, width: 372, height: 900)
            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            for _ in 0..<10 { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); host.layoutSubtreeIfNeeded() }
            host.setFrameSize(NSSize(width: 372, height: min(model.contentHeight, 900)))
            window.setContentSize(host.frame.size)
            for _ in 0..<10 { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); window.displayIfNeeded() }
            let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: rep)
            let url = out.appendingPathComponent(ProcessInfo.processInfo.environment["PROBE_NAME"] ?? "theme.png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print(url.path)
            return
        }
        let pages: [PreferencesPage] = checkPrivacy ? [.networkPrivacy] : checkSidebar ? [.general] : CommandLine.arguments.count > 1 ? CommandLine.arguments.dropFirst().compactMap { a in PreferencesPage.allCases.first { "\($0)" == a } } : PreferencesPage.allCases
        let width = Double(ProcessInfo.processInfo.environment["PROBE_W"] ?? "") ?? (checkPrivacy ? 800 : 900)
        let height = Double(ProcessInfo.processInfo.environment["PROBE_H"] ?? "") ?? (checkPrivacy ? 620 : 660)
        for page in pages {
            controller.show(page: checkPrivacy ? .networkPrivacy : checkSidebar ? .clock : page)
            guard let window = NSApp.windows.first(where: { $0.title == "灯仔设置" }) else { fatalError("no window") }
            window.setFrame(NSRect(x: 80, y: 80, width: width, height: height), display: true)
            for _ in 0..<15 { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); window.displayIfNeeded() }
            if let plugins { precondition(plugins.installed.count == plugins.catalog.count) }
            if checkSidebar {
                verifyGeneralSidebar(window, controller: controller) {
                    let dataExists = files.fileExists(atPath: localData.root.path)
                    let historyExists = files.fileExists(atPath: legacyHistory.path)
                    precondition(dataExists == historyExists && clearedData != dataExists)
                    return clearedData
                }
            }
            if let market, checkPrivacy {
                verifyPrivacy(window, controller: controller, market: market, fullSidebar: fullSidebar)
            }
            guard let frameView = window.contentView?.superview else { fatalError("no frame view") }
            frameView.layoutSubtreeIfNeeded()
            let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds)!
            frameView.cacheDisplay(in: frameView.bounds, to: rep)
            var scrolls: [NSScrollView] = []
            func collect(_ v: NSView) { if let s = v as? NSScrollView { scrolls.append(s) }; v.subviews.forEach(collect) }
            collect(frameView)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            for s in scrolls {
                guard let doc = s.documentView else { continue }
                let visible = doc.visibleRect
                guard visible.width > 0, visible.height > 0, let docRep = doc.bitmapImageRepForCachingDisplay(in: visible) else { continue }
                doc.cacheDisplay(in: visible, to: docRep)
                let image = NSImage(size: visible.size); image.addRepresentation(docRep)
                let dest = s.contentView.convert(s.contentView.bounds, to: frameView)
                image.draw(in: dest)
            }
            NSGraphicsContext.restoreGraphicsState()
            let url = out.appendingPathComponent("\(page)\(fullSidebar ? "-full-sidebar" : "").png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print(url.path)
        }
    }

    @MainActor private static func makeSidebarFixture(at root: URL) -> PluginManager {
        let catalog = PreferencesPage.allCases.compactMap { page -> PluginListing? in
            guard let id = page.pluginID else { return nil }
            let data = try! JSONEncoder().encode(PluginPackage(id: id, version: "1.0.0", api: 1, executable: Data("fixture".utf8)))
            let listing = PluginListing(id: id, name: page.rawValue, summary: "隔离预览", version: "1.0.0",
                                        url: URL(string: "dengzai-bundled:/\(id)-1.0.0.dzplugin")!, sha256: PluginFiles.digest(data), experimental: page == .dispatch)
            try! PluginFiles.writePackage(data, listing: listing, root: root)
            return listing
        }
        return PluginManager(root: root, catalog: catalog, bundledPackages: nil)
    }

    @MainActor private static func verifyPrivacy(_ window: NSWindow, controller: PreferencesController, market: MarketStore, fullSidebar: Bool) {
        func value(_ node: NSObject, _ key: String) -> Any? {
            node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil
        }
        func nodes(_ node: NSObject) -> [NSObject] {
            [node] + ((value(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap(nodes)
        }
        func label(_ node: NSObject) -> String {
            (value(node, "accessibilityLabel") ?? value(node, "accessibilityTitle")) as? String ?? ""
        }
        func press(_ node: NSObject) {
            let selector = NSSelectorFromString("accessibilityPerformPress")
            precondition(node.responds(to: selector), "Cannot press \(label(node))")
            typealias Press = @convention(c) (AnyObject, Selector) -> Bool
            precondition(unsafeBitCast(node.method(for: selector), to: Press.self)(node, selector))
            RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        }
        let sidebar = nodes(window).filter { value($0, "accessibilityRole") as? String == "AXButton" }
        func button(_ title: String) -> NSObject {
            guard let node = sidebar.first(where: { label($0) == title }) else { fatalError("Missing sidebar button \(title)") }
            return node
        }
        let general = button("通用"), privacy = button("网络与隐私"), creation = button("创作")
        let y = [general, privacy, creation].compactMap { (value($0, "accessibilityFrame") as? NSValue)?.rectValue.midY }
        precondition(y.count == 3 && y[0] > y[1] && y[1] > y[2] && y[0] - y[1] < y[1] - y[2], "Sidebar grouping is wrong: \(y)")
        if fullSidebar {
            let frames = PreferencesPage.allCases.map { page in
                (value(button(page == .about ? "关于灯仔" : page.rawValue), "accessibilityFrame") as? NSValue)?.rectValue ?? .zero
            }
            precondition(frames.allSatisfy { !$0.isEmpty && window.frame.contains($0) })
            precondition(frames.dropLast().allSatisfy { $0.minY > frames.last!.maxY }, "Every settings row must fit above About at 800×620")
        }
        press(general)
        precondition(controller.selectedPage == .general)
        press(button("网络与隐私"))
        precondition(controller.selectedPage == .networkPrivacy)
        func serviceText() -> [String] {
            nodes(window).flatMap { [label($0), value($0, "accessibilityValue") as? String ?? ""] }
        }
        func headingY(_ title: String) -> CGFloat {
            guard let node = nodes(window).first(where: {
                (value($0, "accessibilityRole") as? String) == "AXStaticText"
                    && (label($0) == title || value($0, "accessibilityValue") as? String == title)
            }), let frame = (value(node, "accessibilityFrame") as? NSValue)?.rectValue else {
                fatalError("Missing privacy heading: \(title)")
            }
            return frame.midY
        }
        let ai = headingY("AI 访问"), network = headingY("联网控制"), exchange = headingY("汇率来源")
        let notes = headingY("笔记写入"), media = headingY("系统与媒体")
        precondition(ai > network && network > exchange && exchange > max(notes, media) && abs(notes - media) < 1,
                     "Unexpected privacy section order: \([ai, network, exchange, notes, media])")
        precondition(serviceText().contains("用本机 AI 连接灯仔"))
        precondition(!serviceText().contains { $0.contains("可以离线使用") })
        precondition(!serviceText().contains { $0 == "允许切换模式与主题" || $0 == "允许读取用时汇总" })
        precondition(serviceText().contains("复制接入提示词"))

        let sources = [
            ("币安数据来源", ["fstream.binance.com · WebSocket", "fapi.binance.com", BinanceMarketArtwork.host,
                          TradingViewMarketArtwork.searchHost, TradingViewMarketArtwork.logoHost]),
            ("天气数据来源", [OpenMeteoWeather.geocodingHost, OpenMeteoWeather.forecastHost]),
            ("汇率数据来源", ForeignExchangeEndpoints.hosts)
        ]
        func disclosure(_ title: String) -> NSObject {
            guard let node = nodes(window).first(where: { label($0) == title && value($0, "accessibilityRole") as? String == "AXButton" }) else {
                fatalError("Missing disclosure button: \(title)")
            }
            return node
        }
        func verifySources(open title: String? = nil) {
            let shown = Set(serviceText())
            for (label, details) in sources {
                for detail in details {
                    precondition(shown.contains(detail) == (title == label), "Unexpected visibility for \(detail), open: \(title ?? "none")")
                }
            }
        }
        func scrollPrivacy(toEnd: Bool) {
            func scrollViews(in view: NSView) -> [NSScrollView] {
                let descendants = view.subviews.flatMap { scrollViews(in: $0) }
                guard let scroll = view as? NSScrollView else { return descendants }
                return [scroll] + descendants
            }
            guard let scroll = window.contentView.flatMap({ scrollViews(in: $0).max { $0.frame.width < $1.frame.width } }),
                  let document = scroll.documentView else { fatalError("Missing privacy scroll view") }
            let bottom = max(0, document.frame.height - scroll.contentView.bounds.height)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: toEnd == document.isFlipped ? bottom : 0))
            scroll.reflectScrolledClipView(scroll.contentView)
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }
        verifySources()
        let originalPermission = market.networkAllowed
        for (title, _) in sources {
            press(disclosure(title))
            if title == "汇率数据来源" { scrollPrivacy(toEnd: true) }
            verifySources(open: title)
            press(disclosure(title))
            verifySources()
            precondition(market.networkAllowed == originalPermission)
        }
        scrollPrivacy(toEnd: false)

        func marketSwitch() -> NSObject {
            guard let node = nodes(window).first(where: { label($0) == "合约行情联网" && $0.responds(to: NSSelectorFromString("accessibilityPerformPress")) && (value($0, "accessibilityRole") as? String) != "AXStaticText" }) else {
                fatalError("Missing market network switch: \(nodes(window).map(label))")
            }
            return node
        }
        press(marketSwitch())
        precondition(!market.networkAllowed)
        verifySources()
        press(marketSwitch())
        precondition(market.networkAllowed)
        verifySources()
        let text = serviceText()
        let expectedDetails = ["HTTPS POST", "AppleScript", "macOS 辅助功能",
                               "Markdown", "MapKit", "i.scdn.co", "Notion", "flomo", "Obsidian", "Apple Music", "Spotify"]
        for detail in expectedDetails {
            precondition(text.contains { $0.contains(detail) }, "Missing service detail: \(detail)")
        }
        precondition(!text.contains { $0 == "软件更新" || $0 == "自动检查更新" })
        print("PASS: privacy section order, independent source disclosures and market switch, integration details and sidebar grouping")
    }

    @MainActor private static func verifyGeneralSidebar(_ window: NSWindow, controller: PreferencesController, dataWasCleared: () -> Bool) {
        func values(_ node: NSObject, _ key: String) -> Any? {
            node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil
        }
        func nodes(_ node: NSObject) -> [NSObject] {
            [node] + ((values(node,"accessibilityChildren") as? [NSObject]) ?? []).flatMap { nodes($0) }
        }
        let buttons = nodes(window).filter { (values($0,"accessibilityRole") as? String) == "AXButton" }
        let titles = buttons.compactMap { (values($0,"accessibilityLabel") ?? values($0,"accessibilityTitle")) as? String }
        precondition(!titles.contains("关于"), "About should no longer be a sidebar entry")
        guard let general = buttons.first(where: { (values($0,"accessibilityLabel") as? String) == "通用" }) else {
            fatalError("Missing General sidebar button: \(titles)")
        }
        let selector = NSSelectorFromString("accessibilityPerformPress")
        typealias Press = @convention(c) (AnyObject, Selector) -> Bool
        let press = unsafeBitCast(general.method(for:selector), to:Press.self)
        precondition(press(general,selector))
        RunLoop.main.run(until:Date().addingTimeInterval(0.35))
        precondition(controller.selectedPage == .general)
        let text = nodes(window).flatMap { node in
            ["accessibilityValue","accessibilityLabel","accessibilityTitle"].compactMap { values(node,$0) as? String }
        }
        precondition(text.contains("本机数据"), "Missing local data row: \(text)")
        precondition(text.contains("图标显示位置") && text.contains("登录时启动"), "Missing app behavior controls: \(text)")
        precondition(text.contains("应用图标") && !text.contains("图标风格") && !text.contains("启动"), "Unexpected General headings: \(text)")
        if CommandLine.arguments.contains("--check-update") {
            guard let update = nodes(window).first(where: { (values($0,"accessibilityLabel") as? String) == "检查更新" }) else {
                fatalError("Missing check for updates button")
            }
            let check = unsafeBitCast(update.method(for:selector), to:Press.self)
            precondition(check(update,selector))
            for _ in 0..<60 {
                RunLoop.main.run(until: Date().addingTimeInterval(0.1))
                let updateText = NSApp.windows.flatMap { nodes($0) }.flatMap { node in
                    ["accessibilityValue","accessibilityLabel","accessibilityTitle"].compactMap { values(node,$0) as? String }
                }
                if updateText.contains(where: { $0.contains("6.0.2") }) {
                    print("PASS: Settings → Check for Updates discovered version 6.0.2 from the signed feed")
                    return
                }
            }
            fatalError("Sparkle did not display the available version")
        }
        func openClearSheet() -> NSWindow {
            guard let clear = nodes(window).first(where: { (values($0,"accessibilityLabel") as? String) == "清空数据…" }) else {
                fatalError("Missing Clear Data button")
            }
            let clearPress = unsafeBitCast(clear.method(for: selector), to: Press.self)
            precondition(clearPress(clear, selector))
            RunLoop.main.run(until: Date().addingTimeInterval(0.45))
            guard let sheet = window.attachedSheet else { fatalError("Missing clear data sheet") }
            return sheet
        }
        func click(_ title: String, in sheet: NSWindow) {
            func findButton(in view: NSView) -> NSButton? {
                if let button = view as? NSButton, button.title == title { return button }
                return view.subviews.lazy.compactMap(findButton).first
            }
            guard let button = sheet.contentView.flatMap(findButton) else { fatalError("Missing \(title) button") }
            button.performClick(nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.45))
            precondition(window.attachedSheet == nil)
        }
        click("取消", in: openClearSheet())
        precondition(!dataWasCleared())
        click("清空并退出", in: openClearSheet())
        precondition(dataWasCleared())
        print("PASS: General → Clear Data sheet; cancel preserved data and confirm trashed temporary saves and legacy history")
        guard let reveal = nodes(window).first(where: { (values($0,"accessibilityLabel") as? String) == "在 Finder 中查看" }) else {
            fatalError("Missing Finder button")
        }
        if CommandLine.arguments.contains("--reveal-local-data") {
            let revealPress = unsafeBitCast(reveal.method(for: selector), to: Press.self)
            precondition(revealPress(reveal, selector))
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            precondition(NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder", "Finder did not open")
            print("PASS: General → Show in Finder opened Finder")
        }
    }
}
