import AppKit
import SwiftUI

@main struct ShortNoteLayoutProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let domain = "dengzai-short-note-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { defaults.removePersistentDomain(forName: domain); try? FileManager.default.removeItem(at: directory) }
        let store = NoteStore(directory: directory, readToken: { "" })
        store.edit(\.title, "短记")
        let modes = ModeState(); modes.showText(store)
        let theme = ThemeStore(defaults: defaults)
        let host = NSHostingView(rootView: NotebookView(store: store, modes: modes,
            clock: ClockModel(defaults: defaults), theme: theme).ignoresSafeArea())
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 320, height: 420), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderFrontRegardless()
        func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.15)); host.layoutSubtreeIfNeeded() }
        func find<T: NSView>(_ view: NSView, _: T.Type) -> T? {
            if let match = view as? T { return match }
            return view.subviews.lazy.compactMap { find($0, T.self) }.first
        }
        wait()
        let editor = find(host, PaperTextView.self)!
        editor.insertText(String(repeating: "短笔记", count: 400), replacementRange: NSRange(location: 0, length: 0))
        wait()
        precondition(store.draft.textCount == 1000 && editor.string == store.draft.body)
        let before = editor.string
        editor.insertText("不应再加", replacementRange: editor.selectedRange())
        wait(); precondition(editor.string == before && store.draft.textCount == 1000)
        // Title edits must not change the body budget or count.
        store.edit(\.title, "短")
        wait()
        editor.insertText("补", replacementRange: editor.selectedRange())
        wait(); precondition(store.draft.textCount == 1000 && editor.string == before)
        // A full body still allows the title to grow.
        if let title = find(host, NSTextField.self) {
            title.selectText(nil)
            if let fieldEditor = title.currentEditor() as? NSTextView {
                fieldEditor.setSelectedRange(NSRange(location: (fieldEditor.string as NSString).length, length: 0))
                fieldEditor.insertText("标题可以继续编辑", replacementRange: fieldEditor.selectedRange())
                wait()
                precondition(fieldEditor.string == store.draft.title && store.draft.title.contains("标题可以继续编辑") && store.draft.textCount == 1000,
                             "Title must remain editable without consuming body capacity")
            }
        }
        let output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for id in ["white", "black", "lamp", "aurora"] {
            theme.applyPreset(ThemePresets.all.first { $0.id == id }!)
            wait(); host.display()
            let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("short-note-\(id).png"))
        }
        window.orderOut(nil)
        print("PASS: 1000-character cap in real editor binding, title stays editable and does not consume body capacity, narrow-layout theme previews")
    }
}
