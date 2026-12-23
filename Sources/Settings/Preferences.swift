import AppKit
import SwiftUI
import Combine

@MainActor final class PreferencesController: NSObject, NSWindowDelegate, NSToolbarDelegate, AuxiliaryWindowControlling {
    private var window: NSWindow?
    private static let leadingSidebarSpace: CGFloat = 48.5
    private static let leadingSidebarSpacerID = NSToolbarItem.Identifier("leadingSidebarSpace")
    private static let windowSize = NSSize(width: 800, height: 620)
    private var toolbarObservation: AnyCancellable?
    private var backItem: NSToolbarItem?
    private var forwardItem: NSToolbarItem?
    private var sidebarItem: NSToolbarItem?
    private var pageLabel: NSTextField?
    var visibilityChanged: (() -> Void)?
    var clearLocalData: (() -> Void)?
    var openNotionForm: (() -> Void)?
    var isVisible: Bool { window?.isVisible == true }
    var isKey: Bool { window?.isKeyWindow == true }
    var selectedPage: PreferencesPage { navigation.page }

    private let store: NoteStore
    private let model: ClockModel
    private let market: MarketStore?
    private let frameAutosaveName: String?
    private let navigation: PreferencesNavigation
    private var languageObservation: AnyCancellable?

    init(store: NoteStore, model: ClockModel, market: MarketStore?, frameAutosaveName: String? = "Dengzai.Preferences") {
        self.store = store
        self.model = model
        self.market = market
        self.frameAutosaveName = frameAutosaveName
        navigation = PreferencesNavigation()
        super.init()
        languageObservation = AppLanguageStore.shared.$effective.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshLanguage() }
        }
    }

    private func refreshLanguage() {
        window?.title = L("灯仔设置")
        updateToolbar()
        updateSidebarItem()
    }

    func show(page: PreferencesPage, level: NSWindow.Level = .normal) {
        navigation.select(page)
        let window = self.window ?? makeWindow()
        window.level = level
        if window.contentViewController == nil {
            let frame = window.frame
            window.alphaValue = 0
            let host = NSHostingController(rootView: PreferencesView(
                store: store,
                model: model,
                market: market,
                navigation: navigation,
                clearLocalData: { [weak self] in self?.confirmClearLocalData() },
                openNotionForm: { [weak self] in self?.openNotionForm?() },
                expandSidebar: { [weak self] in self?.setSidebarCompact(false) },
                close: { [weak self] in self?.dismiss() }
            ))
            host.sizingOptions = []
            host.preferredContentSize = Self.windowSize
            host.view.frame = NSRect(origin: .zero, size: Self.windowSize)
            host.view.autoresizingMask = [.width, .height]
            window.contentViewController = host
            Self.lockSize(of: window, at: frame)
            host.view.layoutSubtreeIfNeeded()
            window.layoutIfNeeded()
            window.displayIfNeeded()
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            DispatchQueue.main.async { [weak window] in
                guard let window, window.isVisible else { return }
                Self.lockSize(of: window, at: frame)
                window.alphaValue = 1
            }
            visibilityChanged?()
            return
        }
        window.alphaValue = 1
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        visibilityChanged?()
    }

    private func confirmClearLocalData() {
        guard let window, window.attachedSheet == nil, let clearLocalData else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("清空本机数据？")
        alert.informativeText = L("灯仔将退出，并把本机存档移到废纸篓。已保存到其他服务的笔记不受影响。")
        let cancel = alert.addButton(withTitle: L("取消"))
        cancel.keyEquivalent = "\u{1b}"
        let clear = alert.addButton(withTitle: L("清空并退出"))
        clear.hasDestructiveAction = true
        clear.keyEquivalent = ""
        alert.beginSheetModal(for: window) { response in
            if response == .alertSecondButtonReturn { clearLocalData() }
        }
    }

    private func makeWindow() -> NSWindow {
        let window = PreferencesWindow(
            contentRect: NSRect(origin: .zero, size: Self.windowSize),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = L("灯仔设置")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = NSColor(SettingsMetrics.page)
        window.isReleasedWhenClosed = false
        window.delegate = self

        let toolbar = NSToolbar(identifier: "Dengzai.Preferences.Toolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        toolbarObservation = navigation.objectWillChange.sink { [weak self] in
            DispatchQueue.main.async { self?.updateToolbar() }
        }
        updateToolbar()

        let fixedSize = window.frame.size
        if let frameAutosaveName, window.setFrameUsingName(frameAutosaveName) {
            let saved = window.frame
            let fixed = NSRect(x: saved.minX, y: saved.maxY - fixedSize.height, width: fixedSize.width, height: fixedSize.height)
            window.setFrame(window.constrainFrameRect(fixed, to: window.screen ?? NSScreen.main), display: false)
        } else {
            window.center()
        }
        Self.lockSize(of: window, at: window.frame)
        if let frameAutosaveName { window.setFrameAutosaveName(frameAutosaveName) }
        AppIconStore.shared.preloadAllAsync()
        self.window = window
        return window
    }

    private static func lockSize(of window: NSWindow, at frame: NSRect) {
        window.styleMask.remove(.resizable)
        window.collectionBehavior.insert(.fullScreenNone)
        window.minSize = frame.size
        window.maxSize = frame.size
        window.setFrame(frame, display: false)
        window.standardWindowButton(.zoomButton)?.isEnabled = false
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.leadingSidebarSpacerID, .init("toggleSidebar"), .space, .init("back"), .init("forward"), .init("page"), .flexibleSpace]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: id)
        if id == Self.leadingSidebarSpacerID {
            let v = NSView()
            v.translatesAutoresizingMaskIntoConstraints = false
            v.widthAnchor.constraint(equalToConstant: Self.leadingSidebarSpace).isActive = true
            v.heightAnchor.constraint(equalToConstant: 1).isActive = true
            item.view = v
            item.isBordered = false
        } else if id.rawValue == "toggleSidebar" {
            item.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: nil)
            item.target = self
            item.action = #selector(toggleSettingsSidebar)
            sidebarItem = item
            updateSidebarItem()
        } else if id.rawValue == "page" {
            let label = NSTextField(labelWithString: navigation.page.localizedTitle)
            label.font = .systemFont(ofSize: 17, weight: .semibold)
            label.textColor = .labelColor
            label.frame = NSRect(x: 0, y: 0, width: 220, height: 24)
            item.view = label
            pageLabel = label
        } else {
            item.image = NSImage(systemSymbolName: id.rawValue == "back" ? "chevron.left" : "chevron.right", accessibilityDescription: L(id.rawValue == "back" ? "上一页" : "下一页"))
            item.target = self
            item.action = id.rawValue == "back" ? #selector(previousPage) : #selector(nextPage)
            if id.rawValue == "back" { backItem = item } else { forwardItem = item }
        }
        return item
    }

    @objc private func previousPage() { navigation.previous(); updateToolbar() }
    @objc private func nextPage() { navigation.next(); updateToolbar() }
    @objc private func toggleSettingsSidebar() { setSidebarCompact(!navigation.sidebarCompact) }

    private func setSidebarCompact(_ compact: Bool) {
        guard compact != navigation.sidebarCompact, let toolbar = window?.toolbar else { return }
        navigation.sidebarCompact = compact
        if !compact {
            if !toolbar.items.contains(where: { $0.itemIdentifier == Self.leadingSidebarSpacerID }) {
                toolbar.insertItem(withItemIdentifier: Self.leadingSidebarSpacerID, at: 0)
            }
            if !toolbar.items.contains(where: { $0.itemIdentifier == .space }),
               let toggleIdx = toolbar.items.firstIndex(where: { $0.itemIdentifier.rawValue == "toggleSidebar" }) {
                toolbar.insertItem(withItemIdentifier: .space, at: toggleIdx + 1)
            }
        } else {
            for spacerID in [NSToolbarItem.Identifier.space, Self.leadingSidebarSpacerID] {
                if let index = toolbar.items.firstIndex(where: { $0.itemIdentifier == spacerID }) {
                    toolbar.removeItem(at: index)
                }
            }
        }
        updateSidebarItem()
    }

    private func updateSidebarItem() {
        let label = L(navigation.sidebarCompact ? "展开侧栏" : "收起侧栏")
        sidebarItem?.label = label
        sidebarItem?.toolTip = label
    }

    private func updateToolbar() {
        pageLabel?.stringValue = navigation.page.localizedTitle
        backItem?.isEnabled = navigation.canGoBack
        forwardItem?.isEnabled = navigation.canGoForward
    }

    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool { false }
    func dismiss() { window?.close() }
    func closeIfKey() -> Bool { guard window?.isKeyWindow == true else { return false }; window?.close(); return true }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window, !window.isVisible else { return }
            let frame = window.frame
            window.contentViewController = nil
            window.contentView = NSView()
            Self.lockSize(of: window, at: frame)
            AppIconStore.shared.releaseUnusedCache()
            self.visibilityChanged?()
        }
    }
}

private final class PreferencesWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if mods == .command, event.charactersIgnoringModifiers?.lowercased() == "w", attachedSheet == nil {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

enum PreferencesPage: String, CaseIterable {
    case general = "通用"
    case shortcuts = "快捷与自动化"
    case networkPrivacy = "隐私与数据"
    case creation = "创作"
    case card = "卡片"
    case companion = "陪伴"
    case clock = "时钟"
    case aiUsage = "AI 用量"
    case health = "健康"
    case about = "关于"

    var localizedTitle: String { L(rawValue) }
    var localizedDetail: String { L(detail) }
    var detail: String {
        switch self {
        case .general: return "语言、登录启动、Dock 与菜单栏、应用图标"
        case .shortcuts: return "全局快捷键、应用内快捷键与 URL Scheme / Raycast 协议"
        case .networkPrivacy: return "外部服务与本机数据管理"
        case .creation: return "短笔记、Notion 表格速记、保存位置与书写体验"
        case .card: return "实时打样、导出画幅、水印与语义高亮词库"
        case .companion: return "顶部栏的音乐、行情与时间"
        case .clock: return "桌面时钟的主题、天气小屏、行情与时间制式"
        case .aiUsage: return "Codex、Claude、Antigravity 与 Grok 账号登录及本地用量"
        case .health: return "喝水提醒、屏幕光环：看远处、站起来与深呼吸"
        case .about: return "灯仔、软件更新、版本、新手引导与开源许可"
        }
    }
}

@MainActor final class PreferencesNavigation: ObservableObject {
    @Published private(set) var page: PreferencesPage = .general
    @Published var sidebarCompact = false
    let order: [PreferencesPage] = PreferencesPage.allCases

    private var index: Int { order.firstIndex(of: page) ?? 0 }
    var canGoBack: Bool { index > 0 }
    var canGoForward: Bool { index < order.count - 1 }
    func select(_ next: PreferencesPage) {
        if next != page { page = next }
    }
    func previous() { if canGoBack { select(order[index - 1]) } }
    func next() { if canGoForward { select(order[index + 1]) } }
}

private struct PreferencesView: View {
    @ObservedObject var store: NoteStore
    let model: ClockModel
    let market: MarketStore?
    @ObservedObject var navigation: PreferencesNavigation
    let clearLocalData: () -> Void
    let openNotionForm: () -> Void
    let expandSidebar: () -> Void
    let close: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var palette: ThemePalette { SettingsAppearance.palette(dark: scheme == .dark) }
    @State private var hoveredPage: PreferencesPage?
    @ObservedObject private var appIcons = AppIconStore.shared
    @ObservedObject private var languageStore = AppLanguageStore.shared
    @State private var search = ""
    @State private var focusSearchOnExpand = false
    @FocusState private var searchFocused: Bool
    private var compact: Bool { navigation.sidebarCompact }

    var body: some View {
        HStack(spacing: 0) {
            sidebarPanel
            detail
        }
        .font(SettingsMetrics.body)
        .foregroundStyle(SettingsMetrics.ink)
        .tint(SettingsMetrics.accent)
        .background(SettingsMetrics.page)
        .environment(\.appLanguage, languageStore.effective)
        .environment(\.locale, languageStore.locale)
        .onExitCommand(perform: close)
    }

    private var sidebarPanel: some View {
        VStack(spacing: 0) {
            sidebarSearch.padding(.horizontal, 10).padding(.top, 9).padding(.bottom, 9)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    if !compact && search.isEmpty { sidebarLabel(L("基础")) }
                    sidebar(.general)
                    sidebar(.shortcuts)
                    sidebar(.networkPrivacy)
                    sidebarGap
                    if !compact && search.isEmpty { sidebarLabel(L("模块")) }
                    sidebar(.creation)
                    sidebar(.card)
                    sidebar(.companion)
                    sidebar(.clock)
                    sidebar(.aiUsage)
                    sidebar(.health)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }
            .frame(maxHeight: .infinity)
            .accessibilityLabel(L("设置分类"))

            VStack(spacing: 5) {
                Rectangle().fill(SettingsMetrics.divider).frame(height: 0.5).padding(.horizontal, 6)
                sidebarButton(.about, title: L("关于灯仔"), subtitle: versionLabel) {
                    SettingsSidebarAppIcon(store: appIcons, icon: appIcons.selected)
                }
                .overlay(alignment: compact ? .topTrailing : .trailing) {
                    AppUpdateSidebarBadge(shouldProbe: navigation.page != .networkPrivacy, compact: compact)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 2)
            .padding(.bottom, 7)
        }
        .frame(width: compact ? 62 : SettingsMetrics.sidebarWidth)
        .frame(maxHeight: .infinity)
        .background(SettingsMetrics.sidebar, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(SettingsMetrics.border, lineWidth: 0.5))
        .padding(.leading, 8)
        .padding(.vertical, 8)
    }

    @ViewBuilder private var sidebarSearch: some View {
        let icon = Image(systemName: "magnifyingglass").font(.system(size: 13, weight: .medium)).foregroundStyle(SettingsMetrics.muted)
        if compact {
            Button {
                focusSearchOnExpand = true
                expandSidebar()
            } label: {
                icon.frame(maxWidth: .infinity).frame(height: 28).background(SettingsMetrics.raised.opacity(0.7), in: RoundedRectangle(cornerRadius: 8)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("搜索设置"))
            .help(L("搜索设置"))
        } else {
            HStack(spacing: 8) {
                icon.accessibilityHidden(true)
                TextField(L("搜索设置"), text: $search)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($searchFocused)
                    .onAppear {
                        guard focusSearchOnExpand else { return }
                        DispatchQueue.main.async {
                            let shouldFocus = focusSearchOnExpand
                            focusSearchOnExpand = false
                            guard shouldFocus, !compact else { return }
                            searchFocused = true
                        }
                    }
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }.buttonStyle(.plain).accessibilityLabel(L("清除搜索"))
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(SettingsMetrics.card.opacity(scheme == .dark ? 0.85 : 0.92), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(searchFocused ? SettingsMetrics.accent.opacity(0.85) : SettingsMetrics.border, lineWidth: searchFocused ? 1 : 0.5))
        }
    }

    private var detail: some View {
        Group {
            switch navigation.page {
            case .general: general
            case .shortcuts: ShortcutsAutomationSettingsView(palette: palette)
            case .networkPrivacy: page(spacing: 18) { NetworkPrivacySettingsView(palette: palette, clearLocalData: clearLocalData) }
            case .creation: CreationSettingsView(palette: palette, store: store, openNotionForm: openNotionForm)
            case .card: CardSettingsView()
            case .companion: companionPage
            case .clock: ClockSettingsView(model: model, market: market, palette: palette, openAIUsage: { navigation.select(.aiUsage) })
            case .aiUsage: AIUsageSettingsPage(palette: palette, openPage: { navigation.select($0) })
            case .health: HealthSettingsPage(palette: palette)
            case .about: about
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        .overlay(alignment: .top) {
            LinearGradient(
                colors: [SettingsMetrics.page, SettingsMetrics.page.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 10)
            .allowsHitTesting(false)
        }
        .background(SettingsMetrics.page)
    }

    private var sidebarGap: some View { Color.clear.frame(height: 12) }

    private func sidebarLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(SettingsMetrics.muted.opacity(0.8))
            .padding(.horizontal, 8)
            .padding(.bottom, 3)
    }

    @ViewBuilder private func sidebar(_ page: PreferencesPage) -> some View {
        let searchText = page.rawValue + " " + page.detail + " " + page.localizedTitle + " " + page.localizedDetail
        if compact || search.isEmpty || searchText.localizedCaseInsensitiveContains(search) {
            sidebarButton(page, title: page.localizedTitle) { SettingsSidebarArtwork(page: page) }
        }
    }

    private func sidebarButton<Icon: View>(_ page: PreferencesPage, title: String, subtitle: String? = nil, @ViewBuilder icon: () -> Icon) -> some View {
        let selected = navigation.page == page
        return Button { navigation.select(page) } label: {
            HStack(spacing: 8) {
                icon()
                if !compact {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 14, weight: selected ? .semibold : .regular))
                            .foregroundStyle(SettingsMetrics.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        if let subtitle {
                            Text(subtitle).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).lineLimit(1)
                        }
                    }
                }
            }
            .padding(.vertical, 6.5)
            .padding(.horizontal, compact ? 0 : 8)
            .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
            .background {
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .fill(selected ? SettingsMetrics.selection : SettingsMetrics.ink.opacity(hoveredPage == page ? 0.048 : 0))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                            .strokeBorder(SettingsMetrics.border, lineWidth: selected ? 0.5 : 0)
                    )
                    .shadow(color: .black.opacity(selected && scheme != .dark ? 0.04 : 0), radius: 2, y: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over in
            if over { hoveredPage = page } else if hoveredPage == page { hoveredPage = nil }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hoveredPage == page)
        .help(compact ? title : "")
        .accessibilityLabel(title)
        .accessibilityValue(subtitle ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func page<Content: View>(spacing: CGFloat = SettingsMetrics.sectionGap, @ViewBuilder _ content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing, content: content)
                .padding(.horizontal, SettingsMetrics.pageInset)
                .padding(.top, 8)
                .padding(.bottom, SettingsMetrics.pageInset)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var appIcon: Image { Image(nsImage: appIcons.image(for: appIcons.selected)) }
    private var versionLabel: String { (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String).map { LF("版本 %@", $0) } ?? L("开发预览") }

    private var general: some View {
        GeneralSettingsView(palette: palette)
    }

    private var about: some View { page { AboutSettingsView(icon: appIcon, version: versionLabel) } }

    private var companionPage: some View {
        page {
            NotchDisplaySettingsCard(palette: palette, model: model, market: market)
        }
    }
}

private enum SettingsAppearance {
    static func palette(dark: Bool) -> ThemePalette {
        var palette = ThemePalette.mono(dark ? .black : .white)
        palette.ink = SettingsMetrics.ink
        palette.muted = SettingsMetrics.muted
        palette.accent = SettingsMetrics.accent
        palette.nsAccent = NSColor(SettingsMetrics.accent)
        palette.onAccent = .white
        return palette
    }
}
