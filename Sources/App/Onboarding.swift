import AppKit
import SwiftUI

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
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 568),
                             styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        panel.title = L("欢迎使用灯仔")
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.titlebarSeparatorStyle = .none
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: OnboardingView(initialPresentation: initialPresentation) { [weak self] choice in
            guard let self, let window = self.window else { return }
            if let choice { self.choose(choice) }
            window.close()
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

    func windowWillClose(_ notification: Notification) {
        defaults.set(true, forKey: Self.completionKey)
        if let languageObserver { NotificationCenter.default.removeObserver(languageObserver) }
        languageObserver = nil
        window?.delegate = nil
        window = nil
        finish()
    }
}

private enum StartingMode: Int, CaseIterable {
    case companion, clock, write

    var name: String {
        switch self {
        case .companion: return L("陪伴")
        case .clock: return L("时钟")
        case .write: return L("创作")
        }
    }

    var detail: String {
        switch self {
        case .companion: return L("在屏幕顶部看时间、切歌、查行情")
        case .clock: return L("在桌面放一台能换表盘的小钟")
        case .write: return L("随手记下想法，存进常用的笔记应用")
        }
    }

    var tip: String {
        switch self {
        case .companion: return L("想记点什么？点顶部的铅笔就能写。")
        case .clock: return L("拉一下时钟左侧的摇杆，随机换个表盘。")
        case .write: return L("写到一半也能离开，草稿会自动保存在本机。")
        }
    }
}

private struct OnboardingView: View {
    @ObservedObject private var language = AppLanguageStore.shared
    @ObservedObject private var login = LaunchAtLoginStore.shared
    @ObservedObject private var presence = AppPresenceStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var configuring = false
    @State private var mode: StartingMode
    @State private var hovered: StartingMode?
    @State private var drag: CGFloat = 0
    let done: (Int?) -> Void

    private static let logo = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        .flatMap { NSImage(contentsOf: $0) } ?? NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    private var dark: Bool { scheme == .dark }
    private var ink: Color { Color(hex: dark ? 0xF5F1E8 : 0x1C302A) }
    private var paper: Color { Color(hex: dark ? 0x242321 : 0xF5F3ED) }
    private var movement: Animation? { reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.88) }
    private var keyWidth: CGFloat { language.effective == .english ? 140 : 108 }

    init(initialPresentation: Int, done: @escaping (Int?) -> Void) {
        _mode = State(initialValue: StartingMode(rawValue: initialPresentation) ?? .clock)
        self.done = done
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Text(configuring ? L("启动设置") : L("从哪个界面开始？"))
                .font(language.effective == .english ? .system(size: 32, design: .serif) : .custom("Songti SC", size: 32))
                .id(configuring).transition(.opacity)
                .frame(height: 48).accessibilityAddTraits(.isHeader)
            OnboardingObject(position: position)
                .scaleEffect(configuring ? 0.56 : 1)
                .frame(maxWidth: .infinity).frame(height: configuring ? 144 : 252)
                .mask {
                    LinearGradient(stops: [.init(color: .clear, location: 0.07), .init(color: .black, location: 0.17),
                                           .init(color: .black, location: 0.83), .init(color: .clear, location: 0.93)],
                                   startPoint: .leading, endPoint: .trailing)
                }
                .accessibilityHidden(true)
                .overlay {
                    if !configuring {
                        PreviewDragSurface { distance in
                            drag = min(OnboardingObject.stride, max(-OnboardingObject.stride, distance))
                        } finish: { distance in
                            let direction = distance < 0 ? 1 : -1
                            select(abs(distance) > 64 ? StartingMode(rawValue: mode.rawValue + direction) : nil)
                        }.frame(width: 528, height: 208).accessibilityHidden(true)
                        HStack {
                            arrow(-1)
                            Spacer()
                            arrow(1)
                        }.padding(.horizontal, 52)
                    }
                }
            if configuring {
                Text(mode.tip).font(.system(size: 14)).foregroundStyle(ink.opacity(0.75))
                settings.id(language.effective).padding(.top, 16)
            } else {
                modeSwitch
                Text(mode.detail).font(.system(size: 15)).foregroundStyle(ink.opacity(0.75))
                    .id(mode).transition(.opacity)
                    .padding(.top, 16)
            }
            Spacer(minLength: 0)
            navigation
        }
        .foregroundStyle(ink)
        .background { DaylightBackdrop(dark: dark) }.ignoresSafeArea()
    }

    private var position: CGFloat {
        let current = CGFloat(mode.rawValue)
        guard !reduceMotion else { return current }
        let proposed = current - drag / OnboardingObject.stride
        let bounded = min(CGFloat(StartingMode.allCases.count - 1), max(0, proposed))
        let excess = proposed - bounded
        return bounded + excess / (3 + 9 * abs(excess))
    }

    private func select(_ next: StartingMode?) {
        withAnimation(movement) {
            drag = 0
            if let next { mode = next }
        }
    }

    private func arrow(_ direction: Int) -> some View {
        let destination = StartingMode(rawValue: mode.rawValue + direction)
        return Button { select(destination) } label: {
            Image(systemName: direction < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 16, weight: .medium)).frame(width: 44, height: 44).contentShape(Circle())
        }.buttonStyle(PreviewArrowStyle()).keyboardShortcut(direction < 0 ? .leftArrow : .rightArrow, modifiers: [])
            .accessibilityLabel(direction < 0 ? L("上一个界面") : L("下一个界面"))
            .accessibilityValue(destination?.name ?? "").accessibilityHidden(destination == nil)
            .disabled(destination == nil).opacity(destination == nil ? 0 : 1)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(nsImage: Self.logo).resizable().frame(width: 32, height: 32).accessibilityHidden(true)
            Text(L("灯仔")).font(.system(size: 15, weight: .medium))
        }.frame(maxWidth: .infinity).frame(height: 64)
            .overlay(alignment: .trailing) {
                Menu {
                    Picker(L("切换语言"), selection: $language.selection) {
                        ForEach(AppLanguage.allCases) { Text($0.menuTitle).tag($0) }
                    }.pickerStyle(.inline)
                } label: {
                    Label(language.effective.menuTitle, systemImage: "globe")
                }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel(L("切换语言"))
                    .foregroundStyle(ink.opacity(0.7)).padding(.trailing, 24)
            }
    }

    private var modeSwitch: some View {
        let track = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return HStack(spacing: 0) {
            ForEach(StartingMode.allCases, id: \.self) { option in
                let selected = option == mode
                Button { select(option) } label: {
                    HStack(spacing: 8) {
                        Group {
                            switch option {
                            case .companion: NotchModeIcon(size: 18)
                            case .clock: FloatingClockIcon(size: 16)
                            case .write: PhosphorIcon("pencil-simple", size: 16)
                            }
                        }.frame(width: 20).accessibilityHidden(true)
                        Text(option.name).font(.system(size: 14, weight: .medium))
                    }.foregroundStyle(ink.opacity(hovered == option ? 1 : 1 - 0.34 * min(1, abs(position - CGFloat(option.rawValue)))))
                        .frame(width: keyWidth, height: 40).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(option.name).accessibilityHint(option.detail)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .onHover { inside in
                        if inside { hovered = option } else if hovered == option { hovered = nil }
                    }
            }
        }.background(alignment: .leading) {
            let key = RoundedRectangle(cornerRadius: 12, style: .continuous)
            key.fill(LinearGradient(colors: dark ? [Color(hex: 0x565451), Color(hex: 0x41403E)] : [.white, Color(hex: 0xF4F2EC)],
                                    startPoint: .top, endPoint: .bottom))
                .overlay(key.strokeBorder(.white.opacity(dark ? 0.16 : 0.8), lineWidth: 0.75))
                .overlay(alignment: .bottom) {
                    Capsule().fill(Color(hex: 0xE8642F)).frame(width: 14, height: 3).padding(.bottom, 3)
                }
                .shadow(color: .black.opacity(0.22), radius: 0.75, y: 1)
                .shadow(color: .black.opacity(0.12), radius: 3, y: 2)
                .frame(width: keyWidth).offset(x: keyWidth * min(2, max(0, position)))
        }.padding(4)
            .background(track.fill(.black.opacity(dark ? 0.26 : 0.065).shadow(.inner(color: .black.opacity(0.13), radius: 2, y: 1))))
            .overlay(track.strokeBorder(.black.opacity(0.06), lineWidth: 0.75))
    }

    private var settings: some View {
        VStack(spacing: 0) {
            HStack {
                Label(L("登录时启动"), systemImage: "power").labelStyle(SettingLabelStyle())
                Spacer()
                Toggle(L("登录时启动"), isOn: Binding(get: { login.state.requested }, set: { enabled in
                    Task { await login.setEnabled(enabled) }
                })).labelsHidden().toggleStyle(.switch).disabled(login.busy)
            }.frame(height: 52)
            Divider()
            HStack {
                Label(L("显示位置"), systemImage: "macwindow").labelStyle(SettingLabelStyle())
                Spacer()
                Picker(L("显示位置"), selection: $presence.mode) {
                    ForEach(AppPresence.allCases) { Text($0.title).tag($0) }
                }.labelsHidden().fixedSize()
            }.frame(height: 52)
            Group {
                if let message = login.message {
                    Text(message)
                } else if login.state == .requiresApproval {
                    Button(L("系统尚未启用，请在登录项中检查。")) { login.openSettings() }.buttonStyle(.link)
                } else {
                    Text(L("以后可以在「设置 → 通用」里更改。"))
                }
            }.font(.callout).foregroundStyle(ink.opacity(0.68)).padding(.top, 8)
        }.frame(width: 376).font(.system(size: 14))
    }

    private var navigation: some View {
        HStack {
            Button {
                if configuring { withAnimation(movement) { configuring = false } } else { done(nil) }
            } label: {
                Text(configuring ? L("上一步") : L("跳过")).frame(minWidth: 64, minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(NavigationPressStyle()).foregroundStyle(ink.opacity(0.7))
            Spacer()
            Button {
                if configuring { done(mode.rawValue) } else { withAnimation(movement) { configuring = true } }
            } label: {
                HStack(spacing: 8) {
                    Text(configuring ? L("开启灯仔") : L("继续")).font(.system(size: 14, weight: .medium))
                    Image(systemName: "arrow.right").accessibilityHidden(true)
                }.padding(.horizontal, 24).frame(minWidth: 120, minHeight: 44)
                    .foregroundStyle(paper).background(ink, in: Capsule()).contentShape(Capsule())
            }.buttonStyle(NavigationPressStyle()).keyboardShortcut(.defaultAction)
        }.padding(.horizontal, 32).padding(.bottom, 28)
    }
}

struct FilmGrain: View {
    @Environment(\.displayScale) private var displayScale

    private static let grain: CGImage? = {
        let side = 512
        var seed: UInt64 = 0xDB4319
        var samples = [UInt8](repeating: 0, count: side * side)
        for index in samples.indices {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            samples[index] = UInt8(seed >> 56)
        }
        guard let provider = CGDataProvider(data: Data(samples) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side,
                       space: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2) ?? CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: [], provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }()

    var body: some View {
        if let grain = Self.grain {
            Rectangle().fill(ImagePaint(image: Image(decorative: grain, scale: displayScale).interpolation(.none)))
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

struct DaylightBackdrop: View {
    let dark: Bool
    var body: some View {
        ZStack {
            LinearGradient(stops: [
                .init(color: Color(hex: dark ? 0x172A36 : 0xB9D9F2), location: 0),
                .init(color: Color(hex: dark ? 0x222B30 : 0xDAEBF3), location: 0.38),
                .init(color: Color(hex: dark ? 0x201F1E : 0xFFFCF3), location: 0.76)
            ], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(hex: dark ? 0x594736 : 0xFFF7D6), .clear],
                           center: UnitPoint(x: 0.9, y: 0.04), startRadius: 16, endRadius: 364)
                .opacity(dark ? 0.54 : 0.96)
            FilmGrain().opacity(dark ? 0.075 : 0.12)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct SettingLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.icon.frame(width: 20).opacity(0.68)
            configuration.title
        }
    }
}

private struct PreviewArrowStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(hovering ? 1 : 0.55)
            .background(Circle().fill(.primary.opacity(configuration.isPressed ? 0.12 : hovering ? 0.07 : 0.035)).padding(4))
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

private struct NavigationPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : hovering ? 0.86 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct PreviewDragSurface: NSViewRepresentable {
    let update: (CGFloat) -> Void
    let finish: (CGFloat) -> Void

    func makeNSView(context: Context) -> Surface { Surface() }

    func updateNSView(_ view: Surface, context: Context) {
        view.handlers = self
    }

    final class Surface: NSView {
        var handlers: PreviewDragSurface?
        private var start: NSPoint = .zero
        private var tracking = false

        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: tracking ? .closedHand : .openHand)
        }
        override func mouseDown(with event: NSEvent) {
            start = event.locationInWindow
            tracking = true
            window?.invalidateCursorRects(for: self)
        }
        override func mouseDragged(with event: NSEvent) {
            guard tracking else { return }
            handlers?.update(event.locationInWindow.x - start.x)
        }
        override func mouseUp(with event: NSEvent) {
            guard tracking else { return }
            tracking = false
            window?.invalidateCursorRects(for: self)
            let horizontal = event.locationInWindow.x - start.x
            let vertical = event.locationInWindow.y - start.y
            handlers?.finish(abs(horizontal) > abs(vertical) ? horizontal : 0)
        }
    }
}

private struct OnboardingObject: View, Animatable {
    static let stride: CGFloat = 448
    var position: CGFloat
    var animatableData: CGFloat {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        ZStack {
            ForEach(StartingMode.allCases, id: \.self) { option in
                let distance = CGFloat(option.rawValue) - position
                let visibility = max(0, 1 - abs(distance))
                Group {
                    switch option {
                    case .companion: display
                    case .clock: ClockThemeThumbnail(theme: clockThemes[0]).frame(width: 396)
                    case .write: note
                    }
                }.compositingGroup()
                    .shadow(color: .black.opacity(option == .companion ? 0 : 0.2), radius: 1.5, y: 2)
                    .shadow(color: .black.opacity(option == .companion ? 0 : 0.13), radius: 6, x: 2, y: 6)
                    .shadow(color: .black.opacity(option == .companion ? 0 : 0.13), radius: 18, x: 10, y: 15)
                    .scaleEffect(0.84 + visibility * 0.16)
                    .offset(x: distance * Self.stride)
                    .opacity(min(1, visibility * 1.75))
            }
        }.frame(width: 544, height: 216)
    }

    private var display: some View {
        let bezel = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return ZStack(alignment: .top) {
            LinearGradient(colors: [Color(hex: 0xFBD9A6), Color(hex: 0xE78353), Color(hex: 0x963D36)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay {
                    ForEach(0..<5) { index in
                        Ellipse().fill(LinearGradient(colors: [Color(hex: 0xFFCF8C), Color(hex: 0xBB5534), Color(hex: 0x631F33)],
                                                      startPoint: .top, endPoint: .bottom))
                            .frame(width: 660, height: 204).rotationEffect(.degrees(-18))
                            .offset(x: CGFloat(index * 26), y: CGFloat(72 + index * 16))
                    }
                }
            HStack(spacing: 8) {
                Image(systemName: "apple.logo")
                Spacer()
                Image(systemName: "wifi")
                Image(systemName: "battery.100")
            }.font(.system(size: 11)).foregroundStyle(.black.opacity(0.8))
                .padding(.horizontal, 16).frame(height: 28).background(.white.opacity(0.44))
            HStack(spacing: 12) {
                ForEach([CompanionItem.musicControls, .time, .write, .settings], id: \.self) { item in
                    CompanionSampleItem(item: item, context: .bar, asset: .btc, provider: .appleMusic, style: .braunCharcoal)
                }
            }.foregroundStyle(.white).padding(.horizontal, 24).frame(height: 40).companionSilhouette(style: .braunCharcoal)
                .scaleEffect(1.18, anchor: .top).shadow(color: .black.opacity(0.2), radius: 6, y: 4)
        }.frame(width: 484, height: 184).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(8).background(Color(hex: 0x171717), in: bezel)
            .overlay(bezel.strokeBorder(Color(hex: 0x777573), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.18), radius: 10, x: 4, y: 8)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.36), .init(color: .clear, location: 0.90)],
                                 startPoint: .top, endPoint: .bottom))
            .offset(y: 16)
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                FloatingClockIcon(size: 16)
                NotchModeIcon(size: 18)
                Spacer()
                PhosphorIcon("push-pin", size: 15)
                PhosphorIcon("gear", size: 15)
            }.opacity(0.65)
            Text(L("今天的一个想法")).font(.system(size: 19, weight: .medium))
            Text(L("下班后，走那条能看见日落的路。"))
                .font(.system(size: 15)).lineSpacing(4).frame(height: 48, alignment: .top)
            HStack {
                NoteCompanion(palette: ClockPaperMaterial.palette, writing: false).frame(width: 24, height: 24)
                Spacer()
                HStack(spacing: 4) {
                    Text(L("收好"))
                    Image(systemName: "arrow.up.right")
                }.font(.callout.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 6)
                    .foregroundStyle(.white).background(Color(hex: 0x463B31), in: RoundedRectangle(cornerRadius: 8))
            }
        }.padding(20).frame(width: 336).foregroundStyle(Color(hex: 0x40372E))
            .background { ClockPaperCabinet() }
    }
}
