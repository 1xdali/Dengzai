import AppKit
import SwiftUI
import Carbon
import Darwin
import Combine

#if !WINDOW_TRANSITION_TEST && !UNIT_TEST
@main struct LearningNotesMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

#endif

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
    let glint: GlintController
    let market: MarketStore?
    let foreignExchange: ForeignExchangeStore?
    let modes = ModeState()
    var noteHost: NSView!
    var settingsHost: NSView!
    var clockHost: NSView!
    let notchExpansion = NotchExpansionState()
    var renderedNotch = false
    var renderedNotchGeometry: NotchGeometry?
    var classicClockFrame: NSRect?
    var screenObserver: NSObjectProtocol?
    private var terminationPending = false
    private var terminationReplied = false
    var noteFrame: NSRect?
    var noteSize = NSSize(width: 360, height: 420)
    var appliedMode: WindowMode?
    var modeTransitioning = false
    var pendingModeUpdate = false
    private var modeUpdateScheduled = false
    let feedbackToast = FeedbackToastPresenter()
    lazy var hissory = HissorySidebarController(model:glint.model)
    var preparedSnapshot: NSImageView?
    #if WINDOW_TRANSITION_TEST
    var transitionPreparation: [String: Double] = [:]
    #endif
    var modeSubscriptions = Set<AnyCancellable>()

    override convenience init() { self.init(clockModel: ClockModel(), market: MarketStore(), foreignExchange: ForeignExchangeStore()) }
    init(clockModel: ClockModel, market: MarketStore? = nil, foreignExchange: ForeignExchangeStore? = nil) {
        self.foreignExchange = foreignExchange
        self.market = market
        glint = GlintController(model: clockModel)
        clockModel.stopFocus()
        clockModel.resetStopwatch()
        clockModel.postureEnabled = false
        FlightStore.shared.start()
        super.init()
        AppleMusicStore.shared.bindClock(clockModel)
        modes.beforeSurfaceChange = { [weak self] in self?.prepareSurfaceTransition() }
    }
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
        window = DengzaiPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 420), styleMask: [.borderless, .closable, .miniaturizable, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
        window.title = "灯仔"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.hasShadow = true
        window.isOpaque = false
        window.isMovableByWindowBackground = true
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: ThemeStore.shared.palette.isDark ? .darkAqua : .aqua)
        noteHost = makeNotebookHost(surface: .editor)
        settingsHost = makeNotebookHost(surface: .settings)
        window.contentView = noteHost
        clearTitlebarMaterial(window)
        hideWindowControls(window)
        window.minSize = NSSize(width: 280, height: 380)
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.delegate = self
        if !window.setFrameUsingName("LearningNotes.EditorWindow") && !window.setFrameUsingName("LearningNotes.CompactWindow") { window.center() }
        noteSize = window.frame.size
        noteFrame = window.frame
        warmNotebookHost()
        // Avoid the first keychain lookup on the first editor transition.
        if store.connected { _ = Secret.read() }
        clockHost = makeClockHost()
        modes.$mode.dropFirst().sink { [weak self] mode in
            if mode != .clock { self?.notchExpansion.expanded = false }
            self?.scheduleModeUpdate()
        }.store(in: &modeSubscriptions)
        Publishers.MergeMany([
            glint.model.$fontStyle.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$size.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$use24Hour.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$showElapsed.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$numberVisibilityRaw.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$depletionStyleRaw.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$showDepletion.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$focusEnd.map { $0 != nil }.removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            glint.model.$stopwatchText.map { $0.count }.removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            glint.model.$elapsedText.map { $0.count }.removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            glint.model.$focusRemaining.map { $0.count }.removeDuplicates().map { _ in () }.eraseToAnyPublisher(),
            glint.model.$timeTimerMode.map { _ in () }.eraseToAnyPublisher()
        ]).sink { [weak self] in
            self?.scheduleModeUpdate(clockOnly: true)
        }.store(in: &modeSubscriptions)
        modes.$settingsTab.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshWindowPalette() }
        }.store(in: &modeSubscriptions)
        store.$showSettings.dropFirst().sink { [weak self] _ in
            self?.scheduleModeUpdate()
        }.store(in: &modeSubscriptions)
        glint.model.$themeIndex.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshWindowPalette() }
        }.store(in: &modeSubscriptions)
        glint.soundAllowed = { [weak self] in !NSApp.isHidden && self?.modes.mode == .clock && self?.window.isVisible == true && !AppleMusicStore.shared.snapshot.playing }
        glint.model.$muted.dropFirst().sink { [weak self] muted in
            if muted { self?.glint.silence() }
            else if let self, AppleMusicStore.shared.snapshot.playing { AppleMusicStore.shared.toggleClockSound(self.glint.model) }
        }.store(in: &modeSubscriptions)
        if let market {
            market.$enabled.dropFirst().sink { [weak self] _ in
                self?.scheduleModeUpdate(clockOnly: true)
            }.store(in: &modeSubscriptions)
        }
        glint.postureReminder = { [weak self] in
            guard let self else { return }
            PostureNotifications.shared.remind(message: self.glint.model.postureReminderText, sound: !self.glint.model.soundSuppressed)
            if NotchPreferences.shared.enabled, self.modes.mode == .clock {
                self.feedbackToast.show(self.glint.model.postureReminderText, below: self.window, accent: Color(hex: 0x91D4DF))
            }
        }
        glint.model.$focusEndedTick.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, NotchPreferences.shared.enabled, self.modes.mode == .clock else { return }
                self.feedbackToast.show("专注完成，做得不错", below: self.window, accent: Color(hex: 0x91D4DF))
            }
        }.store(in: &modeSubscriptions)
        AppleMusicStore.shared.$message.dropFirst().sink { [weak self] message in
            DispatchQueue.main.async {
                guard let self, let message, NotchPreferences.shared.enabled, self.modes.mode == .clock else { return }
                self.feedbackToast.show(message, below: self.window, accent: Color(hex: 0x91D4DF))
            }
        }.store(in: &modeSubscriptions)
        notchExpansion.objectWillChange.sink { [weak self] _ in self?.scheduleModeUpdate(clockOnly: true) }.store(in: &modeSubscriptions)
        NotchPreferences.shared.objectWillChange.sink { [weak self] _ in self?.scheduleModeUpdate(clockOnly: true) }.store(in: &modeSubscriptions)
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, NotchPreferences.shared.enabled else { return }
                self.clockHost = self.makeClockHost(); self.scheduleModeUpdate(clockOnly: true)
            }
        }
        glint.model.$postureEnabled.dropFirst().removeDuplicates().sink { enabled in
            if enabled { Task { @MainActor in await PostureNotifications.shared.prepare() } }
        }.store(in: &modeSubscriptions)
        glint.model.$celebrationText.dropFirst().sink { [weak self] text in
            DispatchQueue.main.async {
                guard let self, let window = self.window else { return }
                self.feedbackToast.show(text, below: window, accent: Color(hex: self.glint.model.theme.glow))
            }
        }.store(in: &modeSubscriptions)
        hissory.tracker.start()
        NotificationCenter.default.publisher(for:.toggleHissory).sink { [weak self] _ in
            self?.hissory.toggle()
        }.store(in:&modeSubscriptions)
        glint.start()
        buildMenu()
        pinObserver = NotificationCenter.default.addObserver(forName: .pinNote, object: nil, queue: .main) { [weak self] notification in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.window.level = self.modes.mode == .clock && NotchPreferences.shared.enabled ? NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1) : self.modes.mode == .clock || (notification.object as? Bool == true) ? .floating : .normal
            }
        }
        themeObserver = NotificationCenter.default.addObserver(forName: .themeDidChange, object: nil, queue: .main) { [weak self] notification in
            MainActor.assumeIsolated {
                self?.refreshWindowPalette()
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
        applyMode()
    }
    /// Merge simultaneous preference/mode publications into one layout pass.
    func scheduleModeUpdate(clockOnly: Bool = false) {
        guard !clockOnly || modes.mode == .clock else { return }
        guard !modeUpdateScheduled else { return }
        modeUpdateScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.modeUpdateScheduled = false
            self.applyMode()
        }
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
        fileMenu.addItem(withTitle: "收回时钟", action: #selector(returnToClock), keyEquivalent: "w").target = self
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
        item.button?.image = PhosphorIcon.image("lamp", size: 18)
        let statusMenu = NSMenu()
        statusMenu.addItem(withTitle: "打开灯仔", action: #selector(show), keyEquivalent: "").target = self
        statusMenu.addItem(withTitle: "连接 Notion…", action: #selector(settings), keyEquivalent: "").target = self
        statusMenu.addItem(withTitle: "在 Notion 中查看", action: #selector(openDatabase), keyEquivalent: "").target = self
        statusMenu.addItem(.separator())
        statusMenu.addItem(withTitle: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        item.menu = statusMenu
    }
    @objc func saveNote() { show(); modes.settingsTab = .text; Task { await store.save() } }
    @objc func show() {
        modes.showText(store)
        applyMode()
        store.refreshDefaultDate()
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        clearTitlebarMaterial(window)
        hideWindowControls(window)
    }
    @objc func settings() { modes.openSettings(store, tab: modes.mode == .clock ? .clock : .text); applyMode() }
    @objc func openDatabase() { NSWorkspace.shared.open(URL(string: Notebook.databaseURL)!) }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { applyMode(); return true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !terminationPending else { return .terminateLater }
        terminationPending = true
        store?.flush(); glint.silence(); glint.soundAllowed = { false }
        Task { [weak self] in
            await AppleMusicStore.shared.pauseForTermination()
            self?.finishTermination(sender)
        }
        // An unresponsive Music process must not indefinitely prevent quitting.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.finishTermination(sender) }
        return .terminateLater
    }
    private func finishTermination(_ sender: NSApplication) {
        guard !terminationReplied else { return }
        terminationReplied = true
        sender.reply(toApplicationShouldTerminate: true)
    }
    func applicationWillTerminate(_ notification: Notification) { hissory.stop(); FlightStore.shared.stop(); glint.model.setPostureTrackingActive(false); market?.setVisible(false); foreignExchange?.setVisible(false); store?.flush() }
    func applicationWillResignActive(_ notification: Notification) { store?.flush() }
    func applicationDidHide(_ notification: Notification) { feedbackToast.hide(); glint.silence(); updateDataVisibility() }
    func applicationDidUnhide(_ notification: Notification) { updateDataVisibility() }
    @objc func returnToClock() {
        window.makeFirstResponder(nil)
        modes.showClock(store)
        applyMode()
    }
}
