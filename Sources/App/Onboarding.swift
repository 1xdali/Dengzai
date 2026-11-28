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
    private var languageObserver: NSObjectProtocol?

    init(initialPresentation: Int, defaults: UserDefaults = .standard, choose: @escaping (Int) -> Void, finish: @escaping () -> Void) {
        self.initialPresentation = initialPresentation
        self.defaults = defaults
        self.choose = choose
        self.finish = finish
    }

    deinit {
        if let languageObserver { NotificationCenter.default.removeObserver(languageObserver) }
    }

    func show() {
        if let window { window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return }
        let panel = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 840, height: 552),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = L("欢迎使用灯仔")
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.titlebarSeparatorStyle = .none
        panel.toolbar = nil
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.backgroundColor = NSColor(calibratedRed: 0.969, green: 0.969, blue: 0.976, alpha: 1)
        panel.appearance = NSAppearance(named: .aqua)
        panel.contentView = NSHostingView(rootView: OnboardingView(initialPresentation: initialPresentation) { [weak self] choice in
            guard let self else { return }
            if let choice { self.choose(choice) }
            self.complete()
        })
        panel.delegate = self
        panel.center()
        window = panel
        languageObserver = NotificationCenter.default.addObserver(forName: .appLanguageDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.window?.title = L("欢迎使用灯仔") }
        }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func complete() {
        defaults.set(true, forKey: Self.completionKey)
        cleanupLanguageObserver()
        window?.delegate = nil
        window?.close()
        window = nil
        finish()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        defaults.set(true, forKey: Self.completionKey)
        cleanupLanguageObserver()
        window?.delegate = nil
        window = nil
        finish()
        return true
    }

    private func cleanupLanguageObserver() {
        if let languageObserver {
            NotificationCenter.default.removeObserver(languageObserver)
            self.languageObserver = nil
        }
    }
}

private enum OnboardingStep: Int, CaseIterable {
    case welcome = 0
    case chooseMode = 1
    case ready = 2
}

private struct OnboardingView: View {
    @ObservedObject private var languageStore = AppLanguageStore.shared
    @ObservedObject private var login = LaunchAtLoginStore.shared
    @ObservedObject private var presence = AppPresenceStore.shared
    @State private var step: OnboardingStep = .welcome
    @State private var presentation: Int
    @State private var hoveredMode: Int?
    @State private var hoveredSecondary = false
    let done: (Int?) -> Void

    init(initialPresentation: Int, done: @escaping (Int?) -> Void) {
        _presentation = State(initialValue: initialPresentation)
        self.done = done
    }

    private let canvas = Color(hex: 0xF7F7F9)
    private let ink = Color(hex: 0x1D1D1F)
    private let muted = Color(hex: 0x6E6E73)
    private let cardSurface = Color.white
    private let lampLight = ThemePresets.all.first { $0.id == "lamp" }!.palette(dark: false)

    var body: some View {
        let _ = languageStore.effective
        ZStack(alignment: .topTrailing) {
            backgroundLayer

            VStack(spacing: 0) {
                Group {
                    switch step {
                    case .welcome:
                        welcomeStep
                    case .chooseMode:
                        chooseModeStep
                    case .ready:
                        readyStep
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.spring(response: 0.34, dampingFraction: 0.88), value: step)

                bottomBar
            }

            languageMenu
                .padding(.top, 14)
                .padding(.trailing, 18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(ink)
        .ignoresSafeArea()
        .preferredColorScheme(.light)
    }

    private var backgroundLayer: some View {
        ZStack {
            canvas
            RadialGradient(
                colors: [
                    Color(hex: 0xF6C177).opacity(0.14),
                    Color(hex: 0xE7ECFA).opacity(0.16),
                    .clear
                ],
                center: UnitPoint(x: 0.5, y: 0.08),
                startRadius: 12,
                endRadius: 430
            )
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }

    private var languageMenu: some View {
        Menu {
            ForEach(AppLanguage.allCases) { option in
                Button {
                    languageStore.set(option)
                } label: {
                    if languageStore.selection == option {
                        Label(option.menuTitle, systemImage: "checkmark")
                    } else {
                        Text(option.menuTitle)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe")
                    .font(.system(size: 11, weight: .medium))
                Text(shortLanguageLabel)
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(muted)
            .padding(.horizontal, 10)
            .frame(height: 26)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel(L("切换语言"))
    }

    private var shortLanguageLabel: String {
        switch languageStore.effective {
        case .simplifiedChinese, .system: return "简体中文"
        case .traditionalChinese: return "繁體中文"
        case .english: return "English"
        }
    }

    // MARK: - Step 1: Welcome

    private var welcomeStep: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 42)
            logo
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: Color.black.opacity(0.10), radius: 14, y: 6)
                .shadow(color: Color(hex: 0xE6A23C).opacity(0.18), radius: 22, y: 4)
                .padding(.bottom, 18)

            Text(L("欢迎来到灯仔"))
                .font(.system(size: 30, weight: .semibold))
                .tracking(-0.7)
                .foregroundStyle(ink)

            Text(L("一个轻巧的桌面伙伴，陪你记想法、看时间、听音乐。"))
                .font(.system(size: 14))
                .foregroundStyle(muted)
                .padding(.top, 9)

            HStack(spacing: 14) {
                pillarCard(
                    title: L("顶部陪伴"),
                    detail: L("贴合屏幕顶部，随时看时间、听歌和盯行情")
                ) {
                    NotchModeIcon(size: 20).foregroundStyle(ink)
                }
                pillarCard(
                    title: L("桌面时钟"),
                    detail: L("多款质感表盘，拨动摇杆随时换肤")
                ) {
                    FloatingClockIcon(size: 18).foregroundStyle(ink)
                }
                pillarCard(
                    title: L("随手创作"),
                    detail: L("打开即写，一键收好到你的常用笔记")
                ) {
                    PhosphorIcon("pencil-simple", size: 17).foregroundStyle(ink)
                }
            }
            .padding(.horizontal, 44)
            .padding(.top, 36)

            Spacer(minLength: 24)
        }
    }

    private func pillarCard<Icon: View>(title: String, detail: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(hex: 0xF2F2F5))
                    .frame(width: 38, height: 38)
                icon()
            }
            Text(title)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(ink)
            Text(detail)
                .font(.system(size: 12))
                .lineSpacing(2.5)
                .foregroundStyle(muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 34, alignment: .topLeading)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.03), radius: 6, y: 2)
    }

    // MARK: - Step 2: Choose Mode (Authentic Product Previews)

    private var chooseModeStep: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 36)

            Text(L("从哪个界面开始？"))
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.6)
                .foregroundStyle(ink)

            Text(L("随时可以在界面里一键切换，不用担心选错。"))
                .font(.system(size: 13.5))
                .foregroundStyle(muted)
                .padding(.top, 7)

            HStack(spacing: 14) {
                modeCard(
                    value: 0,
                    name: L("陪伴"),
                    detail: L("常驻屏幕顶部，顺手看时间、切歌和盯行情。")
                ) {
                    NotchModeIcon(size: 15)
                } preview: {
                    miniDesktop { companionPreview }
                }

                modeCard(
                    value: 1,
                    name: L("时钟"),
                    detail: L("留在桌面的小钟，可随意拖动，也能换主题。")
                ) {
                    FloatingClockIcon(size: 14)
                } preview: {
                    miniDesktop { clockPreview }
                }

                modeCard(
                    value: 2,
                    name: L("创作"),
                    detail: L("随时记下一段想法，直达你的常用笔记工具。")
                ) {
                    PhosphorIcon("pencil-simple", size: 14)
                } preview: {
                    miniDesktop { creationPreview }
                }
            }
            .padding(.horizontal, 40)
            .padding(.top, 28)

            Spacer(minLength: 20)
        }
    }

    // MARK: - Step 3: Ready & Quick Preferences

    private var readyStep: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 38)

            Text(L("准备就绪"))
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.6)
                .foregroundStyle(ink)

            Text(L("按你的习惯调两项小设置，马上就能开始。"))
                .font(.system(size: 13.5))
                .foregroundStyle(muted)
                .padding(.top, 7)

            VStack(spacing: 0) {
                readyRow(
                    title: L("初始形态"),
                    detail: selectedModeDetail
                ) {
                    Picker(L("初始形态"), selection: $presentation) {
                        Text(L("陪伴")).tag(0)
                        Text(L("时钟")).tag(1)
                        Text(L("创作")).tag(2)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 178)
                }

                Divider().opacity(0.55)

                readyRow(
                    title: L("登录时启动"),
                    detail: L("登录 macOS 时自动打开灯仔")
                ) {
                    Toggle("", isOn: Binding(
                        get: { login.state.requested },
                        set: { enabled in Task { await login.setEnabled(enabled) } }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(login.busy)
                }

                Divider().opacity(0.55)

                readyRow(
                    title: L("显示位置"),
                    detail: L("控制灯仔出现在 Dock 或菜单栏")
                ) {
                    Picker(L("显示位置"), selection: $presence.mode) {
                        ForEach(AppPresence.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
            .frame(width: 540)
            .background(cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.035), radius: 10, y: 4)
            .padding(.top, 28)

            Text(L("更多小玩法（专注飞行、答案之书、水滴星球等），之后可随时在「设置 → 插件」按需开启。"))
                .font(.system(size: 12))
                .foregroundStyle(muted.opacity(0.85))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
                .padding(.top, 18)

            Spacer(minLength: 20)
        }
    }

    private func readyRow<Accessory: View>(title: String, detail: String, @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(ink)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(muted)
            }
            Spacer(minLength: 16)
            accessory()
        }
        .padding(.vertical, 14)
    }

    private var selectedModeDetail: String {
        switch presentation {
        case 0: return L("常驻屏幕顶部，顺手看时间、切歌和盯行情。")
        case 1: return L("留在桌面的小钟，可随意拖动，也能换主题。")
        default: return L("随时记下一段想法，直达你的常用笔记工具。")
        }
    }

    // MARK: - Bottom Bar

    private var bottomBar: some View {
        ZStack {
            HStack(spacing: 7) {
                ForEach(OnboardingStep.allCases, id: \.rawValue) { item in
                    Capsule()
                        .fill(item == step ? ink : Color.black.opacity(0.15))
                        .frame(width: item == step ? 18 : 6, height: 6)
                        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: step)
                }
            }
            .accessibilityHidden(true)

            HStack {
                if step == .welcome {
                    Button { done(nil) } label: {
                        Text(L("跳过"))
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(hoveredSecondary ? ink : muted)
                            .frame(width: 92, height: 42)
                            .background(Color.black.opacity(hoveredSecondary ? 0.055 : 0), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .onHover { hoveredSecondary = $0 }
                } else {
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                            step = OnboardingStep(rawValue: step.rawValue - 1) ?? .welcome
                        }
                    } label: {
                        Text(L("上一步"))
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(hoveredSecondary ? ink : muted)
                            .frame(width: 92, height: 42)
                            .background(Color.black.opacity(hoveredSecondary ? 0.055 : 0), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .onHover { hoveredSecondary = $0 }
                }

                Spacer()

                Button {
                    if let next = OnboardingStep(rawValue: step.rawValue + 1) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                            step = next
                        }
                    } else {
                        done(presentation)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(primaryButtonTitle)
                            .font(.system(size: 14, weight: .semibold))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .frame(minWidth: 124)
                    .frame(height: 42)
                    .background(ink, in: Capsule())
                    .shadow(color: Color.black.opacity(0.14), radius: 10, y: 4)
                    .contentShape(Capsule())
                }
                .buttonStyle(OnboardingPrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 26)
    }

    private var primaryButtonTitle: String {
        switch step {
        case .welcome: return L("继续")
        case .chooseMode: return L("下一步")
        case .ready: return L("开启灯仔")
        }
    }

    // MARK: - Product-Accurate Miniature Previews

    private static let appLogo: NSImage = {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let image = NSImage(contentsOf: url) {
            return image
        }
        return NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    }()

    private var logo: some View {
        Image(nsImage: Self.appLogo)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .accessibilityLabel(L("灯仔 Logo"))
    }

    private func miniDesktop<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [Color(hex: 0xECEEF6), Color(hex: 0xE2E7F4), Color(hex: 0xEFEAE4)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Color(hex: 0xF8D5A8).opacity(0.32), .clear],
                center: UnitPoint(x: 0.18, y: 0.88),
                startRadius: 4,
                endRadius: 110
            )
            RadialGradient(
                colors: [Color(hex: 0x9BB5EA).opacity(0.24), .clear],
                center: UnitPoint(x: 0.88, y: 0.14),
                startRadius: 4,
                endRadius: 100
            )

            HStack(spacing: 4) {
                Circle().fill(Color.black.opacity(0.20)).frame(width: 4, height: 4)
                Capsule().fill(Color.black.opacity(0.14)).frame(width: 14, height: 3)
                Spacer()
                Capsule().fill(Color.black.opacity(0.12)).frame(width: 10, height: 3)
                Capsule().fill(Color.black.opacity(0.18)).frame(width: 16, height: 3)
            }
            .padding(.horizontal, 8)
            .frame(height: 15)
            .background(.white.opacity(0.55))

            content()
        }
        .frame(maxWidth: .infinity)
        .frame(height: 142)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.black.opacity(0.06), lineWidth: 0.75)
        )
    }

    /// 1:1 miniature of Dengzai's real Companion Notch bar: concave UnevenNotchShape, daylight rim,
    /// pixel market ticker, camera gap, pixel time, and Phosphor action icons.
    private var companionPreview: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: 4) {
                    NotchPixelAssetIcon(asset: .btc, size: 11)
                    PixelClockText(text: "96,420", pixel: 0.95)
                        .foregroundStyle(.white.opacity(0.9))
                }
                .padding(.leading, 12)

                Spacer(minLength: 10)

                HStack(spacing: 6) {
                    PixelClockText(text: "09:41", pixel: 1.0)
                        .foregroundStyle(Color(hex: 0xF7DFC4))
                    PhosphorIcon("pencil-simple", size: 9)
                        .foregroundStyle(.white.opacity(0.72))
                    PhosphorIcon("gear", size: 9)
                        .foregroundStyle(.white.opacity(0.72))
                }
                .padding(.trailing, 12)
            }
            .frame(width: 184, height: 24)
            .companionSilhouette(daylight: true, at: Date(timeIntervalSince1970: 1700010000))
            .shadow(color: Color.black.opacity(0.24), radius: 8, y: 4)

            Spacer()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Real ClockThemeThumbnail rendered on the miniature desktop.
    private var clockPreview: some View {
        VStack {
            Spacer(minLength: 18)
            ClockThemeThumbnail(theme: clockThemes[0])
                .padding(.horizontal, 18)
                .shadow(color: Color.black.opacity(0.15), radius: 10, y: 5)
            Spacer(minLength: 6)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 1:1 miniature of Dengzai's real Creation window: frameless warm paper surface, mode jump icons,
    /// pin + theme orb + gear, note title/body, real NoteCompanion face + word count, and accent "收好" button.
    private var creationPreview: some View {
        let p = lampLight
        return VStack {
            Spacer(minLength: 20)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    FloatingClockIcon(size: 9).foregroundStyle(p.ink.opacity(0.72))
                    NotchModeIcon(size: 11).foregroundStyle(p.ink.opacity(0.72))
                    Spacer()
                    PhosphorIcon("push-pin", size: 8.5).foregroundStyle(p.ink.opacity(0.68))
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0xF2C27B), Color(hex: 0xD98B6A)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 8, height: 8)
                        .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 0.5))
                    PhosphorIcon("gear", size: 8.5).foregroundStyle(p.ink.opacity(0.68))
                }
                .padding(.bottom, 7)

                Text(L("今天的一个想法"))
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(p.ink)
                    .lineLimit(1)
                    .padding(.bottom, 5)

                VStack(alignment: .leading, spacing: 4) {
                    Capsule().fill(p.ink.opacity(0.22)).frame(width: 124, height: 2.5)
                    Capsule().fill(p.ink.opacity(0.15)).frame(width: 92, height: 2.5)
                }

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    NoteCompanion(palette: p, writing: false)
                        .frame(width: 13, height: 13)
                    Text("42 / 1000")
                        .font(.system(size: 7.5))
                        .monospacedDigit()
                        .foregroundStyle(p.muted)
                    Spacer()
                    HStack(spacing: 2.5) {
                        Text(L("收好"))
                            .font(.system(size: 7.5, weight: .semibold))
                        PhosphorIcon("arrow-up-right", size: 7)
                    }
                    .foregroundStyle(p.onAccent)
                    .padding(.horizontal, 7)
                    .frame(height: 17)
                    .background(p.accent, in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(width: 170, height: 106)
            .background {
                ZStack {
                    p.paper
                    LinearGradient(
                        colors: p.stops.map { $0.opacity(0.38) } + [.clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.10), lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(0.13), radius: 10, y: 5)
            Spacer(minLength: 8)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func modeCard<Icon: View, Preview: View>(
        value: Int,
        name: String,
        detail: String,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder preview: () -> Preview
    ) -> some View {
        let isSelected = presentation == value
        let isHovered = hoveredMode == value
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                presentation = value
            }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                preview()

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        icon()
                            .foregroundStyle(isSelected ? ink : muted)
                            .accessibilityHidden(true)

                        Text(name)
                            .font(.system(size: 15.5, weight: .semibold))
                            .foregroundStyle(ink)

                        Spacer()

                        ZStack {
                            Circle()
                                .fill(isSelected ? ink : Color.clear)
                                .frame(width: 18, height: 18)
                            Circle()
                                .strokeBorder(isSelected ? ink : Color.black.opacity(0.16), lineWidth: 1.25)
                                .frame(width: 18, height: 18)
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .accessibilityHidden(true)
                    }

                    Text(detail)
                        .font(.system(size: 12))
                        .lineSpacing(2)
                        .foregroundStyle(muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 34, alignment: .topLeading)
                }
                .padding(.horizontal, 2)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(cardSurface, in: shape)
            .overlay(
                shape.strokeBorder(
                    isSelected ? ink : Color.black.opacity(isHovered ? 0.14 : 0.06),
                    lineWidth: isSelected ? 1.5 : 1
                )
            )
            .shadow(
                color: Color.black.opacity(isSelected ? 0.09 : (isHovered ? 0.055 : 0.03)),
                radius: isSelected ? 14 : (isHovered ? 10 : 5),
                y: isSelected ? 6 : (isHovered ? 4 : 2)
            )
            .scaleEffect(isSelected ? 1.006 : (isHovered ? 1.003 : 1.0))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.16)) {
                hoveredMode = hovering ? value : (hoveredMode == value ? nil : hoveredMode)
            }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct OnboardingPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.84 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
