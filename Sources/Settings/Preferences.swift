import AppKit
import SwiftUI
import Combine

@MainActor final class PreferencesController:NSObject,NSWindowDelegate,NSToolbarDelegate,AuxiliaryWindowControlling {
    private var window:NSWindow?
    /// Keeps the detail toolbar near the content column when the sidebar is wide.
    private static let sidebarSpace=SettingsMetrics.sidebarWidth-143
    private static let sidebarSpacerID=NSToolbarItem.Identifier("sidebarSpace")
    private static let windowSize=NSSize(width:800,height:620)
    private var toolbarObservation:AnyCancellable?
    private var backItem:NSToolbarItem?
    private var forwardItem:NSToolbarItem?
    private var sidebarItem:NSToolbarItem?
    private var pageLabel:NSTextField?
    var visibilityChanged:(()->Void)?
    var clearLocalData:(()->Void)?
    var previewPluginLauncher: (() -> Void)?
    var isVisible:Bool { window?.isVisible == true }
    var isKey:Bool { window?.isKeyWindow == true }
    var selectedPage: PreferencesPage { navigation.page }
    private let store:NoteStore
    private let model:ClockModel
    private let market:MarketStore?
    private let frameAutosaveName: String?
    private let navigation:PreferencesNavigation
    private let plugins:PluginManager
    private let answerBook:AnswerBookWindow
    private let launcherShortcut: AppShortcutStore
    private var pluginObservation:AnyCancellable?
    private var languageObservation:AnyCancellable?
    init(store:NoteStore,model:ClockModel,market:MarketStore?,frameAutosaveName: String? = "Dengzai.Preferences",
         plugins:PluginManager?=nil,answerBook:AnswerBookWindow?=nil,launcherShortcut:AppShortcutStore?=nil) {
        self.store=store;self.model=model;self.market=market;self.frameAutosaveName=frameAutosaveName
        let manager=plugins ?? .shared
        self.plugins=manager
        self.answerBook=answerBook ?? .shared
        self.launcherShortcut = launcherShortcut ?? .launcher
        navigation=PreferencesNavigation(installed:manager.installed,catalog:manager.catalog)
        super.init()
        pluginObservation=manager.$installed.removeDuplicates().sink { [weak navigation] installed in
            navigation?.updateInstalled(installed)
        }
        languageObservation=AppLanguageStore.shared.$effective.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshLanguage() }
        }
    }
    private func refreshLanguage() {
        window?.title = L("灯仔设置")
        updateToolbar()
        updateSidebarItem()
    }
    func show(page:PreferencesPage) {
        navigation.select(page)
        let window=self.window ?? makeWindow()
        if window.contentViewController == nil {
            let frame=window.frame
            let host=NSHostingController(rootView:PreferencesView(store:store,model:model,market:market,navigation:navigation,plugins:plugins,answerBook:answerBook,launcherShortcut:launcherShortcut,clearLocalData:{ [weak self] in self?.confirmClearLocalData() },previewPluginLauncher:{ [weak self] in self?.previewPluginLauncher?() },expandSidebar:{ [weak self] in self?.setSidebarCompact(false) },close:{ [weak self] in self?.dismiss() }))
            host.sizingOptions=[]
            window.contentViewController=host
            Self.lockSize(of:window,at:frame)
        }
        window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true);visibilityChanged?()
    }
    private func confirmClearLocalData() {
        guard let window, window.attachedSheet == nil, let clearLocalData else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("清空本机数据？")
        alert.informativeText = L("灯仔将退出，并把本机存档和已安装的插件移到废纸篓。已保存到其他服务的笔记不受影响。")
        let cancel = alert.addButton(withTitle: L("取消"))
        cancel.keyEquivalent = "\u{1b}"
        let clear = alert.addButton(withTitle: L("清空并退出"))
        clear.hasDestructiveAction = true
        clear.keyEquivalent = ""
        alert.beginSheetModal(for: window) { response in
            if response == .alertSecondButtonReturn { clearLocalData() }
        }
    }
    private func makeWindow()->NSWindow {
        let window=NSWindow(contentRect:NSRect(origin:.zero,size:Self.windowSize),styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title=L("灯仔设置");window.titleVisibility = .hidden;window.titlebarAppearsTransparent=true
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .none;window.appearance=NSAppearance(named:.aqua)
        window.backgroundColor = NSColor(calibratedWhite:0.98,alpha:1);window.isReleasedWhenClosed=false
        window.delegate=self
        let toolbar=NSToolbar(identifier:"Dengzai.Preferences.Toolbar")
        toolbar.delegate=self;toolbar.displayMode = .iconOnly;toolbar.allowsUserCustomization=false
        window.toolbar=toolbar
        toolbarObservation=navigation.objectWillChange.sink { [weak self] in DispatchQueue.main.async { self?.updateToolbar() } }
        updateToolbar()
        let fixedSize=window.frame.size
        if let frameAutosaveName,window.setFrameUsingName(frameAutosaveName) {
            // Preserve the saved top-left position without restoring an old resizable size.
            let saved=window.frame
            let fixed=NSRect(x:saved.minX,y:saved.maxY-fixedSize.height,width:fixedSize.width,height:fixedSize.height)
            window.setFrame(window.constrainFrameRect(fixed,to:window.screen ?? NSScreen.main),display:false)
        } else { window.center() }
        Self.lockSize(of:window,at:window.frame)
        if let frameAutosaveName { window.setFrameAutosaveName(frameAutosaveName) }
        self.window=window;return window
    }
    private static func lockSize(of window:NSWindow,at frame:NSRect) {
        window.styleMask.remove(.resizable)
        window.collectionBehavior.insert(.fullScreenNone)
        window.setFrame(frame,display:false)
        window.standardWindowButton(.zoomButton)?.isEnabled=false
    }
    func toolbarAllowedItemIdentifiers(_ toolbar:NSToolbar)->[NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }
    func toolbarDefaultItemIdentifiers(_ toolbar:NSToolbar)->[NSToolbarItem.Identifier] {
        [.init("toggleSidebar"),Self.sidebarSpacerID,.init("back"),.init("forward"),.init("page"),.flexibleSpace]
    }
    func toolbar(_ toolbar:NSToolbar,itemForItemIdentifier id:NSToolbarItem.Identifier,willBeInsertedIntoToolbar:Bool)->NSToolbarItem? {
        let item=NSToolbarItem(itemIdentifier:id)
        if id == Self.sidebarSpacerID {
            item.view=NSView(frame:NSRect(x:0,y:0,width:Self.sidebarSpace,height:1))
            item.isBordered=false
        } else if id.rawValue == "toggleSidebar" {
            item.image=NSImage(systemSymbolName:"sidebar.left",accessibilityDescription:nil)
            item.target=self;item.action = #selector(toggleSettingsSidebar)
            sidebarItem=item
            updateSidebarItem()
        } else if id.rawValue == "page" {
            let label=NSTextField(labelWithString:navigation.page.localizedTitle)
            label.font = .systemFont(ofSize:17,weight:.semibold);label.textColor = .labelColor
            label.frame=NSRect(x:0,y:0,width:220,height:24);item.view=label;pageLabel=label
        } else {
            item.image=NSImage(systemSymbolName:id.rawValue == "back" ? "chevron.left" : "chevron.right",accessibilityDescription:L(id.rawValue == "back" ? "上一页" : "下一页"))
            item.target=self;item.action=id.rawValue == "back" ? #selector(previousPage) : #selector(nextPage)
            if id.rawValue == "back" {backItem=item}else{forwardItem=item}
        }
        return item
    }
    @objc private func previousPage() { navigation.previous();updateToolbar() }
    @objc private func nextPage() { navigation.next();updateToolbar() }
    @objc private func toggleSettingsSidebar() {
        setSidebarCompact(!navigation.sidebarCompact)
    }
    private func setSidebarCompact(_ compact:Bool) {
        guard compact != navigation.sidebarCompact,let toolbar=window?.toolbar else { return }
        navigation.sidebarCompact=compact
        if !compact {
            toolbar.insertItem(withItemIdentifier:Self.sidebarSpacerID,at:1)
        } else if let index=toolbar.items.firstIndex(where:{ $0.itemIdentifier == Self.sidebarSpacerID }) {
            toolbar.removeItem(at:index)
        }
        updateSidebarItem()
    }
    private func updateSidebarItem() {
        let label=L(navigation.sidebarCompact ? "展开侧栏" : "收起侧栏")
        sidebarItem?.label=label
        sidebarItem?.toolTip=label
    }
    private func updateToolbar() {
        pageLabel?.stringValue=navigation.page.localizedTitle
        backItem?.isEnabled = navigation.canGoBack;forwardItem?.isEnabled = navigation.canGoForward
    }
    func windowShouldZoom(_ window:NSWindow,toFrame newFrame:NSRect)->Bool { false }
    func dismiss() { window?.close() }
    func closeIfKey()->Bool { guard window?.isKeyWindow == true else { return false };window?.close();return true }
    func windowWillClose(_ notification:Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self,let window=self.window,!window.isVisible else { return }
            let frame=window.frame
            window.contentViewController=nil
            window.contentView=NSView()
            Self.lockSize(of:window,at:frame)
            self.visibilityChanged?()
        }
    }
}
enum PreferencesPage:String,CaseIterable {
    case general="通用",networkPrivacy="网络与隐私",creation="创作",companion="陪伴",clock="时钟",plugins="插件",exchange="实时汇率",flight="专注航程",hissory="时间小蛇",dispatch="随手投递",answerBook="答案之书",waterDrop="水滴星球",calcPad="投资算盘",fitnessCollection="健身收藏",ambientLight="生命微光",about="关于"
    var pluginID:String? {
        switch self {
        case .exchange:return FeaturePluginID.exchange.rawValue
        case .flight:return FeaturePluginID.flight.rawValue
        case .hissory:return FeaturePluginID.hissory.rawValue
        case .dispatch:return FeaturePluginID.dispatch.rawValue
        case .answerBook:return FeaturePluginID.answerBook.rawValue
        case .waterDrop:return FeaturePluginID.waterDrop.rawValue
        case .calcPad:return FeaturePluginID.calcPad.rawValue
        case .fitnessCollection:return FeaturePluginID.fitnessCollection.rawValue
        case .ambientLight:return FeaturePluginID.ambientLight.rawValue
        default:return nil
        }
    }
    var localizedTitle:String { L(rawValue) }
    var localizedDetail:String { L(detail) }
    /// Also matched by sidebar search, so it names the settings each page holds.
    var detail:String { switch self {case .general:return "语言、登录启动、Dock 与菜单栏、应用图标、本机数据与快捷键";case .networkPrivacy:return "联网控制、合约行情、外币汇率、自动化权限与外部服务";case .creation:return "保存位置、标题日期、书写横线与快捷键";case .companion:return "顶部栏的音乐、行情与时间";case .clock:return "桌面时钟的主题、小屏、行情与时间制式";case .plugins:return "按需安装功能，卸载后数据保留";case .exchange:return "常用外币兑人民币，显示在创作标题栏";case .flight:return "专注即出发，休息即抵达";case .hissory:return "记录应用使用时长，小蛇陪你看时间";case .dispatch:return "将想法投递到已登录的 AI App";case .answerBook:return "翻开书页，查看答案和本机问题记录";case .waterDrop:return "原生像素水族养成、饮水记录、快捷入口、提醒与无限水源沙盒";case .calcPad:return "逐行计算年化、定投均价与金字塔建仓";case .fitnessCollection:return "抖音训练视频、部位收藏夹与本机锻炼月历";case .ambientLight:return "桌面悬浮活体微光、拖拽安放、心神呼吸与纯本机记忆";case .about:return "灯仔、软件更新、版本、新手引导与开源许可"} }
}
private struct SettingsPluginCatalog {
    let official: [PluginListing]
    let experimental: [PluginListing]

    init(_ catalog: [PluginListing]) {
        official = catalog.filter { !$0.isExperimental }
        experimental = catalog.filter(\.isExperimental)
    }

    var ordered: [PluginListing] { official + experimental }
}
@MainActor final class PreferencesNavigation:ObservableObject {
    @Published private(set) var page:PreferencesPage = .general
    @Published var sidebarCompact=false
    /// The arrows step through pages in sidebar order rather than browsing history.
    @Published private(set) var order:[PreferencesPage]
    private let pluginPages: [PreferencesPage]
    init(installed:Set<String>=[],catalog:[PluginListing]) {
        let pages = SettingsPluginCatalog(catalog).ordered.compactMap { listing in
            PreferencesPage.allCases.first { $0.pluginID == listing.id }
        }
        pluginPages = pages
        order = Self.visiblePages(installed,pluginPages:pages)
    }
    private static func visiblePages(_ installed:Set<String>,pluginPages:[PreferencesPage])->[PreferencesPage] {
        let pages = pluginPages.filter { $0.pluginID.map(installed.contains) == true }
        return PreferencesPage.allCases.filter { $0.pluginID == nil }.flatMap { $0 == .plugins ? [$0] + pages : [$0] }
    }
    func updateInstalled(_ installed:Set<String>) {
        let visible=Self.visiblePages(installed,pluginPages:pluginPages)
        if visible != order { order=visible }
        select(page)
    }
    private var index:Int { order.firstIndex(of:page) ?? 0 }
    var canGoBack:Bool { index > 0 }
    var canGoForward:Bool { index < order.count-1 }
    func select(_ next:PreferencesPage) {
        let destination=order.contains(next) ? next : .plugins
        if destination != page { page=destination }
    }
    func previous() { if canGoBack { select(order[index-1]) } }
    func next() { if canGoForward { select(order[index+1]) } }
}
private struct PreferencesView:View {
    @ObservedObject var store:NoteStore
    /// Not observed: ClockModel publishes every second, which would re-render the whole settings tree.
    let model:ClockModel
    let market:MarketStore?
    @ObservedObject var navigation:PreferencesNavigation
    @ObservedObject var plugins:PluginManager
    let answerBook:AnswerBookWindow
    let launcherShortcut: AppShortcutStore
    let clearLocalData:()->Void
    let previewPluginLauncher: () -> Void
    let expandSidebar: () -> Void
    let close:()->Void
    private let palette=SettingsAppearance.palette
    @ObservedObject private var appIcons=AppIconStore.shared
    @ObservedObject private var languageStore=AppLanguageStore.shared
    @State private var search=""
    @State private var focusSearchOnExpand=false
    @FocusState private var searchFocused:Bool
    private var compact:Bool { navigation.sidebarCompact }
    var body:some View {
        HStack(spacing:0) {
            sidebarPanel
            detail
        }
        .font(SettingsMetrics.body).foregroundStyle(SettingsMetrics.ink).tint(.blue)
        .background(SettingsMetrics.page)
        .preferredColorScheme(.light)
        .environment(\.appLanguage, languageStore.effective)
        .environment(\.locale, languageStore.locale)
        .onExitCommand(perform:close)
    }
    private var sidebarPanel:some View {
        VStack(spacing:0) {
            sidebarSearch.padding(.horizontal,10).padding(.top,9).padding(.bottom,9)
            ScrollView(.vertical,showsIndicators:false) {
                VStack(spacing:1) {
                    sidebar(.general)
                    sidebar(.networkPrivacy)
                    sidebarGap
                    sidebar(.creation);sidebar(.companion);sidebar(.clock)
                    sidebarGap
                    ForEach(navigation.order.filter { $0.pluginID != nil || $0 == .plugins },id:\.self) { sidebar($0) }
                }.padding(.horizontal,10).padding(.bottom,8)
            }.frame(maxHeight:.infinity).accessibilityLabel(L("设置分类"))
            VStack(spacing:5) {
                Rectangle().fill(Color(hex:0xEEEEEF)).frame(height:0.5).padding(.horizontal,6)
                sidebarButton(.about,title:L("关于灯仔"),subtitle:versionLabel) {
                    SettingsSidebarAppIcon(store: appIcons, icon: appIcons.selected)
                }.overlay(alignment:compact ? .topTrailing : .trailing) {
                    AppUpdateSidebarBadge(shouldProbe:navigation.page != .networkPrivacy,compact:compact)
                }
            }.padding(.horizontal,10).padding(.top,2).padding(.bottom,7)
        }
        .frame(width:compact ? 62 : SettingsMetrics.sidebarWidth).frame(maxHeight:.infinity)
        .background(Color(hex:0xFFFFFF),in:RoundedRectangle(cornerRadius:15,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:15,style:.continuous).strokeBorder(Color(hex:0xEEEEEF),lineWidth:0.5))
        .shadow(color:.black.opacity(0.025),radius:3,y:1)
        .padding(8)
    }
    @ViewBuilder private var sidebarSearch:some View {
        let icon=Image(systemName:"magnifyingglass").font(.system(size:13,weight:.medium)).foregroundStyle(SettingsMetrics.muted)
        if compact {
            Button {
                focusSearchOnExpand=true
                expandSidebar()
            } label: {
                icon.frame(maxWidth:.infinity).frame(height:28)
                    .background(Color(hex:0xF1F2F3),in:RoundedRectangle(cornerRadius:8))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(L("搜索设置")).help(L("搜索设置"))
        } else {
            HStack(spacing:8) {
                icon.accessibilityHidden(true)
                TextField(L("搜索设置"),text:$search).textFieldStyle(.plain).font(.system(size:13))
                    .focused($searchFocused)
                    .onAppear {
                        guard focusSearchOnExpand else { return }
                        // Wait until the newly mounted field can take keyboard focus.
                        DispatchQueue.main.async {
                            guard focusSearchOnExpand,!compact else { return }
                            focusSearchOnExpand=false
                            searchFocused=true
                        }
                    }
                if !search.isEmpty { Button { search="" } label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.tertiary)}.buttonStyle(.plain).accessibilityLabel(L("清除搜索")) }
            }.padding(.horizontal,10).frame(height:28).background(Color(hex:0xF1F2F3),in:Capsule())
        }
    }
    private var detail:some View {
            Group {
                switch navigation.page {
                case .general: general
                case .networkPrivacy: page(spacing: 18) { NetworkPrivacySettingsView(market: market, palette: palette) }
                case .creation: CreationSettingsView(palette: palette, store: store)
                case .companion: companionPage
                case .clock: ClockSettingsView(model: model, market: market, palette: palette)
                case .exchange: exchangePage
                case .flight: flightPage
                case .hissory: snakePage
                case .dispatch: dispatchPage
                case .answerBook: answerBookPage
                case .waterDrop: waterDropPage
                case .calcPad: calcPadPage
                case .fitnessCollection: fitnessCollectionPage
                case .ambientLight: ambientLightPage
                case .plugins: pluginCenter
                case .about: about
                }
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
            // Content dissolves under the toolbar instead of being cut by a hard edge.
            .mask(VStack(spacing:0) { LinearGradient(colors:[.black.opacity(0),.black],startPoint:.top,endPoint:.bottom).frame(height:10);Color.black })
            .background(SettingsMetrics.page)
    }
    private var sidebarGap:some View { Color.clear.frame(height:10) }
    @ViewBuilder private func sidebar(_ page:PreferencesPage)->some View {
        let searchText = page.rawValue + " " + page.detail + " " + page.localizedTitle + " " + page.localizedDetail
        if compact || search.isEmpty || searchText.localizedCaseInsensitiveContains(search) {
            let experimental=plugins.catalog.contains { $0.id == page.pluginID && $0.isExperimental }
            sidebarButton(page,title:page.localizedTitle,experimental:experimental) { SettingsSidebarArtwork(page:page) }
        }
    }
    private func sidebarButton<Icon:View>(_ page:PreferencesPage,title:String,subtitle:String?=nil,experimental:Bool=false,@ViewBuilder icon:()->Icon)->some View {
        let selected=navigation.page == page
        return Button { navigation.select(page) } label: {
            HStack(spacing:8) {
                icon()
                if !compact { VStack(alignment:.leading,spacing:2) {
                    HStack(spacing:5) {
                        Text(title).font(.system(size:14,weight:selected ? .semibold : .regular)).foregroundStyle(SettingsMetrics.ink).lineLimit(1)
                        if experimental { PluginLabSidebarIcon() }
                    }
                    if let subtitle { Text(subtitle).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).lineLimit(1) }
                } }
            }.padding(.vertical,6).padding(.horizontal,compact ? 0 : 7)
                .frame(maxWidth:.infinity,alignment:compact ? .center : .leading)
                .background(selected ? SettingsMetrics.selection : .clear,in:RoundedRectangle(cornerRadius:8,style:.continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).help(compact ? title : "")
            .accessibilityLabel(title)
            .accessibilityValue(experimental ? L("实验室插件") : (subtitle ?? ""))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func page<Content:View>(spacing:CGFloat = SettingsMetrics.sectionGap,@ViewBuilder _ content:()->Content)->some View {
        ScrollView {
            VStack(alignment:.leading,spacing:spacing,content:content)
                .padding(.horizontal,SettingsMetrics.pageInset).padding(.top,8).padding(.bottom,SettingsMetrics.pageInset)
                .frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    private var appIcon:Image {
        Image(nsImage:appIcons.image(for:appIcons.selected))
    }
    private var versionLabel:String {
        (Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String).map { LF("版本 %@", $0) } ?? L("开发预览")
    }
    private var general:some View {
        let canLaunchPlugin = !PluginLauncher.items(catalog: plugins.catalog, installed: plugins.installed.subtracting(plugins.busy)).isEmpty
        return page(spacing:14) {
            AppBehaviorSettingsCard()
            SettingsCard {
                SettingsIdentityRow(title: "插件启动器", subtitle: canLaunchPlugin ? "在指针旁打开已安装的插件" : "安装插件后即可使用") {
                    PluginLauncherGlyph()
                } accessory: {
                    Button(canLaunchPlugin ? L("启动") : L("查看插件")) {
                        if canLaunchPlugin { previewPluginLauncher() }
                        else { navigation.select(.plugins) }
                    }.buttonStyle(SettingsActionStyle())
                }
            }
            SettingsCard { AppIconGallery() }
            SettingsCard {
                SettingsRow(title:"本机数据") {
                    HStack(spacing:8) {
                        Button(L("在 Finder 中查看")) { NSWorkspace.shared.open(DengzaiData.current.root) }
                            .buttonStyle(SettingsActionStyle())
                        Button(L("清空数据"),action:clearLocalData).buttonStyle(SettingsActionStyle(role:.destructive))
                    }
                }
            }
            GeneralShortcutsSection(palette: palette, launcherShortcut: launcherShortcut, installedPlugins: plugins.installed)
        }
    }
    private var about:some View {
        page { AboutSettingsView(icon:appIcon,version:versionLabel) }
    }
    private var companionPage:some View {
        page {
            NotchDisplaySettingsCard(palette: palette, market: market)
            if let market { CompanionMarketSettings(palette: palette, store: market) }
            CompanionTimeSettings(model:model,palette:palette)
        }
    }
    private func pluginHeader(_ plugin:FeaturePluginID,page:PreferencesPage,open:(()->Void)?=nil)->some View {
        let installed=plugins.isInstalled(plugin)
        let experimental=plugins.catalog.first(where:{ $0.id == plugin.rawValue })?.isExperimental ?? false
        let state=plugins.runtimeStatus(for:plugin)
        let running=state == "运行中" || state == L("运行中")
        let status = !installed ? L("未安装") : running ? L("正在运行") : (state.map(L) ?? (open == nil ? L("已安装，正在启动") : L("已安装")))
        return SettingsCard {
            SettingsIdentityRow(title:page.localizedTitle,subtitle:status+" · "+page.localizedDetail,subtitleColor:running ? Color(hex:0x248A3D) : SettingsMetrics.muted) {
                PluginArtwork(plugin,size:40)
            } badge: {
                if experimental { PluginLabBadge() }
            } accessory: {
                if let open,installed { Button(L("打开"),action:open).buttonStyle(SettingsActionStyle(role:.prominent)).disabled(plugins.isBusy(plugin)) }
                else if installed { Button(L("管理插件")) { navigation.select(.plugins) }.buttonStyle(SettingsActionStyle()) }
                else { Button(L("去安装")) { navigation.select(.plugins) }.buttonStyle(SettingsActionStyle(role:.prominent)) }
            }
        }
    }
    private var dispatchPage:some View {
        page {
            pluginHeader(.dispatch,page:.dispatch,open:{ AgentDispatchWindow.shared.show() })
            if plugins.isInstalled(.dispatch) {
                AgentDispatchSettings(palette:palette)
                    .disabled(plugins.isBusy(.dispatch))
            } else { missingPlugin }
        }
    }
    private var waterDropPage:some View {
        page {
            pluginHeader(.waterDrop,page:.waterDrop,open:{ WaterDropPlanetWindow.shared.show(page: .world) })
            if plugins.isInstalled(.waterDrop) {
                WaterDropPlanetHostSettingsView(palette: palette, embedded: true)
                    .disabled(plugins.isBusy(.waterDrop))
            } else { missingPlugin }
        }
    }
    private var calcPadPage:some View {
        page {
            pluginHeader(.calcPad,page:.calcPad,open:{ CalcPadWindow.shared.show(market: market) })
            if plugins.isInstalled(.calcPad) {
                CalcPadSettingsView(palette: palette, market: market)
                    .disabled(plugins.isBusy(.calcPad))
            } else { missingPlugin }
        }
    }
    private var answerBookPage:some View {
        page {
            pluginHeader(.answerBook,page:.answerBook,open:answerBook.show)
            if plugins.isInstalled(.answerBook) {
                AnswerBookSettings(model:answerBook.settingsModel,palette:palette)
                    .disabled(plugins.isBusy(.answerBook))
            }
        }
    }
    private var fitnessCollectionPage: some View {
        page {
            pluginHeader(.fitnessCollection, page: .fitnessCollection, open: { FitnessWindow.shared.show() })
            if !plugins.isInstalled(.fitnessCollection) { missingPlugin }
        }
    }
    private var ambientLightPage:some View {
        page {
            pluginHeader(.ambientLight,page:.ambientLight,open:{ AmbientLightWindow.shared.showIfInstalled() })
            if plugins.isInstalled(.ambientLight) {
                AmbientLightSettingsView(palette:palette)
                    .disabled(plugins.isBusy(.ambientLight))
            } else { missingPlugin }
        }
    }
    private var exchangePage:some View {
        page {
            pluginHeader(.exchange,page:.exchange)
            if plugins.isInstalled(.exchange) { ForeignExchangeSettingsCard(palette:palette) } else { missingPlugin }
        }
    }
    private var flightPage:some View {
        page {
            pluginHeader(.flight,page:.flight)
            if plugins.isInstalled(.flight) {
                #if !UNIT_TEST
                if FlightStore.shared.canRestart {
                    Button(L("重新启动航程")) { FlightStore.shared.start() }.buttonStyle(SettingsActionStyle())
                }
                #endif
                FlightSettingsSection(palette:palette)
            } else { missingPlugin }
        }
    }
    private var snakePage:some View {
        page {
            pluginHeader(.hissory,page:.hissory)
            if plugins.isInstalled(.hissory) {
                SettingsSection(title:"记录说明",palette:palette) {
                    SettingsRow(title:"记录内容",detail:"仅记录前台应用名称和使用时长，不读取窗口、网页或键盘输入。") { EmptyView() }
                    SettingsRow(title:"自动暂停",detail:"闲置 2 分钟、锁屏、息屏或睡眠时暂停记录。") { EmptyView() }
                    SettingsRow(title:"查看记录",detail:"点击陪伴条或时钟小屏中的小蛇，也可从菜单栏选择「时间小蛇」。") { EmptyView() }
                }
            } else { missingPlugin }
        }
    }
    private var missingPlugin:some View {
        Text(L("安装后，入口会回到原来的位置；卸载只移除功能，不删除历史数据。")).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).padding(.horizontal,SettingsMetrics.cardInset)
    }
    private var pluginCenter:some View {
        PluginCenterView(plugins:plugins)
    }
}
private struct AnswerBookSettings:View {
    @ObservedObject var model:AnswerBookModel
    let palette:ThemePalette
    @State private var confirmingClear=false
    @State private var clearFailed=false

    var body:some View {
        SettingsSection(title:"显示",palette:palette) {
            SettingsRow(title:"中文显示",detail:"同步到书窗和答案，不转换你输入的问题。") {
                HStack(spacing:2) {
                    ForEach(BookScript.allCases) { script in
                        Button { model.script=script } label:{ Text(script.label).padding(.horizontal,12) }
                            .buttonStyle(SettingsSegmentStyle(selected:model.script == script))
                            .accessibilityAddTraits(model.script == script ? .isSelected : [])
                    }
                }.fixedSize(horizontal:true,vertical:false).padding(3)
                    .background(Color.black.opacity(0.055),in:RoundedRectangle(cornerRadius:8))
                    .disabled(!model.canChangeScript)
            }
        }
        SettingsSection(title:"本机数据",palette:palette) {
            SettingsRow(title:"问题记录",detail:recordStatus) {
                if model.archiveError != nil {
                    Button(L("重试")) { Task { await model.loadArchive() } }.buttonStyle(SettingsActionStyle())
                } else {
                    Button(L("清除问题记录")) { confirmingClear=true }
                        .buttonStyle(SettingsActionStyle(role:.destructive)).disabled(!model.canClearQuestions)
                }
            }
        }
        .task { await model.loadArchive() }
        .alert(L("清除所有问题记录？"),isPresented:$confirmingClear) {
            Button(L("取消"),role:.cancel) {}
            Button(L("清除记录"),role:.destructive) { model.clearQuestions { clearFailed = !$0 } }
        } message:{ Text(L("将删除这台 Mac 上已保存的问题及其关联答案，无法恢复。今日翻阅次数不受影响。")) }
        .alert(L("未能清除问题记录"),isPresented:$clearFailed) {
            Button(L("好"),role:.cancel) {}
        } message:{ Text(L("请稍后重试。")) }
    }

    private var recordStatus:String {
        if let error=model.archiveError { return error }
        guard model.archiveLoaded else { return L("正在读取本机记录…") }
        return model.questions.isEmpty ? L("没有已保存的问题") : LF("已保存 %d 条，仅保存在这台 Mac。", model.questions.count)
    }
}
private struct FlightSettingsSection:View {
    let palette:ThemePalette
    @ObservedObject private var flights=FlightStore.shared
    var body:some View {
        SettingsSection(title:"航程设置",footer:"修改从下一程开始生效，进行中的航程和已有机票不变。",palette:palette) {
            FlightPreferences(palette:palette,expanded:true)
        }
    }
}
private struct AppBehaviorSettingsCard:View {
    @ObservedObject private var startup=LaunchAtLoginStore.shared
    @ObservedObject private var presence=AppPresenceStore.shared
    @ObservedObject private var language=AppLanguageStore.shared
    var body:some View {
        SettingsCard {
            SettingsRow(title:"语言") {
                Picker(L("语言"),selection:$language.selection) {
                    ForEach(AppLanguage.allCases) { item in Text(item.menuTitle).tag(item) }
                }.labelsHidden().pickerStyle(.menu).fixedSize()
            }
            SettingsRow(title:"图标显示位置") {
                Picker(L("图标显示位置"),selection:$presence.mode) {
                    ForEach(AppPresence.allCases) { mode in Text(L(mode.title)).tag(mode) }
                }.labelsHidden().pickerStyle(.menu).fixedSize()
            }
            SettingsToggleRow(title:"登录时启动",value:Binding(get:{startup.state.requested},set:{value in Task { await startup.setEnabled(value) }}))
                .disabled(startup.busy)
            if let message=startup.message { Text(L(message)).font(SettingsMetrics.caption).foregroundStyle(.red) }
            if startup.state == .requiresApproval {
                SettingsRow(title:"等待系统允许",detail:"请在系统设置的「登录项」中允许灯仔") { Button(L("打开系统设置")) { startup.openSettings() }.buttonStyle(SettingsActionStyle()) }
            }
        }.onAppear { startup.refresh() }
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in startup.refresh() }
    }
}
private struct PluginLabSidebarIcon:View {
    var body:some View {
        Path { path in
            path.move(to:CGPoint(x:4.8,y:1.5))
            path.addLine(to:CGPoint(x:11.2,y:1.5))
            path.move(to:CGPoint(x:6.1,y:1.5))
            path.addLine(to:CGPoint(x:6.1,y:5.7))
            path.addLine(to:CGPoint(x:1.7,y:13.4))
            path.addQuadCurve(to:CGPoint(x:2.2,y:14.5),control:CGPoint(x:1.1,y:14.5))
            path.addLine(to:CGPoint(x:13.8,y:14.5))
            path.addQuadCurve(to:CGPoint(x:14.3,y:13.4),control:CGPoint(x:14.9,y:14.5))
            path.addLine(to:CGPoint(x:9.9,y:5.7))
            path.addLine(to:CGPoint(x:9.9,y:1.5))
        }
        .stroke(Color(hex:0x68439B),style:StrokeStyle(lineWidth:1.35,lineCap:.round,lineJoin:.round))
        .background {
            Path { path in
                path.move(to:CGPoint(x:3.4,y:10.5))
                path.addQuadCurve(to:CGPoint(x:8,y:11.5),control:CGPoint(x:5.9,y:12.8))
                path.addQuadCurve(to:CGPoint(x:12.3,y:10.2),control:CGPoint(x:10.3,y:10.1))
                path.addLine(to:CGPoint(x:14.3,y:14))
                path.addLine(to:CGPoint(x:1.7,y:14))
                path.closeSubpath()
            }.fill(Color(hex:0xAA7DE0).opacity(0.68))
        }
        .frame(width:16,height:16)
        .help(L("实验室插件")).accessibilityHidden(true)
    }
}

struct PluginLabBadge:View {
    var body:some View {
        Text(L("实验室")).font(.system(size:11,weight:.medium)).foregroundStyle(Color(hex:0x68439B))
            .padding(.horizontal,6).padding(.vertical,1.5)
            .background(Color(hex:0x8656BF).opacity(0.12),in:Capsule()).fixedSize()
    }
}

struct PluginCenterView:View {
    @ObservedObject private var plugins:PluginManager
    @State private var removing:String?
    @MainActor init(plugins:PluginManager?=nil) {
        self.plugins=plugins ?? .shared
    }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                Text(L("所有插件均已内置，可按需离线安装，随灯仔一起更新。卸载插件会保留已有数据。")).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).padding(.horizontal,SettingsMetrics.cardInset)
                let catalog = SettingsPluginCatalog(plugins.catalog)
                catalogSection(catalog.official, experimental:false)
                catalogSection(catalog.experimental, experimental:true)
                if plugins.catalog.isEmpty {
                    SettingsCard { SettingsRow(title:"未找到内置插件",detail:"请重新安装灯仔。") { EmptyView() } }
                }
            }.padding(.horizontal,SettingsMetrics.pageInset).padding(.top,8).padding(.bottom,SettingsMetrics.pageInset)
                .frame(maxWidth:.infinity,alignment:.leading)
        }
        .alert(LF("卸载「%@」？", L(plugins.catalog.first(where:{$0.id==removing})?.name ?? "插件")),isPresented:Binding(get:{removing != nil},set:{if !$0 {removing=nil}})) {
            Button(L("取消"),role:.cancel) { removing=nil }
            Button(L("卸载"),role:.destructive) { if let id=removing { Task { await plugins.uninstall(id) } };removing=nil }
        } message:{Text(L("功能和入口会被移除，历史数据保留，之后可随时重新安装。"))}
    }

    @ViewBuilder private func catalogSection(_ listings:[PluginListing],experimental:Bool)->some View {
        if !listings.isEmpty {
            VStack(alignment:.leading,spacing:8) {
                VStack(alignment:.leading,spacing:3) {
                    Text(experimental ? L("实验室") : L("正式")).font(SettingsMetrics.sectionTitle).foregroundStyle(SettingsMetrics.ink)
                        .accessibilityAddTraits(.isHeader)
                    if experimental {
                        Text(L("这些功能仍在试验中，体验可能不稳定，可按需安装。"))
                            .font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                    }
                }.padding(.horizontal,SettingsMetrics.cardInset)
                ForEach(listings) { item in
                    let installed=plugins.installed.contains(item.id)
                    SettingsCard {
                        HStack(alignment:.center,spacing:12) {
                            PluginArtwork(id:item.id,size:44).frame(width:44,height:44)
                            VStack(alignment:.leading,spacing:4) {
                                HStack(spacing:6) {
                                    Text(L(item.name)).font(.system(size:15,weight:.semibold)).foregroundStyle(SettingsMetrics.ink)
                                    if experimental { PluginLabBadge() }
                                    if installed { Text(L("已安装")).font(.system(size:11,weight:.medium)).foregroundStyle(Color(hex:0x248A3D)).padding(.horizontal,6).padding(.vertical,1.5).background(Color(hex:0x34C759).opacity(0.14),in:Capsule()) }
                                }
                                Text(L(item.summary)).font(.system(size:13)).foregroundStyle(SettingsMetrics.muted).fixedSize(horizontal:false,vertical:true)
                            }
                            Spacer(minLength:16)
                            Group {
                                if plugins.busy.contains(item.id) { ProgressView().controlSize(.small) }
                                else if installed {
                                    Button(L("卸载")) { removing=item.id }.buttonStyle(SettingsActionStyle(role:.destructive))
                                } else {
                                    Button(L("安装")) { Task { await plugins.install(item) } }.buttonStyle(SettingsActionStyle(role:.prominent))
                                }
                            }.frame(minWidth:72,alignment:.trailing)
                        }.padding(.vertical,4)
                        if let message=plugins.messages[item.id] { Text(L(message)).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).textSelection(.enabled) }
                    }
                }
            }.padding(.top,experimental ? 6 : 0)
        }
    }
}

private enum SettingsAppearance {
    static var palette:ThemePalette {
        var palette=ThemePalette.mono(.white)
        palette.ink=SettingsMetrics.ink;palette.muted=SettingsMetrics.muted
        palette.accent = .blue;palette.nsAccent = .systemBlue;palette.onAccent = .white
        return palette
    }
}

private struct CompanionTimeSettings:View {
    let model:ClockModel
    let palette:ThemePalette
    @State private var use24Hour: Bool?
    var body:some View {
        SettingsSection(title:"时间显示",footer:"时间制式与桌面时钟共用，仅显示小时和分钟。",divided:false,palette:palette) {
            SettingsToggleRow(title:"24 小时制",value:Binding(get: { use24Hour ?? model.use24Hour }, set: { model.use24Hour = $0 }))
        }.toggleStyle(.switch).onReceive(model.$use24Hour.removeDuplicates()) { use24Hour = $0 }
    }
}
