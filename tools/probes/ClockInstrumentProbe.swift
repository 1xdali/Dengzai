import AppKit
import SwiftUI
import QuartzCore

/// Native lifecycle checks; no network, real flight actions, drafts or preferences.
@main struct ClockInstrumentProbe {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory); app.finishLaunching()
        let window = NSPanel(contentRect: NSRect(x: -1800, y: 200, width: 328, height: 24), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let strip = ClockMarketStripView(frame: window.contentRect(forFrameRect: window.frame))
        window.contentView = strip; window.orderFrontRegardless()
        let quote = MarketQuote(price: 78000, changePercent: 0.2, time: Date())
        strip.configure(quotes: [.btc: quote], selected: .btc, active: true)
        strip.layoutSubtreeIfNeeded()
        let track = strip.layer!.sublayers!.first!
        precondition(track.animation(forKey: "ticker") != nil)
        func wait(_ interval: Double) { RunLoop.main.run(until: Date().addingTimeInterval(interval)) }
        wait(0.15)
        let before = track.presentation()!.transform.m41
        strip.configure(quotes: [.btc: .init(price: 78001, changePercent: 0.3, time: Date())], selected: .eth, active: true)
        wait(0.15)
        let after = track.presentation()!.transform.m41
        precondition(after < before, "Quote updates must keep scrolling forward")
        let previousWidth = track.sublayers!.first!.bounds.width
        let previousOffset = track.presentation()!.transform.m41
        strip.configure(quotes: [.btc: .init(price: 78314000.10, changePercent: 10.33, time: Date())], selected: .btc, active: true)
        wait(0.03)
        precondition(track.sublayers!.first!.bounds.width > previousWidth)
        precondition(abs(track.presentation()!.transform.m41 - previousOffset) < 3, "Digit-width changes must preserve the visible scroll anchor")

        strip.mouseEntered(with: NSEvent())
        precondition(track.speed == 0)
        strip.mouseExited(with: NSEvent())
        precondition(track.speed == 1)
        strip.configure(quotes: [.btc: quote], selected: .btc, active: false)
        precondition(track.animationKeys()?.isEmpty != false)
        strip.configure(quotes: [.btc: quote], selected: .btc, active: true, staleAssets: [.btc])
        precondition(track.animation(forKey: "ticker") != nil)
        strip.removeFromSuperview()
        precondition(track.animationKeys()?.isEmpty != false)
        precondition(track.sublayers?.count == 8)
        precondition(track.sublayers?.allSatisfy { $0.contents != nil } == true)
        let cellFrames = track.sublayers!.map(\.frame)
        for index in 1..<cellFrames.count {
            precondition(abs(cellFrames[index].minX - cellFrames[index - 1].maxX - 12) < 0.01, "All contract gaps must be identical")
        }
        print("PASS: ticker moves, quote updates retain motion, hover pauses/resumes, reduced motion and removal stop animation")
        if CommandLine.arguments.contains("--ticker-only") { window.orderOut(nil); return }
        let plane = EfficientFlightIconView(frame: NSRect(x: 0, y: 0, width: 22, height: 22))
        window.contentView = plane
        plane.configure(active: true, tint: .yellow, dotMatrix: true)
        plane.layoutSubtreeIfNeeded()
        let aircraft = plane.layer!.sublayers!.last!
        precondition(aircraft.animationKeys()?.isEmpty == false)
        precondition(aircraft.mask?.contents != nil)
        plane.configure(active: false, tint: .yellow, dotMatrix: true)
        precondition(aircraft.animationKeys()?.isEmpty != false)
        window.orderOut(nil)
        let plate = DengzaiPanel(contentRect: NSRect(x: 100, y: 100, width: 360, height: 200), styleMask: .borderless, backing: .buffered, defer: false)
        plate.isReleasedWhenClosed = false
        plate.filtersClockClicks = true
        let metalHost = ClockHostingView(rootView: Color.clear.frame(width: 324, height: 168).modifier(ClockCabinet(scale: 1, showsBorder: true)))
        metalHost.frame = NSRect(x: 0, y: 0, width: 360, height: 200)
        plate.contentView = NSView(frame: metalHost.frame)
        precondition(!metalHost.mouseDownCanMoveWindow)
        plate.orderFrontRegardless()
        func pointer(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: plate.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        plate.contentView = metalHost
        for point in [NSPoint(x: 8, y: 8), NSPoint(x: 180, y: 8), NSPoint(x: 352, y: 100), NSPoint(x: 180, y: 100), NSPoint(x: 180, y: 192)] {
            wait(0.08)
            let origin = plate.frame.origin
            NSApp.postEvent(pointer(.leftMouseUp, point), atStart: true)
            NSApp.postEvent(pointer(.leftMouseDragged, NSPoint(x: point.x + 12, y: point.y + 6)), atStart: true)
            plate.sendEvent(pointer(.leftMouseDown, point))
            precondition(abs(plate.frame.origin.x - origin.x - 12) <= 1 && abs(plate.frame.origin.y - origin.y - 6) <= 1)
            precondition(!plate.allowsClockClick)
        }
        precondition(ClockSoundGeometry.slot(in: NSRect(x: 0, y: 0, width: 32, height: 22)).width == 15)
        print("PASS: hosted metal surface drags from corners, edges and centre without duplicate movement; sound groove is 15pt")
        let sound = ClockSoundSlider(frame: NSRect(x: 0, y: 0, width: 32, height: 22))
        sound.minValue = 0; sound.maxValue = 1
        plate.contentView = sound; plate.orderFrontRegardless()
        var changes: [Bool] = []
        sound.changed = { changes.append($0) }
        let fixedOrigin = plate.frame.origin
        func soundGesture(from: CGFloat, to: CGFloat) {
            NSApp.postEvent(pointer(.leftMouseUp, NSPoint(x: to, y: 11)), atStart: true)
            sound.mouseDown(with: pointer(.leftMouseDown, NSPoint(x: from, y: 11)))
        }
        soundGesture(from: 10, to: 10)
        precondition(changes == [true], "Click must latch the push switch on once")
        soundGesture(from: 18, to: 5)
        precondition(changes == [true, false], "Pull left must switch off")
        soundGesture(from: 5, to: 20)
        precondition(changes == [true, false, true], "Push right must switch on")
        precondition(plate.frame.origin == fixedOrigin)
        plate.orderOut(nil)
        print("PASS: side push switch latches once per click and supports left/right pushing without moving panel")

        print("PASS: round-dot aircraft retains the existing flight compositor animation and stops when inactive")
    }
}
