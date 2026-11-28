import AppKit
import SwiftUI
import ApplicationServices

/// Checks the real 3-step onboarding window with isolated preferences.
@main struct OnboardingPreviewProbe {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        // Ask AppKit to materialize SwiftUI's accessibility tree in this probe.
        // This targets only our own process and never asks for system permission.
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews/onboarding")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let domain = "onboarding-preview-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        func settle(_ window: NSWindow) {
            for _ in 0..<8 { RunLoop.main.run(until: Date().addingTimeInterval(0.05)); window.displayIfNeeded() }
        }
        func attribute(_ element: NSObject, _ key: String) -> Any? {
            element.responds(to: NSSelectorFromString(key)) ? element.value(forKey: key) : nil
        }
        func elements(_ value: Any) -> [NSObject] {
            guard let element = value as? NSObject else { return [] }
            return [element] + ((attribute(element,"accessibilityChildren") as? [Any]) ?? []).flatMap { elements($0) }
        }
        func label(_ element: NSObject) -> String {
            (attribute(element,"accessibilityLabel") as? String) ?? (attribute(element,"accessibilityTitle") as? String) ?? ""
        }
        func press(_ name: String, in window: NSWindow) {
            let buttons = elements(window).filter { (attribute($0, "accessibilityRole") as? String) == "AXButton" }
            guard let button = buttons.first(where: { label($0).components(separatedBy: ", ").contains(name) }) else {
                fatalError("Missing button \(name); found: \(buttons.map { label($0) })")
            }
            let selector = NSSelectorFromString("accessibilityPerformPress")
            typealias Press = @convention(c) (AnyObject, Selector) -> Bool
            let perform = unsafeBitCast(button.method(for:selector), to:Press.self)
            precondition(perform(button,selector), "Could not press \(name)")
            settle(window)
        }
        func clickNavigationEdge(in window: NSWindow, primary: Bool) {
            // Click ten points inside the full button, well outside its text.
            // Send mouse events to AppKit so the view must actually hit-test the point.
            let x = primary ? window.frame.width - 42 : 42
            let point = NSPoint(x: x, y: 48)
            for type: NSEvent.EventType in [.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)!
                window.sendEvent(event)
            }
            settle(window)
        }
        func capture(_ window: NSWindow, _ name: String) throws {
            guard let frame = window.contentView?.superview,
                  let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { fatalError("no frame") }
            frame.cacheDisplay(in: frame.bounds, to: rep)
            let url = out.appendingPathComponent(name + ".png")
            try rep.representation(using: .png, properties: [:])!.write(to: url)
            print(url.path)
        }

        // Verify all 3 modes across all 3 steps and capture screenshots of every step.
        for (index, name) in ["陪伴", "时钟", "创作"].enumerated() {
            defaults.removeObject(forKey: OnboardingController.completionKey)
            var choice: Int?
            var completionCount = 0
            let controller = OnboardingController(initialPresentation: 1, defaults: defaults, choose: { choice = $0 }) {
                completionCount += 1
            }
            controller.show()
            guard let window = app.windows.first(where: { $0.title == "欢迎使用灯仔" && $0.isVisible }) else { fatalError("no window") }
            settle(window)
            precondition(!defaults.bool(forKey: OnboardingController.completionKey))
            if index == 1 { try capture(window, "step1-welcome") }

            // Step 1 -> Step 2
            clickNavigationEdge(in: window, primary: true)
            precondition(choice == nil && completionCount == 0)
            press(name, in: window)
            if index == 1 { try capture(window, "step2-choose-mode") }

            // Step 2 -> Step 3
            clickNavigationEdge(in: window, primary: true)
            precondition(choice == nil && completionCount == 0)
            if index == 1 { try capture(window, "step3-ready") }

            // Step 3 -> Finish
            clickNavigationEdge(in: window, primary: true)
            precondition(choice == index && completionCount == 1 && !window.isVisible)
            precondition(defaults.bool(forKey: OnboardingController.completionKey))
        }

        // Verify skip on step 1 and close window preserve current mode and mark complete.
        for closeWindow in [false, true] {
            defaults.removeObject(forKey: OnboardingController.completionKey)
            var completionCount = 0
            let controller = OnboardingController(initialPresentation: 1, defaults: defaults, choose: { _ in
                preconditionFailure("Skipping must preserve the current mode")
            }) { completionCount += 1 }
            controller.show()
            guard let window = app.windows.first(where: { $0.title == "欢迎使用灯仔" && $0.isVisible }) else { fatalError("no window") }
            settle(window)
            if closeWindow {
                window.performClose(nil)
            } else {
                clickNavigationEdge(in: window, primary: false)
            }
            precondition(completionCount == 1 && !window.isVisible)
            precondition(defaults.bool(forKey: OnboardingController.completionKey))
        }
        print("PASS: 3-step flow, all three modes, full button hit areas, skip and close preserve the current mode and mark onboarding complete")
    }
}
