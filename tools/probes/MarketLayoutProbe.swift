import AppKit
import SwiftUI

/// Deterministic UI fixture, never used by the production app.
private struct PreviewMarket: MarketDataProviding {
    func quote(asset: MarketAsset) async throws -> MarketQuote {
        let values: [MarketAsset: (Double, Double)] = [.btc: (78314.10, 0.207), .eth: (2299.57, 1.172), .hype: (86.767, -1.526), .xau: (3909.97, 0.443)]
        let value = values[asset]!
        return MarketQuote(price: value.0, changePercent: value.1, time: Date())
    }
    func stream(assets: [MarketAsset], receive: @escaping @Sendable (MarketAsset, MarketQuote) -> Void) async throws {
        for asset in MarketAsset.presets { receive(asset, try await quote(asset: asset)) }
        while !Task.isCancelled { try await Task.sleep(nanoseconds: 10_000_000_000) }
    }
}

@main struct MarketLayoutProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApplication.shared.finishLaunching()
        let domain = "dengzai-market-layout-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let market = MarketStore(defaults: defaults, provider: PreviewMarket())
        market.setVisible(true)
        defaults.set(false, forKey: "autoMuteInCalls")
        let model = ClockModel(defaults: defaults)
        model.muted = false; model.callActive = true
        precondition(model.soundSuppressed, "Calls must always silence the clock, even with an old disabled preference")
        model.callActive = false
        precondition(!model.soundSuppressed)
        model.date = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 10, minute: 24, second: 12))!
        let window = DengzaiPanel(contentRect: NSRect(x: 200, y: 250, width: 242, height: 300), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.filtersClockClicks = true
        window.isMovableByWindowBackground = false
        window.backgroundColor = .clear
        let root = ClockHostingView(rootView: ClockModeView(model: model, market: market, write: {}, settings: {}), cabinetColor: { model.theme.instrument.shell[0] })
        window.contentView = root
        window.orderFrontRegardless()
        func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.08)) }
        wait()
        func fit() -> NSSize {
            root.layoutSubtreeIfNeeded()
            let size = root.fittingSize
            window.setContentSize(size)
            root.frame = NSRect(origin: .zero, size: size)
            root.layoutSubtreeIfNeeded()
            return size
        }
        let output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        func capture(_ name: String) throws {
            root.display()
            let bitmap = root.bitmapImageRepForCachingDisplay(in: root.bounds)!
            root.cacheDisplay(in: root.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name + ".png"))
        }
        let reference = fit()
        func hit(_ point: NSPoint) -> NSView? {
            root.hitTest(root.convert(point, to: root.superview))
        }
        for x: CGFloat in [110, 140, 170] {
            wait() // Let WindowServer commit the previous origin before making new native events.
            let local = NSPoint(x: x, y: root.isFlipped ? root.bounds.height - 27 : 27)
            precondition(window.clockPointer.region(at: root.convert(local, to: nil), in: root) == nil, "Gap must remain free of controls")
            let down = root.convert(local, to: nil)
            let origin = window.frame.origin
            func event(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent {
                NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            }
            NSApp.postEvent(event(.leftMouseUp, down), atStart: true)
            NSApp.postEvent(event(.leftMouseDragged, NSPoint(x: down.x + 16, y: down.y + 8)), atStart: true)
            window.sendEvent(event(.leftMouseDown, down))
            precondition(abs(window.frame.origin.x - origin.x - 16) <= 1 && abs(window.frame.origin.y - origin.y - 8) <= 1, "Blank gap must drag through the native host")
        }
        var regions: [ClockPointerRegionView] = []
        func collect(_ view: NSView) {
            if let region = view as? ClockPointerRegionView { regions.append(region) }
            view.subviews.forEach(collect)
        }
        collect(root)
        let actions = regions.filter { $0.role == .action }
        precondition(actions.count == 7, "Ticker, flight, time, speaker and three keys must register actions: \(actions.count)")
        precondition(regions.filter { $0.role == .nativeControl }.count == 1)
        for region in actions {
            wait()
            let point = region.convert(NSPoint(x: region.bounds.midX, y: region.bounds.midY), to: nil)
            precondition(window.clockPointer.region(at: point, in: root) === region)
            var calls = 0
            let original = region.action
            let originalPressed = region.pressed
            region.pressed = { _ in }
            region.action = { calls += 1 }
            func event(_ type: NSEvent.EventType, _ location: NSPoint) -> NSEvent {
                NSEvent.mouseEvent(with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            }
            NSApp.postEvent(event(.leftMouseUp, point), atStart: true)
            window.sendEvent(event(.leftMouseDown, point))
            precondition(calls == 1, "Click must activate exactly once")
            NSApp.postEvent(event(.leftMouseUp, point), atStart: true)
            NSApp.postEvent(event(.leftMouseDragged, NSPoint(x: point.x + 12, y: point.y + 5)), atStart: true)
            window.sendEvent(event(.leftMouseDown, point))
            precondition(calls == 1, "Drag from action must not activate")
            wait()
            NSApp.postEvent(event(.leftMouseUp, point), atStart: true)
            window.sendEvent(event(.leftMouseDown, point))
            precondition(calls == 2, "Next click must recover after drag")
            region.action = original
            region.pressed = originalPressed
        }
        if let native = regions.first(where: { $0.role == .nativeControl }) {
            let point = native.convert(NSPoint(x: native.bounds.midX, y: native.bounds.midY), to: nil)
            let local = root.convert(point, from: nil)
            guard let slider = hit(local) as? ClockSoundSlider else { preconditionFailure("Capture surface must not obscure the native sound slider") }
            let originalChange = slider.changed
            var changes = 0
            slider.changed = { _ in changes += 1 }
            let origin = window.frame.origin
            func soundEvent(_ type: NSEvent.EventType) -> NSEvent {
                NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            }
            NSApp.postEvent(soundEvent(.leftMouseUp), atStart: true)
            window.sendEvent(soundEvent(.leftMouseDown))
            precondition(changes == 1 && window.frame.origin == origin, "Native slider must commit once without dragging the clock")
            slider.changed = originalChange
        }
        print("PASS: real host blank gaps drag; all seven action regions click once, suppress on drag and recover; sound retains native ownership")

        for asset in MarketAsset.presets {
            market.asset = asset; wait()
            let current = fit()
            precondition(abs(current.width - reference.width) < 1 && abs(current.height - reference.height) < 1)
        }
        precondition(market.quotes.count == 4)
        try capture("clock-instrument-markets")
        model.fontStyle = .digital; wait(); _ = fit()
        try capture("clock-instrument-digital")
        model.use24Hour = false; wait(); let twelve = fit()
        try capture("clock-instrument-12h")
        model.use24Hour = true; wait(); let twentyFour = fit()
        precondition(twelve == twentyFour)
        model.numberVisibilityRaw = NumberVisibility.full.rawValue; wait()
        precondition(fit() == twentyFour)
        print("PASS: four cached quotes, fixed instrument dimensions, 12/24 hour and companion seconds independence")
        model.showsFlightDisplay = false; wait()
        let withoutFlight = fit()
        precondition(reference.width - withoutFlight.width == ClockInstrumentLayout.screenSide + ClockInstrumentLayout.screenGap)
        precondition(withoutFlight.height == reference.height)
        try capture("clock-instrument-no-flight")
        precondition(!ClockModel(defaults: defaults).showsFlightDisplay, "Setting must persist")
        model.showsFlightDisplay = true; wait()
        precondition(fit() == reference)
        print("PASS: flight screen hides, shell and ticker shrink 82pt, preference restores, showing restores dimensions")
        for index in clockThemes.indices {
            model.themeIndex = index
            model.use24Hour = false
            model.date = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 10, minute: 24, second: 12))!
            RunLoop.main.run(until: Date().addingTimeInterval(0.45)); let themedSize = fit(); precondition(themedSize == reference, "Theme \(model.theme.id) changed dimensions: \(themedSize) vs \(reference)")
            try capture("clock-" + model.theme.id)
            model.date = model.date.addingTimeInterval(46)
            RunLoop.main.run(until: Date().addingTimeInterval(0.45))
            try capture("clock-" + model.theme.id + "-countdown")
        }
        let enabled = fit()
        market.enabled = false; wait()
        let disabled = fit()
        precondition(disabled.height < enabled.height)
        market.setVisible(false)
        window.orderOut(nil)
        print("PASS: separate market strip can be hidden; clock remains digital")
    }
}
