import AppKit
import ApplicationServices
import SwiftUI

/// Drags a library item across the preview at 120 Hz under `NSApp.run()` and reports main-thread load and event lateness.
/// `--real` hosts the full settings window; `--crowded` fills the tray, where measurement feedback once stalled each frame.
@main struct CompanionToolbarDragPerfProbe {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.finishLaunching()
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let domain = "dengzai.toolbar-perf-probe.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let real = CommandLine.arguments.contains("--real")
        let preferences = real ? NotchPreferences.shared : NotchPreferences(defaults: defaults)
        let start = CompanionLayout(left: [.market, .nowPlaying], right: [.sound, .clock, .write], trayLeft: [.musicControls], trayRight: [.time])
        let crowded = CompanionLayout(left: [.market], right: [.time], trayLeft: [.nowPlaying, .musicControls], trayRight: [.sound, .clock, .write])
        preferences.setLayout(CommandLine.arguments.contains("--crowded") ? crowded : start)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(domain)
        defer { try? FileManager.default.removeItem(at: root) }
        let plugins = PluginManager(root: root, catalog: [], bundledPackages: nil)
        let host: NSView, window: NSWindow
        var controller: PreferencesController?
        if real {
            let folder = root.appendingPathComponent("notes")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let c = PreferencesController(store: NoteStore(directory: folder, readToken: { "" }), model: ClockModel(), market: MarketStore(defaults: defaults), frameAutosaveName: nil, plugins: plugins)
            c.show(page: .companion)
            controller = c
            guard let w = NSApp.windows.first(where: { $0.title == "灯仔设置" }) else { fatalError("no window") }
            w.setFrame(NSRect(x: 80, y: 80, width: 900, height: 760), display: true)
            window = w; host = w.contentView!
        } else {
            let h = NSHostingView(rootView: ScrollView {
                CompanionToolbarEditor(preferences: preferences, plugins: plugins, provider: .appleMusic, palette: .mono(.white))
                    .padding(20).frame(width: 640).background(.white)
            }.frame(width: 640, height: 620))
            window = NSWindow(contentRect: NSRect(x: 100, y: 120, width: 640, height: 620), styleMask: [.titled], backing: .buffered, defer: false)
            window.contentView = h
            host = h
        }
        _ = controller
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        RunLoop.main.run(until: Date().addingTimeInterval(1.0))

        func read(_ node: NSObject, _ key: String) -> Any? { node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil }
        func nodes(_ node: NSObject) -> [NSObject] { [node] + ((read(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap(nodes) }
        func frame(_ id: String) -> CGRect {
            let all = nodes(window) + nodes(host)
            guard let r = all.filter({ read($0, "accessibilityIdentifier") as? String == id }).compactMap({ (read($0, "accessibilityFrame") as? NSValue)?.rectValue }).first(where: { !$0.isEmpty }) else { fatalError("missing \(id)") }
            return window.convertFromScreen(r)
        }
        func send(_ type: NSEvent.EventType, _ p: CGPoint) {
            let e = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                       windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            app.sendEvent(e)
        }
        let tile = frame("companion-library-settings")
        let isCrowded = CommandLine.arguments.contains("--crowded")
        let left = frame(isCrowded ? "companion-preview-nowPlaying-trayLeft" : "companion-preview-market-left")
        let right = frame(isCrowded ? "companion-preview-write-trayRight" : "companion-preview-write-right")
        let src = CGPoint(x: tile.midX, y: tile.midY)
        // Up into the bar, then sweep left and right across both wings.
        var path: [CGPoint] = []
        let barY = right.midY
        for i in 1...40 { let t = CGFloat(i) / 40; path.append(CGPoint(x: src.x + (right.midX - src.x) * t, y: src.y + (barY - src.y) * t)) }
        if CommandLine.arguments.contains("--library-only") {
            path = (0..<360).map { i in CGPoint(x: src.x + CGFloat(i % 40), y: src.y) }
        } else { for pass in 0..<4 {
            let (a, b) = pass % 2 == 0 ? (right.maxX, left.minX) : (left.minX, right.maxX)
            for i in 1...80 { path.append(CGPoint(x: a + (b - a) * CGFloat(i) / 80, y: barY)) }
        } }
        let tick = 1.0 / 120
        var lateness: [Double] = [], index = 0
        send(.leftMouseDown, src)
        let began = Date()
        let cpu0 = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        func finish() {
            let wall = Date().timeIntervalSince(began)
            let cpu = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - cpu0) / 1e9
            send(.leftMouseUp, path.last!)
            let sorted = lateness.sorted()
            print(String(format: "steps=%d wall=%.0fms main CPU=%.0fms (%.0f%%) lateness p50=%.1fms p95=%.1fms max=%.1fms over16ms=%d",
                         path.count, wall * 1000, cpu * 1000, cpu / wall * 100, sorted[sorted.count / 2] * 1000,
                         sorted[sorted.count * 95 / 100] * 1000, sorted.last! * 1000, sorted.filter { $0 > 0.016 }.count))
            print("stalls:", lateness.enumerated().filter { $0.element > 0.016 }.map { "\($0.offset):\(Int($0.element * 1000))" }.joined(separator: " "))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                print("layout after release:", preferences.layout.left, preferences.layout.right)
                exit(0)
            }
        }
        func step() {
            guard index < path.count else { return finish() }
            let ideal = began.addingTimeInterval(Double(index) * tick)
            lateness.append(max(0, Date().timeIntervalSince(ideal)))
            send(.leftMouseDragged, path[index])
            index += 1
            let next = began.addingTimeInterval(Double(index) * tick)
            let timer = Timer(fire: max(next, Date()), interval: 0, repeats: false) { _ in
                MainActor.assumeIsolated { step() }
            }
            RunLoop.main.add(timer, forMode: .common)
        }
        step()
        app.run()
    }
}
