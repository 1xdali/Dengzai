import AppKit
import ApplicationServices
import Carbon
import SwiftUI

@main struct PluginLauncherProbe {
    @MainActor static func main() throws {
        setvbuf(stdout, nil, _IONBF, 0)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dz-launcher-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let domain = "local.dali.dengzai.launcher-probe.\(UUID())"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let shortcutStore = AppShortcutStore(key: "appShortcut.pluginLauncher", defaults: defaults)
        let keys = AppHotKeys()
        let launcher = PluginLauncher()
        defer { launcher.dismiss(); keys.stop() }

        let app = NSApplication.shared
        let previousApp = NSWorkspace.shared.frontmostApplication
        app.setActivationPolicy(.regular)
        app.finishLaunching()
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        defer { previousApp?.activate(options: []) }

        let names = ["专注航程", "实时汇率", "答案之书", "时间小蛇", "水滴星球", "投资算盘", "随手投递"]
        let targets: [PluginLaunchTarget] = [.flight, .exchange, .answerBook, .hissory, .waterDrop, .calcPad, .dispatch]
        let packages = directory.appendingPathComponent("bundled", isDirectory: true)
        try FileManager.default.createDirectory(at: packages, withIntermediateDirectories: true)
        let catalog = try zip(targets, names).map { target, name in
            let id = target.rawValue
            let version = "1.0.0"
            let file = packages.appendingPathComponent("\(id)-\(version).dzplugin")
            let data = try JSONEncoder().encode(PluginPackage(id: id, version: version, api: PluginFiles.api, executable: Data([1])))
            try data.write(to: file)
            return PluginListing(id: id, name: name, summary: "", version: version, url: file, sha256: PluginFiles.digest(data))
        }
        let installed = Set(targets.map(\.rawValue))
        let items = PluginLauncher.items(catalog: catalog, installed: installed)
        precondition(items.map(\.target) == targets)
        precondition(PluginLauncher.items(catalog: catalog, installed: ["answer-book", "missing"]).map(\.target) == [.answerBook])
        let secondary = CGRect(x: -1080, y: -400, width: 1080, height: 1920)
        for opensRight in [true, false] {
            let edge = CGPoint(x: opensRight ? secondary.minX : secondary.maxX, y: secondary.minY)
            for count in 1...items.count {
                let layout = PluginLauncherLayout(count: count, opensRight: opensRight)
                precondition(secondary.contains(layout.frame(near: edge, in: secondary)))
                let cards = layout.cards(at: 1)
                precondition(PluginLauncherLayout.index(at: layout.center, in: cards) == nil)
                for (index, card) in cards.enumerated() {
                    let icon = card.iconCenter
                    precondition(opensRight ? icon.x > layout.center.x : icon.x < layout.center.x)
                    precondition(PluginLauncherLayout.index(at: icon, in: cards) == index)
                    precondition(PluginLauncherLayout.bounds.contains(card.path.boundingRect))
                    for x in [-14.0, 14.0] {
                        for y in [-14.0, 14.0] {
                            precondition(PluginLauncherLayout.index(at: CGPoint(x: icon.x + x, y: icon.y + y), in: cards) == index)
                        }
                    }
                }
            }
        }
        let layout = PluginLauncherLayout(count: items.count, opensRight: true)
        let cards = layout.cards(at: 1)
        let initial = layout.cards(at: 0)
        let early = layout.cards(at: 0.19)
        let middle = layout.cards(at: 0.58)
        precondition(initial.allSatisfy { $0.opacity == 0 })
        precondition(early[0].opacity == 1 && early[1].opacity > 0 && early[6].opacity == 0)
        precondition(early[6].iconCenter.y < middle[6].iconCenter.y && middle[6].iconCenter.y < cards[6].iconCenter.y)
        precondition(middle[0].iconCenter == cards[0].iconCenter && middle[6].opacity > 0)
        let overlap = cards[5].path.boundingRect.intersection(cards[6].path.boundingRect)
        let overlapPoint = stride(from: overlap.minY, to: overlap.maxY, by: 2).lazy.compactMap { y in
            stride(from: overlap.minX, to: overlap.maxX, by: 2).lazy.map { CGPoint(x: $0, y: y) }.first { point in
                PluginLauncherLayout.index(at: point, in: cards) == 5 && cards[6].path.contains(point)
            }
        }.first!

        var launched: [PluginLaunchTarget] = []
        let open: (PluginLaunchTarget) -> Void = { launched.append($0) }
        let manager = PluginManager(root: directory, catalog: catalog)
        let preferences = PreferencesController(store: NoteStore(directory: directory.appendingPathComponent("drafts"), readToken: { "" }),
                                                model: ClockModel(), market: nil, frameAutosaveName: nil,
                                                plugins: manager, launcherShortcut: shortcutStore)
        defer { preferences.dismiss() }
        preferences.previewPluginLauncher = { launcher.show(items: items, open: open) }
        preferences.show(page: .general)
        let settings = app.windows.first { $0.title == "灯仔设置" }!

        func pump(_ interval: TimeInterval) {
            let deadline = Date().addingTimeInterval(interval)
            while Date() < deadline {
                if let event = app.nextEvent(matching: .any, until: deadline, inMode: .default, dequeue: true) {
                    app.sendEvent(event)
                }
            }
            settings.displayIfNeeded()
            launcher.panel?.displayIfNeeded()
        }
        func wait(_ name: String, until condition: () -> Bool) {
            for _ in 0..<100 {
                if condition() { return }
                pump(0.025)
            }
            fatalError("Timed out: \(name)")
        }
        func capture(_ panel: NSPanel, to path: String) throws {
            let screen = NSScreen.screens[0].frame
            let rect = "\(Int(panel.frame.minX)),\(Int(screen.maxY - panel.frame.maxY)),\(Int(panel.frame.width)),\(Int(panel.frame.height))"
            let capture = Process()
            capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            capture.arguments = ["-x", "-R\(rect)", path]
            try capture.run()
            capture.waitUntilExit()
            precondition(capture.terminationStatus == 0)
        }
        func nodes(_ object: NSObject) -> [NSObject] {
            let children = object.responds(to: NSSelectorFromString("accessibilityChildren"))
                ? object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] : []
            return [object] + children.flatMap(nodes)
        }
        func button(_ text: String) -> NSObject? {
            nodes(settings).first {
                $0.responds(to: NSSelectorFromString("accessibilityLabel"))
                    && $0.value(forKey: "accessibilityLabel") as? String == text
                    && $0.responds(to: NSSelectorFromString("accessibilityPerformPress"))
            }
        }
        func press(_ name: String) {
            wait(name) { button(name) != nil }
            let control = button(name)!
            let selector = NSSelectorFromString("accessibilityPerformPress")
            typealias Press = @convention(c) (AnyObject, Selector) -> Bool
            precondition(unsafeBitCast(control.method(for: selector), to: Press.self)(control, selector))
        }
        func key(_ code: UInt16, characters: String = "", flags: NSEvent.ModifierFlags = [], in window: NSWindow) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                             timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                             context: nil, characters: characters, charactersIgnoringModifiers: characters,
                             isARepeat: false, keyCode: code)!
        }
        func launcherLabels(in panel: NSPanel) -> Set<String> {
            Set(nodes(panel).compactMap { node in
                guard node.responds(to: NSSelectorFromString("accessibilityPerformPress")),
                      node.responds(to: NSSelectorFromString("accessibilityLabel")) else { return nil }
                return node.value(forKey: "accessibilityLabel") as? String
            })
        }

        keys.start()
        keys.perform = { action in
            precondition(action == .pluginLauncher)
            launcher.toggle(items: items, open: open)
        }
        let registration = shortcutStore.$shortcut.sink { precondition(keys.register($0, for: .pluginLauncher)) }
        defer { registration.cancel() }
        press("查看插件")
        precondition(preferences.selectedPage == .plugins)
        Task {
            for listing in catalog { await manager.install(listing) }
        }
        wait("fixture plugins installed") { manager.installed == installed }
        preferences.show(page: .general)
        press("未设置")
        wait("shortcut recorder") { shortcutStore.recording }
        let keyCode = UInt16(kVK_ANSI_9)
        app.postEvent(key(keyCode, characters: "9", flags: .shift, in: settings), atStart: false)
        wait("shortcut saved") { shortcutStore.shortcut?.key == UInt32(keyCode) }
        precondition(shortcutStore.shortcut?.modifiers == UInt32(shiftKey))
        let reloaded = AppShortcutStore(key: "appShortcut.pluginLauncher", defaults: defaults)
        precondition(reloaded.shortcut == shortcutStore.shortcut)

        press("启动")
        wait("settings opens the ring") { launcher.panel?.isKeyWindow == true }
        var panel = launcher.panel!
        let motionShot = ProcessInfo.processInfo.environment["DENGZAI_LAUNCHER_MOTION_SHOT"]
        if let motionShot, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            pump(0.11)
            try capture(panel, to: "\(motionShot)-opening.png")
        }
        pump(0.35)
        wait("all icons have accessible names") { launcherLabels(in: panel).isSuperset(of: names) }
        panel.sendEvent(key(124, in: panel))
        panel.sendEvent(key(124, in: panel))
        panel.sendEvent(key(36, in: panel))
        wait("selection finishes closing and opens the plugin") { launched == [.exchange] && launcher.panel == nil }
        press("启动")
        wait("ring reopens") { launcher.panel?.isKeyWindow == true }
        panel = launcher.panel!
        pump(0.35)
        panel.sendEvent(key(53, in: panel))
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            precondition(launcher.panel === panel)
            pump(0.10)
            if let motionShot { try capture(panel, to: "\(motionShot)-closing.png") }
            launcher.toggle(items: items, open: open)
            precondition(launcher.panel === panel)
            pump(0.35)
            precondition(launcher.panel === panel && panel.isVisible)
            panel.sendEvent(key(53, in: panel))
        }
        wait("Escape finishes folding") { launched == [.exchange] && launcher.panel == nil }
        print("PASS: General records and reloads a Shift-only chord; Launch, accessible icons, arrow navigation, Return and Escape")

        if ProcessInfo.processInfo.environment["DENGZAI_VERIFY_POINTER"] == "1",
           CGPreflightPostEventAccess(),
           let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first {
            let oldCursor = CGEvent(source: nil)?.location
            defer { if let oldCursor { CGWarpMouseCursorPosition(oldCursor) } }
            finder.activate(options: [])
            wait("Finder is active") { NSWorkspace.shared.frontmostApplication?.processIdentifier == finder.processIdentifier }
            let screen = NSScreen.screens[0].frame
            let cursor = CGPoint(x: screen.width / 4, y: screen.height / 2)
            CGWarpMouseCursorPosition(cursor)
            func shortcut() {
                for down in [true, false] {
                    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(keyCode), keyDown: down)!
                    event.flags = .maskShift
                    event.post(tap: .cghidEventTap)
                }
            }
            shortcut()
            wait("global shortcut opens above Finder") { launcher.panel?.isKeyWindow == true }
            precondition(NSWorkspace.shared.frontmostApplication?.processIdentifier == finder.processIdentifier)
            panel = launcher.panel!
            pump(0.35)
            let point = CGPoint(x: panel.frame.minX + overlapPoint.x, y: screen.maxY - panel.frame.maxY + overlapPoint.y)
            for destination in [CGPoint(x: point.x + 5, y: point.y), point] {
                CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: destination, mouseButton: .left)?.post(tap: .cghidEventTap)
                pump(0.07)
            }
            wait("system hover selects the card on top of the overlap") {
                nodes(panel).contains {
                    $0.responds(to: NSSelectorFromString("accessibilityLabel"))
                        && $0.value(forKey: "accessibilityLabel") as? String == "投资算盘"
                        && $0.value(forKey: "accessibilityValue") as? String == "已选中"
                }
            }
            if let path = ProcessInfo.processInfo.environment["DENGZAI_LAUNCHER_SHOT"] {
                pump(0.2)
                try capture(panel, to: path)
            }
            for event in [CGEventType.leftMouseDown, .leftMouseUp] {
                CGEvent(mouseEventSource: nil, mouseType: event, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
            }
            wait("system click opens the top card at the overlap") { launched == [.exchange, .calcPad] && launcher.panel == nil }
            let rightCursor = CGPoint(x: screen.width * 0.75, y: cursor.y)
            CGWarpMouseCursorPosition(rightCursor)
            shortcut()
            wait("global shortcut reopens on the right") { launcher.panel?.isKeyWindow == true }
            panel = launcher.panel!
            pump(0.35)
            let mirroredPoint = CGPoint(x: panel.frame.maxX - overlapPoint.x, y: screen.maxY - panel.frame.maxY + overlapPoint.y)
            precondition(mirroredPoint.x < rightCursor.x)
            for event in [CGEventType.leftMouseDown, .leftMouseUp] {
                CGEvent(mouseEventSource: nil, mouseType: event, mouseCursorPosition: mirroredPoint, mouseButton: .left)?.post(tap: .cghidEventTap)
            }
            wait("system click opens the mirrored top card") { launched == [.exchange, .calcPad, .calcPad] && launcher.panel == nil }
            shortcut()
            wait("global shortcut reopens") { launcher.panel != nil }
            shortcut()
            wait("same shortcut dismisses") { launcher.panel == nil }
            print("PASS: Finder stays in front, the launcher opens inward on both sides, overlap clicks select the top card, and the shortcut toggles")
        } else {
            print("SKIP: system pointer and global dispatch (opt-in and event posting access required)")
        }
    }
}
