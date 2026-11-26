import AppKit
import ApplicationServices

let tradingViewID = "com.tradingview.tradingviewapp.desktop"

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func marketButton(in element: AXUIElement) -> AXUIElement? {
    if attribute(element, "AXRole") as? String == "AXButton",
       ["AXTitle", "AXDescription"].contains(where: {
           (attribute(element, $0) as? String)?.hasSuffix("打开 TradingView") == true
       }) { return element }
    return (attribute(element, "AXChildren") as? [AXUIElement] ?? []).lazy.compactMap(marketButton).first
}

func waitUntil(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() && Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
    return condition()
}

func tradingView() -> [NSRunningApplication] {
    NSRunningApplication.runningApplications(withBundleIdentifier: tradingViewID).filter { !$0.isTerminated }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func verify() -> String? {
    guard AXIsProcessTrusted(), CGPreflightPostEventAccess() else { return "需要辅助功能与指针自动化权限。" }
    guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: tradingViewID) != nil else { return "请先安装 TradingView 桌面版。" }
    guard tradingView().isEmpty else { return "请先正常退出 TradingView，再运行冷启动验收。" }
    guard let lamp = NSRunningApplication.runningApplications(withBundleIdentifier: "local.dali.dengzai").first,
          let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first,
          let button = marketButton(in: AXUIElementCreateApplication(lamp.processIdentifier)),
          let location = attribute(button, "AXPosition"), CFGetTypeID(location) == AXValueGetTypeID(),
          let dimensions = attribute(button, "AXSize"), CFGetTypeID(dimensions) == AXValueGetTypeID() else {
        return "请在灯仔陪伴顶栏显示行情，并暂时关闭自动隐藏。"
    }
    var origin = CGPoint.zero
    var size = CGSize.zero
    guard AXValueGetValue(location as! AXValue, .cgPoint, &origin),
          AXValueGetValue(dimensions as! AXValue, .cgSize, &size), size.width > 0, size.height > 0, origin.y < 40 else {
        return "找不到陪伴顶栏的行情点击区。"
    }
    let point = CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
    let initialPointer = CGEvent(source: nil)?.location
    defer { if let initialPointer { CGWarpMouseCursorPosition(initialPointer) } }

    func clickFromFinder() -> Bool {
        _ = finder.activate(options: [])
        guard waitUntil(3, { finder.isActive }) else { return false }
        for type: CGEventType in [.mouseMoved, .leftMouseDown, .leftMouseUp] {
            CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        }
        return true
    }

    guard clickFromFinder(), waitUntil(15, { tradingView().first?.isActive == true }),
          let launched = tradingView().first else { return "点按陪伴行情后 TradingView 未冷启动并进入前台。" }
    print("PASS: companion market cold-launched TradingView (\(launched.processIdentifier))")
    guard clickFromFinder(), waitUntil(8, { tradingView().first?.isActive == true }),
          tradingView().map(\.processIdentifier) == [launched.processIdentifier] else { return "再次点按未复用原 TradingView 进程。" }
    print("PASS: companion market reactivated the same TradingView process")
    return nil
}

if let error = verify() { fail(error) }
