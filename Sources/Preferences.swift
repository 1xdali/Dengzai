import AppKit
import SwiftUI
import Combine

@MainActor final class PreferencesController:NSObject,NSWindowDelegate,NSToolbarDelegate {
    private var window:NSWindow?
    /// Pushes the history buttons just past the floating sidebar panel.
    private static let sidebarSpace:CGFloat=153
    private var toolbarObservation:AnyCancellable?
    private var backItem:NSToolbarItem?
    private var forwardItem:NSToolbarItem?
    private var pageLabel:NSTextField?
    var visibilityChanged:(()->Void)?
    var isVisible:Bool { window?.isVisible == true }
    private let store:NoteStore
    private let model:ClockModel
    private let market:MarketStore?
    private let navigation=PreferencesNavigation()
    init(store:NoteStore,model:ClockModel,market:MarketStore?) { self.store=store;self.model=model;self.market=market }
    /// Builds the real window offscreen after launch, so the first open only orders it front.
    func prewarm() {
        guard window == nil else { return }
        let window=makeWindow()
        // Visit the pages users open from the editor and clock once, so their first switch is warm too.
        for page in [PreferencesPage.creation,.companion,.clock,.general] {
            navigation.select(page);window.contentView?.layoutSubtreeIfNeeded();window.displayIfNeeded()
        }
    }
    func show(tab:SettingsTab) { show(page:tab == .text ? .creation : tab == .companion ? .companion : .clock) }
    func show(page:PreferencesPage) {
        navigation.select(page)
        let window=self.window ?? makeWindow()
        window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true);visibilityChanged?()
    }
    private func makeWindow()->NSWindow {
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:800,height:620),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title="灯仔设置";window.titleVisibility = .hidden;window.titlebarAppearsTransparent=true
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .none;window.appearance=NSAppearance(named:.aqua)
        window.backgroundColor = NSColor(calibratedWhite:0.98,alpha:1);window.isReleasedWhenClosed=false
        window.minSize=NSSize(width:740,height:560);window.delegate=self
        window.contentViewController=NSHostingController(rootView:PreferencesView(store:store,model:model,market:market,navigation:navigation,close:{ [weak self] in self?.window?.close() }))
        let toolbar=NSToolbar(identifier:"Dengzai.Preferences.Toolbar")
        toolbar.delegate=self;toolbar.displayMode = .iconOnly;toolbar.allowsUserCustomization=false
        window.toolbar=toolbar
        toolbarObservation=navigation.objectWillChange.sink { [weak self] in DispatchQueue.main.async { self?.updateToolbar() } }
        updateToolbar()
        if !window.setFrameUsingName("Dengzai.Preferences") { window.center() }
        window.setFrameAutosaveName("Dengzai.Preferences")
        self.window=window;return window
    }
    func toolbarAllowedItemIdentifiers(_ toolbar:NSToolbar)->[NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }
    func toolbarDefaultItemIdentifiers(_ toolbar:NSToolbar)->[NSToolbarItem.Identifier] {
        [.init("sidebarSpace"),.init("back"),.init("forward"),.init("page"),.flexibleSpace]
    }
    func toolbar(_ toolbar:NSToolbar,itemForItemIdentifier id:NSToolbarItem.Identifier,willBeInsertedIntoToolbar:Bool)->NSToolbarItem? {
        let item=NSToolbarItem(itemIdentifier:id)
        if id.rawValue == "sidebarSpace" {
            item.view=NSView(frame:NSRect(x:0,y:0,width:Self.sidebarSpace,height:1))
            item.isBordered=false
        } else if id.rawValue == "page" {
            let label=NSTextField(labelWithString:navigation.page.rawValue)
            label.font = .systemFont(ofSize:17,weight:.semibold);label.textColor = .labelColor
            label.frame=NSRect(x:0,y:0,width:140,height:24);item.view=label;pageLabel=label
        } else {
            item.image=NSImage(systemSymbolName:id.rawValue == "back" ? "chevron.left" : "chevron.right",accessibilityDescription:id.rawValue == "back" ? "上一页" : "下一页")
            item.target=self;item.action=id.rawValue == "back" ? #selector(previousPage) : #selector(nextPage)
            if id.rawValue == "back" {backItem=item}else{forwardItem=item}
        }
        return item
    }
    @objc private func previousPage() { navigation.previous();updateToolbar() }
    @objc private func nextPage() { navigation.next();updateToolbar() }
    private func updateToolbar() {
        pageLabel?.stringValue=navigation.page.rawValue
        backItem?.isEnabled = navigation.canGoBack;forwardItem?.isEnabled = navigation.canGoForward
    }
    func dismiss() { window?.close() }
    func closeIfKey()->Bool { guard window?.isKeyWindow == true else { return false };window?.close();return true }
    /// The window is kept after closing so reopening is instant; only ClockSettingsView observes the per-second clock.
    func windowWillClose(_ notification:Notification) { DispatchQueue.main.async { [weak self] in self?.visibilityChanged?() } }
}
enum PreferencesPage:String,CaseIterable {
    case general="通用",creation="创作",companion="陪伴",clock="时钟",exchange="实时汇率",flight="专注航程",hissory="时间小蛇",dispatch="随手投递",plugins="插件",credits="感谢开源",about="关于"
    var icon:String { switch self {case .general:return "gearshape";case .creation:return "square.and.pencil";case .companion:return "menubar.rectangle";case .clock:return "clock";case .exchange:return "dollarsign.circle";case .flight:return "airplane";case .hissory:return "waveform.path";case .dispatch:return "paperplane";case .plugins:return "puzzlepiece.extension";case .credits:return "heart";case .about:return "info.circle"} }
    var color:Color { switch self {case .general:return .pink;case .creation:return .orange;case .companion:return .indigo;case .clock:return .blue;case .exchange:return .orange;case .flight:return .cyan;case .hissory:return .green;case .dispatch:return .blue;case .plugins:return .orange;case .credits:return .red;case .about:return .yellow} }
    /// Also matched by sidebar search, so it names the settings each page holds.
    var detail:String { switch self {case .general:return "登录启动、图标位置与新手引导";case .creation:return "保存位置、标题日期、书写横线与快捷键";case .companion:return "顶部栏的音乐、行情与时间";case .clock:return "桌面时钟的主题、进度与提醒";case .exchange:return "常用外币兑人民币，显示在创作标题栏";case .flight:return "专注即出发，休息即抵达";case .hissory:return "记录应用使用时长，小蛇陪你看时间";case .dispatch:return "将想法投递到已登录的 AI App";case .plugins:return "按需安装功能，卸载后数据保留";case .credits:return "开源项目、字体与许可证";case .about:return "专注时陪着你，该休息时提醒你。"} }
}
@MainActor final class PreferencesNavigation:ObservableObject {
    @Published private(set) var page:PreferencesPage = .general
    /// The arrows step through pages in sidebar order rather than browsing history.
    static let order:[PreferencesPage]=[.general,.creation,.companion,.clock,.exchange,.flight,.hissory,.dispatch,.plugins,.credits,.about]
    private var index:Int { Self.order.firstIndex(of:page) ?? 0 }
    var canGoBack:Bool { index > 0 }
    var canGoForward:Bool { index < Self.order.count-1 }
    func select(_ next:PreferencesPage) { if next != page { page=next } }
    func previous() { if canGoBack { page=Self.order[index-1] } }
    func next() { if canGoForward { page=Self.order[index+1] } }
}
private struct PreferencesView:View {
    @ObservedObject var store:NoteStore
    /// Not observed: ClockModel publishes every second, which would re-render the whole settings tree.
    let model:ClockModel
    let market:MarketStore?
    @ObservedObject var navigation:PreferencesNavigation
    let close:()->Void
    private let palette=SettingsAppearance.palette
    @ObservedObject private var plugins=PluginManager.shared
    @ObservedObject private var appIcons=AppIconStore.shared
    @State private var search=""
    var body:some View {
        HStack(spacing:0) {
            sidebarPanel
            detail
        }
        .font(SettingsMetrics.body).foregroundStyle(SettingsMetrics.ink).tint(.blue)
        .background(SettingsMetrics.page)
        .preferredColorScheme(.light)
        .onExitCommand(perform:close)
    }
    /// Floating white panel that reaches into the title bar, so the window buttons sit inside it.
    private var sidebarPanel:some View {
        VStack(spacing:0) {
            Color.clear.frame(height:44)
            HStack(spacing:7) {
                Image(systemName:"magnifyingglass").font(.system(size:14)).foregroundStyle(SettingsMetrics.muted)
                TextField("搜索设置",text:$search).textFieldStyle(.plain).font(SettingsMetrics.body)
                if !search.isEmpty { Button { search="" } label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.tertiary)}.buttonStyle(.plain).accessibilityLabel("清除搜索") }
            }.padding(.horizontal,11).frame(height:34).background(Color.black.opacity(0.05),in:Capsule())
                .padding(.horizontal,12).padding(.bottom,10)
            ScrollView(.vertical,showsIndicators:false) {
                VStack(spacing:2) {
                    sidebar(.general)
                    sidebarGap
                    sidebar(.creation);sidebar(.companion);sidebar(.clock)
                    sidebarGap
                    sidebar(.exchange);sidebar(.flight);sidebar(.hissory);sidebar(.dispatch);sidebar(.plugins)
                    sidebarGap
                    sidebar(.credits);sidebar(.about)
                }.padding(.horizontal,10).padding(.bottom,16)
            }.accessibilityLabel("设置分类")
        }
        .frame(width:SettingsMetrics.sidebarWidth).frame(maxHeight:.infinity)
        .background(Color.white,in:RoundedRectangle(cornerRadius:16,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:16,style:.continuous).stroke(Color.black.opacity(0.06),lineWidth:0.5))
        .shadow(color:.black.opacity(0.07),radius:8,y:2)
        .padding(8)
        .ignoresSafeArea(.container,edges:.top)
    }
    private var detail:some View {
            Group {
                switch navigation.page {
                case .general: general
                case .creation: SettingsView(embedded:true,paletteOverride:palette,store:store)
                case .companion: companionPage
                case .clock: ClockSettingsView(model:model,market:market,paletteOverride:palette,showsFlight:false)
                case .exchange: exchangePage
                case .flight: flightPage
                case .hissory: snakePage
                case .dispatch: AgentDispatchSettings(palette:palette)
                case .plugins: pluginCenter
                case .credits: OpenSourceCreditsView()
                case .about: about
                }
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
            // Content dissolves under the toolbar instead of being cut by a hard edge.
            .mask(VStack(spacing:0) { LinearGradient(colors:[.black.opacity(0),.black],startPoint:.top,endPoint:.bottom).frame(height:10);Color.black })
            .background(SettingsMetrics.page)
    }
    private var sidebarGap:some View { Color.clear.frame(height:14) }
    @ViewBuilder private func sidebar(_ page:PreferencesPage)->some View {
        if search.isEmpty || (page.rawValue+" "+page.detail).localizedCaseInsensitiveContains(search) {
            Button { navigation.select(page) } label: {
                HStack(spacing:10) {
                    SettingsSidebarArtwork(page:page).frame(width:27,height:27).scaleEffect(SettingsMetrics.sidebarIcon/27).frame(width:SettingsMetrics.sidebarIcon,height:SettingsMetrics.sidebarIcon)
                    Text(page.rawValue).font(.system(size:15,weight:navigation.page == page ? .medium : .regular)).foregroundStyle(SettingsMetrics.ink).lineLimit(1)
                    Spacer(minLength:0)
                }.padding(.vertical,7).padding(.horizontal,8).frame(maxWidth:.infinity,alignment:.leading)
                    .background(navigation.page == page ? SettingsMetrics.selection : .clear,in:RoundedRectangle(cornerRadius:10,style:.continuous)).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityAddTraits(navigation.page == page ? .isSelected : [])
        }
    }
    private func page<Content:View>(@ViewBuilder _ content:()->Content)->some View {
        ScrollView {
            VStack(alignment:.leading,spacing:SettingsMetrics.sectionGap,content:content)
                .padding(.horizontal,SettingsMetrics.pageInset).padding(.top,8).padding(.bottom,SettingsMetrics.pageInset)
                .frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    private var appIcon:some View {
        Image(nsImage:appIcons.image(for:appIcons.selected)).resizable().scaledToFit()
    }
    private var version:String { Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "开发预览" }
    private var general:some View {
        page {
            SettingsCard {
                SettingsIdentityRow(title:"灯仔",subtitle:"版本 "+version) { appIcon } accessory: {
                    Button("查看新手引导") { NSApp.sendAction(#selector(AppDelegate.showOnboarding),to:NSApp.delegate,from:nil) }.buttonStyle(SettingsActionStyle())
                }
            }
            LoginSettingsCard()
            AppPresenceSettings()
        }
    }
    private var companionPage:some View {
        page {
            NotchDisplaySettingsCard(palette:palette)
            CompanionMarketSettings(palette:palette)
            CompanionTimeSettings(model:model,palette:palette)
        }
    }
    private func pluginHeader(_ id:String,page:PreferencesPage)->some View {
        let installed=plugins.installed.contains(id)
        let state=plugins.runtime[id]
        let running=state == "运行中"
        let status = !installed ? "未安装" : running ? "正在运行" : (state ?? "已安装，正在启动")
        return SettingsCard {
            SettingsIdentityRow(title:page.rawValue,subtitle:status+" · "+page.detail,subtitleColor:running ? Color(hex:0x248A3D) : SettingsMetrics.muted) {
                PluginArtwork(id:id,size:40)
            } accessory: {
                if installed { Button("管理插件") { navigation.select(.plugins) }.buttonStyle(SettingsActionStyle()) }
                else { Button("去安装") { navigation.select(.plugins) }.buttonStyle(SettingsActionStyle(role:.prominent)) }
            }
        }
    }
    private var exchangePage:some View {
        page {
            pluginHeader("exchange",page:.exchange)
            if plugins.installed.contains("exchange") { ForeignExchangeSettingsCard(palette:palette) } else { missingPlugin }
        }
    }
    private var flightPage:some View {
        page {
            pluginHeader("flight",page:.flight)
            if plugins.installed.contains("flight") {
                FlightSettingsSection(palette:palette)
            } else { missingPlugin }
        }
    }
    private var snakePage:some View {
        page {
            pluginHeader("hissory",page:.hissory)
            if plugins.installed.contains("hissory") {
                SettingsSection(title:"记录说明",palette:palette) {
                    SettingsRow(title:"记录内容",detail:"仅记录前台应用名称和使用时长，不读取窗口、网页或键盘输入。") { EmptyView() }
                    SettingsRow(title:"自动暂停",detail:"闲置 2 分钟、锁屏、息屏或睡眠时暂停记录。") { EmptyView() }
                    SettingsRow(title:"查看记录",detail:"点击顶部栏或屏幕侧边的小蛇；拖动小蛇可切换停靠位置。") { EmptyView() }
                }
            } else { missingPlugin }
        }
    }
    private var missingPlugin:some View {
        Text("安装后，入口会回到原来的位置；卸载只移除功能，不删除历史数据。").font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).padding(.horizontal,SettingsMetrics.cardInset)
    }
    private var pluginCenter:some View {
        PluginCenterView()
    }
    private var about:some View {
        page {
            SettingsCard {
                VStack(spacing:10) {
                    appIcon.frame(width:72,height:72)
                    Text("灯仔").font(.system(size:22,weight:.semibold,design:.rounded))
                    Text(PreferencesPage.about.detail).font(.system(size:13)).foregroundStyle(SettingsMetrics.muted)
                    Text("版本 "+version).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                }.frame(maxWidth:.infinity).padding(.vertical,18)
            }
            SettingsSection(title:"数据",palette:palette) {
                SettingsRow(title:"本机保存",detail:"草稿、机票和使用记录只保存在这台 Mac；卸载插件不会删除它们。") { EmptyView() }
            }
        }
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
private struct LoginSettingsCard:View {
    @ObservedObject private var startup=LaunchAtLoginStore.shared
    var body:some View {
        SettingsSection(title:"启动",palette:SettingsAppearance.palette) {
            SettingsToggleRow(title:"登录时启动",detail:"登录 Mac 后自动在后台运行灯仔",value:Binding(get:{startup.state.requested},set:{value in Task { await startup.setEnabled(value) }}))
                .disabled(startup.busy)
            if let message=startup.message { Text(message).font(SettingsMetrics.caption).foregroundStyle(.red) }
            if startup.state == .requiresApproval {
                SettingsRow(title:"等待系统允许",detail:"请在系统设置的「登录项」中允许灯仔") { Button("打开系统设置") { startup.openSettings() }.buttonStyle(SettingsActionStyle()) }
            }
        }.onAppear { startup.refresh() }
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in startup.refresh() }
    }
}
struct PluginCenterView:View {
    @ObservedObject private var plugins=PluginManager.shared
    @State private var removing:String?
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                Text("按需安装功能。卸载只移除功能和入口，已有数据会保留。").font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).padding(.horizontal,SettingsMetrics.cardInset)
                ForEach(plugins.catalog) { item in
                    let installed=plugins.installed.contains(item.id)
                    SettingsCard {
                        HStack(alignment:.center,spacing:12) {
                            PluginArtwork(id:item.id,size:44).frame(width:44,height:44)
                            VStack(alignment:.leading,spacing:4) {
                                HStack(spacing:6) {
                                    Text(item.name).font(.system(size:15,weight:.semibold)).foregroundStyle(SettingsMetrics.ink)
                                    if installed { Text("已安装").font(.system(size:11,weight:.medium)).foregroundStyle(Color(hex:0x248A3D)).padding(.horizontal,6).padding(.vertical,1.5).background(Color(hex:0x34C759).opacity(0.14),in:Capsule()) }
                                }
                                Text(item.summary).font(.system(size:13)).foregroundStyle(SettingsMetrics.muted).fixedSize(horizontal:false,vertical:true)
                                Text("版本 "+item.version+(item.url.isFileURL ? " · 本机插件包" : " · 在线下载")).font(.system(size:11)).foregroundStyle(SettingsMetrics.muted.opacity(0.8))
                            }
                            Spacer(minLength:16)
                            Group {
                                if plugins.busy.contains(item.id) { ProgressView().controlSize(.small) }
                                else if installed { Button("卸载") { removing=item.id }.buttonStyle(SettingsActionStyle(role:.destructive)) }
                                else { Button(item.url.isFileURL ? "安装" : "下载并安装") { Task { await plugins.install(item) } }.buttonStyle(SettingsActionStyle(role:.prominent)) }
                            }.frame(minWidth:72,alignment:.trailing)
                        }.padding(.vertical,4)
                        if let message=plugins.messages[item.id] { Text(message).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).textSelection(.enabled) }
                    }
                }
                if plugins.catalog.isEmpty { SettingsCard { SettingsRow(title:"暂无可用插件",detail:"当前版本没有配置插件目录。") { EmptyView() } } }
            }.padding(.horizontal,SettingsMetrics.pageInset).padding(.top,8).padding(.bottom,SettingsMetrics.pageInset)
                .frame(maxWidth:.infinity,alignment:.leading)
        }
        .alert("卸载「"+(plugins.catalog.first(where:{$0.id==removing})?.name ?? "插件")+"」？",isPresented:Binding(get:{removing != nil},set:{if !$0 {removing=nil}})) {
            Button("取消",role:.cancel) { removing=nil }
            Button("卸载",role:.destructive) { if let id=removing { Task { await plugins.uninstall(id) } };removing=nil }
        } message:{Text("功能和入口会被移除，历史数据保留，之后可随时重新安装。")}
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

struct CompanionMarketSettings:View {
    let palette:ThemePalette
    @ObservedObject private var preferences=NotchPreferences.shared
    var body:some View {
        SettingsSection(title:"行情数据",footer:"数据来自 Binance 币安 USDT 永续合约。",palette:palette) {
            SettingsRow(title:"交易对") {
                MarketAssetPicker(selection:$preferences.marketAsset).frame(width:SettingsMetrics.accessoryWidth,height:28)
            }
        }
    }
}
private struct AppPresenceSettings:View {
    @ObservedObject private var presence=AppPresenceStore.shared
    private var presenceDetail:String {
        switch presence.mode {
        case .both:return "Dock 和菜单栏都显示灯仔图标"
        case .dock:return "只在 Dock 显示，点击图标打开创作"
        case .menuBar:return "只在菜单栏显示，点击小灯打开灯仔"
        }
    }
    var body:some View {
        SettingsSection(title:"应用图标",palette:SettingsAppearance.palette) {
            AppIconGallery()
            SettingsRow(title:"图标显示位置",detail:presenceDetail) {
                Picker("显示 App 图标",selection:$presence.mode) {
                    ForEach(AppPresence.allCases) { mode in Text(mode.title).tag(mode) }
                }.labelsHidden().pickerStyle(.menu).fixedSize()
            }
        }
    }
}

private struct CompanionTimeSettings:View {
    @ObservedObject var model:ClockModel
    let palette:ThemePalette
    var body:some View {
        SettingsSection(title:"时间显示",footer:"与桌面时钟共用这两项设置。",divided:false,palette:palette) {
            SettingsToggleRow(title:"24 小时制",value:$model.use24Hour)
            SettingsToggleRow(title:"显示秒数",value:Binding(get:{model.numberVisibility == .full},set:{model.numberVisibilityRaw=($0 ? NumberVisibility.full : .hideSeconds).rawValue}))
        }.toggleStyle(.switch)
    }
}
