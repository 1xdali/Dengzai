import AppKit
import ApplicationServices
import SwiftUI
import QuartzCore

private struct ThemeProbeMarket: MarketDataProviding {
    func quote(asset: MarketAsset) async throws -> MarketQuote { throw CancellationError() }
    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        for (index, asset) in MarketAsset.presets.enumerated() {
            receive(asset, MarketQuote(price: [98_233.1, 3_811.4, 47.23, 4_010.2][index], changePercent: Double(index) - 1.35, time: Date()))
        }
        try await Task.sleep(nanoseconds: 60_000_000_000)
    }
}

@main struct ClockThemeSwitchProbe {
    @MainActor static func main() {
        setbuf(stdout, nil)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)

        let suite = "dengzai.clock-theme-probe.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = ClockModel(defaults: defaults)
        model.use24Hour = true
        let initialTime = Calendar.current.date(bySettingHour: 12, minute: 34, second: 0, of: Date())!
        model.date = initialTime
        let pixelStart = CommandLine.arguments.contains("--pixel-start")
        if pixelStart { model.themeIndex = clockThemes.firstIndex { $0.id == "pixel" }! }
        let hasMarket = !CommandLine.arguments.contains("--without-market")
        let market = MarketStore(defaults: defaults, provider: ThemeProbeMarket())
        if hasMarket { market.setVisible(true) }
        defer { market.setVisible(false) }
        let weather = WeatherStore(defaults: defaults)
        weather.networkAllowed = false
        let settingsMode = CommandLine.arguments.contains("--settings")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("theme-switch-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let preferences = PreferencesController(store: NoteStore(directory: directory, readToken: { "" }), model: model,
                                                market: hasMarket ? market : nil, frameAutosaveName: nil)
        let host = ClockHostingView(rootView: ClockModeView(model: model, market: hasMarket ? market : nil,
                                                           weather: weather, write: {}, settings: {}),
                                    leverModel: model, cabinetColor: { model.theme.instrument.shell[0] })
        let captureLever = CommandLine.arguments.contains("--capture-lever")
        let window = DengzaiPanel(contentRect: NSRect(origin: NSPoint(x: captureLever ? 140 : -1600, y: 100), size: host.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.filtersClockClicks = true
        window.backgroundColor = .clear
        window.orderFrontRegardless()
        if settingsMode { preferences.show(page: .clock) }
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        let quoteDeadline = Date().addingTimeInterval(3)
        while hasMarket && market.quotes.count < MarketAsset.presets.count && Date() < quoteDeadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        precondition(!hasMarket || market.quotes.count == MarketAsset.presets.count, "Synthetic ticker quotes did not arrive")
        if settingsMode { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }

        func labels(in node: NSObject) -> [String] {
            let children = node.responds(to: NSSelectorFromString("accessibilityChildren"))
                ? node.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] : []
            let values = ["accessibilityLabel", "accessibilityTitle"].compactMap { key in
                node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) as? String : nil
            }
            return values + children.flatMap(labels)
        }
        let initialLabels = labels(in: window) + labels(in: host)
        guard initialLabels.contains(LF("当前时间 %@", "12:34")) else {
            fatalError("Missing initial time in \(initialLabels)")
        }
        model.date = initialTime.addingTimeInterval(60)
        RunLoop.current.run(until: Date().addingTimeInterval(0.08))
        let updatedLabels = labels(in: window) + labels(in: host)
        guard updatedLabels.contains(LF("当前时间 %@", "12:35")) else {
            fatalError("Missing updated time in \(updatedLabels)")
        }
        print("PASS: hosted clock updates its readout at the minute boundary")

        if !hasMarket {
            HydrationReminderScheduler.shared.triggerReminder()
            RunLoop.current.run(until: Date().addingTimeInterval(0.55))
            let hydrationLabels = labels(in: window) + labels(in: host)
            guard hydrationLabels.contains(L("喝水提醒")) else {
                fatalError("Hydration did not replace the weather screen: \(hydrationLabels)")
            }
            HydrationReminderScheduler.shared.clearReminder()
            RunLoop.current.run(until: Date().addingTimeInterval(0.55))
            let weatherLabels = labels(in: window) + labels(in: host)
            guard weatherLabels.contains(L("天气")) else {
                fatalError("Weather did not return: \(weatherLabels)")
            }
            print("PASS: hydration temporarily takes over the weather screen")
        }

        func find<Native: NSView>(_ type: Native.Type, in view: NSView) -> Native? {
            if let match = view as? Native { return match }
            return view.subviews.lazy.compactMap { find(type, in: $0) }.first
        }
        let lever = find(ClockThemeLeverView.self, in: host)!
        if !settingsMode && hasMarket {
            checkLever(lever, host: host, window: window, model: model, defaults: defaults)
        }
        func capture(_ name: String) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            let directory = URL(fileURLWithPath: ".build/previews/clock-lever", isDirectory: true)
            try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let capture = Process()
            capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            capture.arguments = ["-x", "-o", "-l", String(window.windowNumber), directory.appendingPathComponent("\(name).png").path]
            try! capture.run()
            capture.waitUntilExit()
            precondition(capture.terminationStatus == 0, "Clock screenshot unavailable")
        }
        var oldTicker = find(ClockMarketStripView.self, in: host)
        var oldSlider = find(ClockSoundSlider.self, in: host)
        precondition(!hasMarket || oldTicker != nil)
        precondition(oldSlider != nil, "The clock must mount its native sound slider")
        let originalFrame = window.frame
        let originalSize = host.fittingSize
        var tickerReplacements = 0
        var sliderReplacements = 0

        var samples: [(theme: String, milliseconds: Double)] = []
        let sequence = pixelStart ? [0, 4, 0] + Array(clockThemes.indices.dropFirst()) + [0] : Array(clockThemes.indices.dropFirst()) + [0, 8, 7, 6, 5, 1, 4, 2, 3, 0]
        for (step, index) in sequence.enumerated() {
            let start = ProcessInfo.processInfo.systemUptime
            model.themeIndex = index
            let appearance: NSAppearance.Name = ThemePalette.glint(model.theme).isDark ? .darkAqua : .aqua
            if window.appearance?.name != appearance { window.appearance = NSAppearance(named: appearance) }
            host.needsDisplay = true
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            CATransaction.flush()
            if settingsMode {
                RunLoop.current.run(until: Date().addingTimeInterval(0.001))
                for visible in app.windows where visible.isVisible {
                    visible.contentView?.layoutSubtreeIfNeeded()
                    visible.displayIfNeeded()
                }
                CATransaction.flush()
            }
            samples.append((model.theme.id, (ProcessInfo.processInfo.systemUptime - start) * 1000))
            print(String(format: "Switch to %@: %.2f ms", model.theme.id, samples.last!.milliseconds))
            let nextTicker = find(ClockMarketStripView.self, in: host)
            let nextSlider = find(ClockSoundSlider.self, in: host)
            if oldTicker !== nextTicker { tickerReplacements += 1 }
            if oldSlider !== nextSlider { sliderReplacements += 1 }
            oldTicker = nextTicker
            oldSlider = nextSlider
            precondition(window.contentView === host && window.frame == originalFrame && host.fittingSize == originalSize)
            precondition(model.theme.id == clockThemes[index].id)
            precondition(defaults.string(forKey: "instrumentTheme") == clockThemes[index].id)
            if captureLever {
                capture(model.theme.id)
                if step == sequence.count - 1 {
                    _ = lever.pull(leftBy: ClockThemeLeverView.pullDistance)
                    capture("metal-pulled")
                    lever.returnToRest()
                    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
                }
            }
        }

        let times = samples.sorted { $0.milliseconds < $1.milliseconds }
        let slowest = times.last!
        print(String(format: "Desktop theme switch (ticker %@): median %.2f ms, max %.2f ms (%@); remounts: ticker %d, sound slider %d",
                     hasMarket ? "on" : "off", times[times.count / 2].milliseconds, slowest.milliseconds, slowest.theme, tickerReplacements, sliderReplacements))
        precondition(tickerReplacements == 0 && sliderReplacements == 0, "Theme changes must keep the live screen views mounted")
        window.orderOut(nil)
        preferences.dismiss()
    }

    @MainActor private static func checkLever(_ lever: ClockThemeLeverView, host: NSView, window: DengzaiPanel, model: ClockModel, defaults: UserDefaults) {
        let originalFrame = window.frame
        let originalTheme = model.theme.id
        let grip = lever.convert(ClockThemeLeverView.restingGrip, to: nil)
        let halfway = NSPoint(x: grip.x - ClockThemeLeverView.pullDistance / 2, y: grip.y)
        let full = NSPoint(x: grip.x - ClockThemeLeverView.pullDistance - 20, y: grip.y)
        let pivot = ClockThemeLeverView.pivot
        let originalGrip = ClockThemeLeverView.restingGrip
        let armLength = originalGrip.y - pivot.y
        precondition(lever.gripPosition == originalGrip && originalGrip.x == pivot.x && armLength == 33,
                     "The original upright lever must be preserved at rest")
        precondition(!lever.pull(leftBy: ClockThemeLeverView.pullDistance / 2))
        let pulledGrip = lever.gripPosition
        precondition(pulledGrip.x < originalGrip.x && pulledGrip.y < originalGrip.y && pulledGrip.y > pivot.y)
        precondition(abs(hypot(pulledGrip.x - pivot.x, pulledGrip.y - pivot.y) - armLength) < 0.01,
                     "The lever must rotate about the socket, not stretch")
        lever.returnToRest()
        var changes: [String] = []
        let subscription = model.$themeIndex.dropFirst().sink { changes.append(clockThemes[$0].id) }
        defer { subscription.cancel() }
        func event(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        func gesture(_ start: NSPoint, through positions: [NSPoint]) {
            let hitPoint = host.superview?.convert(start, from: nil) ?? start
            guard let responder = host.hitTest(hitPoint) else { preconditionFailure("Missing clock responder at \(start)") }
            let events = positions.map { event(.leftMouseDragged, $0) } + [event(.leftMouseUp, positions.last ?? start)]
            for next in events.reversed() { NSApp.postEvent(next, atStart: true) }
            responder.mouseDown(with: event(.leftMouseDown, start))
            precondition(lever.gripPosition == originalGrip, "Releasing must restore the original upright position")
        }
        gesture(grip, through: [])
        gesture(grip, through: [NSPoint(x: grip.x, y: grip.y - 50)])
        gesture(grip, through: [NSPoint(x: grip.x + 50, y: grip.y)])
        gesture(grip, through: [halfway])
        gesture(grip, through: [halfway, grip])
        precondition(changes.isEmpty && window.frame == originalFrame,
                     "Only a full leftward pull should change the theme: \(changes), \(window.frame), expected \(originalFrame)")
        gesture(grip, through: [halfway, full, grip, full])
        precondition(changes.count == 1 && changes.last != originalTheme, "A pull beyond the grip must shuffle exactly once")
        precondition(window.contentView === host && window.frame == originalFrame)
        precondition(lever.accessibilityPerformPress())
        precondition(changes.count == 2)
        let catalog = Set(clockThemes.map(\.id))
        while changes.count < catalog.count * 2 {
            let count = changes.count
            gesture(grip, through: [full])
            precondition(changes.count == count + 1 && window.frame == originalFrame)
            precondition(lever.accessibilityValue() as? String == model.theme.name)
        }
        precondition(Set(changes.prefix(catalog.count)) == catalog && Set(changes.suffix(catalog.count)) == catalog)
        precondition(zip(changes, changes.dropFirst()).allSatisfy { $0.0 != $0.1 }, "Themes must not repeat across rounds")
        precondition(ClockModel(defaults: defaults).theme.id == model.theme.id, "Shuffled theme must survive model reload")
        let body = NSPoint(x: window.frame.width - 8, y: window.frame.height / 2)
        gesture(body, through: [NSPoint(x: body.x + 21, y: body.y)])
        precondition(window.frame.minX > originalFrame.minX + 4 && window.frame.size == originalFrame.size && changes.count == catalog.count * 2,
                     "Dragging the cabinet must move the window without switching themes: \(window.frame), originally \(originalFrame)")
        window.setFrame(originalFrame, display: false)
        print("PASS: upright lever, rigid left pivot, spring target, one change per pull, two full theme rounds and cabinet drag (AppKit events)")
    }
}
