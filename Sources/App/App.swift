import AppKit
import SwiftUI
import Darwin
import Combine

#if !WINDOW_TRANSITION_TEST && !UNIT_TEST
@main struct DengzaiMain {
    static func main() {
        if CommandLine.arguments.dropFirst().elementsEqual(["--mcp"]) {
            DengzaiMCP.run()
            return
        }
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
    var store: NoteStore! {
        didSet { store?.onMissingCredentials = { [weak self] in self?.showPreferences(.creation) } }
    }
    var window: NSWindow!
    var item: NSStatusItem!
    /// Menu entries for the answer book; shown only while its plugin is installed.
    var answerBookItems: [NSMenuItem] = []
    private var waterDropItem: NSMenuItem?
    private var waterDropActive = false
    private var calcPadItem: NSMenuItem?
    private var fitnessCollectionItem: NSMenuItem?
    private var ambientLightItem: NSMenuItem?
    private let hotKeys = AppHotKeys()
    private let pluginLauncher = PluginLauncher()
    var pinObserver: NSObjectProtocol?
    var themeObserver: NSObjectProtocol?
    var appearanceObserver: NSKeyValueObservation?
    var lockFD: Int32 = -1
    let glint: GlintController
    let market: MarketStore?
    let foreignExchange: ForeignExchangeStore?
    private let preferencesFrameName: String?
    let modes = ModeState()
    var noteHost: NSView!
    var clockHost: NSView!
    let companionAutoHide = CompanionAutoHide()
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
    private var mcpSocket: MCPUnixSocket?
    var isStoppingMCP: Bool { terminationPending || storesStopped }
    var noteFrame: NSRect?
    var noteSize = NSSize(width: 360, height: 420)
    let noteChrome = CreationChromeState()
    var changingNoteChrome = false
    var noteChromeAnimation: CreationChromeAnimation?
    var appliedMode: WindowMode?
    var modeTransitioning = false
    var pendingModeUpdate = false
    private var modeUpdateScheduled = false
    private var compactResizeScheduled = false
    let feedbackToast = FeedbackToastPresenter()
    lazy var hissory = HissorySidebarController(model:glint.model)
    var modeSubscriptions = Set<AnyCancellable>()

    override convenience init() { self.init(clockModel: ClockModel(), market: MarketStore(), foreignExchange: ForeignExchangeStore()) }
    init(clockModel: ClockModel, market: MarketStore? = nil, foreignExchange: ForeignExchangeStore? = nil, preferencesFrameName: String? = "Dengzai.Preferences") {
        self.foreignExchange = foreignExchange
        self.market = market
        self.preferencesFrameName = preferencesFrameName
        glint = GlintController(model: clockModel)
        clockModel.postureEnabled = false
        #if UNIT_TEST
        FlightStore.shared.start()
        #endif
        super.init()
        AppleMusicStore.shared.bindClock(clockModel)
        modes.preferencesHandler = { [weak self] page in self?.showPreferences(page) }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let folder = DengzaiData.current.root
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        lockFD = open(folder.appendingPathComponent("instance.lock").path, O_CREAT | O_RDWR, 0o600)
        if lockFD < 0 || flock(lockFD, LOCK_EX | LOCK_NB) != 0 {
            NSRunningApplication.runningApplications(withBundleIdentifier: "local.dali.dengzai").first(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier })?.activate(options: [.activateAllWindows])
            NSApp.terminate(nil); return
        }
        NSApp.setActivationPolicy(.regular)
        do { try DengzaiData.current.migrateLegacyFolders() }
        catch {
            let alert = NSAlert(error: error)
            alert.messageText = L("无法迁移灯仔的本机数据")
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        AppIconStore.shared.apply()
        store = NoteStore(saveDelay: 0.4)
        #if !UNIT_TEST
        let plugins = PluginManager.shared
        plugins.registerRemoval(for: .exchange, ExchangePluginRunner.stop)
        plugins.registerRemoval(for: .dispatch) { try AgentDispatchWindow.shared.preparePluginRemoval() }
        plugins.registerRemoval(for: .flight) { try await FlightWindowController.shared.preparePluginRemoval() }
        plugins.registerRemoval(for: .answerBook) { await AnswerBookWindow.shared.unload() }
        plugins.registerRemoval(for: .waterDrop) { [weak self] in
            self?.waterDropActive = false
            self?.notchExpansion.collapse()
            await WaterDropPlanetWindow.shared.unload()
        }
        plugins.registerRemoval(for: .calcPad) { await CalcPadWindow.shared.unload() }
        plugins.registerRemoval(for: .fitnessCollection) { await FitnessWindow.shared.unload() }
        plugins.registerRemoval(for: .ambientLight) { await AmbientLightWindow.shared.unload() }
        plugins.registerRemoval(for: .hissory) { [weak self] in
            guard let self else { return }
            try await self.hissory.preparePluginRemoval(screen: self.window?.screen)
        }
        #endif
        AnswerBookWindow.catalog = { try await AnswerBookPluginRunner.answers() }
        PluginManager.shared.$installed.sink { [weak self] _ in
            DispatchQueue.main.async { self?.syncFeaturePlugins();self?.updateDataVisibility();self?.scheduleModeUpdate(clockOnly:true) }
        }.store(in:&modeSubscriptions)
        _ = AppLanguageStore.shared
        _ = ThemeStore.shared
        window = DengzaiPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 420), styleMask: [.borderless, .closable, .miniaturizable, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
        window.title = L("灯仔")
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
        if let frame = UserDefaults.standard.string(forKey: CreationZenPreferences.windowFrameKey).map(NSRectFromString), frame.width >= CreationChrome.minimumWidth,
           frame.height >= CreationChrome.minimumFullHeight {
            window.setFrame(frame, display: false)
        } else if !window.setFrameUsingName("Dengzai.EditorWindow") && !window.setFrameUsingName("Dengzai.CompactWindow") {
            window.center()
        }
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
            glint.model.$showsThemeLever.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$fontStyle.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$use24Hour.map { _ in () }.eraseToAnyPublisher(),
            glint.model.$numberVisibilityRaw.map { _ in () }.eraseToAnyPublisher()
        ]).sink { [weak self] in
            self?.scheduleModeUpdate(clockOnly: true)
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
        NotchPreferences.shared.compactWidth.$fraction.dropFirst().sink { [weak self] _ in
            self?.scheduleCompactBarResize()
        }.store(in: &modeSubscriptions)
        NotchPreferences.shared.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                let layout = NotchPreferences.shared.layout
                self.market?.companionAsset = NotchPreferences.shared.marketAsset
                if self.notchExpansion.mode == .tray && !layout.expandable { self.notchExpansion.collapse() }
                if self.notchExpansion.mode == .waterDrop && !layout.contains(.waterDrop) { self.notchExpansion.collapse() }
                self.scheduleModeUpdate(clockOnly: true)
            }
        }.store(in: &modeSubscriptions)
        startWaterDropPlanet()
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, NotchPreferences.shared.enabled else { return }
                self.clockHost = self.makeClockHost(); self.scheduleModeUpdate(clockOnly: true)
            }
        }
        glint.model.$celebrationText.dropFirst().sink { [weak self] text in
            DispatchQueue.main.async {
                guard let self, let window = self.window else { return }
                self.feedbackToast.show(text, below: window, accent: Color(hex: self.glint.model.theme.glow), matchesClockCabinet: true)
            }
        }.store(in: &modeSubscriptions)
        hissory.tracker.start()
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
        AppLanguageStore.shared.$effective.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshLanguage() }
        }.store(in: &modeSubscriptions)
        ThemeStore.shared.applySystemAppearance()
        configureHotKeys()
        if !UserDefaults.standard.bool(forKey:OnboardingController.completionKey) {
            showOnboarding()
        } else { applyMode() }
        mcpSocket = MCPUnixSocket { [weak self] call in
            await self?.handleMCP(call) ?? .init(status: "unavailable", message: L("灯仔未运行。"))
        }
    }
    @objc func showOnboarding() {
        if let onboarding { onboarding.show(); return }
        let controller = OnboardingController(initialPresentation: modes.mode == .text ? 2 : (NotchPreferences.shared.enabled ? 0 : 1), choose: { [weak self] choice in
            guard let self else { return }
            NotchPreferences.shared.enabled = choice == 0
            if choice == 2 { self.modes.showText() } else { self.modes.showClock(self.store) }
        }) { [weak self] in
            guard let self else { return }
            self.onboarding=nil
            self.applyMode()
        }
        onboarding=controller
        window?.orderOut(nil)
        updateDataVisibility()
        controller.show()
    }
    func syncAnswerBookMenu() {
        let installed = PluginManager.shared.isInstalled(.answerBook)
        answerBookItems.forEach { $0.isHidden = !installed }
    }
    func syncFeaturePlugins() {
        syncAnswerBookMenu()
        let plugins = PluginManager.shared
        let hasPlanet = plugins.isInstalled(.waterDrop)
        waterDropItem?.isHidden = !hasPlanet
        calcPadItem?.isHidden = !plugins.isInstalled(.calcPad)
        fitnessCollectionItem?.isHidden = !plugins.isInstalled(.fitnessCollection)
        let hasAmbientLight = plugins.isInstalled(.ambientLight)
        ambientLightItem?.isHidden = !hasAmbientLight
        #if !UNIT_TEST
        if hasAmbientLight || !plugins.scanning {
            AmbientLightWindow.shared.sync(installed: hasAmbientLight)
        }
        #endif
        if hasPlanet && !waterDropActive {
            waterDropActive = true
            #if !UNIT_TEST
            HydrationReminderScheduler.shared.start()
            #endif
        } else if !hasPlanet && !plugins.scanning {
            #if !UNIT_TEST
            HydrationReminderScheduler.shared.stop()
            #endif
        }
        #if !UNIT_TEST
        if PluginManager.shared.isInstalled(.flight) { FlightStore.shared.start() }
        if PluginManager.shared.isInstalled(.hissory) { hissory.tracker.start() }
        #endif
    }
    func showPreferences(_ page: PreferencesPage) {
        #if !UNIT_TEST
        if page == .flight { FlightStore.shared.start() }
        #endif
        makePreferences().show(page: page)
    }
    @discardableResult private func makePreferences()->PreferencesController {
        if let preferences { return preferences }
        let controller=PreferencesController(store:store,model:glint.model,market:market,frameAutosaveName:preferencesFrameName)
        controller.clearLocalData = { [weak self] in self?.clearLocalDataAndQuit() }
        controller.previewPluginLauncher = { [weak self] in self?.togglePluginLauncher() }
        controller.visibilityChanged = { [weak self] in self?.updateDataVisibility() }
        preferences=controller;return controller
    }
    private func configureHotKeys() {
        hotKeys.perform = { [weak self] action in
            switch action {
            case .dispatch: AgentDispatchWindow.shared.toggle()
            case .pluginLauncher: self?.togglePluginLauncher()
            }
        }
        hotKeys.start()
        let dispatch = AppShortcutStore.dispatch
        let launcher = AppShortcutStore.launcher
        Publishers.CombineLatest3(dispatch.$shortcut.combineLatest(dispatch.$recording),
                                  launcher.$shortcut.combineLatest(launcher.$recording),
                                  PluginManager.shared.$installed)
            .sink { [weak self] send, launch, installed in
                guard let self else { return }
                let recording = send.1 || launch.1
                let requests: [(AppHotKeys.Action, AppShortcutStore, AppShortcut?)] = [
                    (.dispatch, dispatch, installed.contains(.dispatch) ? send.0 : nil),
                    (.pluginLauncher, launcher, launch.0)
                ]
                for (action, store, shortcut) in requests {
                    if !self.hotKeys.register(recording ? nil : shortcut, for: action) {
                        store.message = L("这个快捷键无法注册，可能已被占用，请换一个。")
                    }
                }
            }
            .store(in: &modeSubscriptions)
    }

    private func togglePluginLauncher() {
        let manager = PluginManager.shared
        let items = PluginLauncher.items(catalog: manager.catalog, installed: manager.installed.subtracting(manager.busy))
        pluginLauncher.toggle(items: items) { [weak self] in self?.launchPlugin($0) }
    }

    private func launchPlugin(_ target: FeaturePluginID) {
        let manager = PluginManager.shared
        guard manager.isInstalled(target), !manager.isBusy(target) else { return }
        switch target {
        case .flight: showFlightFromMenu()
        case .hissory: showHissoryFromMenu()
        case .answerBook: showAnswerBook()
        case .waterDrop: WaterDropPlanetFloatingController.shared.show()
        case .dispatch: showAgentDispatch()
        case .calcPad: showCalcPad()
        case .fitnessCollection: showFitnessCollection()
        case .ambientLight: toggleAmbientLight()
        case .exchange: showPreferences(.exchange)
        }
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
    private func scheduleCompactBarResize() {
        guard !compactResizeScheduled else { return }
        compactResizeScheduled = true
        // Include native slider tracking so the pending size is applied while the mouse is held.
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.compactResizeScheduled = false
                self.resizeCompactBar()
            }
        }
    }
    @objc func showAgentDispatch() {
        if PluginManager.shared.isInstalled(.dispatch) {AgentDispatchWindow.shared.show()}
        else {makePreferences().show(page:.dispatch)}
    }
    @objc func showFlightFromMenu() {
        guard PluginManager.shared.isInstalled(.flight) else { makePreferences().show(page:.flight); return }
        FlightWindowController.shared.setClockVisible(true)
        FlightWindowController.shared.show()
    }
    @objc func showHissoryFromMenu() {
        guard PluginManager.shared.isInstalled(.hissory) else { makePreferences().show(page:.hissory); return }
        hissory.setClockVisible(true,screen:window.screen,companion:usesCompanionSnake)
        hissory.expand()
    }
    /// The clock screen's snake face: one click opens the records panel, the next closes it.
    func toggleHissoryRecords() {
        guard PluginManager.shared.isInstalled(.hissory) else { makePreferences().show(page:.hissory); return }
        hissory.setClockVisible(true,screen:window.screen)
        hissory.toggle()
    }
    func showDispatchSettings() { makePreferences().show(page:.dispatch) }
    @objc func showAnswerBook() {
        guard PluginManager.shared.isInstalled(.answerBook) else { makePreferences().show(page:.plugins); return }
        AnswerBookWindow.shared.show()
    }
    @objc func showWaterDropPlanet() {
        guard waterDropActive else { return }
        WaterDropPlanetFloatingController.shared.toggle()
    }
    @objc func showCalcPad() {
        guard PluginManager.shared.isInstalled(.calcPad) else { makePreferences().show(page: .plugins); return }
        CalcPadWindow.shared.show(market: market)
    }
    @objc func showFitnessCollection() {
        guard PluginManager.shared.isInstalled(.fitnessCollection) else { makePreferences().show(page: .plugins); return }
        guard !PluginManager.shared.isBusy(.fitnessCollection) else { return }
        FitnessWindow.shared.show()
    }
    @objc func toggleAmbientLight() {
        guard PluginManager.shared.isInstalled(.ambientLight) else { makePreferences().show(page: .plugins); return }
        AmbientLightWindow.shared.toggleEnabled()
    }

    func startWaterDropPlanet() {
        WaterDropPlanetPreferences.shared.$enabled.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.waterDropActive else { return }
                self.scheduleModeUpdate(clockOnly: true)
            }
        }.store(in: &modeSubscriptions)
    }
    func buildMenu() {
        let menu = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L("关于灯仔"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(withTitle: L("新手引导…"), action: #selector(showOnboarding), keyEquivalent: "").target = self
        appMenu.addItem(withTitle:L("随手投递…"),action:#selector(showAgentDispatch),keyEquivalent:"").target=self
        let bookMenuItem = appMenu.addItem(withTitle: L("答案之书…"), action: #selector(showAnswerBook), keyEquivalent: "")
        bookMenuItem.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("设置…"), action: #selector(settings), keyEquivalent: ",").target = self
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: L("退出灯仔"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let root = NSMenuItem(); root.submenu = appMenu; menu.addItem(root)
        let fileMenu = NSMenu(title: L("文件"))
        fileMenu.addItem(withTitle: L("保存笔记"), action: #selector(saveNote), keyEquivalent: "s").target = self
        fileMenu.addItem(withTitle: L("收回时钟"), action: #selector(returnToClock), keyEquivalent: "").target = self
        let fileItem = NSMenuItem(title: L("文件"), action: nil, keyEquivalent: ""); fileItem.submenu = fileMenu; menu.addItem(fileItem)
        let edit = NSMenu(title: L("编辑"))
        for (title, action, key) in [("撤销", Selector(("undo:")), "z"), ("剪切", #selector(NSText.cut(_:)), "x"), ("拷贝", #selector(NSText.copy(_:)), "c"), ("粘贴", #selector(NSText.paste(_:)), "v"), ("全选", #selector(NSText.selectAll(_:)), "a")] { edit.addItem(withTitle: L(title), action: action, keyEquivalent: key) }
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
            }.store(in:&modeSubscriptions)
        }
        item.button?.setAccessibilityLabel(L("灯仔"))
        let statusMenu = NSMenu()
        for (title, action) in [
            ("开始创作", #selector(show)),
            ("随手投递", #selector(showAgentDispatch)),
            ("专注航程", #selector(showFlightFromMenu)),
            ("时间小蛇", #selector(showHissoryFromMenu))
        ] {
            statusMenu.addItem(withTitle: L(title), action: action, keyEquivalent: "").target = self
        }
        let bookStatusItem = statusMenu.addItem(withTitle: L("答案之书"), action: #selector(showAnswerBook), keyEquivalent: "")
        bookStatusItem.target = self
        answerBookItems = [bookMenuItem, bookStatusItem]
        syncAnswerBookMenu()
        let planetItem = statusMenu.addItem(withTitle: L("水滴星球"), action: #selector(showWaterDropPlanet), keyEquivalent: "")
        planetItem.target = self
        planetItem.isHidden = !PluginManager.shared.isInstalled(.waterDrop)
        waterDropItem = planetItem
        let calcItem = statusMenu.addItem(withTitle: L("投资算盘"), action: #selector(showCalcPad), keyEquivalent: "")
        calcItem.target = self
        calcItem.isHidden = !PluginManager.shared.isInstalled(.calcPad)
        calcPadItem = calcItem
        let fitnessItem = statusMenu.addItem(withTitle: L("健身收藏"), action: #selector(showFitnessCollection), keyEquivalent: "")
        fitnessItem.target = self
        fitnessItem.isHidden = !PluginManager.shared.isInstalled(.fitnessCollection)
        fitnessCollectionItem = fitnessItem
        let lightItem = statusMenu.addItem(withTitle: L("生命微光"), action: #selector(toggleAmbientLight), keyEquivalent: "")
        lightItem.target = self
        lightItem.isHidden = !PluginManager.shared.isInstalled(.ambientLight)
        ambientLightItem = lightItem
        statusMenu.addItem(withTitle: L("设置"), action: #selector(settings), keyEquivalent: "").target = self
        item.menu = statusMenu
    }
    private func refreshLanguage() {
        window?.title = L("灯仔")
        buildMenu()
        scheduleModeUpdate(clockOnly: true)
    }
    func applyAppPresence(_ mode:AppPresence) {
        // Keep one launcher available before hiding the other.
        item?.isVisible = mode != .dock
        NSApp.setActivationPolicy(mode == .menuBar ? .accessory : .regular)
        if preferences?.isVisible == true || modes.mode == .text { NSApp.activate(ignoringOtherApps:true) }
    }
    var auxiliaryWindows: [AuxiliaryWindowControlling] {
        var list: [AuxiliaryWindowControlling] = [
            AnswerBookWindow.shared,
            WaterDropPlanetFloatingController.shared,
            WaterDropPlanetWindow.shared,
            CalcPadWindow.shared,
            FitnessWindow.shared,
        ]
        if let preferences { list.append(preferences) }
        return list
    }
    var canPerformSaveNote: Bool {
        modes.mode == .text
            && window?.isVisible == true
            && !auxiliaryWindows.contains(where: \.isKey)
    }
    @objc func saveNote() {
        guard canPerformSaveNote else { return }
        Task { await store.save() }
    }
    @objc func show() {
        if let onboarding { onboarding.show(); return }
        modes.showText()
        applyMode()
        store.refreshDefaultDate()
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        clearTitlebarMaterial(window)
        hideWindowControls(window)
    }
    @objc func settings() { if let onboarding { onboarding.show(); return }; showPreferences(modes.mode == .clock ? (NotchPreferences.shared.enabled ? .companion : .clock) : .creation) }
    @objc func openDatabase() {
        switch store.service {
        case .appleNotes: AppleNotesClient.openNotesApp()
        case .notion: NSWorkspace.shared.open(URL(string: Notebook.databaseURL)!)
        case .flomo: NSWorkspace.shared.open(FlomoClient.home)
        case .obsidian:
            if let directory = store.obsidianDirectory { NSWorkspace.shared.open(directory) }
            else { showPreferences(.creation) }
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { applyMode(); return true }
    private func clearLocalDataAndQuit() {
        guard !terminationPending else { return }
        if !PluginManager.shared.busy.isEmpty {
            showClearDataError(L("插件正在处理，请稍后再试。"))
            return
        }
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
        FitnessWindow.shared.collapse()
        store?.flush(); CalcPadStore.shared.shutdown(); AmbientLightWindow.shared.shutdown(); glint.silence(); glint.soundAllowed = { false }
        Task { [weak self] in
            var workersStopped = true
            await AnswerBookWindow.shared.finish()
            if self?.waterDropActive == true {
                WaterDropPlanetFloatingController.shared.hide()
                await WaterDropPlanetWindow.shared.finish()
            }
            #if !UNIT_TEST
            let tracker=self?.hissory.tracker
            workersStopped = await withTaskGroup(of: Bool.self) { group in
                group.addTask {
                    do { try await FlightStore.shared.stopPlugin(); return true }
                    catch { return false }
                }
                group.addTask {
                    do { try await tracker?.stopPlugin(); return true }
                    catch { return false }
                }
                group.addTask { await AppleMusicStore.shared.pauseForTermination(); return true }
                var stopped = true
                for await result in group { stopped = stopped && result }
                return stopped
            }
            #else
            await AppleMusicStore.shared.pauseForTermination()
            #endif
            self?.finishTermination(sender, workersStopped: workersStopped)
        }
        // An unresponsive Music process must not indefinitely prevent quitting.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.finishTermination(sender) }
        return .terminateLater
    }
    private func finishTermination(_ sender: NSApplication, workersStopped: Bool = false) {
        guard !terminationReplied else { return }
        terminationReplied = true
        if clearDataOnQuit {
            if workersStopped && PluginManager.shared.busy.isEmpty {
                stopLocalStores()
                do { try DengzaiData.current.trashLocalData() }
                catch { showClearDataError(error.localizedDescription) }
            } else {
                showClearDataError(L("本机数据仍在保存。请重新打开灯仔后再试。"))
            }
        }
        sender.reply(toApplicationShouldTerminate: true)
    }
    private func stopLocalStores() {
        guard !storesStopped else { return }
        storesStopped = true
        hotKeys.stop()
        pluginLauncher.dismiss()
        companionAutoHide.stop()
        mcpSocket = nil
        ExchangePluginRunner.stop()
        hissory.stop()
        FlightStore.shared.stop()
        AmbientLightWindow.shared.shutdown()
        glint.model.setPostureTrackingActive(false)
        market?.setVisible(false)
        foreignExchange?.setVisible(false)
        store?.flush()
    }
    func applicationWillTerminate(_ notification: Notification) { stopLocalStores() }
    func applicationWillResignActive(_ notification: Notification) { store?.flush() }
    func applicationDidHide(_ notification: Notification) { companionAutoHide.stop(); feedbackToast.hide(); glint.silence(); updateDataVisibility() }
    func applicationDidUnhide(_ notification: Notification) { scheduleModeUpdate(clockOnly: true); updateDataVisibility() }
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
        if menuItem.action == #selector(saveNote) {
            return canPerformSaveNote
        }
        return true
    }
}
