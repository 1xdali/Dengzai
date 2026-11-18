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
    var selectedPage: PreferencesPage { navigation.page }
    private let store:NoteStore
    private let model:ClockModel
    private let market:MarketStore?
    private let frameAutosaveName: String?
    private let navigation=PreferencesNavigation()
    init(store:NoteStore,model:ClockModel,market:MarketStore?,frameAutosaveName: String? = "Dengzai.Preferences") {
        self.store=store;self.model=model;self.market=market;self.frameAutosaveName=frameAutosaveName
    }
    func show(page:PreferencesPage) {
        navigation.select(page)
        let window=self.window ?? makeWindow()
        if window.contentViewController == nil {
            let frame=window.frame
            let host=NSHostingController(rootView:PreferencesView(store:store,model:model,market:market,navigation:navigation,close:{ [weak self] in self?.dismiss() }))
            host.sizingOptions=[]
            window.contentViewController=host
            window.setFrame(frame,display:false)
        }
        window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true);visibilityChanged?()
    }
    private func makeWindow()->NSWindow {
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:800,height:620),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title="灯仔设置";window.titleVisibility = .hidden;window.titlebarAppearsTransparent=true
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .none;window.appearance=NSAppearance(named:.aqua)
        window.backgroundColor = NSColor(calibratedWhite:0.98,alpha:1);window.isReleasedWhenClosed=false
        window.minSize=NSSize(width:740,height:560);window.delegate=self
        let toolbar=NSToolbar(identifier:"Dengzai.Preferences.Toolbar")
        toolbar.delegate=self;toolbar.displayMode = .iconOnly;toolbar.allowsUserCustomization=false
        window.toolbar=toolbar
        toolbarObservation=navigation.objectWillChange.sink { [weak self] in DispatchQueue.main.async { self?.updateToolbar() } }
        updateToolbar()
        if let frameAutosaveName {
            if !window.setFrameUsingName(frameAutosaveName) { window.center() }
            window.setFrameAutosaveName(frameAutosaveName)
        } else { window.center() }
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
    func windowWillClose(_ notification:Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self,let window=self.window,!window.isVisible else { return }
            let frame=window.frame
            window.contentViewController=nil
            window.contentView=NSView()
            window.setFrame(frame,display:false)
            self.visibilityChanged?()
        }
    }
}
enum PreferencesPage:String,CaseIterable {
    case general="通用",creation="创作",companion="陪伴",clock="时钟",exchange="实时汇率",flight="专注航程",hissory="时间小蛇",dispatch="随手投递",plugins="插件",credits="感谢开源"
    /// Also matched by sidebar search, so it names the settings each page holds.
    var detail:String { switch self {case .general:return "登录启动、图标位置、新手引导、关于灯仔、版本与本机数据";case .creation:return "保存位置、标题日期、书写横线与快捷键";case .companion:return "顶部栏的音乐、行情与时间";case .clock:return "桌面时钟的主题、小屏、行情与时间制式";case .exchange:return "常用外币兑人民币，显示在创作标题栏";case .flight:return "专注即出发，休息即抵达";case .hissory:return "记录应用使用时长，小蛇陪你看时间";case .dispatch:return "将想法投递到已登录的 AI App";case .plugins:return "按需安装功能，卸载后数据保留";case .credits:return "开源项目、字体与许可证"} }
}
@MainActor final class PreferencesNavigation:ObservableObject {
    @Published private(set) var page:PreferencesPage = .general
    /// The arrows step through pages in sidebar order rather than browsing history.
    static let order=PreferencesPage.allCases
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
                    sidebar(.credits)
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
                case .creation: CreationSettingsView(palette: palette, store: store)
                case .companion: companionPage
                case .clock: ClockSettingsView(model: model, market: market, palette: palette)
                case .exchange: exchangePage
                case .flight: flightPage
                case .hissory: snakePage
                case .dispatch: AgentDispatchSettings(palette:palette)
                case .plugins: pluginCenter
                case .credits: OpenSourceCreditsView()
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
                    SettingsSidebarArtwork(page:page)
                    Text(page.rawValue).font(.system(size:15,weight:navigation.page == page ? .medium : .regular)).foregroundStyle(SettingsMetrics.ink).lineLimit(1)
                    Spacer(minLength:0)
                }.padding(.vertical,7).padding(.horizontal,8).frame(maxWidth:.infinity,alignment:.leading)
                    .background(navigation.page == page ? SettingsMetrics.selection : .clear,in:RoundedRectangle(cornerRadius:10,style:.continuous)).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityAddTraits(navigation.page == page ? .isSelected : [])
        }
    }
    private func page<Content:View>(spacing:CGFloat = SettingsMetrics.sectionGap,@ViewBuilder _ content:()->Content)->some View {
        ScrollView {
            VStack(alignment:.leading,spacing:spacing,content:content)
                .padding(.horizontal,SettingsMetrics.pageInset).padding(.top,8).padding(.bottom,SettingsMetrics.pageInset)
                .frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    private var appIcon:some View {
        Image(nsImage:appIcons.image(for:appIcons.selected)).resizable().scaledToFit()
    }
    private var version:String { Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "开发预览" }
    private var general:some View {
        page(spacing:14) {
            SettingsCard {
                SettingsIdentityRow(title:"灯仔",subtitle:"版本 "+version) { appIcon } accessory: {
                    Button("查看新手引导") { NSApp.sendAction(#selector(AppDelegate.showOnboarding),to:NSApp.delegate,from:nil) }.buttonStyle(SettingsActionStyle())
                }
                if AppUpdates.available {
                    SettingsRow(title:"软件更新",detail:"从 GitHub 检查新版。更新会保留本机草稿、设置和插件。") {
                        Button("检查更新",action:AppUpdates.check).buttonStyle(SettingsActionStyle())
                    }
                }
            }
            AppBehaviorSettingsCard()
            SettingsCard { AppIconGallery() }
            SettingsCard {
                VStack(alignment:.leading,spacing:8) {
                    SettingsRow(title:"本机数据",detail:"卸载灯仔后，草稿、机票、使用记录和插件文件仍会保留。") {
                        Button("在 Finder 中查看",action:revealLocalData).buttonStyle(SettingsActionStyle())
                    }
                    Text("清理前请退出灯仔，再将这些文件夹移到废纸篓。已保存到目标服务的笔记不受影响。")
                        .font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).fixedSize(horizontal:false,vertical:true)
                }
            }
        }
    }
    private func revealLocalData() {
        let files = FileManager.default
        guard let support = files.urls(for:.applicationSupportDirectory,in:.userDomainMask).first else { return }
        let folders = ["LearningNotes","DengzaiFlights","DengzaiHissory","DengzaiPlugins"]
            .map { support.appendingPathComponent($0,isDirectory:true) }
            .filter { (try? $0.resourceValues(forKeys:[.isDirectoryKey]).isDirectory) == true }
        if folders.isEmpty { NSWorkspace.shared.open(support) }
        else { NSWorkspace.shared.activateFileViewerSelecting(folders) }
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
                #if !UNIT_TEST
                if FlightStore.shared.canRestart {
                    Button("重新启动航程") { FlightStore.shared.start() }.buttonStyle(SettingsActionStyle())
                }
                #endif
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
                    SettingsRow(title:"查看记录",detail:"点击陪伴条或时钟小屏中的小蛇，也可从菜单栏选择「时间小蛇」。") { EmptyView() }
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
    var body:some View {
        SettingsCard {
            SettingsRow(title:"图标显示位置") {
                Picker("图标显示位置",selection:$presence.mode) {
                    ForEach(AppPresence.allCases) { mode in Text(mode.title).tag(mode) }
                }.labelsHidden().pickerStyle(.menu).fixedSize()
            }
            SettingsToggleRow(title:"登录时启动",value:Binding(get:{startup.state.requested},set:{value in Task { await startup.setEnabled(value) }}))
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
                    let bundled=item.url.scheme == "dengzai-bundled"
                    let local=bundled || item.url.isFileURL
                    SettingsCard {
                        HStack(alignment:.center,spacing:12) {
                            PluginArtwork(id:item.id,size:44).frame(width:44,height:44)
                            VStack(alignment:.leading,spacing:4) {
                                HStack(spacing:6) {
                                    Text(item.name).font(.system(size:15,weight:.semibold)).foregroundStyle(SettingsMetrics.ink)
                                    if installed { Text("已安装").font(.system(size:11,weight:.medium)).foregroundStyle(Color(hex:0x248A3D)).padding(.horizontal,6).padding(.vertical,1.5).background(Color(hex:0x34C759).opacity(0.14),in:Capsule()) }
                                }
                                Text(item.summary).font(.system(size:13)).foregroundStyle(SettingsMetrics.muted).fixedSize(horizontal:false,vertical:true)
                                Text("版本 "+item.version+(bundled ? " · 内置离线包" : local ? " · 本机插件包" : " · 在线下载")).font(.system(size:11)).foregroundStyle(SettingsMetrics.muted.opacity(0.8))
                            }
                            Spacer(minLength:16)
                            Group {
                                if plugins.busy.contains(item.id) { ProgressView().controlSize(.small) }
                                else if installed { Button("卸载") { removing=item.id }.buttonStyle(SettingsActionStyle(role:.destructive)) }
                                else { Button(local ? "安装" : "下载并安装") { Task { await plugins.install(item) } }.buttonStyle(SettingsActionStyle(role:.prominent)) }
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
private struct CompanionTimeSettings:View {
    @ObservedObject var model:ClockModel
    let palette:ThemePalette
    var body:some View {
        SettingsSection(title:"时间显示",footer:"时间制式与桌面时钟共用，仅显示小时和分钟。",divided:false,palette:palette) {
            SettingsToggleRow(title:"24 小时制",value:$model.use24Hour)
        }.toggleStyle(.switch)
    }
}
