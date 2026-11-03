import AppKit
import SwiftUI

/// Exercises the real editor binding and compares rendered bot pixels over time.
@main struct CompanionMotionProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "dengzai-motion-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { defaults.removePersistentDomain(forName: domain); try? FileManager.default.removeItem(at: directory) }
        let store = NoteStore(directory: directory, readToken: { "" })
        let modes = ModeState()
        modes.showText(store)
        let host = NSHostingView(rootView: NotebookView(store: store, modes: modes,
            clock: ClockModel(defaults: defaults), theme: ThemeStore(defaults: defaults)))
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 360, height: 420),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        func find<T: NSView>(_ view: NSView, _: T.Type) -> T? {
            if let match = view as? T { return match }
            return view.subviews.lazy.compactMap { find($0, T.self) }.first
        }
        wait(0.2); host.layoutSubtreeIfNeeded()
        let bot = find(host, CompanionView.self)!
        let editor = find(host, NSTextView.self)!
        func pixels() -> Data {
            bot.display()
            let bitmap = bot.bitmapImageRepForCachingDisplay(in: bot.bounds)!
            bot.cacheDisplay(in: bot.bounds, to: bitmap)
            return bitmap.representation(using: .png, properties: [:])!
        }
        precondition(bot.activityLevel == 0, "Bot starts in its default idle pose")
        let idle = pixels(); wait(0.6)
        precondition(idle != pixels(), "Idle keeps natural gaze motion")
        editor.insertText("hello", replacementRange: NSRange(location: 0, length: 0))
        wait(0.1)
        precondition(store.draft.body.contains("hello"), "Exercise the real editor binding")
        let first = pixels(); wait(0.3)
        precondition(first != pixels(), "Writing must visibly change the rendered bot")
        wait(1.8)
        editor.insertText("!", replacementRange: NSRange(location: 5, length: 0))
        wait(1.1)
        let extended = pixels(); wait(0.2)
        precondition(extended != pixels(), "Each edit must renew the three-second deadline")
        wait(2.3)
        precondition(bot.activityLevel == 0, "Bot returns to default pose after the three-second deadline")
        let resting = pixels(); wait(0.6)
        precondition(resting != pixels(), "Default idle is alive, not frozen")
        editor.insertText("again", replacementRange: NSRange(location: 6, length: 0))
        wait(0.1)
        let resumed = pixels(); wait(0.3)
        precondition(resumed != pixels(), "Writing must restart the visible animation")
        window.orderOut(nil)
        print("PASS: real editor input starts visible motion, renews idle deadline, returns to a living default pose after 3s, and resumes")
    }
}
