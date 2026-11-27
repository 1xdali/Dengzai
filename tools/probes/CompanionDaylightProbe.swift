import AppKit
import ApplicationServices
import SwiftUI

@main struct CompanionDaylightProbe {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        guard let screen = NSScreen.main else { fatalError("No desktop screen") }
        let domain = "dengzai.daylight-probe.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let preferences = NotchPreferences(defaults: defaults)
        let model = ClockModel(defaults: defaults)
        model.use24Hour = true
        let music = AppleMusicStore(executor: DaylightProbeMusic(), openMusic: {}, defaults: defaults)
        let plugins = PluginManager(root: FileManager.default.temporaryDirectory.appendingPathComponent(domain), catalog: [], bundledPackages: nil)
        let expansion = NotchExpansionState()
        let autoHide = CompanionAutoHide()
        let output = URL(fileURLWithPath: ".build/previews/companion-daylight", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        let calendar = Calendar.current
        let start = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_768_478_400))
        func time(_ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(bySettingHour: hour, minute: minute, second: 0, of: start)!
        }
        let dawn = CompanionDaylight.sample(at: time(7), calendar: calendar)
        let day = CompanionDaylight.sample(at: time(12), calendar: calendar)
        let dusk = CompanionDaylight.sample(at: time(18), calendar: calendar)
        let night = CompanionDaylight.sample(at: time(23), calendar: calendar)
        precondition(night.brightness < dusk.brightness && dusk.brightness < day.brightness)
        precondition(dusk.red - dusk.blue > dawn.red - dawn.blue && day.blue > day.red)
        var previous = CompanionDaylight.sample(at: time(23, 59), calendar: calendar)
        for minute in 0..<1440 {
            let light = CompanionDaylight.sample(at: time(minute / 60, minute % 60), calendar: calendar)
            let delta = max(abs(light.red - previous.red), abs(light.green - previous.green),
                            abs(light.blue - previous.blue), abs(light.brightness - previous.brightness))
            precondition(delta < 0.01, "Light must change gradually, including midnight and keyframes")
            previous = light
        }

        let window = DengzaiPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        defer { autoHide.stop(); window.orderOut(nil) }
        let compact = CompanionLayout(left: [.time], right: [], trayLeft: [], trayRight: [.sound, .settings])
        preferences.setLayout(compact)
        let base = NotchGeometry.resolve(screen: screen, layout: compact)
        func settle(_ seconds: TimeInterval = 0.2) {
            RunLoop.main.run(until: Date().addingTimeInterval(seconds))
            window.contentView?.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
        }
        func mount(_ geometry: NotchGeometry) {
            window.setFrame(geometry.frame(on: screen.frame), display: false)
            let host = NotchHostingView(rootView: NotchPresentationView(model: model, preferences: preferences, music: music,
                market: nil, geometry: geometry, expansion: expansion, autoHide: autoHide, write: {}, settings: {}, plugins: plugins))
            host.sizingOptions = []
            if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            app.activate(ignoringOtherApps: true)
            settle()
            precondition(host.bounds.size == geometry.size)
        }
        func click(_ point: NSPoint, in window: NSWindow) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
                NSApp.postEvent(event, atStart: false)
            }
            let until = Date().addingTimeInterval(0.05)
            while let event = app.nextEvent(matching: [.leftMouseDown, .leftMouseUp], until: until, inMode: .default, dequeue: true) {
                window.sendEvent(event)
            }
            settle()
        }
        func clickBar() {
            click(NSPoint(x: window.frame.width * 0.75, y: window.frame.height - base.height / 2), in: window)
        }
        func capture(_ name: String, in surface: NSWindow? = nil) throws -> NSBitmapImageRep {
            let view = (surface ?? window).contentView!
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("\(name).png"))
            return bitmap
        }
        func edgeColor(_ bitmap: NSBitmapImageRep) -> NSColor {
            bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh - 1)!.usingColorSpace(.sRGB)!
        }
        func verifyOpenBorder(_ lit: NSBitmapImageRep, _ dark: NSBitmapImageRep) {
            precondition(lit.pixelsWide == dark.pixelsWide && lit.pixelsHigh == dark.pixelsHigh)
            for row in 0..<3 {
                for column in (lit.pixelsWide / 5)..<(lit.pixelsWide * 4 / 5) {
                    precondition(lit.colorAt(x: column, y: row) == dark.colorAt(x: column, y: row), "Screen edge must have no horizontal stroke")
                }
            }
            let midY = lit.pixelsHigh / 2
            let sideWidth = Int(16 * CGFloat(lit.pixelsWide) / window.frame.width)
            func peak(_ image: NSBitmapImageRep, in range: Range<Int>) -> CGFloat {
                range.compactMap { image.colorAt(x: $0, y: midY)?.usingColorSpace(.sRGB)?.blueComponent }.max() ?? 0
            }
            for range in [0..<sideWidth, (lit.pixelsWide - sideWidth)..<lit.pixelsWide] {
                precondition(peak(lit, in: range) > peak(dark, in: range) + 0.1, "Both side strokes must remain")
            }
            precondition(edgeColor(lit).blueComponent > edgeColor(dark).blueComponent + 0.1, "Bottom stroke must remain")
        }

        precondition(!preferences.showsDaylight && !preferences.autoHide)
        model.date = time(12)
        mount(base)
        let baseline = try capture("off-collapsed")
        clickBar()
        precondition(expansion.expanded, "The injected AppKit click must expand the original bar")
        expansion.collapse()
        settle()
        let frame = window.frame
        preferences.showsDaylight = true
        settle()
        precondition(NotchPreferences(defaults: defaults).showsDaylight && window.frame == frame)
        let collapsedDay = try capture("day-collapsed")
        verifyOpenBorder(collapsedDay, baseline)
        let interiorX = baseline.pixelsWide * 3 / 4
        let interiorY = baseline.pixelsHigh / 2
        precondition(collapsedDay.colorAt(x: interiorX, y: interiorY) == baseline.colorAt(x: interiorX, y: interiorY))
        precondition(collapsedDay.colorAt(x: 0, y: baseline.pixelsHigh - 1) == baseline.colorAt(x: 0, y: baseline.pixelsHigh - 1))
        for (name, hour) in [("dawn", 7), ("dusk", 18), ("night", 23)] {
            model.date = time(hour)
            settle()
            _ = try capture("\(name)-collapsed")
        }

        clickBar()
        precondition(expansion.expanded, "The border must not intercept the existing expansion click")
        mount(base.expanded(true, layout: compact))
        precondition(window.frame.maxY == frame.maxY && (window.childWindows ?? []).isEmpty)
        model.date = time(12)
        preferences.showsDaylight = false
        settle()
        let expandedBaseline = try capture("off-expanded")
        preferences.showsDaylight = true
        var expandedColors: [NSColor] = []
        for (name, hour) in [("day", 12), ("dusk", 18), ("night", 23)] {
            model.date = time(hour)
            settle()
            let bitmap = try capture("\(name)-expanded")
            if hour == 12 { verifyOpenBorder(bitmap, expandedBaseline) }
            expandedColors.append(edgeColor(bitmap))
        }
        precondition(expandedColors[0].blueComponent > expandedColors[0].redComponent)
        precondition(expandedColors[1].redComponent > expandedColors[1].blueComponent)
        precondition(expandedColors[2].redComponent < expandedColors[1].redComponent / 2)
        clickBar()
        precondition(!expansion.expanded)

        mount(base)
        if !frame.insetBy(dx: -3, dy: -3).contains(NSEvent.mouseLocation), NSEvent.pressedMouseButtons == 0 {
            autoHide.start(window: window, didHide: {}, visibilityChanged: {})
            autoHide.updatePointer(at: NSPoint(x: frame.midX, y: frame.midY - 200))
            settle(0.55)
            precondition(autoHide.hidden && !window.isVisible)
            autoHide.updatePointer(at: NSPoint(x: frame.midX, y: frame.maxY - 1))
            settle()
            precondition(!autoHide.hidden && window.isVisible && window.frame == frame)
            autoHide.stop()
            print("PASS: existing auto-hide controller removes and restores the same window with the border enabled")
        } else {
            print("SKIP: auto-hide requires the pointer to be away from the probe bar")
        }

        preferences.setLayout(CompanionLayout(left: [.time], right: [.settings]))
        let camera = NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 24, layout: preferences.layout)
        mount(camera)
        precondition(camera.gap == 180 && window.frame.midX - (camera.size.width / 2 - camera.wing - camera.gap / 2) == screen.frame.midX)
        _ = try capture("night-simulated-camera-gap")
        print("PASS: minute continuity, native view click open/close, unchanged frame, no top stroke and retained side/bottom strokes; screen camera gap: \(base.gap) pt")

        window.orderOut(nil)
        preferences.showsDaylight = false
        let settingsSize = NSSize(width: 800 - SettingsMetrics.sidebarWidth, height: 480)
        let settingsWindow = NSWindow(contentRect: NSRect(origin: .zero, size: settingsSize), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        settingsWindow.title = L("陪伴")
        settingsWindow.isReleasedWhenClosed = false
        defer { settingsWindow.orderOut(nil) }
        func makeSettingsHost() -> NSHostingView<some View> {
            let host = NSHostingView(rootView: ScrollView {
                NotchDisplaySettingsCard(palette: .mono(.white), preferences: preferences, music: music)
                    .padding(.horizontal, SettingsMetrics.pageInset).padding(.top, 8)
            }.background(SettingsMetrics.page).preferredColorScheme(.light))
            host.sizingOptions = []
            return host
        }
        AppLocalization.shared.setEffective(.simplifiedChinese)
        var settings = makeSettingsHost()
        settingsWindow.contentView = settings
        settingsWindow.center()
        settingsWindow.makeKeyAndOrderFront(nil)
        settle()
        func attribute(_ node: NSObject, _ key: String) -> Any? {
            node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil
        }
        func nodes(_ node: NSObject) -> [NSObject] {
            [node] + ((attribute(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap(nodes)
        }
        func settingsFrame(_ name: String, roles: [String]) -> NSRect {
            for node in nodes(settingsWindow) + nodes(settings) {
                guard roles.contains(attribute(node, "accessibilityRole") as? String ?? ""),
                      ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].contains(where: { attribute(node, $0) as? String == L(name) }),
                      let frame = (attribute(node, "accessibilityFrame") as? NSValue)?.rectValue, !frame.isEmpty else { continue }
                return frame
            }
            fatalError("Missing settings element: \(L(name))")
        }
        func verifySettingsRow() -> (NSRect, NSRect) {
            let autoHideSwitch = settingsFrame("自动隐藏", roles: ["AXCheckBox", "AXSwitch"])
            let daylightSwitch = settingsFrame("天光边框", roles: ["AXCheckBox", "AXSwitch"])
            precondition(abs(autoHideSwitch.midY - daylightSwitch.midY) < 1 && autoHideSwitch.maxX < daylightSwitch.minX,
                         "Both switches must be on the same row")
            for caption in ["指针触及栏顶时显示", "边框随时间变色"] {
                let frame = settingsFrame(caption, roles: ["AXStaticText"])
                precondition(frame.height < 22, "Settings caption wraps at default width: \(L(caption)) \(frame)")
            }
            return (autoHideSwitch, daylightSwitch)
        }
        let (autoHideSwitch, daylightSwitch) = verifySettingsRow()
        func clickSwitch(_ frame: NSRect) {
            click(settingsWindow.convertPoint(fromScreen: NSPoint(x: frame.midX, y: frame.midY)), in: settingsWindow)
        }
        clickSwitch(daylightSwitch)
        precondition(preferences.showsDaylight && !preferences.autoHide)
        _ = try capture("settings-same-row", in: settingsWindow)
        clickSwitch(autoHideSwitch)
        precondition(preferences.showsDaylight && preferences.autoHide)
        clickSwitch(daylightSwitch)
        let reloaded = NotchPreferences(defaults: defaults)
        precondition(!reloaded.showsDaylight && reloaded.autoHide)
        print("PASS: two same-row settings switches click and persist independently")
        preferences.autoHide = false
        preferences.showsDaylight = true
        for language in [AppLanguage.traditionalChinese, .english] {
            AppLocalization.shared.setEffective(language)
            settings = makeSettingsHost()
            settingsWindow.contentView = settings
            settle()
            _ = verifySettingsRow()
            _ = try capture("settings-same-row-\(language.lprojCode)", in: settingsWindow)
        }
        print("PASS: both settings captions render on one line at default width in zh-Hans, zh-Hant and en")
        print(output.standardizedFileURL.path)
    }
}

private struct DaylightProbeMusic: MusicExecuting {
    func execute(_ command: MusicCommand) async throws -> Data { Data("{}".utf8) }
}
