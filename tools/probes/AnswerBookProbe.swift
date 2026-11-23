import AppKit
import ApplicationServices
import SwiftUI

@main struct AnswerBookProbe {
    @MainActor static func main() async throws {
        let app = NSApplication.shared
        let library = AnswerBookLibrary.answers
        precondition(library.count == 348 && Set(library.map(\.id)).count == library.count && Set(library.map(\.text)).count == library.count,
                     "Library must hold 348 unique answers")
        precondition(AnswerBookPluginReply(answers: library).valid && !AnswerBookPluginReply(answers: []).valid)
        let wire = try JSONDecoder().decode(AnswerBookPluginReply.self, from: JSONEncoder().encode(AnswerBookPluginReply(answers: library)))
        precondition(wire.answers == library, "The worker reply must round-trip")
        precondition(library.allSatisfy { !$0.text.isEmpty && !$0.english.isEmpty && $0.page % 2 == 1 && (1...AnswerBookLibrary.pageCount).contains($0.page) })
        let legacy = try JSONDecoder().decode(BookAnswer.self, from: Data(#"{"id":"old","page":3,"text":"旧记录"}"#.utf8))
        precondition(legacy.english.isEmpty && legacy.text == "旧记录", "Archives written before bilingual answers must still load")
        app.setActivationPolicy(.regular)
        app.finishLaunching()
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("answer-book-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("book.json")
        let domain = "answer-book-probe-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let fixture = BookAnswer(id: "fixture", page: 15, text: "测试答案", english: "Probe answer")
        let fixtures = [fixture, BookAnswer(id: "fixture-2", page: 401, text: "测试答案二", english: "Probe answer two")]
        var date = Date()
        let model = AnswerBookModel(disk: AnswerBookDisk(file: file), now: { date }, defaults: defaults) { fixtures }
        let controller = AnswerBookWindow()
        controller.show(model: model)
        let window = controller.window!
        precondition(window is ControlFloatingPanel && !window.styleMask.contains(.titled))

        func descendants(_ element: NSObject) -> [NSObject] {
            let children = element.responds(to: NSSelectorFromString("accessibilityChildren")) ? element.value(forKey: "accessibilityChildren") as? [NSObject] : nil
            return [element] + (children ?? []).flatMap(descendants)
        }
        func attribute(_ element: NSObject, _ key: String) -> String? {
            element.responds(to: NSSelectorFromString(key)) ? element.value(forKey: key) as? String : nil
        }
        func nodes() -> [NSObject] { descendants(window) + (window.attachedSheet.map(descendants) ?? []) }
        func label(_ element: NSObject) -> String {
            if let label = attribute(element, "accessibilityLabel"), !label.isEmpty { return label }
            return attribute(element, "accessibilityTitle") ?? attribute(element, "accessibilityValue") ?? ""
        }
        func wait(_ name: String, _ until: () -> Bool) async throws {
            for _ in 0..<150 {
                if until() { return }
                try await Task.sleep(nanoseconds: 20_000_000)
                window.displayIfNeeded()
            }
            fatalError("Timed out: \(name); state: \(model.face); UI: \(nodes().map(label).filter { !$0.isEmpty })")
        }
        func press(_ name: String, match: (String, String) -> Bool = (==)) async throws {
            let selector = NSSelectorFromString("accessibilityPerformPress")
            func button() -> NSObject? {
                if let sheet = window.attachedSheet, let content = sheet.contentView {
                    return views(content).compactMap { $0 as? NSButton }.first { match($0.title, name) && $0.isEnabled }
                }
                return nodes().first { element in
                    guard ["AXButton", "AXLink"].contains(attribute(element, "accessibilityRole")), match(label(element), name), element.responds(to: selector) else { return false }
                    if element.responds(to: NSSelectorFromString("isAccessibilityEnabled")) {
                        return (element.value(forKey: "accessibilityEnabled") as? Bool) != false
                    }
                    return true
                }
            }
            try await wait(name) { button() != nil }
            let target = button()!
            if let native = target as? NSButton { native.performClick(nil); return }
            typealias Press = @convention(c) (AnyObject, Selector) -> Bool
            precondition(unsafeBitCast(target.method(for: selector), to: Press.self)(target, selector), "Failed to press \(name)")
        }
        func capture(_ name: String, wait: Bool = true) {
            let output = URL(fileURLWithPath: ".build/previews/answer-book")
            try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            let command = Process()
            command.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            command.arguments = ["-x", "-l", String(window.windowNumber), output.appendingPathComponent(name + ".png").path]
            command.standardError = FileHandle.nullDevice
            do { try command.run() } catch { return }
            if wait {
                command.waitUntilExit()
                if command.terminationStatus != 0 { print("SKIP: window capture \(name) unavailable") }
            }
        }
        func revealing() -> Bool { if case .revealed = model.face { return true }; return false }
        func escape() {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                         timestamp: ProcessInfo.processInfo.systemUptime,
                                         windowNumber: window.windowNumber, context: nil,
                                         characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                                         isARepeat: false, keyCode: 53)!
            app.sendEvent(event)
        }
        func views(_ root: NSView) -> [NSView] { [root] + root.subviews.flatMap(views) }
        func controlFrame(_ name: String) -> NSRect? {
            nodes().filter { label($0) == name && attribute($0, "accessibilityRole") == "AXButton" }
                .filter { $0.responds(to: NSSelectorFromString("accessibilityFrame")) }
                .compactMap { ($0.value(forKey: "accessibilityFrame") as? NSValue)?.rectValue }
                .first { !$0.isEmpty }
        }
        func checkBookClearance() async throws {
            let names = ["简体", "繁體", "收起"]
            try await wait("书窗顶栏布局") { names.allSatisfy { controlFrame($0) != nil } }
            let scene = views(window.contentView!).compactMap { $0 as? BookSceneView }.first!
            let stage = window.convertToScreen(scene.convert(scene.bounds, to: nil))
            for name in names {
                precondition(controlFrame(name)!.minY >= stage.maxY + 3, "\(name) must be above the book scene")
            }
        }

        try await wait("合上的书") { window.isVisible && model.ready && model.face == .closed }
        try await Task.sleep(nanoseconds: 160_000_000)
        try await checkBookClearance()
        capture("closed")
        let started = ProcessInfo.processInfo.systemUptime
        try await press("翻开答案之书")
        try await wait("正在翻书") { if case .turning = model.face { return true }; return false }
        model.turn()
        precondition(model.count == 0 && !nodes().map(label).contains { $0.contains("测试答案") })
        let scene = views(window.contentView!).compactMap { $0 as? BookSceneView }.first!
        let hinges = scene.layer!.sublayers!.first!.sublayers!.compactMap { $0 as? CATransformLayer }
        precondition(hinges.count >= 2)
        try await wait("封面绕书脊翻转") { abs(hinges[0].presentation()?.transform.m13 ?? 0) > 0.25 }
        try await checkBookClearance()
        try await wait("纸页继续翻转") { abs(hinges[1].presentation()?.transform.m13 ?? 0) > 0.25 }
        capture("turning", wait: false)
        precondition(model.count == 0 && !nodes().map(label).contains { $0.contains("测试答案") })
        try await wait("第一次揭晓") { revealing() && model.count == 1 }
        print("Native opening + page turn completed in \(Int((ProcessInfo.processInfo.systemUptime - started) * 1000))ms (not a frame-rate measurement)")
        try await Task.sleep(nanoseconds: 330_000_000)
        guard let turnFrame = controlFrame("再翻一次"), let recordFrame = controlFrame("记录问题") else {
            fatalError("Missing reading actions")
        }
        precondition(turnFrame.size == recordFrame.size && turnFrame.width >= 110 && turnFrame.height >= 30 &&
                     abs(turnFrame.midY - recordFrame.midY) < 1 && turnFrame.maxX < recordFrame.minX,
                     "Reading actions should have equal hit areas on one row")
        capture("revealed")
        let originalFace = model.face
        try await press("繁體")
        try await wait("繁體答案和英文") { nodes().map(label).contains { $0.contains("測試答案") && $0.contains("Probe answer") } }
        precondition(model.face == originalFace && model.count == 1)
        let scriptRestored = AnswerBookModel(disk: AnswerBookDisk(file: file), defaults: defaults) { fixtures }
        precondition(scriptRestored.script == .traditional)
        try await checkBookClearance()
        capture("traditional-revealed")
        try await press("简体")

        try await press("记录问题")
        try await wait("问题编辑器") { views(window.contentView!).contains { ($0 as? NSTextView)?.isEditable == true } }
        let editor = views(window.contentView!).compactMap { $0 as? NSTextView }.first(where: \.isEditable)!
        precondition(window.makeFirstResponder(editor))
        editor.insertText("隔离测试问题", replacementRange: editor.selectedRange())
        try await Task.sleep(nanoseconds: 90_000_000)
        try await press("保存问题")
        try await wait("保存并返回答案") { fixtures.contains(model.questions.first?.answer ?? legacy) && model.questions.first?.question == "隔离测试问题" && !model.offerRecord }
        try await press("问题记录")
        try await Task.sleep(nanoseconds: 130_000_000)
        guard let backFrame = controlFrame("返回书页"), let hideFrame = controlFrame("收起") else {
            fatalError("Missing history toolbar controls")
        }
        precondition(backFrame.size == hideFrame.size && abs(backFrame.midY - hideFrame.midY) < 1,
                     "Back and hide must have the same size and align on one row")
        capture("history")
        try await press("繁體")
        try await wait("問題原文保留") { model.script == .traditional && nodes().map(label).contains("隔离测试问题") }
        precondition(fixtures.contains(model.questions.first!.answer))
        try await press("简体")
        try await press("隔离测试问题") { $0.contains($1) }
        try await press("返回记录")
        try await press("返回书页")
        guard case .revealed(let firstReading) = model.face else { fatalError("Not revealed") }
        let atFirst = firstReading.answer.page == 15
        let allowed: AnswerBookModel.Direction = atFirst ? .forward : .backward
        let blocked: AnswerBookModel.Direction = atFirst ? .backward : .forward
        precondition(!model.canTurnPage(blocked))
        model.turn(blocked)
        precondition(model.count == 1 && !model.needsConfirmation && model.face == .revealed(firstReading))
        try await press(allowed == .forward ? "向后翻页" : "向前翻页")
        guard case .turning(_, _, let target) = model.face, target.page == (atFirst ? 401 : 15) else {
            fatalError("A directed turn must stay in its requested direction")
        }
        try await wait("按方向翻到第二次") { revealing() && model.count == 2 }
        precondition(!model.canTurnPage(allowed))
        model.turn(allowed)
        precondition(revealing() && model.count == 2 && !model.needsConfirmation)
        print("PASS: both directional boundaries stop without wrapping or incrementing the read count")
        try await press("再翻一次")
        try await wait("第三次") { revealing() && model.count == 3 }
        try await press("再翻一次")
        try await wait("超额确认") { window.attachedSheet != nil }
        try await press("暂时算了")
        try await wait("取消不计次") { window.attachedSheet == nil && !model.needsConfirmation && model.count == 3 }
        try await press("再翻一次")
        try await press("继续翻阅")
        try await wait("确认后计次") { revealing() && model.count == 4 }
        try await press("再翻一次")
        try await wait("第五次直接开始翻页") { if case .turning = model.face { return window.attachedSheet == nil }; return false }
        window.close()
        try await Task.sleep(nanoseconds: 900_000_000)
        precondition(model.count == 4 && model.face == .closed && !window.isVisible)
        await controller.finish()

        let saved = model.questions.first!.answer
        let replacement = BookAnswer(id: fixture.id, page: 15, text: "更新后的测试占位")
        let restored = AnswerBookModel(disk: AnswerBookDisk(file: file), now: { date }, defaults: defaults) { [replacement] }
        controller.show(model: restored)
        try await wait("重建窗口及数据") { restored.ready && window.isVisible }
        precondition(restored.face == .closed && restored.count == 4 && restored.questions.first?.answer == saved)
        try await press("问题记录")
        try await press("隔离测试问题") { $0.contains($1) }
        try await press("删除记录")
        try await wait("删除确认") { window.attachedSheet != nil }
        try await press("删除记录")
        try await wait("删除不影响计次") { restored.questions.isEmpty && restored.count == 4 }
        date = Calendar.current.date(byAdding: .day, value: 1, to: date)!
        NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
        try await wait("跨天重置") { restored.count == 0 }
        try await press("返回书页")
        try await press("翻阅")
        try await wait("新一天直接翻页") { restored.count == 1 }
        window.makeKeyAndOrderFront(nil)
        window.becomeKey()
        escape()
        try await wait("Esc 先合书再收起") { if case .closing = restored.face { return window.isVisible }; return false }
        let foldingScene = views(window.contentView!).compactMap { $0 as? BookSceneView }.first!
        let foldingStage = foldingScene.layer!.sublayers!.first!
        let foldingCover = foldingStage.sublayers!.compactMap { $0 as? CATransformLayer }.first!
        try await wait("合书经过书脊而非淡出") { abs(foldingCover.presentation()?.transform.m13 ?? 0) > 0.35 }
        try await checkBookClearance()
        precondition(foldingStage.sublayers?.first?.opacity == 1 && foldingCover.animation(forKey: "travel") == nil)
        capture("closing", wait: false)
        try await wait("原生合上后隐藏") { restored.face == .closed && !window.isVisible }
        controller.show(model: restored)
        try await wait("重开恢复合上") { window.isVisible && restored.face == .closed }
        try await press("收起")
        try await wait("合上的书直接收起") { !window.isVisible }
        await controller.finish()

        let reducedScene = BookSceneView(script: .simplified)
        let token = UUID()
        var reduced = false
        reducedScene.show(.turning(token, opening: true, target: fixture), reduceMotion: true) { reduced = $0 == token }
        try await wait("减少动态效果直接完成") { reduced }
        print("PASS: equal-sized history controls and toolbar clearance above closed, animated and open book")
        print("PASS: native opening, reveal gating, history, 4th confirmation and uninterrupted 5th turn, cancellation, reload, date rollover and reduced motion")
    }
}
