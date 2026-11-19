import AppKit
import SwiftUI
import ApplicationServices

@MainActor private final class PreviewLoginService: LoginItemManaging {
    var state: LoginItemState = .off
    func register() throws { state = .enabled }
    func unregister() async throws { state = .off }
    func openSettings() {}
}

/// Real onboarding views with an isolated plugin catalog and fake login service.
/// No plugin worker, account, login item or user history is touched.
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
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("dz-onboarding-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let names = [("flight", "专注航程"), ("hissory", "时间小蛇"), ("exchange", "实时汇率"), ("agent-dispatch", "随手投递")]
        let catalog = names.map { id, name in
            PluginListing(id: id, name: name, summary: "预览", version: "1", url: root.appendingPathComponent("missing.dzplugin"), sha256: String(repeating: "0", count: 64))
        }
        let plugins = PluginManager(root: root, catalog: catalog)
        let service = PreviewLoginService()
        let startup = LaunchAtLoginStore(service: service)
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
            let buttons = elements(window).filter { (attribute($0,"accessibilityRole") as? String) == "AXButton" }
            guard let button = buttons.first(where: { label($0) == name }) else {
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
        func checkBottomSpacing(_ window: NSWindow, lastLabel: String) {
            let nodes = elements(window)
            guard let area = nodes.first(where: { (attribute($0,"accessibilityIdentifier") as? String) == "onboarding-plugin-card" }),
                  let last = nodes.last(where: { label($0) == lastLabel || (attribute($0,"accessibilityValue") as? String) == lastLabel }),
                  let areaFrame = attribute(area,"accessibilityFrame") as? NSValue,
                  let lastFrame = attribute(last,"accessibilityFrame") as? NSValue else { fatalError("Missing plugin layout geometry") }
            let gap = lastFrame.rectValue.minY - areaFrame.rectValue.minY
            precondition(gap >= 0 && gap <= 30, "Extra blank space below last plugin: \(gap) pt")
            print("PASS: last control label to card bottom \(gap) pt")
        }
        func capture(_ window: NSWindow, _ name: String) throws {
            guard let frame = window.contentView?.superview,
                  let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { fatalError("no frame") }
            frame.cacheDisplay(in: frame.bounds, to: rep)
            // Native scroll content needs its own cache pass.
            func paintScrolls(_ view: NSView) {
                if let scroll = view as? NSScrollView, let document = scroll.documentView,
                   let imageRep = document.bitmapImageRepForCachingDisplay(in: document.visibleRect) {
                    document.cacheDisplay(in: document.visibleRect, to: imageRep)
                    let image = NSImage(size: document.visibleRect.size); image.addRepresentation(imageRep)
                    image.draw(in: scroll.contentView.convert(scroll.contentView.bounds, to: frame))
                }
                view.subviews.forEach(paintScrolls)
            }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            paintScrolls(frame)
            NSGraphicsContext.restoreGraphicsState()
            let url = out.appendingPathComponent(name + ".png")
            try rep.representation(using: .png, properties: [:])!.write(to: url)
            print(url.path)
        }
        var completed = false
        let controller = OnboardingController(initialPresentation: 2, plugins: plugins, startup: startup) { completed = true }
        controller.show()
        guard let window = app.windows.first(where: { $0.title == "欢迎使用灯仔" && $0.isVisible }) else { fatalError("no window") }
        settle(window)
        try capture(window, "step0")
        press("开始设置", in: window)
        try capture(window, "step1")
        clickNavigationEdge(in: window, primary: true)
        for (_, name) in names {
            precondition(elements(window).contains { label($0) == "安装" + name }, "Missing plugin \(name)")
        }
        try capture(window, "step2")
        checkBottomSpacing(window, lastLabel: "安装随手投递")
        press("安装随手投递", in: window)
        precondition(plugins.messages["agent-dispatch"] != nil && plugins.installed.isEmpty, "Failure must remain visible without installing anything")
        try capture(window, "step2-error")
        press("下一步", in: window)
        precondition(elements(window).contains { (attribute($0,"accessibilityValue") as? String) == "创作" || label($0) == "创作" }, "Reopened guide must reflect the current creation mode")
        try capture(window, "step3")
        precondition(service.state == .off, "Viewing onboarding must not register a login item")
        clickNavigationEdge(in: window, primary: false)
        precondition(elements(window).contains { label($0) == "下一步" }, "Click on the edge of 返回 did not go back")
        print("PASS: clicks outside the text activate 下一步 and 返回")
        press("下一步", in: window)
        press("开启灯仔", in: window)
        precondition(completed && !window.isVisible)

        // Already-installed rows match the user's screenshot, without installing
        // or launching any real plugin. The scanner reads inert temporary fixtures.
        let installedCatalog = try catalog.map { listing in
            let worker = Data("onboarding layout fixture".utf8)
            let package = try JSONEncoder().encode(PluginPackage(id:listing.id,version:"1",api:1,executable:worker))
            let directory = root.appendingPathComponent(listing.id)
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            try package.write(to:directory.appendingPathComponent("package.dzplugin"))
            try worker.write(to:directory.appendingPathComponent("worker"))
            return PluginListing(id:listing.id,name:listing.name,summary:listing.summary,version:"1",url:listing.url,sha256:PluginFiles.digest(package))
        }
        let installed = PluginManager(root:root,catalog:installedCatalog)
        let installedController = OnboardingController(plugins:installed,startup:startup,finish:{})
        installedController.show(startingAt:2)
        guard let installedWindow = app.windows.first(where: { $0.title == "欢迎使用灯仔" && $0.isVisible }) else { fatalError("no installed preview") }
        settle(installedWindow)
        precondition(installed.installed.count == 4)
        checkBottomSpacing(installedWindow,lastLabel:"已安装")
        try capture(installedWindow,"step2-installed")
        installedWindow.performClose(nil)

        let base = PluginManager(root:root,catalog:[])
        var baseCompleted = false
        let baseController = OnboardingController(plugins:base,startup:startup) { baseCompleted = true }
        baseController.show(startingAt:2)
        guard let baseWindow = app.windows.first(where: { $0.title == "欢迎使用灯仔" && $0.isVisible }) else { fatalError("no base preview") }
        settle(baseWindow)
        let baseCopy = elements(baseWindow).flatMap { [label($0), attribute($0,"accessibilityValue") as? String ?? ""] }
        precondition(baseCopy.contains { $0.contains("此版本未提供可安装的插件") }, "Base edition must explain why plugins are unavailable")
        precondition(!baseCopy.contains { $0.contains("点击安装") || $0.contains("暂时无法读取") })
        press("下一步", in:baseWindow)
        press("开启灯仔", in:baseWindow)
        precondition(baseCompleted && !baseWindow.isVisible && service.state == .off)
        print("PASS: four-step navigation, full catalog installation states, base edition copy and completion; no real plugins or login items changed")
    }
}
