import AppKit
import SwiftUI

/// Run in an isolated .app so Workspace activations and icon assets match the production path.
@main struct HissoryForegroundIconProbe {
    @MainActor static func main() throws {
        precondition(Bundle.main.bundleIdentifier == "local.dali.dengzai.hissory-icon-probe")
        let workspace = NSWorkspace.shared
        let prior = workspace.frontmostApplication
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.finishLaunching()
        let icons = AppIconStore.shared
        let previousIcon = icons.selected
        let window = NSWindow(contentRect: NSRect(x: 120, y: 200, width: 130, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        defer {
            icons.select(previousIcon)
            window.orderOut(nil)
            prior?.activate()
        }
        window.contentView = NSHostingView(rootView: HissoryNotchMascot(color: .green).padding())
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        let store = ForegroundAppIconStore.shared
        func wait(_ description: String, until matches: () -> Bool) {
            let deadline = Date().addingTimeInterval(5)
            while !matches() && Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            precondition(matches(), "Did not observe \(description); front: \(workspace.frontmostApplication?.localizedName ?? "none"), icon: \(store.name ?? "none")")
        }
        func pixels(_ image: NSImage?) -> Data? { image?.tiffRepresentation }
        wait("own native activation") { store.bundleID == Bundle.main.bundleIdentifier && store.name == "灯仔" }
        icons.select(.classic)
        let classic = pixels(store.icon)
        precondition(classic != nil)
        icons.select(.blueprint)
        let blueprint = pixels(store.icon)
        precondition(blueprint != nil && classic != blueprint, "Changing the selected icon while active must refresh the snake")
        let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first!
        if #available(macOS 14.0, *) { app.yieldActivation(to: finder) }
        finder.activate(options: [.activateIgnoringOtherApps])
        wait("Finder activation") { store.bundleID == finder.bundleIdentifier }
        let finderPixels = pixels(store.icon)
        precondition(finderPixels != nil && finderPixels != blueprint)
        icons.select(.classic)
        precondition(pixels(store.icon) == finderPixels, "Changing Dengzai's icon in the background must not replace Finder's")
        app.activate(ignoringOtherApps: true)
        wait("switch back to Dengzai") { store.bundleID == Bundle.main.bundleIdentifier }
        precondition(pixels(store.icon) == classic && store.name == "灯仔", "Switching back must show Dengzai's selected icon")
        print("PASS: Workspace switches Dengzai → Finder → Dengzai; the foreground icon follows the saved style")
    }
}
