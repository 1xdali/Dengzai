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
    var preferences: PreferencesController?
    var onboarding: OnboardingController?
    var store: NoteStore!
    var window: NSWindow!
    var item: NSStatusItem!
    var hotkey: EventHotKeyRef?
    var dispatchHotkey: EventHotKeyRef?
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
    var renderedClockLayout: ClockSurfaceLayout?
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
    var modeSubscriptions = Set<AnyCancellable>()

    override convenience init() { self.init(clockModel: ClockModel(), market: MarketStore(), foreignExchange: ForeignExchangeStore()) }
    init(clockModel: ClockModel, market: MarketStore? = nil, foreignExchange: ForeignExchangeStore? = nil) {
        self.foreignExchange = foreignExchange
        self.market = market
        glint = GlintController(model: clockModel)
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
        AppIconStore.shared.apply()
        store = NoteStore(saveDelay: 0.4)
        #if !UNIT_TEST
        PluginManager.shared.beforeUninstall = { [weak self] id in
            if id == "agent-dispatch" {
                guard !AgentDispatchStore.shared.busy else {throw NoteError(message:"投递正在进行，请完成后再卸载。")};AgentDispatchWindow.shared.hide()
            }
            if id == "flight" { FlightWindowController.shared.hide();try await FlightStore.shared.stopPlugin() }
            if id == "hissory",let self { self.hissory.setClockVisible(false,screen:self.window?.screen);try await self.hissory.tracker.stopPlugin() }
        }
        #endif
        modes.settingsHandler = { [weak self] tab in self?.showPreferences(tab) }
        PluginManager.shared.$installed.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.syncFeaturePlugins();self?.updateDataVisibility() }
        }.store(in:&modeSubscriptions)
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
        // Start with the clock alone. TextKit and settings are created only
        // when the owner first opens those surfaces.
        window.contentView = NSView()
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
        market?.companionAsset=NotchPreferences.shared.marketAsset
        clockHost = makeClockHost()
        modes.$mode.dropFirst().sink { [weak self] mode in
            if mode != .clock { self?.notchExpansion.expanded = false }
            self?.scheduleModeUpdate()
        }.store(in: &modeSubscriptions)
        Publishers.MergeMany([
            glint.model.$showsFlightDisplay.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$screenContentRaw.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$fontStyle.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$use24Hour.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$numberVisibilityRaw.map { _ in () }.eraseToAnyPublisher()
        ]).sink { [weak self] in
            self?.scheduleModeUpdate(clockOnly: true)
        }.store(in: &modeSubscriptions)
        modes.$settingsTab.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshWindowPalette() }
        }.store(in: &modeSubscriptions)
        store.$showSettings.dropFirst().sink { [weak self] showing in
            if showing {
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.store.showSettings=false
                    self.showPreferences(.text)
                }
                return
            }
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
        AppleMusicStore.shared.$message.dropFirst().sink { [weak self] message in
            DispatchQueue.main.async {
                guard let self, let message, NotchPreferences.shared.enabled, self.modes.mode == .clock else { return }
                self.feedbackToast.show(message, below: self.window, accent: Color(hex: 0x91D4DF))
            }
        }.store(in: &modeSubscriptions)
        notchExpansion.objectWillChange.sink { [weak self] _ in self?.scheduleModeUpdate(clockOnly: true) }.store(in: &modeSubscriptions)
        NotchPreferences.shared.objectWillChange.sink { [weak self] _ in DispatchQueue.main.async { self?.market?.companionAsset=NotchPreferences.shared.marketAsset;self?.scheduleModeUpdate(clockOnly:true) } }.store(in: &modeSubscriptions)
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, NotchPreferences.shared.enabled else { return }
                self.clockHost = self.makeClockHost(); self.scheduleModeUpdate(clockOnly: true)
            }
        }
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
        #if !UNIT_TEST
        prewarmPreferences()
        #endif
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
        InstallEventHandler(GetApplicationEventTarget(), { _, event, data in
            guard let data else { return noErr }
            var id = EventHotKeyID()
            if let event { GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id) }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(data).takeUnretainedValue()
            let dispatch = id.id == 2
            MainActor.assumeIsolated { if dispatch { AgentDispatchWindow.shared.toggle() } else { delegate.show() } }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        Publishers.CombineLatest(AppShortcutStore.shared.$shortcut,AppShortcutStore.shared.$recording)
            .sink { [weak self] shortcut,recording in self?.registerShortcut(recording ? nil : shortcut) }
            .store(in:&modeSubscriptions)
        Publishers.CombineLatest3(AppShortcutStore.dispatch.$shortcut,AppShortcutStore.dispatch.$recording,PluginManager.shared.$installed)
            .sink { [weak self] shortcut,recording,installed in self?.registerDispatchShortcut(recording || !installed.contains("agent-dispatch") ? nil : shortcut) }
            .store(in:&modeSubscriptions)
        NotificationCenter.default.publisher(for:.onboardingPresentationChosen).sink { [weak self] notification in
            guard let self, let choice=notification.object as? Int else { return }
            if choice == 2 { self.modes.showText(self.store) } else { self.modes.showClock(self.store) }
        }.store(in:&modeSubscriptions)
        if !UserDefaults.standard.bool(forKey:OnboardingController.completionKey) {
            showOnboarding()
        } else { applyMode() }
    }
    @objc func showOnboarding() {
        if let onboarding { onboarding.show(); return }
        let controller=OnboardingController { [weak self] in
            guard let self else { return }
            self.onboarding=nil
            self.applyMode()
        }
        onboarding=controller
        window?.orderOut(nil)
        updateDataVisibility()
        controller.show()
    }
    func syncFeaturePlugins() {
        #if !UNIT_TEST
        if PluginManager.shared.installed.contains("flight") { FlightStore.shared.start() }
        if PluginManager.shared.installed.contains("hissory") { hissory.tracker.start() }
        #endif
    }
    func showPreferences(_ tab:SettingsTab) {
        makePreferences().show(tab:tab)
    }
    @discardableResult private func makePreferences()->PreferencesController {
        if let preferences { return preferences }
        let controller=PreferencesController(store:store,model:glint.model,market:market)
        controller.visibilityChanged = { [weak self] in self?.updateDataVisibility() }
        preferences=controller;return controller
    }
    /// Called once after launch settles; the first settings open otherwise pays ~0.4 s of SwiftUI cold start.
    func prewarmPreferences() {
        DispatchQueue.main.asyncAfter(deadline:.now()+2) { [weak self] in self?.makePreferences().prewarm() }
    }
    func registerShortcut(_ shortcut:AppShortcut?) {
        if let hotkey { UnregisterEventHotKey(hotkey);self.hotkey=nil }
        guard let shortcut else { return }
        let result=RegisterEventHotKey(shortcut.key,shortcut.modifiers,EventHotKeyID(signature:0x4C4E4F54,id:1),GetApplicationEventTarget(),0,&hotkey)
        if result != noErr { AppShortcutStore.shared.message="这个快捷键无法注册，可能已被占用，请换一个。" }
    }
    func registerDispatchShortcut(_ shortcut:AppShortcut?) {
        if let dispatchHotkey { UnregisterEventHotKey(dispatchHotkey);self.dispatchHotkey=nil }
        guard let shortcut else { return }
        let result=RegisterEventHotKey(shortcut.key,shortcut.modifiers,EventHotKeyID(signature:0x4C4E4F54,id:2),GetApplicationEventTarget(),0,&dispatchHotkey)
        if result != noErr { AppShortcutStore.dispatch.message="这个快捷键无法注册，可能已被占用，请换一个。" }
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
    @objc func showAgentDispatch() {
        if PluginManager.shared.installed.contains("agent-dispatch") {AgentDispatchWindow.shared.show()}
        else {makePreferences().show(page:.dispatch)}
    }
    @objc func showFlightFromMenu() {
        guard PluginManager.shared.installed.contains("flight") else { makePreferences().show(page:.flight); return }
        FlightWindowController.shared.setClockVisible(true)
        FlightWindowController.shared.show(model:glint.model)
    }
    @objc func showHissoryFromMenu() {
        guard PluginManager.shared.installed.contains("hissory") else { makePreferences().show(page:.hissory); return }
        // When the clock screen already carries the snake, only the records panel opens.
        let screenCarriesSnake = glint.model.showsFlightDisplay && glint.model.screenContent.panels.contains(.snake)
        hissory.setClockVisible(true,screen:window.screen,docked:!screenCarriesSnake)
        hissory.expand()
    }
    /// The clock screen's snake face: one click opens the records panel, the next closes it.
    func toggleHissoryRecords() {
        guard PluginManager.shared.installed.contains("hissory") else { makePreferences().show(page:.hissory); return }
        hissory.setClockVisible(true,screen:window.screen,docked:false)
        hissory.toggleRecords()
    }
    func showDispatchSettings() { makePreferences().show(page:.dispatch) }
    func buildMenu() {
        let menu = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于灯仔", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(withTitle: "新手引导…", action: #selector(showOnboarding), keyEquivalent: "").target = self
        appMenu.addItem(withTitle:"随手投递…",action:#selector(showAgentDispatch),keyEquivalent:"").target=self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "设置…", action: #selector(settings), keyEquivalent: ",").target = self
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "退出灯仔", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let root = NSMenuItem(); root.submenu = appMenu; menu.addItem(root)
        let fileMenu = NSMenu(title: "文件")
        fileMenu.addItem(withTitle: "保存笔记", action: #selector(saveNote), keyEquivalent: "s").target = self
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
        for (title, action) in [
            ("开始创作", #selector(show)),
            ("随手投递", #selector(showAgentDispatch)),
            ("专注航程", #selector(showFlightFromMenu)),
            ("时间小蛇", #selector(showHissoryFromMenu)),
            ("设置", #selector(settings))
        ] {
            statusMenu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        item.menu = statusMenu
        AppPresenceStore.shared.$mode.sink { [weak self] mode in
            DispatchQueue.main.async { self?.applyAppPresence(mode) }
        }.store(in:&modeSubscriptions)
    }
    func applyAppPresence(_ mode:AppPresence) {
        // Keep one launcher available before hiding the other.
        item?.isVisible = mode != .dock
        NSApp.setActivationPolicy(mode == .menuBar ? .accessory : .regular)
        if preferences?.isVisible == true || modes.mode == .text { NSApp.activate(ignoringOtherApps:true) }
    }
    @objc func saveNote() { show(); modes.settingsTab = .text; Task { await store.save() } }
    @objc func show() {
        if let onboarding { onboarding.show(); return }
        modes.showText(store)
        applyMode()
        store.refreshDefaultDate()
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        clearTitlebarMaterial(window)
        hideWindowControls(window)
    }
    @objc func settings() { if let onboarding { onboarding.show(); return }; modes.openSettings(store, tab: modes.mode == .clock ? (NotchPreferences.shared.enabled ? .companion : .clock) : .text); applyMode() }
    @objc func openDatabase() {
        if store.service == .appleNotes {
            AppleNotesClient.openNotesApp()
        } else {
            NSWorkspace.shared.open(URL(string: Notebook.databaseURL)!)
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { applyMode(); return true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !terminationPending else { return .terminateLater }
        terminationPending = true
        store?.flush(); glint.silence(); glint.soundAllowed = { false }
        Task { [weak self] in
            #if !UNIT_TEST
            let tracker=self?.hissory.tracker
            await withTaskGroup(of:Void.self) { group in
                group.addTask { try? await FlightStore.shared.stopPlugin() }
                group.addTask { try? await tracker?.stopPlugin() }
                group.addTask { await AppleMusicStore.shared.pauseForTermination() }
            }
            #else
            await AppleMusicStore.shared.pauseForTermination()
            #endif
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
    func applicationWillTerminate(_ notification: Notification) { ExchangePluginRunner.stop(); hissory.stop(); FlightStore.shared.stop(); glint.model.setPostureTrackingActive(false); market?.setVisible(false); foreignExchange?.setVisible(false); store?.flush() }
    func applicationWillResignActive(_ notification: Notification) { store?.flush() }
    func applicationDidHide(_ notification: Notification) { feedbackToast.hide(); glint.silence(); updateDataVisibility() }
    func applicationDidUnhide(_ notification: Notification) { updateDataVisibility() }
    @objc func returnToClock() {
        if preferences?.closeIfKey() == true { return }
        window.makeFirstResponder(nil)
        modes.showClock(store)
        applyMode()
    }
}
