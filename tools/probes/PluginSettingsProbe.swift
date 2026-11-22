import AppKit
import ApplicationServices
import SwiftUI

@main struct PluginSettingsProbe {
    @MainActor static func main() async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dz-plugin-preview-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        func fixture(_ id: String, name: String, experimental: Bool = false) throws -> PluginListing {
            let version = "1.0.0"
            let package = try JSONEncoder().encode(PluginPackage(id: id, version: version, api: 1, executable: Data("fixture".utf8)))
            let filename = "\(id)-\(version).dzplugin"
            try package.write(to: directory.appendingPathComponent(filename))
            return PluginListing(id: id, name: name, summary: "隔离预览", version: version,
                                 url: URL(string: "dengzai-bundled:/\(filename)")!, sha256: PluginFiles.digest(package), experimental: experimental)
        }
        let dispatch = try fixture("agent-dispatch", name: "随手投递", experimental: true)
        let answerBook = try fixture("answer-book", name: "答案之书")
        let waterDrop = try fixture("water-drop", name: "水滴星球")
        let manager = PluginManager(root: directory.appendingPathComponent("installed"), catalog: [dispatch, answerBook, waterDrop], bundledPackages: directory)
        let store = NoteStore(directory: directory.appendingPathComponent("notes"), readToken: { "" })
        let bookFile = directory.appendingPathComponent("book.json")
        let bookAnswer = BookAnswer(id: "fixture", page: 9, text: "测试样页")
        let readingDay = AnswerBookArchive.dayKey(Date())
        let questions = ["第一条测试问题", "第二条测试问题"].map {
            BookQuestion(id: UUID(), question: $0, answer: bookAnswer, revealedAt: Date())
        }
        try JSONEncoder().encode(AnswerBookArchive(day: readingDay, reads: 2, questions: questions)).write(to: bookFile)
        let domain = "dz-plugin-preview-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let disk = AnswerBookDisk(file: bookFile)
        let bookModel = AnswerBookModel(disk: disk, defaults: defaults) { [bookAnswer] }
        let book = AnswerBookWindow(model: bookModel)
        let preferences = PreferencesController(store: store, model: ClockModel(), market: nil, frameAutosaveName: nil,
                                                plugins: manager, answerBook: book)
        preferences.show(page: .plugins)
        let window = app.windows.first { $0.title == "灯仔设置" }!
        defer { preferences.dismiss() }
        func nodes(_ object: NSObject) -> [NSObject] {
            [object] + ((object.responds(to:NSSelectorFromString("accessibilityChildren")) ? object.value(forKey:"accessibilityChildren") : nil) as? [NSObject] ?? []).flatMap(nodes)
        }
        func attribute(_ object: NSObject, _ name: String) -> String? {
            object.responds(to:NSSelectorFromString(name)) ? object.value(forKey:name) as? String : nil
        }
        func buttons(in target: NSWindow? = nil) -> [NSObject] {
            nodes(target ?? window).filter { ["AXButton", "AXLink"].contains(attribute($0,"accessibilityRole")) }
        }
        func label(_ object:NSObject) -> String { attribute(object,"accessibilityLabel") ?? attribute(object,"accessibilityTitle") ?? "" }
        func wait(_ name: String, until condition: () -> Bool) async throws {
            for _ in 0..<100 {
                if condition() { return }
                try await Task.sleep(nanoseconds: 35_000_000)
                window.displayIfNeeded()
            }
            fatalError("Timed out waiting for \(name); buttons: \(buttons().map(label))")
        }
        func press(_ name: String, in target: NSWindow? = nil) async throws {
            try await wait(name) { buttons(in: target).contains(where: { label($0) == name }) }
            let button = buttons(in: target).first(where: { label($0) == name })!
            let selector = NSSelectorFromString("accessibilityPerformPress")
            typealias Press = @convention(c) (AnyObject, Selector) -> Bool
            let perform = unsafeBitCast(button.method(for: selector), to: Press.self)
            precondition(perform(button, selector), "Failed to press \(name)")
        }
        func texts(in target: NSWindow? = nil) -> [String] {
            nodes(target ?? window).flatMap { object in [label(object),attribute(object,"accessibilityValue") ?? ""] }.filter { !$0.isEmpty }
        }
        func confirmClear(_ choice: String) async throws {
            try await press("清除问题记录")
            func findButton(in view: NSView) -> NSButton? {
                if let button = view as? NSButton, button.title == choice, button.isEnabled { return button }
                for child in view.subviews { if let button = findButton(in: child) { return button } }
                return nil
            }
            func sheetButton() -> NSButton? { window.attachedSheet?.contentView.flatMap { findButton(in: $0) } }
            try await wait("clear questions sheet: \(choice)") { sheetButton() != nil }
            sheetButton()!.performClick(nil)
            try await wait("clear questions sheet dismissed") { window.attachedSheet == nil }
        }
        try await wait("formal and lab plugin groups") {
            let visible = texts()
            guard let formal = visible.firstIndex(of:"正式"), let book = visible.firstIndex(of:"答案之书"),
                  let laboratory = visible.firstIndex(of:"实验室"), let dispatch = visible.firstIndex(of:"随手投递") else { return false }
            return !visible.contains("内建功能") && formal < book && book < laboratory && laboratory < dispatch && visible.dropFirst(dispatch + 1).contains("实验室")
        }
        precondition(!buttons().contains { ["答案之书", "随手投递", "打开"].contains(label($0)) })
        print("PASS: bundled metadata groups formal and experimental plugins and shows the lab badge")
        precondition(!buttons().map(label).contains { ["检查插件更新", "下载并安装", "更新"].contains($0) })
        try await press("安装")
        try await wait("installed from app and sidebar visible") { manager.installed.contains("answer-book") && buttons().contains { label($0) == "答案之书" } }
        precondition(!buttons().contains { label($0) == "打开" })
        try await press("答案之书")
        try await wait("book settings selected") { preferences.selectedPage == .answerBook }
        try await wait("grouped settings load history without opening the book") {
            texts().contains("显示") && texts().contains("本机数据") && texts().contains("已保存 2 条，仅保存在这台 Mac。")
        }
        precondition(book.window == nil && !bookModel.ready)
        try await press("繁體")
        try await wait("script preference saved") { bookModel.script == .traditional }
        let restored = AnswerBookModel(disk: disk, defaults: defaults) { [bookAnswer] }
        precondition(restored.script == .traditional)
        try await confirmClear("取消")
        let untouched = try await disk.read()
        precondition(untouched.questions.count == 2 && untouched.reads == 2)
        try await press("打开")
        try await wait("book opens from its settings page") { book.window?.isVisible == true && bookModel.ready }
        let bookWindow = book.window!
        try await wait("book opens in the script selected in settings") { texts(in: bookWindow).contains("心中默念你的問題，然後翻開書。") }
        try await press("简体", in: bookWindow)
        try await wait("script changes in the book are saved too") { bookModel.script == .simplified }
        try await press("问题记录", in: bookWindow)
        try await press(questions[0].question, in: bookWindow)
        try await wait("question detail is showing") { texts(in: bookWindow).contains("完整记录") }
        window.makeKeyAndOrderFront(nil)
        try await confirmClear("清除记录")
        try await wait("clear updates both windows") {
            texts().contains("没有已保存的问题") && texts(in: bookWindow).contains("还没有问题记录")
        }
        let cleared = try await disk.read()
        precondition(cleared.questions.isEmpty && cleared.count(on: readingDay) == 2 && bookModel.count == 2)
        await restored.loadArchive()
        precondition(restored.questions.isEmpty && restored.count == 2)
        print("PASS: shared script preference, clear confirmation/cancel, live history refresh and persisted counts")
        await book.finish()
        try await press("插件")
        precondition(buttons().contains { label($0) == "卸载" })
        try await press("答案之书")
        await manager.uninstall("answer-book")
        try await wait("uninstall hides sidebar and redirects selected page") {
            preferences.selectedPage == .plugins && !buttons().contains { ["答案之书", "打开"].contains(label($0)) }
        }
        try await press("安装")
        try await wait("reinstall restores sidebar") { buttons().contains { label($0) == "答案之书" } }
        print("PASS: offline install, open from the book settings, uninstall and restore the sidebar on reinstall")

        let uninstallCount = buttons().filter { label($0) == "卸载" }.count
        await manager.install(waterDrop)
        try await wait("Water Drop installed card and sidebar") {
            let labels = buttons().map(label)
            return manager.installed.contains(waterDrop.id) && labels.contains("水滴星球")
                && labels.filter { $0 == "卸载" }.count == uninstallCount + 1
        }
        precondition(!buttons().map(label).contains { ["打开", "前往设置"].contains($0) })
        print("PASS: installed Water Drop card shows uninstall without open or settings shortcuts")
        await manager.install(dispatch)
        try await wait("sidebar matches catalog order") {
            let expected = ["答案之书", "水滴星球", "随手投递"]
            let sidebar = buttons().filter { expected.contains(label($0)) }.sorted { lhs, rhs in
                func y(_ item: NSObject) -> CGFloat {
                    (item.value(forKey: "accessibilityFrame") as? NSValue)?.rectValue.midY ?? 0
                }
                return y(lhs) > y(rhs)
            }.map(label)
            return sidebar == expected
        }
        print("PASS: settings sidebar follows official and lab catalog order")
    }
}
