import AppKit
import SwiftUI

// Synthetic tickets, isolated preferences/storage, native nonactivating panels.
@main struct SouvenirFlipProbe {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let panel = ControlFloatingPanel(contentRect: NSRect(x: 50, y: 50, width: 1260, height: 434), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: VStack(spacing: 10) {
            row(reduced: false)
            row(reduced: true)
        }.padding(10).foregroundStyle(HissoryChrome.ink).background(HissoryChrome.paper))
        panel.contentView = host; panel.orderFrontRegardless(); pump()
        let front = try snapshot(host, name: "souvenir-front")
        for row in 0..<2 {
            for column in 0..<5 {
                let x = CGFloat(130 + column * 250), top = CGFloat(111 + row * 212)
                click(panel, x: x, top: top)
                precondition(try! snapshot(host) != front, "City did not flip")
                click(panel, x: x, top: top)
                precondition(try! snapshot(host) == front, "City did not return")
            }
        }
        click(panel, x: 12, top: 12)
        precondition(try! snapshot(host) != front, "Padding hit failed")
        click(panel, x: 12, top: 12)
        precondition(try! snapshot(host) == front)
        for row in 0..<2 {
            for column in 0..<5 { click(panel, x: CGFloat(130 + column * 250), top: CGFloat(111 + row * 212)) }
        }
        _ = try snapshot(host, name: "souvenir-back")
        panel.orderOut(nil)

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var ledger = FlightLedger(); ledger.recover()
        let start = Date(timeIntervalSince1970: 1000)
        ledger.tickets = FlightSouvenir.catalog.enumerated().map { i, item in
            FocusFlight(origin: FlightCity.city("DLC"), destination: FlightCity.city(item.id), startedAt: start, endedAt: start.addingTimeInterval(Double(i+1)*1500), focusedSeconds: 1500)
        }
        try JSONEncoder().encode(ledger).write(to: folder.appendingPathComponent("flights.json"))
        let store = FlightStore(directory: folder); store.finishHistoryLoad()
        let tracker = HissoryTracker(directory: folder.appendingPathComponent("history"), legacyFile: folder.appendingPathComponent("absent.json"))
        tracker.finishHistoryLoad()
        let suite = "souvenir-probe-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("纪念品", forKey: "hissory-view")
        let collection = NSHostingView(rootView: HissoryContentView(tracker: tracker, flights: store).defaultAppStorage(defaults).frame(width: 260, height: 450))
        let gridPanel = ControlFloatingPanel(contentRect: NSRect(x: 100, y: 100, width: 260, height: 450), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        gridPanel.contentView = collection; gridPanel.orderFrontRegardless(); pump()
        let gridFront = try snapshot(collection, name: "souvenir-collection-front")
        click(gridPanel, x: 130, top: 130)
        let gridBack = try snapshot(collection, name: "souvenir-collection-back")
        precondition(gridBack != gridFront)
        click(gridPanel, x: 130, top: 130)
        precondition(try! snapshot(collection) == gridFront)
        // Scroll the actual native clip view to the last earned city.
        guard let scroll = scrollView(in: collection), let document = scroll.documentView else {
            preconditionFailure("Collection native scroll view missing")
        }
        scroll.contentView.scroll(to: NSPoint(x: 0, y: document.bounds.height - scroll.contentView.bounds.height))
        scroll.reflectScrolledClipView(scroll.contentView)
        pump()
        let scrolled = try snapshot(collection, name: "souvenir-collection-scrolled")
        precondition(scrolled != gridFront, "Collection did not scroll")
        click(gridPanel, x: 130, top: 330)
        precondition(try! snapshot(collection, name: "souvenir-collection-scrolled-back") != scrolled)
        click(gridPanel, x: 130, top: 330)
        precondition(try! snapshot(collection) == scrolled)
        gridPanel.orderOut(nil)
        print("PASS: five cities × normal/reduced motion click/return; padding hit; actual 260×450 collection with header click/return. Synthetic storage only.")
    }
    @MainActor static func scrollView(in view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView { return scroll }
        for child in view.subviews { if let scroll = scrollView(in: child) { return scroll } }
        return nil
    }
    static func row(reduced: Bool) -> some View {
        HStack(spacing: 10) {
            ForEach(FlightSouvenir.catalog) { item in
                SouvenirFlipCard(souvenir: item, reduceMotion: reduced).frame(width: 240)
            }
        }.frame(height: 202)
    }
    @MainActor static func pump() { RunLoop.main.run(until: Date().addingTimeInterval(0.5)) }
    @MainActor static func click(_ panel: NSWindow, x: CGFloat, top: CGFloat) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: panel.frame.height-top), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 0)!
            panel.sendEvent(event)
        }
        pump()
    }
    @MainActor static func snapshot(_ view: NSView, name: String? = nil) throws -> Data {
        view.layoutSubtreeIfNeeded(); view.window?.displayIfNeeded()
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let data = bitmap.representation(using: .png, properties: [:])!
        if let name { try data.write(to: URL(fileURLWithPath: ".build/" + name + ".png")) }
        return data
    }
}
