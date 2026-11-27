import AppKit
import SwiftUI

/// Separate from the working panel: onboarding never resizes the user's saved window.
@MainActor final class OnboardingController: NSObject, NSWindowDelegate {
    static let completionKey = "Dengzai.Onboarding.Completed.v1"
    private var window: NSWindow?
    private let finish: () -> Void
    private let initialPresentation: Int
    private let defaults: UserDefaults
    private let choose: (Int) -> Void

    init(initialPresentation: Int, defaults: UserDefaults = .standard, choose: @escaping (Int) -> Void, finish: @escaping () -> Void) {
        self.initialPresentation = initialPresentation
        self.defaults = defaults
        self.choose = choose
        self.finish = finish
    }

    func show() {
        if let window { window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true); return }
        let panel = NSWindow(contentRect:NSRect(x:0,y:0,width:860,height:530),styleMask:[.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
        panel.title = L("欢迎使用灯仔")
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.titlebarSeparatorStyle = .none
        panel.toolbar = nil
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = NSColor(calibratedRed:0.10,green:0.095,blue:0.13,alpha:1)
        panel.appearance = NSAppearance(named:.darkAqua)
        panel.contentView = NSHostingView(rootView: OnboardingView(initialPresentation: initialPresentation) { [weak self] choice in
            guard let self else { return }
            if let choice { self.choose(choice) }
            self.complete()
        })
        panel.delegate = self
        panel.center(); window = panel
        panel.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true)
    }
    private func complete() {
        defaults.set(true, forKey: Self.completionKey)
        window?.delegate = nil; window?.close(); window = nil
        finish()
    }
    func windowShouldClose(_ sender:NSWindow) -> Bool {
        defaults.set(true, forKey: Self.completionKey)
        window?.delegate = nil; window = nil
        finish(); return true
    }
}

private struct OnboardingView: View {
    @ObservedObject private var languageStore = AppLanguageStore.shared
    @State private var presentation: Int
    let done: (Int?) -> Void

    init(initialPresentation: Int, done: @escaping (Int?) -> Void) {
        _presentation = State(initialValue: initialPresentation)
        self.done = done
    }

    private let nightLamp = ThemePresets.all.first { $0.id == "lamp" }!.palette(dark:true)
    private var accent:Color { nightLamp.accent }
    private var ink:Color { nightLamp.ink }
    var body: some View {
        let _ = languageStore.effective
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            logo.frame(width: 82, height: 82)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .background {
                    RadialGradient(colors: [accent.opacity(0.30), Color(hex: 0xBB78B0).opacity(0.12), .clear],
                                   center: .center, startRadius: 8, endRadius: 124)
                        .frame(width: 270, height: 270).allowsHitTesting(false)
                }
                .padding(.bottom, 16)
            Text(L("很高兴，陪你在这里。"))
                .font(.system(size: 30, weight: .medium)).tracking(-0.7)
            Text(L("从哪个界面开始？之后可以随时切换。"))
                .font(.system(size: 13)).foregroundStyle(ink.opacity(0.66)).padding(.top, 9)
            modes.padding(.top, 24)
            Spacer(minLength: 20)
            HStack {
                Button { done(nil) } label: {
                    Text(L("跳过")).foregroundStyle(ink.opacity(0.66))
                        .frame(width: 92, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Spacer()
                Button { done(presentation) } label: {
                    Text(L("开启灯仔")).font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(hex: 0x352A1D))
                        .frame(width: 110, height: 44)
                        .background(accent, in: Capsule()).contentShape(Rectangle())
                }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
            }.padding(.horizontal, 32).padding(.bottom, 26)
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
        Image(nsImage:Self.appLogo).resizable().interpolation(.high).scaledToFit().accessibilityLabel(L("灯仔 Logo"))
    }
    private var modes:some View {
        HStack(spacing:14) {
            modeCard(0,L("陪伴"),L("把时间和常用操作留在屏幕顶部。")) {
                miniScreen(alignment:.top) {
                    HStack(spacing:0) { Image(systemName:"music.note").font(.system(size:10,weight:.semibold));Spacer();Text("09:41").font(.system(size:10,weight:.medium)).monospacedDigit() }
                        .foregroundStyle(.white).padding(.horizontal,12).frame(width:132,height:24)
                        .background(.black,in:RoundedRectangle(cornerRadius:9,style:.continuous)).padding(.top,-6)
                }
            }
            modeCard(1,L("时钟"),L("桌上的小钟，可以拖动，也可以换肤。")) {
                miniScreen(alignment:.center) {
                    ClockThemeThumbnail(theme:clockThemes[0]).padding(.horizontal,12)
                }
            }
            modeCard(2,L("创作"),L("打开一页短笔记，随手写下想法。")) {
                miniScreen(alignment:.center) {
                    VStack(alignment:.leading,spacing:8) {
                        Text(L("今天的一个想法")).font(.system(size:11,weight:.medium)).foregroundStyle(ink)
                        ForEach(0..<3) { i in Capsule().fill(ink.opacity(0.2)).frame(width:i == 2 ? 60 : 104,height:3) }
                    }.padding(14).background(nightLamp.paper,in:RoundedRectangle(cornerRadius:10,style:.continuous))
                        .overlay(RoundedRectangle(cornerRadius:10,style:.continuous).stroke(ink.opacity(0.12),lineWidth:0.5))
                }
            }
        }.padding(.horizontal, 48)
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
        Button { presentation = value } label: {
            VStack(alignment:.leading,spacing:12) {
                preview()
                HStack { Text(name).font(.system(size:16,weight:.medium));Spacer();Image(systemName:presentation == value ? "checkmark.circle.fill" : "circle").font(.system(size:16)).foregroundStyle(presentation == value ? accent : ink.opacity(0.25)) }.padding(.top,4)
                Text(detail).font(.system(size:12)).foregroundStyle(ink.opacity(0.58)).fixedSize(horizontal:false,vertical:true).frame(minHeight:32,alignment:.topLeading)
            }.padding(14).frame(maxWidth:.infinity).background(.white.opacity(presentation == value ? 0.085 : 0.035),in:RoundedRectangle(cornerRadius:20))
                .overlay(RoundedRectangle(cornerRadius:20).stroke(presentation == value ? accent.opacity(0.8) : ink.opacity(0.13),lineWidth:1))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(presentation == value ? .isSelected : [])
    }
}
