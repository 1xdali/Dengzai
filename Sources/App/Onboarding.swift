import AppKit
import SwiftUI

/// Separate from the working panel: onboarding never resizes the user's saved window.
@MainActor final class OnboardingController: NSObject, NSWindowDelegate {
    static let completionKey = "Dengzai.Onboarding.Completed.v1"
    static let stepCount = 4
    private var window: NSWindow?
    private let finish: () -> Void
    private let initialPresentation: Int
    private let plugins: PluginManager
    private let startup: LaunchAtLoginStore
    init(initialPresentation: Int? = nil, plugins: PluginManager? = nil, startup: LaunchAtLoginStore? = nil, finish: @escaping () -> Void) {
        self.initialPresentation = initialPresentation ?? (NotchPreferences.shared.enabled ? 0 : 1)
        self.plugins = plugins ?? .shared; self.startup = startup ?? .shared; self.finish = finish
    }
    func show(startingAt step:Int = 0) {
        if let window { window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true); return }
        let panel = NSWindow(contentRect:NSRect(x:0,y:0,width:860,height:640),styleMask:[.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
        panel.title = "欢迎使用灯仔"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.titlebarSeparatorStyle = .none
        panel.toolbar = nil
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = NSColor(calibratedRed:0.10,green:0.095,blue:0.13,alpha:1)
        panel.appearance = NSAppearance(named:.darkAqua)
        panel.contentView = NSHostingView(rootView:OnboardingView(startPage:step,initialPresentation:initialPresentation,plugins:plugins,startup:startup,done:{ [weak self] in self?.complete() }))
        panel.delegate = self
        panel.center(); window = panel
        panel.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true)
    }
    private func complete() {
        UserDefaults.standard.set(true,forKey:Self.completionKey)
        window?.delegate = nil; window?.close(); window = nil
        finish()
    }
    func windowShouldClose(_ sender:NSWindow) -> Bool {
        // Closing skips setup without treating unfinished choices as saved.
        window?.delegate = nil; window = nil
        finish(); return true
    }
}

private struct OnboardingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var plugins: PluginManager
    @ObservedObject private var startup: LaunchAtLoginStore
    @State private var page:Int
    @State private var presentation: Int
    @State private var presentationChanged = false
    let done: () -> Void
    init(startPage:Int = 0,initialPresentation:Int,plugins:PluginManager,startup:LaunchAtLoginStore,done:@escaping () -> Void) {
        _page = State(initialValue:min(max(startPage,0),OnboardingController.stepCount-1))
        _presentation = State(initialValue:initialPresentation)
        self.plugins = plugins; self.startup = startup; self.done = done
    }
    private let nightLamp = ThemePresets.all.first { $0.id == "lamp" }!.palette(dark:true)
    private var accent:Color { nightLamp.accent }
    private var ink:Color { nightLamp.ink }
    private var title:String { ["很高兴，陪你在这里。","先选一个，陪你开场","需要什么，再添什么","准备好了，开始吧。"][page] }
    private var subtitle:String {
        switch page {
        case 0:return "写下想法，留住时间。用一小会儿，认识现在的灯仔。"
        case 1:return "三种界面，随时切换。这里的选择会在完成引导时应用。"
        case 2:return "创作、陪伴与时钟开箱即用；额外的功能，按需安装。"
        default:return "从一种熟悉的方式开始，慢慢用成自己的习惯。"
        }
    }
    private let modeNames=["陪伴","时钟","创作"]
    var body:some View {
        VStack(spacing:0) {
            Spacer(minLength:24)
            if page == 0 {
                logo.frame(width:100,height:100).clipShape(RoundedRectangle(cornerRadius:26,style:.continuous))
                    .background { RadialGradient(colors:[accent.opacity(0.30),Color(hex:0xBB78B0).opacity(0.12),.clear],center:.center,startRadius:8,endRadius:150).frame(width:320,height:320).allowsHitTesting(false) }
                    .padding(.bottom,24)
            }
            Text(title).font(.system(size:30,weight:.medium)).tracking(-0.7).foregroundStyle(ink)
            Text(subtitle).font(.system(size:13)).foregroundStyle(ink.opacity(0.58)).padding(.top,12)
            Group {
                if page == 0 { welcome }
                else if page == 1 { modes }
                else if page == 2 { pluginChoices }
                else { ready }
            }.frame(height:page == 0 ? 150 : 330).padding(.top,32)
            Spacer(minLength:20)
            HStack {
                Button {
                    if page == 0 { done() } else { move(-1) }
                } label: {
                    Text(page == 0 ? "稍后设置" : "返回")
                        .foregroundStyle(ink.opacity(0.6))
                        .frame(width:92,height:44)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                Spacer()
                HStack(spacing:8) {
                    ForEach(0..<OnboardingController.stepCount,id:\.self) { index in Circle().fill(index == page ? accent : ink.opacity(0.18)).frame(width:6,height:6) }
                }.accessibilityLabel("第 \(page+1) 步，共 4 步")
                Spacer()
                Button {
                    if page == 3 { commit(); done() } else { move(1) }
                } label: {
                    Text(page == 3 ? "开启灯仔" : page == 0 ? "开始设置" : "下一步")
                        .font(.system(size:14,weight:.semibold))
                        .foregroundStyle(Color(hex:0x352A1D))
                        .frame(width:110,height:44)
                        .background(accent,in:Capsule())
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
            }.padding(.horizontal,32).padding(.bottom,26)
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .background {
            ZStack {
                nightLamp.paper
                LinearGradient(colors:nightLamp.stops.map { $0.opacity(0.38) } + [.clear],startPoint:.topLeading,endPoint:.bottomTrailing)
                PaperGrainView(key:.init(material:.grain,amount:0.75,hue:3,dark:true)).equatable()
            }.ignoresSafeArea()
        }
        .foregroundStyle(ink)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }
    private static let appLogo: NSImage = {
        if let url=Bundle.main.url(forResource:"AppIcon",withExtension:"icns"), let image=NSImage(contentsOf:url) { return image }
        return NSWorkspace.shared.icon(forFile:Bundle.main.bundlePath)
    }()
    private var logo:some View {
        Image(nsImage:Self.appLogo).resizable().interpolation(.high).scaledToFit().accessibilityLabel("灯仔 Logo")
    }
    private var welcome:some View {
        HStack(spacing:14) {
            feature("pencil.line","留住一个想法","短笔记可收进 Notion、Apple 备忘录或 flomo")
            feature("clock","桌上的小陪伴","六种整机时钟主题，或把时间和音乐留在屏幕顶部")
            feature("airplane","看见时间的足迹","用专注航程收集机票与纪念品，用时间小蛇回看一天")
        }.padding(.horizontal,64)
    }
    private func feature(_ icon:String,_ name:String,_ detail:String)->some View {
        VStack(alignment:.leading,spacing:8) {
            Image(systemName:icon).font(.system(size:16,weight:.regular)).foregroundStyle(accent)
                .frame(width:34,height:34).background(accent.opacity(0.14),in:RoundedRectangle(cornerRadius:10,style:.continuous))
            Text(name).font(.system(size:14,weight:.medium)).foregroundStyle(ink).padding(.top,4)
            Text(detail).font(.system(size:12)).foregroundStyle(ink.opacity(0.58)).fixedSize(horizontal:false,vertical:true)
        }.padding(16).frame(maxWidth:.infinity,minHeight:150,alignment:.topLeading)
            .background(.white.opacity(0.04),in:RoundedRectangle(cornerRadius:16,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:16,style:.continuous).stroke(ink.opacity(0.09),lineWidth:1))
    }
    private var modes:some View {
        VStack(spacing:18) {
        HStack(spacing:14) {
            modeCard(0,"陪伴","时间、音乐与行情，停在屏幕顶部。点击展开常用操作。") {
                miniScreen(alignment:.top) {
                    HStack(spacing:0) { Image(systemName:"music.note").font(.system(size:10,weight:.semibold));Spacer();Text("09:41").font(.system(size:10,weight:.medium)).monospacedDigit() }
                        .foregroundStyle(.white).padding(.horizontal,12).frame(width:132,height:24)
                        .background(.black,in:RoundedRectangle(cornerRadius:9,style:.continuous)).padding(.top,-6)
                }
            }
            modeCard(1,"时钟","可拖动的桌面小物。小屏可查看航程或时间小蛇。") {
                miniScreen(alignment:.center) {
                    ClockThemeThumbnail(theme:clockThemes[0]).padding(.horizontal,12)
                }
            }
            modeCard(2,"创作","一页短笔记，支持文字与图片。写好后点「收好」保存。") {
                miniScreen(alignment:.center) {
                    VStack(alignment:.leading,spacing:8) {
                        Text("今天的一个想法").font(.system(size:11,weight:.medium)).foregroundStyle(ink)
                        ForEach(0..<3) { i in Capsule().fill(ink.opacity(0.2)).frame(width:i == 2 ? 60 : 104,height:3) }
                    }.padding(14).background(nightLamp.paper,in:RoundedRectangle(cornerRadius:10,style:.continuous))
                        .overlay(RoundedRectangle(cornerRadius:10,style:.continuous).stroke(ink.opacity(0.12),lineWidth:0.5))
                }
            }
        }
        Text("时钟有金属、终端、灯仔、软胶、像素与蓝图六种主题，可在「设置 → 时钟」更换。")
            .font(.system(size:12)).foregroundStyle(ink.opacity(0.58))
        }.padding(.horizontal,48)
    }
    /// Same miniature desktop behind every mode, so the previews compare like for like.
    private func miniScreen<Content:View>(alignment:Alignment,@ViewBuilder _ content:()->Content)->some View {
        ZStack(alignment:alignment) {
            LinearGradient(colors:[Color(hex:0x4A4F66),Color(hex:0x2B2D3A)],startPoint:.topLeading,endPoint:.bottomTrailing)
            content()
        }.frame(maxWidth:.infinity).frame(height:112)
            .clipShape(RoundedRectangle(cornerRadius:12,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:12,style:.continuous).stroke(.white.opacity(0.08),lineWidth:1))
    }
    private func modeCard<Preview:View>(_ value:Int,_ name:String,_ detail:String,@ViewBuilder preview:()->Preview)->some View {
        Button { presentation=value;presentationChanged=true } label: {
            VStack(alignment:.leading,spacing:12) {
                preview()
                HStack { Text(name).font(.system(size:16,weight:.medium));Spacer();Image(systemName:presentation == value ? "checkmark.circle.fill" : "circle").font(.system(size:16)).foregroundStyle(presentation == value ? accent : ink.opacity(0.25)) }.padding(.top,4)
                Text(detail).font(.system(size:12)).foregroundStyle(ink.opacity(0.58)).fixedSize(horizontal:false,vertical:true).frame(minHeight:32,alignment:.topLeading)
            }.padding(14).frame(maxWidth:.infinity).background(.white.opacity(presentation == value ? 0.085 : 0.035),in:RoundedRectangle(cornerRadius:20))
                .overlay(RoundedRectangle(cornerRadius:20).stroke(presentation == value ? accent.opacity(0.8) : ink.opacity(0.13),lineWidth:1))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(presentation == value ? .isSelected : [])
    }
    private static let pluginBlurbs=[
        "flight":"自动累计或定时工作／休息，留下机票与城市纪念品",
        "hissory":"在本机记录应用用时，用时间轴和时间块回看一天",
        "exchange":"创作标题栏里的外币兑人民币日参考价，非成交价",
        "agent-dispatch":"实验功能 · 向已登录的 AI App 投递文本，需辅助功能授权"
    ]
    private static let pluginOrder=["flight","hissory","exchange","agent-dispatch"]
    private var listings:[PluginListing] {
        plugins.catalog.sorted { (Self.pluginOrder.firstIndex(of:$0.id) ?? 99,$0.id) < (Self.pluginOrder.firstIndex(of:$1.id) ?? 99,$1.id) }
    }
    private var pluginChoices:some View {
        VStack(spacing:12) {
            if listings.isEmpty {
                Text(plugins.onlineEnabled ? (plugins.scanning || plugins.refreshing ? "正在读取插件目录…" : "可直接继续，之后在「设置 → 插件」下载。") : "此版本未提供可安装的插件，可直接继续。若需要插件，请使用全插件版。").font(.system(size:13)).foregroundStyle(ink.opacity(0.58)).frame(maxHeight:.infinity)
            } else {
                ViewThatFits(in:.vertical) {
                    pluginList.fixedSize(horizontal:false,vertical:true)
                        .modifier(OnboardingPluginCard())
                    ScrollView { pluginList }
                        .modifier(OnboardingPluginCard())
                }.frame(maxHeight:280)
            }
            if !listings.isEmpty {
                Text("点击安装即生效；跳过引导不会撤销安装。之后可在「设置 → 插件」中管理。").font(.system(size:12)).foregroundStyle(ink.opacity(0.5))
            }
        }.frame(width:640)
            .task(id:plugins.scanning) { if !plugins.scanning { await plugins.refreshOnlineCatalog() } }
    }
    private var pluginList:some View {
        VStack(spacing:0) {
            ForEach(Array(listings.enumerated()),id:\.element.id) { index,listing in
                if index > 0 { Rectangle().fill(ink.opacity(0.08)).frame(height:1) }
                pluginRow(listing)
            }
        }.padding(.horizontal,18).padding(.vertical,4)
    }
    private func pluginRow(_ listing:PluginListing)->some View {
        let installed=plugins.installed.contains(listing.id), busy=plugins.busy.contains(listing.id)
        return VStack(alignment:.leading,spacing:4) {
            HStack(spacing:14) {
                PluginArtwork(id:listing.id,size:40).frame(width:40,height:40)
                VStack(alignment:.leading,spacing:3) {
                    Text(listing.name).font(.system(size:14,weight:.medium))
                    Text(Self.pluginBlurbs[listing.id] ?? listing.summary).font(.system(size:12)).foregroundStyle(ink.opacity(0.58)).fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:12)
                if installed {
                    Label("已安装",systemImage:"checkmark.circle.fill").font(.system(size:12,weight:.medium)).foregroundStyle(accent).frame(minWidth:84)
                } else if busy || (plugins.onlineEnabled && plugins.scanning) {
                    HStack(spacing:6) { ProgressView().controlSize(.small);Text("安装中…").font(.system(size:12)) }.foregroundStyle(ink.opacity(0.65)).frame(minWidth:84)
                } else {
                    let online = listing.url.scheme == "https"
                    Button(online ? "下载并安装" : "安装") { Task { await plugins.install(listing) } }
                        .accessibilityLabel("安装" + listing.name)
                        .buttonStyle(.plain).font(.system(size:13,weight:.semibold)).foregroundStyle(Color(hex:0x352A1D))
                        .frame(width:84,height:30).background(accent,in:Capsule())
                }
            }
            if let message=plugins.messages[listing.id], !installed { Text(message).font(.system(size:11)).foregroundStyle(.orange).padding(.leading,54) }
        }.padding(.vertical,10)
    }
    private var ready:some View {
        VStack(spacing:14) {
            VStack(spacing:0) {
                summaryRow("出现方式",modeNames[presentation],icon:"macwindow")
                Rectangle().fill(ink.opacity(0.08)).frame(height:1)
                summaryRow("插件",pluginSummary,icon:"puzzlepiece.extension")
                Rectangle().fill(ink.opacity(0.08)).frame(height:1)
                HStack(spacing:12) {
                    rowIcon("power")
                    VStack(alignment:.leading,spacing:3) {
                        Text("登录时启动").font(.system(size:14))
                        Text(startup.message ?? "开关立即生效，可随时在通用设置中更改").font(.system(size:12)).foregroundStyle(startup.message == nil ? ink.opacity(0.55) : .orange)
                    }
                    Spacer()
                    if startup.state == .requiresApproval { Button("打开系统设置") { startup.openSettings() }.controlSize(.small) }
                    Toggle("登录时启动",isOn:Binding(get:{startup.state.requested},set:{ value in Task { await startup.setEnabled(value) } })).labelsHidden().toggleStyle(.switch).tint(accent).disabled(startup.busy)
                }.padding(.vertical,12)
            }.padding(.horizontal,18).padding(.vertical,4)
                .background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:18,style:.continuous))
                .overlay(RoundedRectangle(cornerRadius:18,style:.continuous).stroke(ink.opacity(0.1),lineWidth:1))
            HStack(spacing:24) {
                Label("⌘ , 打开设置",systemImage:"gearshape")
                Label("⌘ S 收好笔记",systemImage:"square.and.arrow.down")
            }.font(.system(size:12)).foregroundStyle(ink.opacity(0.75)).padding(.top,4)
            Text("保存位置与创作快捷键，在「设置 → 创作」中配置。\n保存服务与 Apple Music，用到时再连接或授权。")
                .font(.system(size:12)).lineSpacing(4).multilineTextAlignment(.center).foregroundStyle(ink.opacity(0.58))
        }.frame(width:560)
    }
    private var pluginSummary:String {
        let names=listings.filter { plugins.installed.contains($0.id) }.map(\.name)
        return names.isEmpty ? "暂未安装，可随时在设置中添加" : names.joined(separator:"、")
    }
    private func rowIcon(_ name:String)->some View {
        Image(systemName:name).font(.system(size:13)).foregroundStyle(accent).frame(width:28,height:28).background(accent.opacity(0.14),in:RoundedRectangle(cornerRadius:8,style:.continuous))
    }
    private func summaryRow(_ title:String,_ value:String,icon:String)->some View {
        HStack(spacing:12) {
            rowIcon(icon)
            Text(title).font(.system(size:14))
            Spacer()
            Text(value).font(.system(size:13)).foregroundStyle(ink.opacity(0.65))
        }.padding(.vertical,12)
    }
    private func move(_ delta:Int) { withAnimation(reduceMotion ? nil : .easeInOut(duration:0.18)) { page += delta } }
    private func commit() {
        if presentationChanged { NotchPreferences.shared.enabled = presentation == 0 }
        UserDefaults.standard.set(presentation,forKey:"Dengzai.Onboarding.Presentation")
        NotificationCenter.default.post(name:.onboardingPresentationChosen,object:presentationChanged ? presentation : nil)
    }
}

private struct OnboardingPluginCard: ViewModifier {
    func body(content:Content)->some View {
        content
            .background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:18,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:18,style:.continuous).stroke(.white.opacity(0.1),lineWidth:1))
            .accessibilityElement(children:.contain)
            .accessibilityIdentifier("onboarding-plugin-card")
    }
}

extension Notification.Name { static let onboardingPresentationChosen = Notification.Name("Dengzai.Onboarding.PresentationChosen") }
