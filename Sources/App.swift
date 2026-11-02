import AppKit
import SwiftUI
import Carbon
import Darwin

@main struct LearningNotesMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var store: NoteStore!
    var window: NSWindow!
    var item: NSStatusItem!
    var hotkey: EventHotKeyRef?
    var eventHandler: EventHandlerRef?
    var pinObserver: NSObjectProtocol?
    var themeObserver: NSObjectProtocol?
    var appearanceObserver: NSKeyValueObservation?
    var lockFD: Int32 = -1

    func applicationDidFinishLaunching(_ notification: Notification) {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("LearningNotes")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        lockFD = open(folder.appendingPathComponent("instance.lock").path, O_CREAT | O_RDWR, 0o600)
        if lockFD < 0 || flock(lockFD, LOCK_EX | LOCK_NB) != 0 {
            NSRunningApplication.runningApplications(withBundleIdentifier: "local.dali.dengzai").first(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier })?.activate(options: [.activateAllWindows])
            NSApp.terminate(nil); return
        }
        NSApp.setActivationPolicy(.regular)
        store = NoteStore(saveDelay: 0.4)
        _ = ThemeStore.shared
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 420), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "灯仔"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.hasShadow = true
        window.isOpaque = true
        window.isMovableByWindowBackground = true
        window.backgroundColor = ThemeStore.shared.palette.nsPaper
        window.appearance = NSAppearance(named: ThemeStore.shared.palette.isDark ? .darkAqua : .aqua)
        let hosting = NSHostingView(rootView: NotebookView(store: store).ignoresSafeArea())
        if #available(macOS 13.3, *) { hosting.safeAreaRegions = [] }
        hosting.frame = NSRect(origin: .zero, size: window.contentLayoutRect.size)
        window.contentView = hosting
        clearTitlebarMaterial(window)
        layoutTrafficLights(window)
        window.minSize = NSSize(width: 320, height: 380)
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.delegate = self
        window.setFrameAutosaveName("LearningNotes.CompactWindow")
        if !window.setFrameUsingName("LearningNotes.CompactWindow") { window.center() }
        buildMenu()
        pinObserver = NotificationCenter.default.addObserver(forName: .pinNote, object: nil, queue: .main) { [weak self] notification in
            MainActor.assumeIsolated { self?.window.level = (notification.object as? Bool == true) ? .floating : .normal }
        }
        themeObserver = NotificationCenter.default.addObserver(forName: .themeDidChange, object: nil, queue: .main) { [weak self] notification in
            MainActor.assumeIsolated {
                if let paper = notification.object as? NSColor {
                    self?.window.backgroundColor = paper
                }
                // 红绿灯、滚动条、弹窗等系统控件跟着纸面明暗走
                self?.window.appearance = NSAppearance(named: ThemeStore.shared.palette.isDark ? .darkAqua : .aqua)
            }
        }
        // 系统外观切换（含自动日落切换）时，自动模式在纯白/纯黑间切换
        appearanceObserver = NSApp.observe(\.effectiveAppearance) { _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { ThemeStore.shared.applySystemAppearance() } }
        }
        ThemeStore.shared.applySystemAppearance()
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, data in
            guard let data else { return noErr }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(data).takeUnretainedValue()
            MainActor.assumeIsolated { delegate.show() }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        let result = RegisterEventHotKey(UInt32(kVK_ANSI_N), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x4C4E4F54, id: 1), GetApplicationEventTarget(), 0, &hotkey)
        if result != noErr { store.message = "快捷键被占用，可从菜单栏铅笔图标打开便签。" }
        show()
    }
    func buildMenu() {
        let menu = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于灯仔", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "设置…", action: #selector(settings), keyEquivalent: ",").target = self
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "退出灯仔", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let root = NSMenuItem(); root.submenu = appMenu; menu.addItem(root)
        let fileMenu = NSMenu(title: "文件")
        fileMenu.addItem(withTitle: "保存到 Notion", action: #selector(saveNote), keyEquivalent: "s").target = self
        fileMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let fileItem = NSMenuItem(title: "文件", action: nil, keyEquivalent: ""); fileItem.submenu = fileMenu; menu.addItem(fileItem)
        let edit = NSMenu(title: "编辑")
        for (title, action, key) in [("撤销", Selector(("undo:")), "z"), ("剪切", #selector(NSText.cut(_:)), "x"), ("拷贝", #selector(NSText.copy(_:)), "c"), ("粘贴", #selector(NSText.paste(_:)), "v"), ("全选", #selector(NSText.selectAll(_:)), "a")] { edit.addItem(withTitle: title, action: action, keyEquivalent: key) }
        let editItem = NSMenuItem(title: "编辑", action: nil, keyEquivalent: ""); editItem.submenu = edit; menu.addItem(editItem)
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "显示灯仔", action: #selector(show), keyEquivalent: "").target = self
        let windowItem = NSMenuItem(title: "窗口", action: nil, keyEquivalent: ""); windowItem.submenu = windowMenu; menu.addItem(windowItem)
        NSApp.windowsMenu = windowMenu
        NSApp.mainMenu = menu
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "lamp.desk", accessibilityDescription: "灯仔")
        let statusMenu = NSMenu()
        statusMenu.addItem(withTitle: "打开灯仔", action: #selector(show), keyEquivalent: "").target = self
        statusMenu.addItem(withTitle: "连接 Notion…", action: #selector(settings), keyEquivalent: "").target = self
        statusMenu.addItem(withTitle: "在 Notion 中查看", action: #selector(openDatabase), keyEquivalent: "").target = self
        statusMenu.addItem(.separator())
        statusMenu.addItem(withTitle: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        item.menu = statusMenu
    }
    @objc func saveNote() { Task { await store.save() } }
    @objc func show() {
        store.refreshDefaultDate()
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        clearTitlebarMaterial(window)
        layoutTrafficLights(window)
    }
    @objc func settings() { show(); store.showSettings = true }
    @objc func openDatabase() { NSWorkspace.shared.open(URL(string: Notebook.databaseURL)!) }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { show(); return true }
    func applicationWillTerminate(_ notification: Notification) { store?.flush() }
    func applicationWillResignActive(_ notification: Notification) { store?.flush() }
    func windowWillClose(_ notification: Notification) { store.flush() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func windowDidBecomeKey(_ notification: Notification) {
        store.refreshDefaultDate()
        clearTitlebarMaterial(window)
        layoutTrafficLights(window)
    }
    func windowDidResize(_ notification: Notification) { layoutTrafficLights(window) }
    private func clearTitlebarMaterial(_ window: NSWindow) {
        guard let titlebar = window.standardWindowButton(.closeButton)?.superview?.superview else { return }
        titlebar.wantsLayer = true
        func scrub(_ view: NSView) {
            let name = String(describing: type(of: view))
            if name.contains("VisualEffect") || name.contains("Decoration") || name.contains("Background") || name.contains("Glass") {
                view.isHidden = true
                view.alphaValue = 0
                view.layer?.opacity = 0
            }
            view.subviews.forEach(scrub)
        }
        scrub(titlebar)
    }
    /// 让红绿灯的左边距、上边距更接近正文与右侧图标的呼吸感。
    private func layoutTrafficLights(_ window: NSWindow) {
        guard let close = window.standardWindowButton(.closeButton),
              let mini = window.standardWindowButton(.miniaturizeButton),
              let zoom = window.standardWindowButton(.zoomButton),
              let container = close.superview else { return }
        let left: CGFloat = 16
        let top: CGFloat = 13
        let gap: CGFloat = 8
        let buttons = [close, mini, zoom]
        let height = buttons.map(\.frame.height).max() ?? 12
        let y = max(0, container.bounds.height - top - height)
        var x = left
        for button in buttons {
            button.setFrameOrigin(NSPoint(x: x, y: y + (height - button.frame.height) / 2))
            x += button.frame.width + gap
        }
    }
}
