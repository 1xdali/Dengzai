import AppKit
import ApplicationServices
import SwiftUI

@main struct CompanionToolbarPreviewProbe {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.finishLaunching()
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)

        let domain = "dengzai.toolbar-preview-probe.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(try JSONEncoder().encode(["left": ["lamp", "market"], "right": ["settings"]]), forKey: NotchPreferences.layoutKey)
        let preferences = NotchPreferences(defaults: defaults)
        precondition(preferences.layout == CompanionLayout(left: [.market], right: [.settings]))
        preferences.setLayout(.standard())
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(domain)
        defer { try? FileManager.default.removeItem(at: root) }
        let listings = try [("hissory", "时间小蛇"), ("answer-book", "答案之书"), ("calc-pad", "投资算盘")].map { id, name in
            let package = try JSONEncoder().encode(PluginPackage(id: id, version: "1.0.0", api: PluginFiles.api, executable: Data([0])))
            let listing = PluginListing(id: id, name: name, summary: "", version: "1.0.0", url: root, sha256: PluginFiles.digest(package))
            try PluginFiles.writePackage(package, listing: listing, root: root)
            return listing
        }
        let plugins = PluginManager(root: root, catalog: listings, bundledPackages: nil)
        let host = NSHostingView(rootView: ScrollView {
            CompanionToolbarEditor(preferences: preferences, plugins: plugins, provider: .appleMusic, palette: .mono(.white))
                .padding(20).frame(width: 540).background(.white)
        }.frame(width: 540, height: 540))
        let window = NSWindow(contentRect: NSRect(x: 100, y: 200, width: 540, height: 480), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.setContentSize(host.fittingSize)
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        defer { window.orderOut(nil) }

        let output = URL(fileURLWithPath: ".build/previews/companion-toolbar", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try verifyIconSizing(output: output)
        let disconnectedMusic = CompanionItemView(item: .nowPlaying, context: .bar, model: ClockModel(defaults: defaults),
            preferences: preferences, music: AppleMusicStore(), market: nil, write: {}, settings: {}, close: {})
            .frame(width: CompanionItem.nowPlaying.slotWidth())
            .foregroundStyle(.white)
        let connectHost = NSHostingView(rootView: disconnectedMusic)
        precondition(connectHost.fittingSize.height > 0 && connectHost.fittingSize.height < 20,
                     "The disconnected Apple Music button must fit on one line: \(connectHost.fittingSize)")
        let connection = ImageRenderer(content: disconnectedMusic.frame(height: 32).background(.black))
        connection.scale = 2
        let connectionBitmap = NSBitmapImageRep(cgImage: connection.cgImage!)
        try connectionBitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("music-connect.png"))
        print("PASS: disconnected Apple Music fits on one line at the standard bar slot width")

        func settle() {
            RunLoop.main.run(until: Date().addingTimeInterval(0.25))
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
        }
        func read(_ node: NSObject, _ key: String) -> Any? {
            node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil
        }
        func nodes(_ node: NSObject) -> [NSObject] {
            [node] + ((read(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap(nodes)
        }
        func label(_ node: NSObject) -> String? {
            (read(node, "accessibilityLabel") as? String) ?? (read(node, "accessibilityTitle") as? String)
        }
        func frame(_ identifier: String) -> CGRect {
            let all = nodes(window) + nodes(host)
            let matches = all.filter { read($0, "accessibilityIdentifier") as? String == identifier || label($0) == identifier }
            guard let rect = matches.compactMap({ (read($0, "accessibilityFrame") as? NSValue)?.rectValue }).first(where: { !$0.isEmpty }) else {
                fatalError("Missing \(identifier); found \(all.compactMap(label))")
            }
            return rect
        }
        func drag(from source: CGRect, to destination: CGPoint) {
            drag(from: source, through: [destination]) { _ in }
        }
        func drag(from source: CGRect, through waypoints: [CGPoint], held: (Int) -> Void) {
            let primaryTop = NSScreen.screens[0].frame.maxY
            let start = CGPoint(x: source.midX, y: primaryTop - source.midY)
            let cursor = CGEvent(source: nil)?.location ?? start
            var delivered: Set<NSEvent.EventType> = []
            func pump(_ seconds: TimeInterval) {
                let deadline = Date().addingTimeInterval(seconds)
                while Date() < deadline, let event = app.nextEvent(matching: .any, until: deadline, inMode: .default, dequeue: true) {
                    if event.windowNumber == window.windowNumber { delivered.insert(event.type) }
                    app.sendEvent(event)
                }
            }
            func post(_ type: CGEventType, at point: CGPoint) {
                CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
            }
            post(.mouseMoved, at: start)
            pump(0.12)
            post(.leftMouseDown, at: start)
            pump(0.05)
            var previous = start
            for (index, destination) in waypoints.enumerated() {
                let end = CGPoint(x: destination.x, y: primaryTop - destination.y)
                for step in 1...16 {
                    let progress = Double(step) / 16
                    post(.leftMouseDragged, at: CGPoint(x: previous.x + (end.x - previous.x) * progress,
                                                        y: previous.y + (end.y - previous.y) * progress))
                    pump(0.018)
                }
                pump(0.42)
                settle()
                held(index)
                previous = end
            }
            post(.leftMouseUp, at: previous)
            pump(0.18)
            post(.mouseMoved, at: cursor)
            pump(0.12)
            let required: [(NSEvent.EventType, String)] = [
                (.leftMouseDown, "down"), (.leftMouseDragged, "dragged"), (.leftMouseUp, "up")
            ]
            let missing = required.filter { !delivered.contains($0.0) }.map(\.1)
            precondition(missing.isEmpty,
                         "System did not deliver \(missing.joined(separator: ", ")) to the editor window for drag from \(source) through \(waypoints)")
            settle()
        }
        func verifyPreview(_ name: String, musicZone: CompanionZone, timeZone: CompanionZone) throws {
            precondition(HissoryHorizonMark.artwork != nil, "Example artwork is missing")
            let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name + ".png"))
            let all = nodes(window) + nodes(host)
            for (item, zone) in [(CompanionItem.market, CompanionZone.left), (.nowPlaying, musicZone), (.hissory, timeZone), (.time, timeZone)] {
                precondition(all.contains { read($0, "accessibilityIdentifier") as? String == "companion-preview-\(item.rawValue)-\(zone.rawValue)" },
                             "Missing \(item.title) in \(zone.title); visible labels: \(all.compactMap(label))")
            }
            precondition(!all.contains { label($0)?.hasPrefix("连接 Apple Music") == true })
            precondition(!all.contains { label($0) == "专注航程" || label($0) == "随手投递" })
            precondition(!all.contains { label($0) == "灯仔标志" || label($0) == "陪伴设置" })
            precondition(all.contains { read($0, "accessibilityIdentifier") as? String == "companion-library-settings" && label($0) == "设置" })
        }
        func clickPreset() {
            let all = nodes(window) + nodes(host)
            let frames = all.filter { label($0) == "使用" }.compactMap { (read($0, "accessibilityFrame") as? NSValue)?.rectValue }
            guard let frame = frames.first(where: { !$0.isEmpty }) else { fatalError("Missing preset button") }
            let point = window.convertPoint(fromScreen: NSPoint(x: frame.midX, y: frame.midY))
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
                app.postEvent(event, atStart: false)
            }
            let until = Date().addingTimeInterval(0.05)
            while let event = app.nextEvent(matching: [.leftMouseDown, .leftMouseUp], until: until, inMode: .default, dequeue: true) {
                window.sendEvent(event)
            }
            settle()
        }

        settle()
        precondition(plugins.installed == ["hissory", "answer-book", "calc-pad"])
        let calcPadLibrary = "companion-library-calcPad"
        _ = frame(calcPadLibrary)
        if CommandLine.arguments.contains("--drag") || CommandLine.arguments.contains("--calc-pad") {
            precondition(CGPreflightPostEventAccess(), "System pointer automation unavailable")
            preferences.setLayout(CompanionLayout(left: [.market], right: [.clock], trayRight: [.write]))
            settle()
            let clock = frame("companion-preview-clock-right")
            drag(from: frame(calcPadLibrary), to: CGPoint(x: clock.midX - 6, y: clock.midY))
            precondition(preferences.layout.right == [.calcPad, .clock])
            let write = frame("companion-preview-write-trayRight")
            drag(from: frame("companion-preview-calcPad-right"), to: CGPoint(x: write.midX - 6, y: write.midY))
            let saved = NotchPreferences(defaults: defaults).layout
            precondition(saved.trayRight == [.calcPad, .write] && saved.right == [.clock])
            precondition(!saved.visible(installed: []).contains(.calcPad))
            precondition(saved.visible(installed: ["calc-pad"]).zone(of: .calcPad) == .trayRight)
            let library = frame(calcPadLibrary)
            drag(from: frame("companion-preview-calcPad-trayRight"), to: CGPoint(x: library.midX, y: library.midY))
            precondition(!NotchPreferences(defaults: defaults).layout.contains(.calcPad))
            print("PASS: Investment Calculator drag from library to top bar, move to tray, reload, hide when unavailable, and drag out")
            if CommandLine.arguments.contains("--calc-pad") { return }
            preferences.setLayout(.standard())
            settle()
        }
        try verifyPreview("standard", musicZone: .left, timeZone: .left)
        clickPreset()
        precondition(preferences.layout == .compact, "Preset click did not apply 简洁: \(preferences.layout)")
        try verifyPreview("compact", musicZone: .trayLeft, timeZone: .right)
        let topID = "companion-preview-market-left"
        _ = frame("companion-compact-width")
        let originalMarket = frame(topID)
        let trayID = "companion-preview-nowPlaying-trayLeft"
        let originalTray = frame(trayID)
        preferences.compactWidth.fraction = 0.75
        preferences.compactWidth.save()
        settle()
        precondition(frame(topID) == originalMarket)
        precondition(frame(trayID) == originalTray)
        precondition(NotchPreferences(defaults: defaults).compactWidth.fraction == 0.75)
        preferences.compactWidth.fraction = 0
        settle()
        precondition(frame(topID) == originalMarket && frame(trayID) == originalTray)
        let narrow = NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 32, layout: .compact)
        let wide = NotchGeometry.metrics(width: 1512, cameraGap: 180, safeTop: 37, menuHeight: 32, layout: .compact, compactWidth: 1)
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        precondition(wide.size.width - narrow.size.width == 200 && wide.frame(on: screen).midX == narrow.frame(on: screen).midX)
        precondition(wide.gap == narrow.gap && wide.height == narrow.height)
        let small = NotchGeometry.metrics(width: 330, cameraGap: 0, safeTop: 0, menuHeight: 32, layout: .compact, compactWidth: 1)
        precondition(small.size.width == 306)
        print("PASS: compact width persists, preserves the fixed editor preview, and keeps the native top bar centered")
        clickPreset()
        precondition(preferences.layout == .standard())
        if CommandLine.arguments.contains("--drag") {
            precondition(CGPreflightPostEventAccess(), "System pointer automation unavailable")
            preferences.setLayout(.compact)
            // The default sits at the right limit; start mid-row so the drag can travel both ways.
            let startFraction: CGFloat = 0.45
            preferences.setTrayDividerFraction(startFraction)
            settle()
            let handleID = "companion-tray-divider"
            let controlsID = "companion-preview-musicControls-trayLeft"
            let topID = "companion-preview-market-left"
            let handle = frame(handleID), controls = frame(controlsID), top = frame(topID)
            let westSplit = CGPoint(x: handle.midX - 36, y: handle.midY)
            let eastSplit = CGPoint(x: handle.midX + 36, y: handle.midY)
            var heldSplits: [CGFloat] = [], heldControls: [CGFloat] = []
            drag(from: handle, through: [westSplit, eastSplit, westSplit]) { step in
                precondition(preferences.trayDividerFraction == startFraction,
                             "Divider saved at waypoint \(step + 1) before probe release: \(String(describing: preferences.trayDividerFraction))")
                precondition(frame(topID) == top, "The top row must not move")
                heldSplits.append(frame(handleID).midX)
                heldControls.append(frame(controlsID).midX)
            }
            precondition(heldSplits[0] < handle.midX - 8 && heldSplits[1] > handle.midX + 8 && abs(heldSplits[0] - heldSplits[2]) < 2)
            precondition(heldControls[0] < controls.midX - 8 && heldControls[1] > controls.midX + 8 && abs(heldControls[0] - heldControls[2]) < 2)
            precondition(abs(frame(handleID).midX - heldSplits[2]) < 2 && abs(frame(controlsID).midX - heldControls[2]) < 2)
            precondition(preferences.trayDividerFraction != startFraction && NotchPreferences(defaults: defaults).trayDividerFraction == preferences.trayDividerFraction)
            print("PASS: dragging the divider moves the left controls both ways, keeps the top row fixed, and saves on release")

            preferences.setLayout(try CompanionLayout.compact.removing(.time).removing(.hissory))
            settle()
            let market = frame("companion-preview-market-left")
            let well = frame("陪伴栏预览")
            let otherWindow = NSWindow(contentRect: NSRect(x: 32, y: 48, width: 84, height: 48), styleMask: [.titled], backing: .buffered, defer: false)
            otherWindow.makeKeyAndOrderFront(nil)
            defer { otherWindow.orderOut(nil) }
            settle()
            precondition(!window.isKeyWindow, "Editor must not be key before the first drag")
            drag(from: frame("companion-library-time"), to: CGPoint(x: well.midX + well.width / 4, y: market.midY))
            precondition(preferences.layout.right.contains(.time), "First drag into the empty right wing was lost: \(preferences.layout)")
            let sound = frame("companion-preview-sound-trayRight")
            drag(from: frame("companion-preview-time-right"), to: CGPoint(x: sound.midX, y: sound.midY))
            precondition(preferences.layout.zone(of: .time) == .trayRight && !preferences.layout.contains(.hissory))
            let currentMarket = frame("companion-preview-market-left")
            drag(from: frame("companion-library-hissory"), to: CGPoint(x: currentMarket.midX, y: currentMarket.midY))
            precondition(preferences.layout.zone(of: .hissory) == .left && preferences.layout.zone(of: .time) == .trayRight)
            let song = frame("companion-preview-nowPlaying-trayLeft")
            drag(from: frame("companion-preview-hissory-left"), to: CGPoint(x: song.midX, y: song.midY))
            precondition(preferences.layout.zone(of: .hissory) == .trayLeft && preferences.layout.zone(of: .time) == .trayRight)
            let library = frame("companion-library-time")
            drag(from: frame("companion-preview-time-trayRight"), to: CGPoint(x: library.midX, y: library.midY))
            precondition(!preferences.layout.contains(.time) && preferences.layout.zone(of: .hissory) == .trayLeft)
            print("PASS: first system drag without a focus click, then all four zones and drag-to-remove")

            let bookLayout = CompanionLayout(left: [.market], right: [.sound, .clock, .write])
            preferences.setLayout(bookLayout)
            settle()
            let bookClock = frame("companion-preview-clock-right")
            let beforeBookClock = CGPoint(x: bookClock.midX - 7, y: bookClock.midY)
            let afterBookClock = CGPoint(x: bookClock.midX + 7, y: bookClock.midY)
            drag(from: frame("companion-library-answerBook"), through: [beforeBookClock, afterBookClock, beforeBookClock]) { step in
                precondition(preferences.layout == bookLayout)
                let bookX = frame("companion-preview-answerBook-right").midX
                let clockX = frame("companion-preview-clock-right").midX
                precondition(step == 1 ? bookX > clockX : bookX < clockX, "Book insertion did not track the pointer")
            }
            precondition(preferences.layout.right == [.sound, .answerBook, .clock, .write])
            print("PASS: dragging Answer Book up from the library and reversing reorders its neighbours before release")

            // Bring Settings in from the library, reverse twice over the Clock's original midpoint,
            // and read the neighbour's actual on-screen position while the button is still down.
            let startLayout = CompanionLayout(left: [.market], right: [.sound, .clock, .write])
            preferences.setLayout(startLayout)
            settle()
            let clockID = "companion-preview-clock-right"
            let settingsID = "companion-preview-settings-right"
            let clock = frame(clockID)
            let west = CGPoint(x: clock.midX - 7, y: clock.midY)
            let east = CGPoint(x: clock.midX + 7, y: clock.midY)
            var heldClockX: [CGFloat] = []
            drag(from: frame("companion-library-settings"), through: [west, east, west]) { step in
                precondition(preferences.layout == startLayout, "A preview must not save the layout until release")
                let clockX = frame(clockID).midX, settingsX = frame(settingsID).midX
                precondition(step == 1 ? clockX < settingsX : settingsX < clockX,
                             "Settings did not reserve the slot on the expected side of Clock while held")
                heldClockX.append(clockX)
            }
            precondition(heldClockX[0] > heldClockX[1] + 8 && abs(heldClockX[0] - heldClockX[2]) < 2,
                         "Clock must make room in both directions without waiting for release: \(heldClockX)")
            precondition(preferences.layout.right == [.sound, .settings, .clock, .write])
            precondition(abs(frame(clockID).midX - heldClockX[2]) < 2, "Release must keep the previewed position")
            print("PASS: Settings insertion moves Clock both ways before release and saves the shown order on release")
        }
        print("PASS: both preset buttons, sample cover, separate time and snake, hidden unavailable plugins, and screenshots")
    }

    @MainActor private static func verifyIconSizing(output: URL) throws {
        let icons: [CompanionItem] = [.sound, .answerBook, .calcPad, .clock, .settings, .write]
        for context: CompanionItemView.Context in [.bar, .tray] {
            let top = context == .bar
            let rowHeight = top ? 24 : 26
            let extents: [CGFloat] = top ? [15.5, 16.5, 14.5, 17, 16.5, 15.5] : [13.5, 14.5, 12.5, 17, 14.5, 13.5]
            let renderer = ImageRenderer(content: HStack(spacing: 0) {
                ForEach(icons) { item in
                    CompanionSampleItem(item: item, context: context, asset: .btc, provider: .appleMusic)
                }
            }.foregroundStyle(.white))
            renderer.scale = 2
            guard let image = renderer.cgImage else { fatalError("Could not render the companion icons") }
            let bitmap = NSBitmapImageRep(cgImage: image)
            let slot = 48
            precondition(bitmap.pixelsWide == icons.count * slot && bitmap.pixelsHigh == rowHeight * 2)

            for (index, item) in icons.enumerated() {
                var ink = CGRect.null
                for y in 0..<bitmap.pixelsHigh {
                    for x in 0..<slot where (bitmap.colorAt(x: index * slot + x, y: y)?.alphaComponent ?? 0) > 0.4 {
                        ink = ink.union(CGRect(x: x, y: y, width: 1, height: 1))
                    }
                }
                precondition(!ink.isNull && abs(max(ink.width, ink.height) / 2 - extents[index]) <= 0.75,
                             "Unexpected visible size for \(item): \(ink)")
                precondition(abs(ink.midX - CGFloat(slot) / 2) <= 1 && abs(ink.midY - CGFloat(rowHeight)) <= 1,
                             "Icon is not centered in its slot: \(item)")
            }
            let name = top ? "bar-icons.png" : "tray-icons.png"
            try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
        }
        print("PASS: actual icon ink bounds and centered slots in both rows")
    }
}
