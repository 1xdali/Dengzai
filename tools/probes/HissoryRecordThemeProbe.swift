import AppKit

@main struct HissoryRecordThemeProbe {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        guard let screen = NSScreen.main else { fatalError("No display") }
        precondition(HissoryHorizonMark.artwork != nil, "缺少黑洞图片资源")

        let domain = "local.dali.dengzai.theme-probe.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let day = Calendar.current.startOfDay(for: Date())
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: day)!
        func records(on date: Date) -> [HissorySession] {
            let apps = [("Safari", "com.apple.Safari"), ("备忘录", "com.apple.Notes"), ("日历", "com.apple.iCal")]
            return apps.enumerated().map { index, app in
                let start = date.addingTimeInterval(Double(8 + index) * 3600)
                return HissorySession(app: app.0, bundle: app.1, start: start, end: start.addingTimeInterval(2040))
            }
        }
        let tracker = HissoryTracker()
        let today = records(on: day)
        let previous = records(on: yesterday)
        tracker.apply(.init(history: previous, today: today, date: day, current: "日历", bundle: "com.apple.iCal",
                            idle: false, mood: .settled, currentSession: today.last, previousSession: today.dropLast().last,
                            loading: false, error: nil))
        let controller = HissorySidebarController(tracker: tracker, defaults: defaults)
        defer { controller.stop() }
        controller.setClockVisible(true, screen: screen)
        controller.expand()
        pump()
        guard let panel = app.windows.first(where: { $0.title == "时间小蛇 · 灯仔" && $0.isVisible }) else {
            fatalError("使用记录未打开")
        }
        let frame = panel.frame
        let directory = URL(fileURLWithPath: ".build/previews/hissory-record-theme")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try capture(panel, in: directory, name: "crt-timeline")
        precondition(defaults.string(forKey: "hissory-record-theme") == nil)

        click(panel, x: 199, fromTop: 22)
        precondition(defaults.string(forKey: "hissory-record-theme") == "interstellar", "主题按钮未切换到星际穿越")
        precondition(panel.frame == frame && tracker.day == day && tracker.visible == today)
        try capture(panel, in: directory, name: "interstellar-timeline")

        click(panel, x: 78, fromTop: 22)
        precondition(defaults.string(forKey: "hissory-view") == "数码宠物")
        try capture(panel, in: directory, name: "interstellar-blocks")
        click(panel, x: 45, fromTop: 56)
        precondition(tracker.day == yesterday && tracker.visible == previous)
        click(panel, x: 199, fromTop: 22)
        precondition(defaults.string(forKey: "hissory-record-theme") == "crt", "主题按钮未切回 CRT")
        precondition(defaults.string(forKey: "hissory-view") == "数码宠物" && tracker.day == yesterday && tracker.visible == previous)
        try capture(panel, in: directory, name: "crt-blocks")

        click(panel, x: 199, fromTop: 22)
        controller.toggle()
        precondition(!controller.expandedVisible)
        controller.expand()
        pump()
        precondition(controller.expandedVisible && panel.isVisible && panel.frame == frame)
        precondition(defaults.string(forKey: "hissory-record-theme") == "interstellar" && defaults.string(forKey: "hissory-view") == "数码宠物")
        precondition(tracker.day == yesterday && tracker.visible == previous)
        print("PASS: 原生浮窗点按切换 CRT ↔ 星际穿越，保留窗口、日期、页签、记录；重开保留主题。")
    }

    @MainActor private static func pump() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
    }

    @MainActor private static func click(_ panel: NSWindow, x: CGFloat, fromTop: CGFloat) {
        let point = NSPoint(x: x, y: panel.frame.height - fromTop)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 0)!
            panel.sendEvent(event)
        }
        pump()
    }

    @MainActor private static func capture(_ panel: NSWindow, in directory: URL, name: String) throws {
        let host = panel.contentView!
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw CocoaError(.fileWriteUnknown) }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: directory.appendingPathComponent(name + ".png"))
    }
}
