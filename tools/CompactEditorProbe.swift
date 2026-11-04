import AppKit
import SwiftUI
private struct CompactFX: ForeignExchangeProviding {
    func fetch() async throws -> ForeignExchangeQuote { .init(rate: 7.1265, timestamp: Date()) }
}
@main struct CompactEditorProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "compact-editor-" + UUID().uuidString
        let d = UserDefaults(suiteName: domain)!, directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { d.removePersistentDomain(forName: domain); try? FileManager.default.removeItem(at: directory) }
        let clock = ClockModel(defaults: d), fx = ForeignExchangeStore(defaults: d, provider: CompactFX())
        let app = AppDelegate(clockModel: clock, foreignExchange: fx)
        app.store = NoteStore(directory: directory, readToken: { "" })
        app.window = DengzaiPanel(contentRect: NSRect(x: 200,y: 200,width: 280,height: 420),styleMask: [.borderless,.resizable,.nonactivatingPanel],backing: .buffered,defer: false)
        app.window.isReleasedWhenClosed = false; app.window.delegate = app
        app.noteFrame = app.window.frame; app.noteSize = app.window.frame.size
        app.noteHost = app.makeNotebookHost(surface: .editor); app.settingsHost = app.makeNotebookHost(surface: .settings); app.clockHost = app.makeClockHost()
        func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.35)) }
        app.modes.showText(app.store); app.applyMode(); wait()
        fx.setVisible(true); wait()
        precondition(fx.quote != nil, "Exercise full FX text, not just the placeholder")
        precondition(app.window.frame.width == 280 && app.window.minSize.width == 280)
        precondition(app.noteHost.fittingSize.width <= 280, "Editor content must fit actual minimum")
        if let view = app.window.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.needsDisplay = true; view.displayIfNeeded(); view.cacheDisplay(in: view.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/compact-editor.png"))
        }
        app.modes.openSettings(app.store, tab: .text); app.applyMode(); wait()
        precondition(app.window.frame.width == 280 && app.window.minSize.width == 280)
        app.modes.openSettings(app.store, tab: .clock); app.applyMode(); wait()
        precondition(app.window.frame.width == 280 && app.window.minSize.width == 280)
        if let view = app.window.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.needsDisplay = true; view.displayIfNeeded(); view.cacheDisplay(in: view.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/compact-settings.png"))
        }
        app.modes.openSettings(app.store, tab: .text); app.applyMode(); wait()
        app.modes.closeSettings(app.store); app.applyMode(); wait()
        precondition(app.window.frame.width == 280, "Settings must not overwrite editor width")
        fx.setVisible(false); app.window.orderOut(nil)
        print("PASS: 280pt editor with FX and mode switcher; both settings tabs fit 280pt; return restores 280pt")
    }
}
