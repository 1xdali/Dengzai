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
        if checkSidebar {
            _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }
        let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews/settings")
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dz-settings-probe-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = NoteStore(directory: folder, readToken: { "" })
        if ProcessInfo.processInfo.environment["PROBE_SERVICE"] == "apple" { try? store.setService(.appleNotes) }
        let controller = PreferencesController(store: store, model: ClockModel(), market: nil, frameAutosaveName: nil)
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
        let pages = checkSidebar ? [.general] : CommandLine.arguments.count > 1 ? CommandLine.arguments.dropFirst().compactMap { a in PreferencesPage.allCases.first { "\($0)" == a } } : PreferencesPage.allCases
        let width = Double(ProcessInfo.processInfo.environment["PROBE_W"] ?? "") ?? 900
        let height = Double(ProcessInfo.processInfo.environment["PROBE_H"] ?? "") ?? 660
        for page in pages {
            controller.show(page: checkSidebar ? .clock : page)
            guard let window = NSApp.windows.first(where: { $0.title == "灯仔设置" }) else { fatalError("no window") }
            window.setFrame(NSRect(x: 80, y: 80, width: width, height: height), display: true)
            for _ in 0..<15 { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); window.displayIfNeeded() }
            if checkSidebar {
                verifyGeneralSidebar(window, controller: controller)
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
            let url = out.appendingPathComponent("\(page).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print(url.path)
        }
        try? FileManager.default.removeItem(at: folder)
    }

    @MainActor private static func verifyGeneralSidebar(_ window: NSWindow, controller: PreferencesController) {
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
        precondition(text.contains("本机数据") && text.contains(where: { $0.hasPrefix("版本 ") }), "Missing merged About content: \(text)")
        precondition(text.contains(where: { $0.hasPrefix("卸载灯仔后，") }))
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
        guard let reveal = nodes(window).first(where: { (values($0,"accessibilityLabel") as? String) == "在 Finder 中查看" }) else {
            fatalError("Missing Finder button")
        }
        if CommandLine.arguments.contains("--reveal-local-data") {
            let revealPress = unsafeBitCast(reveal.method(for:selector), to:Press.self)
            precondition(revealPress(reveal,selector))
            RunLoop.main.run(until:Date().addingTimeInterval(0.5))
        }
        print("PASS: clicked General, found version, app behavior controls, icon gallery and Finder cleanup; no redundant headings")
    }
}
