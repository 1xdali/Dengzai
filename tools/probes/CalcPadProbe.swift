import AppKit
import SwiftUI

@main struct CalcPadProbe {
    @MainActor static func main() throws {
        setvbuf(stdout, nil, _IONBF, 0)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("calcpad-probe-\(UUID().uuidString)", isDirectory: true)
        setenv("DENGZAI_CALCPAD_ROOT", root.path, 1)
        defer { try? FileManager.default.removeItem(at: root) }
        let shotDir = ProcessInfo.processInfo.environment["DENGZAI_CALCPAD_SHOTS"] ?? root.path
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let id = UUID()
        let fixture = "# 探针\n本金 = 10万\n本金 存 30天 12% APR\n300\n200\n\n均价(2万@100, 3万@86)\napple + 1"
        let archive = CalcPadArchive(activeSheetID: id, sheets: [CalcPadSheet(id: id, title: "探针", content: fixture, updatedAt: Date(), subtotalLines: [5])])
        try JSONEncoder().encode(archive).write(to: root.appendingPathComponent("sheets.json"))

        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.finishLaunching()
        let store = CalcPadStore.shared
        CalcPadWindow.shared.show()
        let window = CalcPadWindow.shared.window!
        func check(_ ok: Bool, _ message: String) {
            guard ok else {
                try? FileManager.default.removeItem(at: root)
                fatalError(message)
            }
        }
        check(window.frame.size == CalcPadWindow.minimumSize, "Calculator opens at its minimum size, got \(window.frame.size)")
        window.setFrame(NSRect(x: 200, y: 200, width: 460, height: 380), display: true)
        precondition(window.level == .floating, "Calculator floats above other apps")

        func pump(_ ms: UInt64 = 60) {
            let deadline = Date().addingTimeInterval(Double(ms) / 1000)
            repeat {
                while Date() < deadline,
                      let event = app.nextEvent(matching: .any, until: min(deadline, Date().addingTimeInterval(0.005)), inMode: .default, dequeue: true) {
                    app.sendEvent(event)
                }
            } while Date() < deadline
            window.displayIfNeeded()
        }
        func views(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(views) }
        func wait(_ name: String, _ until: () -> Bool) {
            for _ in 0..<150 { if until() { return }; pump(20) }
            check(false, "Timed out: \(name); active=\(app.isActive) key=\(window.isKeyWindow) firstResponder=\(String(describing: window.firstResponder)); sheet tail: \(store.activeSheet?.content.suffix(160) ?? "")")
        }
        wait("editor") { views(window.contentView!).contains { $0 is NSTextView } }
        let tv = views(window.contentView!).compactMap { $0 as? NSTextView }.first!
        func focusEditor(for action: String) {
            app.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            wait("\(action)：窗口取得焦点") { app.isActive && window.isKeyWindow }
            check(window.makeFirstResponder(tv), "\(action)：编辑器应能取得焦点")
            wait("\(action)：编辑器成为第一响应者") { window.firstResponder === tv }
        }
        focusEditor(for: "开始输入")
        // Without NSApp.run() event-based undo groups never close; group each simulated keystroke batch explicitly.
        let undo = tv.undoManager!
        undo.groupsByEvent = false
        func type(_ text: String, at range: NSRange? = nil) {
            let range = range ?? tv.selectedRange()
            undo.beginUndoGrouping()
            // Apply a committed edit without involving the user's currently selected input method.
            check(tv.shouldChangeText(in: range, replacementString: text), "Editor rejected the committed edit")
            tv.replaceCharacters(in: range, with: text)
            tv.setSelectedRange(NSRange(location: range.location + text.utf16.count, length: 0))
            tv.didChangeText()
            undo.endUndoGrouping()
            tv.breakUndoCoalescing()
        }
        pump(200)
        precondition(tv.string.hasPrefix("# 探针"), "Editor must load the fixture")
        let lines = store.evaluation.lines
        let amounts = 100_000 + 100_000 * 0.12 * 30 / 365 + 500
        precondition(lines[5].kind == .subtotal && abs((lines[5].value ?? 0) - amounts) < 1e-6, "Subtotal sums the block since the header")
        precondition(abs((store.evaluation.numericSum ?? 0) - amounts) < 1e-6, "Total skips the subtotal and the average price")
        precondition(lines[7].value == nil, "Unknown words stay blank")

        func snapshot(_ name: String) {
            let view = window.contentView!
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            let url = URL(fileURLWithPath: shotDir).appendingPathComponent("calcpad-\(name).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print("截图：\(url.path)")
        }
        snapshot("initial")
        func click(_ point: NSPoint) {
            for (n, type) in [NSEvent.EventType.leftMouseDown, .leftMouseUp].enumerated() {
                app.sendEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: window.windowNumber, context: nil, eventNumber: 100 + n, clickCount: 1, pressure: 1)!)
                pump(30)
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        wait("key window") { window.isKeyWindow }
        let h = window.contentView!.bounds.height
        click(NSPoint(x: 50, y: h - 17))
        pump(250)
        snapshot("sheet-menu")
        click(NSPoint(x: 300, y: 120))
        pump(200)
        click(NSPoint(x: window.frame.width - 104, y: h - 17))
        pump(300)
        snapshot("formula")
        click(NSPoint(x: window.frame.width - 104, y: h - 17))
        pump(250)
        focusEditor(for: "插入行引用")

        // Click the answer for line 4 (300): it should insert a live pill at the caret.
        tv.setSelectedRange(NSRange(location: (tv.string as NSString).length, length: 0))
        type("\n")
        pump(150)
        let editorScroll = tv.enclosingScrollView!
        editorScroll.contentView.scroll(to: .zero)
        editorScroll.reflectScrolledClipView(editorScroll.contentView)
        pump(120)
        let lm = tv.layoutManager!
        let ns = tv.string as NSString
        let line4 = ns.range(of: "300")
        let frag = lm.lineFragmentRect(forGlyphAt: lm.glyphIndexForCharacter(at: line4.location), effectiveRange: nil)
        let inText = NSPoint(x: frag.midX, y: frag.minY + tv.textContainerOrigin.y + 8)
        let inWindow = tv.convert(inText, to: nil)
        let answerPoint = NSPoint(x: window.frame.width - 60, y: inWindow.y)
        undo.beginUndoGrouping()
        click(answerPoint)
        wait("pill inserted") { store.activeSheet?.content.contains("{{L4}}") == true }
        undo.endUndoGrouping()
        tv.breakUndoCoalescing()
        precondition(store.evaluation.lines.last?.value == 300, "Pill line evaluates to the referenced value")
        type("+ 1")
        wait("pill math") { store.evaluation.lines.last?.value == 301 }
        snapshot("pill")
        type("\n100 usd + 100 cny + 100 jpy")
        wait("mixed currency") { store.evaluation.lines.last?.subtitle == "按汇率合并为 USD" && (store.evaluation.lines.last?.value ?? 0) > 100 }
        snapshot("mixed")
        tv.undoManager?.undo()
        wait("undo mixed") { store.evaluation.lines.last?.value == 301 }

        // Insert a line at the top: the pill and the subtotal follow their lines.
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        type("备注 100\n")
        wait("shift") { store.activeSheet?.content.contains("{{L5}} + 1") == true }
        precondition(store.activeSheet?.subtotalLines == [6], "Subtotal follows its blank line")
        precondition(store.evaluation.lines.last?.value == 301)

        // Undo twice returns to the pill-at-L4 state, not an empty or stale document.
        tv.undoManager?.undo()
        wait("undo") { store.activeSheet?.content.contains("{{L4}} + 1") == true }
        precondition(store.activeSheet?.subtotalLines == [5], "Undo moves the subtotal back")

        // Delete the referenced line: the pill must not silently point at another line.
        let target = (tv.string as NSString).lineRange(for: (tv.string as NSString).range(of: "300"))
        type("", at: target)
        wait("deleted ref") { store.activeSheet?.content.contains("{{L0}}") == true || store.evaluation.lines.last?.value == nil }
        precondition(store.evaluation.lines.last?.value == nil, "Pill to a deleted line yields no answer")
        tv.undoManager?.undo()
        wait("undo delete") { store.evaluation.lines.last?.value == 301 }

        // Typing latency on a long sheet, through SwiftUI and display.
        var long = ""
        for i in 0..<400 { long += "本金\(i) = \(i * 100)\n收益\(i) = 本金\(i) 存 30天 12% APR\n" }
        let longID = store.addSheet(title: "长表", content: long).id
        store.selectSheet(longID)
        wait("long sheet") { tv.string.count > 10_000 }
        pump(300)
        tv.setSelectedRange(NSRange(location: (tv.string as NSString).length, length: 0))
        var worst = 0.0, total = 0.0
        for ch in "12345 + 678" {
            let t0 = Date()
            type(String(ch))
            window.displayIfNeeded()
            pump(1)
            window.displayIfNeeded()
            let ms = Date().timeIntervalSince(t0) * 1000
            worst = max(worst, ms); total += ms
        }
        print(String(format: "800 行输入：平均 %.1f ms，最慢 %.1f ms", total / 11, worst))
        let scroll = tv.enclosingScrollView!
        let t1 = Date()
        for step in 0..<120 {
            scroll.contentView.scroll(to: NSPoint(x: 0, y: CGFloat(step) * 40))
            scroll.reflectScrolledClipView(scroll.contentView)
            window.displayIfNeeded()
            pump(1)
        }
        print(String(format: "800 行滚动：每帧 %.2f ms", Date().timeIntervalSince(t1) * 1000 / 120))
        do {
            let text = store.activeSheet!.content
            let t2 = Date()
            for _ in 0..<5 { _ = CalcPadEngine.evaluate(text: text) }
            let lines = text.components(separatedBy: "\n")
            let t3 = Date()
            for _ in 0..<5 { _ = CalcPadLineMap.map(old: lines, new: lines + ["x"]) }
            print(String(format: "800 行计算：引擎 %.1f ms，行映射 %.1f ms", t2.distance(to: t3) * 200, Date().timeIntervalSince(t3) * 200))
        }
        if let mode = ProcessInfo.processInfo.environment["DENGZAI_CALCPAD_PROFILE"] {
            print("PROFILE \(mode) start pid=\(getpid())")
            let until = Date().addingTimeInterval(8)
            var step = 0
            while Date() < until {
                if mode == "scroll" {
                    scroll.contentView.scroll(to: NSPoint(x: 0, y: CGFloat(step % 400) * 40))
                    scroll.reflectScrolledClipView(scroll.contentView)
                } else {
                    type(step % 2 == 0 ? "1" : "+")
                }
                window.displayIfNeeded()
                pump(1)
                step += 1
            }
            print("PROFILE end steps=\(step)")
            store.shutdown()
            window.close()
            return
        }

        // Scrolled near the bottom, answer rows pass under the top bar; the buttons must still get the click.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        wait("key window") { window.isKeyWindow }
        let docHeight = tv.frame.height
        let clipHeight = scroll.contentView.bounds.height
        let contentBefore = store.activeSheet?.content
        for back in stride(from: 0, through: 60, by: 6) {
            scroll.contentView.scroll(to: NSPoint(x: 0, y: max(0, docHeight - clipHeight - CGFloat(back))))
            scroll.reflectScrolledClipView(scroll.contentView)
            pump(120)
            let dark = store.isDarkTheme
            click(NSPoint(x: window.frame.width - 71, y: window.contentView!.bounds.height - 17))
            pump(120)
            check(store.isDarkTheme != dark, "滚到底部后主题按钮能点中（距底 \(back)pt）")
            check(store.activeSheet?.content == contentBefore, "点顶栏按钮不能误触下方结果（距底 \(back)pt）")
        }
        if store.isDarkTheme { store.isDarkTheme = false }
        pump(200)
        snapshot("long-scrolled")

        store.selectSheet(id)
        pump(300)
        store.isDarkTheme = true
        pump(300)
        snapshot("dark")
        store.isDarkTheme = false

        // The mark toggles line numbers; text shifts right to make room and shifts back when hidden.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        wait("key window") { window.isKeyWindow }
        pump(200)
        let plainOrigin = tv.textContainerOrigin.x
        let startedWithNumbers = store.showLineNumbers
        click(NSPoint(x: 18, y: window.contentView!.bounds.height - 17))
        wait("行号切换") { store.showLineNumbers != startedWithNumbers }
        pump(200)
        if !startedWithNumbers {
            check(tv.textContainerOrigin.x > plainOrigin + 10, "Line numbers open a gutter")
            snapshot("line-numbers")
        }
        click(NSPoint(x: 18, y: window.contentView!.bounds.height - 17))
        wait("行号再切换") { store.showLineNumbers == startedWithNumbers }
        pump(200)
        check(abs(tv.textContainerOrigin.x - plainOrigin) < 0.5, "Hiding line numbers restores the text position")

        // Inserting a formula leaves the caret at its end, ready to keep typing.
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        store.insertTemplate(CalcPadTemplate.all.first { $0.id == "pyramid" }!)
        wait("公式插入") { tv.string.hasSuffix("到 90 是百分之多少") }
        pump(200)
        check(tv.selectedRange() == NSRange(location: (tv.string as NSString).length, length: 0), "Caret sits after the inserted formula")
        check(window.firstResponder === tv, "Editor keeps focus after inserting")
        check(store.evaluation.lines.last?.value != nil, "Inserted pyramid formula evaluates")

        // Tab fills a natural template placeholder by placeholder.
        focusEditor(for: "Tab 填参")
        func selectedText() -> String { (tv.string as NSString).substring(with: tv.selectedRange()) }
        func tab() {
            undo.beginUndoGrouping()
            tv.insertTab(nil)
            undo.endUndoGrouping()
        }
        tv.setSelectedRange(NSRange(location: (tv.string as NSString).length, length: 0))
        type("\ndca")
        pump(100)
        tab()
        check(selectedText() == "总金额", "Tab 展开后选中第一个参数，实际 \(selectedText())")
        for (value, next) in [("1万", "加仓次数"), ("5", "间隔"), ("5", "入场价")] {
            type(value)
            tab()
            check(selectedText() == next, "Tab 跳到 \(next)，实际 \(selectedText())")
        }
        type("100")
        let filledDCA = "dca 1万 分 5 次 每跌 5% 从 100"
        check(tv.string.hasSuffix(filledDCA), "Tab 填参后的编辑器内容：\(tv.string.suffix(160))")
        wait("dca 填参") { store.activeSheet?.content.hasSuffix(filledDCA) == true && store.evaluation.lines.last?.value != nil }
        type("\n止盈(1R, 30%, 2R, 30%, 3R)")
        wait("止盈") { store.evaluation.lines.last?.value != nil }

        // Details stay readable at the smallest window size.
        window.setFrame(NSRect(origin: window.frame.origin, size: CalcPadWindow.minimumSize), display: true)
        pump(200)
        let lastIndex = store.evaluation.lines.count - 1
        for (offset, name) in [(3, "detail-pyramid"), (1, "detail-dca"), (0, "detail-tp")] {
            store.inspectRequest = lastIndex - offset
            pump(300)
            snapshot(name)
        }
        click(NSPoint(x: window.frame.width - 104, y: window.contentView!.bounds.height - 17))
        pump(200)
        click(NSPoint(x: window.frame.width - 104, y: window.contentView!.bounds.height - 17))
        pump(200)
        type("\n1btc to hype")
        wait("币对币") { store.evaluation.lines.last?.currency == "HYPE" }
        pump(200)
        snapshot("crypto-answer")
        focusEditor(for: "Esc 收起")
        app.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                       timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                       context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                                       isARepeat: false, keyCode: 53)!)
        pump(100)
        if window.isVisible {
            print("Esc 诊断：active=\(NSApp.isActive) key=\(window.isKeyWindow) fr=\(String(describing: window.firstResponder)) sheet=\(String(describing: window.attachedSheet)) marked=\(tv.hasMarkedText()) keyWin=\(String(describing: NSApp.keyWindow))")
        }
        wait("编辑时按 Esc 收起") { !window.isVisible }
        let saved = try JSONDecoder().decode(CalcPadArchive.self, from: Data(contentsOf: root.appendingPathComponent("sheets.json")))
        precondition(saved.sheets.count == 2 && saved.sheets[0].content.contains("{{L4}} + 1"), "Esc saves edits")
        CalcPadStore.shared.shutdown()
        window.close()
        print("投资算盘探针通过")
    }
}
