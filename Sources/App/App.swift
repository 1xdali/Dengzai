import AppKit
import SwiftUI
import Darwin
import Combine

#if !WINDOW_TRANSITION_TEST && !UNIT_TEST
@main struct DengzaiMain {
    static func main() {
        if let domain = Bundle.main.bundleIdentifier {
            DengzaiData.migratePreferences(in: .standard, domain: domain)
        }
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
    var store: NoteStore! { didSet { store?.onMissingCredentials = { [weak self] in self?.showPreferences(.creation) } } }
    var window: NSWindow!
    var item: NSStatusItem!
    private let hotKeys = AppHotKeys()
    var themeObserver: NSObjectProtocol?
    var appearanceObserver: NSKeyValueObservation?
    var lockFD: Int32 = -1
    let glint: GlintController
    let market: MarketStore?
    private let preferencesFrameName: String?
    let modes = ModeState()
    var noteHost: NSView!
    var clockHost: NSView!
    let companionAutoHide = CompanionAutoHide()
    let companionFullscreen = CompanionFullscreenMonitor()
    var companionDisplayID: CGDirectDisplayID?
    let notchExpansion = NotchExpansionState()
    var renderedNotch = false
    var renderedNotchGeometry: NotchGeometry?
    var renderedClockLayout: ClockSurfaceLayout?
    var classicClockFrame: NSRect?
    var screenObserver: NSObjectProtocol?
    private var terminationPending = false
    private var terminationReplied = false
    private var clearDataOnQuit = false
    private var storesStopped = false
    var noteFrame: NSRect?
    var noteFrameSaveWorkItem: DispatchWorkItem?
    var noteSize = NSSize(width: 360, height: 420)
    let noteChrome = CreationChromeState()
    var changingNoteChrome = false
    var noteChromeAnimation: CreationChromeAnimation?
    var appliedMode: WindowMode?
    var modeTransitioning = false
    var pendingModeUpdate = false
    var modeUpdateScheduled = false
    var modeUpdateGeneration = 0
    private var compactResizeScheduled = false
    private var launched = false
    private var pendingURLs: [URL] = []
    let feedbackToast = FeedbackToastPresenter()
    var modeSubscriptions = Set<AnyCancellable>()

    override convenience init() {
        self.init(clockModel: ClockModel(), market: MarketStore())
    }

    init(clockModel: ClockModel, market: MarketStore? = nil, preferencesFrameName: String? = "Dengzai.Preferences") {
        self.market = market
        self.preferencesFrameName = preferencesFrameName
        glint = GlintController(model: clockModel)
        clockModel.postureEnabled = false
        super.init()
        AppleMusicStore.shared.bindClock(clockModel)
        modes.preferencesHandler = { [weak self] page in self?.showPreferences(page) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let folder = DengzaiData.current.root
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        lockFD = open(folder.appendingPathComponent("instance.lock").path, O_CREAT | O_RDWR, 0o600)
        if lockFD < 0 || flock(lockFD, LOCK_EX | LOCK_NB) != 0 {
            NSRunningApplication.runningApplications(withBundleIdentifier: "local.dali.dengzai")
                .first(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier })?
                .activate(options: [.activateAllWindows])
            NSApp.terminate(nil)
            return
        }
        NSApp.setActivationPolicy(.regular)
        do {
            try DengzaiData.current.migrateLegacyFolders()
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = L("无法迁移灯仔的本机数据")
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        AppIconStore.shared.applyAsync()
        store = NoteStore(saveDelay: 0.4)
        _ = AppLanguageStore.shared
        _ = ThemeStore.shared

        window = DengzaiPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 420),
            styleMask: [.borderless, .closable, .miniaturizable, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.title = L("灯仔")
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.hasShadow = true
        window.isOpaque = false
        window.isMovableByWindowBackground = true
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: ThemeStore.shared.palette.isDark ? .darkAqua : .aqua)
        window.contentView = NSView()
        clearTitlebarMaterial(window)
        hideWindowControls(window)
        window.minSize = NSSize(width: 280, height: 380)
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.delegate = self

        if let frame = UserDefaults.standard.string(forKey: CreationZenPreferences.windowFrameKey).map(NSRectFromString),
           frame.width >= CreationChrome.minimumWidth, frame.height >= CreationChrome.minimumFullHeight {
            window.setFrame(frame, display: false)
        } else if !window.setFrameUsingName("Dengzai.EditorWindow") && !window.setFrameUsingName("Dengzai.CompactWindow") {
            window.center()
        }
        noteSize = window.frame.size
        noteFrame = window.frame
        market?.companionAsset = NotchPreferences.shared.marketAsset
        clockHost = makeClockHost()

        modes.$mode.dropFirst().sink { [weak self] mode in
            if mode != .clock { self?.notchExpansion.expanded = false }
            self?.scheduleModeUpdate()
        }.store(in: &modeSubscriptions)

        Publishers.MergeMany([
            glint.model.$showsFlightDisplay.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            glint.model.$showsThemeLever.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            glint.model.$fontStyle.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            glint.model.$use24Hour.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            glint.model.$numberVisibilityRaw.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            glint.model.$topTickerModeRaw.dropFirst().map { _ in () }.eraseToAnyPublisher()
        ]).sink { [weak self] in
            self?.scheduleModeUpdate(clockOnly: true)
        }.store(in: &modeSubscriptions)

        glint.model.$themeIndex.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshWindowPalette() }
        }.store(in: &modeSubscriptions)

        glint.soundAllowed = { [weak self] in
            !NSApp.isHidden && self?.modes.mode == .clock && self?.window.isVisible == true && !AppleMusicStore.shared.snapshot.playing
        }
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
                guard let self, let message, NotchPreferences.shared.enabled,
                      self.modes.mode == .clock, !self.companionFullscreen.isFullscreen else { return }
                self.feedbackToast.show(message, below: self.window, accent: Color(hex: 0x91D4DF))
            }
        }.store(in: &modeSubscriptions)

        notchExpansion.objectWillChange.sink { [weak self] _ in self?.scheduleModeUpdate(clockOnly: true) }.store(in: &modeSubscriptions)
        Publishers.Merge(
            CompanionAudioOutputStore.shared.$activeDeviceUIDs.dropFirst().map { _ in () },
            CompanionAudioOutputStore.shared.$devices.dropFirst().map { _ in () }
        ).sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.notchExpansion.mode == .audio else { return }
                self.notchExpansion.updateAudioDrawerHeight(CompanionAudioOutputDrawer.estimatedHeight(for: .shared))
                self.scheduleModeUpdate(clockOnly: true)
            }
        }.store(in: &modeSubscriptions)
        NotchPreferences.shared.compactWidth.$fraction.dropFirst().sink { [weak self] _ in
            self?.scheduleCompactBarResize()
        }.store(in: &modeSubscriptions)
        var lastNotchWindowPrefs = (
            enabled: NotchPreferences.shared.enabled,
            layout: NotchPreferences.shared.layout,
            autoHide: NotchPreferences.shared.autoHide,
            hideInFullscreen: NotchPreferences.shared.hideInFullscreen,
            style: NotchPreferences.shared.appearanceStyle
        )
        NotchPreferences.shared.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                let prefs = NotchPreferences.shared
                self.market?.companionAsset = prefs.marketAsset
                let next = (
                    enabled: prefs.enabled,
                    layout: prefs.layout,
                    autoHide: prefs.autoHide,
                    hideInFullscreen: prefs.hideInFullscreen,
                    style: prefs.appearanceStyle
                )
                guard next != lastNotchWindowPrefs else { return }
                lastNotchWindowPrefs = next
                if self.notchExpansion.mode == .tray && !next.layout.expandable { self.notchExpansion.collapse() }
                self.scheduleModeUpdate(clockOnly: true)
            }
        }.store(in: &modeSubscriptions)

        #if !UNIT_TEST
        HealthRhythmCoordinator.shared.onAwaySleepChanged = { [weak self] sleeping in
            self?.market?.setAwaySuspended(sleeping)
            WeatherStore.shared.setAwaySuspended(sleeping)
            AIUsageStore.shared.setAwaySuspended(sleeping)
        }
        HydrationReminderScheduler.shared.start()
        EdgeLightScheduler.shared.start()
        KeepAwakeController.shared.start()
        AIUsageStore.shared.start()
        #endif

        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, NotchPreferences.shared.enabled else { return }
                self.scheduleModeUpdate(clockOnly: true)
            }
        }
        glint.model.$celebrationText.dropFirst().sink { [weak self] text in
            DispatchQueue.main.async {
                guard let self, let window = self.window else { return }
                guard !self.companionFullscreen.isFullscreen else { return }
                self.feedbackToast.show(text, below: window, accent: Color(hex: self.glint.model.theme.glow), matchesClockCabinet: true)
            }
        }.store(in: &modeSubscriptions)

        glint.start()
        buildMenu()

        themeObserver = NotificationCenter.default.addObserver(forName: .themeDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshWindowPalette() }
        }
        appearanceObserver = NSApp.observe(\.effectiveAppearance) { _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { ThemeStore.shared.applySystemAppearance() } }
        }
        AppLanguageStore.shared.$effective.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshLanguage() }
        }.store(in: &modeSubscriptions)

        ThemeStore.shared.applySystemAppearance()
        configureHotKeys()

        if !UserDefaults.standard.bool(forKey: OnboardingController.completionKey) {
            showOnboarding()
        } else {
            applyMode()
        }

        launched = true
        if !pendingURLs.isEmpty {
            let queued = pendingURLs
            pendingURLs.removeAll()
            for url in queued { handleIncomingURL(url) }
        }
    }

    @objc func showOnboarding() {
        if let onboarding { onboarding.show(); return }
        let controller = OnboardingController(
            initialPresentation: modes.mode == .text ? 2 : (NotchPreferences.shared.enabled ? 0 : 1),
            choose: { [weak self] choice in
                guard let self else { return }
                NotchPreferences.shared.enabled = choice == 0
                if choice == 2 { self.modes.showText() } else { self.modes.showClock(self.store) }
            }
        ) { [weak self] in
            guard let self else { return }
            self.onboarding = nil
            self.applyMode()
        }
        onboarding = controller
        CardToasterWindow.shared.hide()
        window?.orderOut(nil)
        updateDataVisibility()
        controller.show()
    }

    func showPreferences(_ page: PreferencesPage, level: NSWindow.Level = .normal) {
        makePreferences().show(page: page, level: level)
    }

    @discardableResult
    private func makePreferences() -> PreferencesController {
        if let preferences { return preferences }
        let controller = PreferencesController(
            store: store,
            model: glint.model,
            market: market,
            frameAutosaveName: preferencesFrameName
        )
        controller.clearLocalData = { [weak self] in self?.clearLocalDataAndQuit() }
        controller.openNotionForm = { [weak self] in self?.showNotionForm() }
        controller.visibilityChanged = { [weak self] in self?.updateDataVisibility() }
        preferences = controller
        return controller
    }

    private func configureHotKeys() {
        hotKeys.perform = { [weak self] action in
            switch action {
            case .creation: self?.toggleCreation()
            case .notionForm: self?.toggleNotionForm()
            case .cardToaster: self?.toggleCardToaster()
            }
        }
        hotKeys.start()
        for (action, shortcutStore) in [
            (AppHotKeys.Action.creation, AppShortcutStore.creation),
            (.notionForm, AppShortcutStore.notionForm),
            (.cardToaster, AppShortcutStore.cardToaster)
        ] {
            shortcutStore.$shortcut.combineLatest(shortcutStore.$recording)
                .sink { [weak self] shortcut, recording in
                    guard let self else { return }
                    if !self.hotKeys.register(recording ? nil : shortcut, for: action) {
                        shortcutStore.message = L("这个快捷键无法注册，可能已被占用，请换一个。")
                    }
                }.store(in: &modeSubscriptions)
        }
    }

    func scheduleModeUpdate(clockOnly: Bool = false) {
        guard !clockOnly || modes.mode == .clock else { return }
        guard !modeUpdateScheduled else { return }
        modeUpdateScheduled = true
        let generation = modeUpdateGeneration
        DispatchQueue.main.async { [weak self] in
            guard let self, self.modeUpdateGeneration == generation else { return }
            self.modeUpdateScheduled = false
            self.applyMode()
        }
    }

    private func scheduleCompactBarResize() {
        guard !compactResizeScheduled else { return }
        compactResizeScheduled = true
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.compactResizeScheduled = false
                self.resizeCompactBar()
            }
        }
    }

    @objc func showNotionForm() {
        showCreation(.table)
    }

    @objc func toggleCardToaster() {
        if let onboarding { onboarding.show(); return }
        CardToasterWindow.shared.toggle()
    }

    func toggleCreation() {
        if modes.mode == .text && modes.creationSubmode == .note && window?.isVisible == true && NSApp.isActive && !auxiliaryWindows.contains(where: \.isKey) {
            returnToClock()
        } else {
            showCreation(.note)
        }
    }

    func toggleNotionForm() {
        if modes.mode == .text && modes.creationSubmode == .table && window?.isVisible == true && NSApp.isActive && !auxiliaryWindows.contains(where: \.isKey) {
            returnToClock()
        } else {
            showCreation(.table)
        }
    }

    func showCreation(_ submode: CreationSubmode) {
        if let onboarding { onboarding.show(); return }
        modes.showCreation(submode)
        applyMode()
        store.refreshDefaultDate()
        if submode == .table { NotionFormStore.shared.refreshTokenState() }
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        clearTitlebarMaterial(window)
        hideWindowControls(window)
    }

    @objc func showHydrationSettings() {
        showPreferences(.health)
    }

    func buildMenu() {
        let menu = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L("关于灯仔"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(withTitle: L("新手引导…"), action: #selector(showOnboarding), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("设置…"), action: #selector(settings), keyEquivalent: ",").target = self
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: L("退出灯仔"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let root = NSMenuItem(); root.submenu = appMenu; menu.addItem(root)

        let fileMenu = NSMenu(title: L("文件"))
        fileMenu.addItem(withTitle: L("保存笔记"), action: #selector(saveNote), keyEquivalent: "s").target = self
        fileMenu.addItem(withTitle: L("表格速记"), action: #selector(showNotionForm), keyEquivalent: "").target = self
        fileMenu.addItem(withTitle: L("吐卡机"), action: #selector(toggleCardToaster), keyEquivalent: "").target = self
        fileMenu.addItem(withTitle: L("收回时钟"), action: #selector(returnToClock), keyEquivalent: "").target = self
        let fileItem = NSMenuItem(title: L("文件"), action: nil, keyEquivalent: ""); fileItem.submenu = fileMenu; menu.addItem(fileItem)

        let edit = NSMenu(title: L("编辑"))
        for (title, action, key) in [
            ("撤销", Selector(("undo:")), "z"),
            ("剪切", #selector(NSText.cut(_:)), "x"),
            ("拷贝", #selector(NSText.copy(_:)), "c"),
            ("粘贴", #selector(NSText.paste(_:)), "v"),
            ("全选", #selector(NSText.selectAll(_:)), "a")
        ] {
            edit.addItem(withTitle: L(title), action: action, keyEquivalent: key)
        }
        let editItem = NSMenuItem(title: L("编辑"), action: nil, keyEquivalent: ""); editItem.submenu = edit; menu.addItem(editItem)

        let windowMenu = NSMenu(title: L("窗口"))
        windowMenu.addItem(withTitle: L("最小化"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: L("显示灯仔"), action: #selector(show), keyEquivalent: "").target = self
        let windowItem = NSMenuItem(title: L("窗口"), action: nil, keyEquivalent: ""); windowItem.submenu = windowMenu; menu.addItem(windowItem)
        NSApp.windowsMenu = windowMenu
        NSApp.mainMenu = menu

        if item == nil {
            item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = DengzaiStatusIcon.image
            AppPresenceStore.shared.$mode.sink { [weak self] mode in
                DispatchQueue.main.async { self?.applyAppPresence(mode) }
            }.store(in: &modeSubscriptions)
        }
        item.button?.setAccessibilityLabel(L("灯仔"))
        let statusMenu = NSMenu()
        statusMenu.minimumWidth = 196

        func addFeatureItem(_ title: String, action: Selector, page: PreferencesPage) {
            let menuItem = statusMenu.addItem(withTitle: L(title), action: action, keyEquivalent: "")
            menuItem.target = self
            menuItem.image = StatusMenuArtwork.icon(for: page)
        }

        statusMenu.addItem(StatusMenuArtwork.sectionHeader(L("创作")))
        addFeatureItem("开始创作", action: #selector(show), page: .creation)
        let notionFormItem = statusMenu.addItem(withTitle: L("表格速记"), action: #selector(showNotionForm), keyEquivalent: "")
        notionFormItem.target = self
        notionFormItem.image = StatusMenuArtwork.notionFormIcon()
        addFeatureItem("吐卡机", action: #selector(toggleCardToaster), page: .card)

        statusMenu.addItem(.separator())
        addFeatureItem("健康", action: #selector(showHydrationSettings), page: .health)

        statusMenu.addItem(.separator())
        let prefsItem = statusMenu.addItem(withTitle: L("设置…"), action: #selector(settings), keyEquivalent: ",")
        prefsItem.target = self
        prefsItem.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        statusMenu.addItem(.separator())
        statusMenu.addItem(withTitle: L("退出灯仔"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = statusMenu
    }

    private func refreshLanguage() {
        window?.title = L("灯仔")
        buildMenu()
        scheduleModeUpdate(clockOnly: true)
    }

    func applyAppPresence(_ mode: AppPresence) {
        item?.isVisible = mode != .dock
        NSApp.setActivationPolicy(mode == .menuBar ? .accessory : .regular)
        if preferences?.isVisible == true || modes.mode == .text || onboarding != nil {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    var auxiliaryWindows: [any AuxiliaryWindowControlling] {
        var list: [AuxiliaryWindowControlling] = [CardToasterWindow.shared]
        if let preferences { list.append(preferences) }
        return list
    }

    var canPerformSaveNote: Bool {
        modes.mode == .text && window?.isVisible == true && !auxiliaryWindows.contains(where: \.isKey)
    }

    @objc func saveNote() {
        guard canPerformSaveNote else { return }
        if modes.creationSubmode == .table {
            NotificationCenter.default.post(name: .saveTableEntry, object: nil)
        } else {
            Task { await store.save() }
        }
    }

    @objc func show() {
        showCreation(.note)
    }

    @objc func settings() {
        if let onboarding { onboarding.show(); return }
        showPreferences(modes.mode == .clock ? (NotchPreferences.shared.enabled ? .companion : .clock) : .creation)
    }

    @objc func openDatabase() {
        switch store.service {
        case .appleNotes: AppleNotesClient.openNotesApp()
        case .notion: NSWorkspace.shared.open(URL(string: Notebook.databaseURL)!)
        case .flomo: NSWorkspace.shared.open(FlomoClient.home)
        case .obsidian:
            if let directory = store.obsidianDirectory { NSWorkspace.shared.open(directory) }
            else { showPreferences(.creation) }
        case .cardToaster:
            CardToasterWindow.shared.show()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let onboarding { onboarding.show(); return true }
        applyMode()
        return true
    }

    private func clearLocalDataAndQuit() {
        guard !terminationPending else { return }
        clearDataOnQuit = true
        NSApp.terminate(nil)
    }

    private func showClearDataError(_ detail: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("无法清空本机数据")
        alert.informativeText = detail
        alert.runModal()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !terminationPending else { return .terminateLater }
        terminationPending = true
        store?.flush()
        glint.silence()
        glint.soundAllowed = { false }
        Task { [weak self] in
            await AppleMusicStore.shared.pauseForTermination()
            self?.finishTermination(sender)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.finishTermination(sender) }
        return .terminateLater
    }

    private func finishTermination(_ sender: NSApplication) {
        guard !terminationReplied else { return }
        terminationReplied = true
        Task { @MainActor in
            if CardNoteStore.isSharedInitialized {
                await CardNoteStore.shared.finishPendingSave()
            }
            if clearDataOnQuit {
                stopLocalStores()
                do { try DengzaiData.current.trashLocalData() }
                catch { showClearDataError(error.localizedDescription) }
            }
            sender.reply(toApplicationShouldTerminate: true)
        }
    }

    private func stopLocalStores() {
        guard !storesStopped else { return }
        storesStopped = true
        hotKeys.stop()
        companionAutoHide.stop()
        companionFullscreen.stop()
        HydrationReminderScheduler.shared.stop()
        EdgeLightScheduler.shared.stop()
        KeepAwakeController.shared.stop()
        AIUsageStore.shared.stop()
        glint.model.setPostureTrackingActive(false)
        market?.setVisible(false)
        store?.flush()
    }

    func applicationWillTerminate(_ notification: Notification) { flushNotebookFrame(); stopLocalStores() }
    func applicationWillResignActive(_ notification: Notification) { store?.flush() }
    func applicationDidHide(_ notification: Notification) { companionAutoHide.stop(); companionFullscreen.stop(); feedbackToast.hide(); glint.silence(); updateDataVisibility() }
    func applicationDidUnhide(_ notification: Notification) {
        if modes.mode == .clock { applyMode() }
        updateDataVisibility()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard launched else {
            pendingURLs.append(contentsOf: urls)
            return
        }
        for url in urls {
            handleIncomingURL(url)
        }
    }

    @discardableResult
    func handleIncomingURL(_ url: URL) -> Bool {
        guard let command = AppURLRouter.parse(url) else { return false }
        executeURLCommand(command)
        return true
    }

    func executeURLCommand(_ command: AppURLCommand) {
        switch command {
        case .note(let text, let title, let append):
            showCreation(.note)
            if let title { store.edit(\.title, title) }
            if let text {
                let existing = store.draft.body
                if append && !existing.isEmpty {
                    let separator = existing.hasSuffix("\n") ? "" : "\n"
                    store.edit(\.body, existing + separator + text)
                } else {
                    store.edit(\.body, text)
                }
            }

        case .notionForm:
            showCreation(.table)

        case .clock:
            if let onboarding { onboarding.show(); return }
            NotchPreferences.shared.enabled = false
            modes.showClock(store)
            applyMode()
            window.deminiaturize(nil)
            window.orderFront(nil)

        case .companion:
            if let onboarding { onboarding.show(); return }
            NotchPreferences.shared.enabled = true
            modes.showClock(store)
            applyMode()

        case .settings(let page):
            showPreferences(page)

        case .card(let action):
            if let onboarding { onboarding.show(); return }
            CardToasterWindow.shared.perform(action)

        case .healthDrink:
            HydrationPreferences.shared.recordDrink()
            HealthRhythmCoordinator.shared.recordDrink()
            HydrationReminderToastController.shared.hide()

        case .healthPauseToday:
            let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86400)
            HydrationPreferences.shared.reminderPausedUntil = Calendar.current.startOfDay(for: tomorrow)
            HealthRhythmCoordinator.shared.stopActiveReminder()
            EdgeLightScheduler.shared.stopActiveLight()

        case .healthResume:
            HydrationPreferences.shared.reminderPausedUntil = nil
            HealthRhythmCoordinator.shared.reschedule()

        case .healthPreview(let scene):
            EdgeLightScheduler.shared.preview(scene)
        }
    }

    @objc func returnToClock() {
        for panel in auxiliaryWindows where panel.closeIfKey() { return }
        guard modes.mode != .clock else { return }
        window.makeFirstResponder(nil)
        modes.showClock(store)
        applyMode()
    }
}

extension AppDelegate: NSMenuItemValidation {
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(saveNote) { return canPerformSaveNote }
        return true
    }
}
