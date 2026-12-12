import AppKit
import SwiftUI
import ApplicationServices

/// Checks the real onboarding window with isolated preferences.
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
            let point = NSPoint(x: x, y: 50)
            for type: NSEvent.EventType in [.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)!
                window.sendEvent(event)
            }
            settle(window)
        }
        func slidePreview(in window: NSWindow) throws {
            let start = NSPoint(x: window.frame.midX, y: window.frame.midY)
            for index in 0...8 {
                let type: NSEvent.EventType = index == 0 ? .leftMouseDown : index == 8 ? .leftMouseUp : .leftMouseDragged
                let location = NSPoint(x: window.frame.width / 2 + CGFloat(index * 36), y: 330)
                let event = NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: index, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!
                window.sendEvent(event)
                RunLoop.main.run(until: Date().addingTimeInterval(0.016))
                if index == 6 { try capture(window, "drag") }
            }
            settle(window)
            precondition(window.frame.midX == start.x && window.frame.midY == start.y)
        }
        func capture(_ window: NSWindow, _ name: String) throws {
            guard let frame = window.contentView?.superview,
                  let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { fatalError("no frame") }
            frame.cacheDisplay(in: frame.bounds, to: rep)
            let url = out.appendingPathComponent(name + ".png")
            try rep.representation(using: .png, properties: [:])!.write(to: url)
            print(url.path)
        }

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
            switch index {
            case 0: try slidePreview(in: window)
            case 1:
                press("创作", in: window)
                press("上一个界面", in: window)
            default: press("下一个界面", in: window)
            }
            precondition(elements(window).contains { label($0) == name })
            try capture(window, "mode-\(index)")
            clickNavigationEdge(in: window, primary: true)
            precondition(choice == nil && completionCount == 0)
            try capture(window, "settings-\(index)")
            clickNavigationEdge(in: window, primary: false)
            precondition(choice == nil && completionCount == 0)
            press(L("继续"), in: window)
            clickNavigationEdge(in: window, primary: true)
            precondition(choice == index && completionCount == 1 && !window.isVisible)
            precondition(defaults.bool(forKey: OnboardingController.completionKey))
        }

        let language = AppLanguageStore.shared
        let previousLanguage = language.selection
        defer { language.set(previousLanguage) }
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
                window.appearance = NSAppearance(named: .darkAqua)
                language.set(.english)
                settle(window)
                press("Companion", in: window)
                try capture(window, "english-dark")
                press(L("继续"), in: window)
                try capture(window, "english-settings")
                language.set(.traditionalChinese)
                settle(window)
                try capture(window, "traditional-settings")
                window.performClose(nil)
            } else {
                clickNavigationEdge(in: window, primary: false)
            }
            precondition(completionCount == 1 && !window.isVisible)
            precondition(defaults.bool(forKey: OnboardingController.completionKey))
        }
        print("PASS: two steps, preview drag, arrows, all modes, back, navigation hit areas, skip and close")
    }
}
