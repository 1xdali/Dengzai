import SwiftUI
import AppKit
import UniformTypeIdentifiers

private let titlebarSideInset: CGFloat = 18
private let titlebarIconSize: CGFloat = 18
private let contentSideInset: CGFloat = 20
private let noteSectionGap: CGFloat = 8

struct TitlebarIcon: View {
    let systemName: String
    var active = false
    var ink: Color = Color(red: 0.30, green: 0.26, blue: 0.20)
    var accent: Color? = nil
    var body: some View {
        PhosphorIcon(systemName == "gearshape" ? "gear" : systemName == "pin.fill" ? "push-pin-fill" : systemName.hasPrefix("pin") ? "push-pin" : systemName, size: titlebarIconSize)
            .font(.system(size: titlebarIconSize, weight: .medium))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle((accent ?? ink).opacity(active ? 0.95 : 0.78))
            .shadow(color: (accent ?? ink).opacity(active ? 0.35 : 0), radius: active ? 2.5 : 0)
            .frame(width: titlebarHit, height: titlebarHeight)
            .contentShape(Rectangle())
    }
}

/// 主按钮：底色取主题 accent，字色取按对比度算好的 onAccent，深浅主题都清晰。
struct PressedButton: ButtonStyle {
    @Environment(\.pixelPalette) private var pixel
    @Environment(\.blueprintPalette) private var blueprint
    @Environment(\.siliconePalette) private var silicone
    @Environment(\.shinchanPalette) private var shinchan
    @Environment(\.tigaPalette) private var tiga
    var heroSkin: HeroSkin? = nil
    var accent: Color
    var onAccent: Color
    /// ButtonStyle 读不到 disabled，由调用方传入，用来把按钮压暗
    var enabled = true

    func makeBody(configuration: Configuration) -> some View {
        let customSurface = silicone != nil || blueprint != nil || pixel != nil || shinchan != nil || tiga != nil || heroSkin != nil
        configuration.label
            .font(shinchan != nil ? ShinchanArtwork.font(14) : .system(size: 12, weight: .semibold, design: heroSkin == .wukong ? .serif : (heroSkin == .ironMan || heroSkin == .batman) ? .monospaced : tiga != nil ? .rounded : .default))
            // 明确指定 label 颜色，避免系统 disabled / ProgressView 冲掉主题字色
            .foregroundStyle(onAccent)
            .tint(onAccent)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 30)
            .background {
                if let silicone {
                    SiliconeSaveSurface(palette: silicone, pressed: configuration.isPressed)
                } else if let pixel {
                    PixelSaveSurface(palette: pixel, pressed: configuration.isPressed)
                } else if let blueprint {
                    BlueprintSaveSurface(palette: blueprint, pressed: configuration.isPressed)
                } else if let shinchan {
                    ShinchanSaveSurface(palette: shinchan, pressed: configuration.isPressed)
                } else if let tiga {
                    TigaSaveSurface(palette: tiga, pressed: configuration.isPressed)
                } else if let heroSkin {
                    HeroSaveSurface(
                        skin: heroSkin,
                        palette: heroSkin.palette(dark: accent == heroSkin.palette(dark: true).accent),
                        pressed: configuration.isPressed
                    )
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(accent.opacity(configuration.isPressed ? 0.86 : 1))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(onAccent.opacity(customSurface ? 0 : 0.16), lineWidth: 1)
                    .padding(0.5)
            )
            .shadow(color: accent.opacity(customSurface ? 0 : (enabled && !configuration.isPressed ? 0.22 : 0.06)), radius: configuration.isPressed ? 1 : 4, y: 1)
            .offset(y: configuration.isPressed ? 1 : 0)
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}

/// 次按钮：浅底描边，字色用正文墨色，和主按钮同高。
struct GhostButton: ButtonStyle {
    @Environment(\.siliconePalette) private var silicone
    var ink: Color
    var accent: Color
    var enabled = true
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11 : 12, weight: .semibold))
            .foregroundStyle(ink.opacity(configuration.isPressed ? 1 : 0.85))
            .tint(ink)
            .lineLimit(1)
            .padding(.horizontal, compact ? 9 : 12)
            .frame(minHeight: compact ? 28 : 30)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(ink.opacity(configuration.isPressed ? 0.12 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(ink.opacity(0.14), lineWidth: 0.8)
            )
            .modifier(SiliconeRelief(palette: silicone, pressed: configuration.isPressed))
            .offset(y: configuration.isPressed ? 1 : 0)
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}

struct NotebookView: View {
    @ObservedObject var store: NoteStore
    let modes: ModeState
    @ObservedObject private var plugins = PluginManager.shared
    var foreignExchange: ForeignExchangeStore? = nil
    @StateObject private var writingActivity = WritingActivity()
    @State private var confirmImportReset = false
    @AppStorage(CreationZenPreferences.storageKey) private var zenMode = false
    @State private var hoveredEdge: CreationChrome = []
    @State private var themePopoverOpen = false
    @ObservedObject private var chrome: CreationChromeState
    private let updateChrome: (CreationChrome) -> Void
    @ObservedObject var theme = ThemeStore.shared
    @ObservedObject private var languageStore = AppLanguageStore.shared
    @MainActor init(store: NoteStore, modes: ModeState, foreignExchange: ForeignExchangeStore? = nil,
                    theme: ThemeStore? = nil, chrome: CreationChromeState? = nil,
                    updateChrome: @escaping (CreationChrome) -> Void = { _ in }) {
        self.store = store; self.modes = modes
        self.chrome = chrome ?? CreationChromeState()
        self.updateChrome = updateChrome
        self.theme = theme ?? ThemeStore.shared
        self.foreignExchange = foreignExchange
    }
    var binding: (WritableKeyPath<Draft, String>) -> Binding<String> {
        { key in Binding(get: { store.draft[keyPath: key] }, set: {
            let current = store.draft[keyPath: key]
            let value = key == \.body ? ShortNotePolicy.constrain($0, current: current, maximum: ShortNotePolicy.limit) : $0
            guard current != value else { return }
            writingActivity.recordEdit()
            store.edit(key, value)
        }) }
    }
    private var palette: ThemePalette { theme.palette }
    var body: some View {
        let _ = languageStore.effective
        ZStack {
            palette.paper
            // 纯白/纯黑是平整纸面：不叠渐变与纸纹
            if palette.isPixel {
                PixelBackdrop(palette: palette)
            } else if palette.isBlueprint {
                BlueprintBackdrop(palette: palette)
            } else if palette.isSilicone {
                SiliconeBackdrop(palette: palette)
            } else if palette.isShinchan {
                ShinchanBackdrop(palette: palette, hue: theme.textureHueBucket)
            } else if palette.isTiga {
                TigaBackdrop(palette: palette)
            } else if let skin = palette.heroSkin {
                HeroBackdrop(
                    skin: skin,
                    palette: palette,
                    texture: .init(material: theme.material, amount: theme.grain, hue: theme.textureHueBucket, dark: palette.isDark)
                )
            } else if !palette.isFlat {
                LinearGradient(
                    colors: palette.stops.map { $0.opacity(0.38) } + [.clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                PaperGrainView(key: .init(
                    material: theme.material,
                    amount: theme.grain,
                    hue: theme.textureHueBucket,
                    dark: palette.isDark
                ))
                .equatable()
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 2) {
                    ModeJumpControl(ink: palette.ink, clock: {
                        NotchPreferences.shared.enabled = false; modes.showClock(store)
                    }, notch: {
                        NotchPreferences.shared.enabled = true; modes.showClock(store)
                    })
                    if plugins.isInstalled(.exchange), let foreignExchange {
                        ForeignExchangeCapsule(store: foreignExchange, palette: palette)
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(1)
                            .padding(.leading, 4)
                    }
                    Spacer(minLength: 4)
                        .frame(height: titlebarHeight)
                        .overlay {
                            if let skin = palette.heroSkin {
                                ViewThatFits(in: .horizontal) {
                                    switch skin {
                                    case .ironMan:
                                        IronManTitleEmblem(dark: palette.isDark)
                                    case .wukong:
                                        WukongTitleEmblem(dark: palette.isDark)
                                    case .batman:
                                        BatmanTitleEmblem(dark: palette.isDark)
                                    }
                                    Color.clear.frame(width: 0, height: 0)
                                }
                                .allowsHitTesting(false)
                            } else if palette.isShinchan || palette.isTiga {
                                GeometryReader { geo in
                                    if geo.size.width >= 56 {
                                        Group {
                                            if palette.isShinchan {
                                                ShinchanTitlePeek(dark: palette.isDark)
                                            } else {
                                                TigaTitlePeek(dark: palette.isDark)
                                            }
                                        }
                                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                                        .padding(.bottom, 1.5)
                                    }
                                }
                                .allowsHitTesting(false)
                            }
                        }
                    HStack(spacing: 2) {
                    Button {
                        store.pinned.toggle()
                        NotificationCenter.default.post(name: .pinNote, object: store.pinned)
                    } label: {
                        TitlebarIcon(systemName: store.pinned ? "pin.fill" : "pin", active: store.pinned, ink: palette.ink, accent: palette.accent)
                    }
                    .buttonStyle(SiliconeIconButtonStyle())

                    .accessibilityLabel(L("置顶"))
                    .accessibilityValue(store.pinned ? L("已置顶") : L("未置顶"))

                    ThemeOrbButton(theme: theme) { open in
                        themePopoverOpen = open
                        if zenMode { updateChrome(open ? .top : hoveredEdge) }
                    }

                    Button {
                        modes.openPreferences(.creation)
                    } label: {
                        TitlebarIcon(systemName: "gearshape", active: false, ink: palette.ink, accent: palette.accent)
                    }
                    .buttonStyle(SiliconeIconButtonStyle())

                    .accessibilityLabel(L("创作设置"))
                    .keyboardShortcut(",", modifiers: .command)
                    }
                    .background {
                        if palette.isSilicone {
                            SiliconeKeySurface(palette: palette, radius: 13)
                                .padding(.vertical, 7).padding(.horizontal, -4)
                        } else if palette.isPixel {
                            PixelControlSurface(palette: palette)
                                .padding(.vertical, 7).padding(.horizontal, -4)
                        } else if palette.isBlueprint {
                            BlueprintControlSurface(palette: palette)
                                .padding(.vertical, 7).padding(.horizontal, -4)
                        } else if palette.isShinchan {
                            ShinchanControlSurface(palette: palette, radius: 13)
                                .padding(.vertical, 7).padding(.horizontal, -4)
                        } else if palette.isTiga {
                            TigaControlSurface(palette: palette, radius: 13)
                                .padding(.vertical, 7).padding(.horizontal, -4)
                        } else if let skin = palette.heroSkin {
                            HeroControlSurface(skin: skin, palette: palette, radius: 13)
                                .padding(.vertical, 7).padding(.horizontal, -4)
                        }
                    }
                }
                .padding(.leading, contentSideInset)
                .padding(.trailing, titlebarSideInset)
                .frame(height: titlebarHeight, alignment: .center)
                .frame(height: chrome.insets.top, alignment: .top)
                .clipped()
                .opacity(chrome.insets.top > CreationChrome.foldedEdgeHeight ? 1 : 0)
                .accessibilityHidden(chrome.insets.top < titlebarHeight)
                .allowsHitTesting(chrome.insets.top == titlebarHeight)

                noteBody
                bottomFooterBar
                    .padding(.horizontal, contentSideInset)
                    .frame(height: CreationChrome.footerHeight, alignment: .top)
                    .frame(height: chrome.insets.bottom, alignment: .bottom)
                    .clipped()
                    .opacity(chrome.insets.bottom > CreationChrome.foldedEdgeHeight ? 1 : 0)
                    .accessibilityHidden(chrome.insets.bottom < CreationChrome.footerHeight)
                    .allowsHitTesting(chrome.insets.bottom == CreationChrome.footerHeight)
            }
        }
        .frame(minWidth: CreationChrome.minimumWidth, minHeight: chrome.insets.minimumHeight)
        .overlay {
            if theme.mono == .terminal { PhosphorScreenTexture().allowsHitTesting(false) }
        }
        .environment(\.siliconePalette, palette.isSilicone ? palette : nil)
        .environment(\.blueprintPalette, palette.isBlueprint ? palette : nil)
        .environment(\.pixelPalette, palette.isPixel ? palette : nil)
        .environment(\.shinchanPalette, palette.isShinchan ? palette : nil)
        .environment(\.tigaPalette, palette.isTiga ? palette : nil)
        .environment(\.heroPalette, palette.heroSkin != nil ? palette : nil)
        .overlay(
            ZenHoverSensor(enabled: zenMode, insets: chrome.insets) { edge in
                hoveredEdge = edge
                updateChrome(themePopoverOpen ? .top : edge)
            }
        )
        .overlay(EditorResizeEdges(minimumSize: chrome.insets.minimumSize))
        .preferredColorScheme(palette.isDark ? .dark : .light)
        .onChange(of: zenMode) { enabled in
            hoveredEdge = []
            updateChrome(enabled ? [] : .all)
        }
    }

    private var canSave: Bool {
        !store.busy && !store.loadFailed && store.draft.body.contains(where: { !$0.isWhitespace })
    }

    private var noteBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.showsTitle {
                TextField(L("笔记标题"), text: binding(\.title), prompt: Text(""), axis: .vertical)
                    .font(palette.isShinchan ? ShinchanArtwork.font(20) : .system(size: 18, weight: .medium, design: palette.heroSkin == .wukong ? .serif : (palette.heroSkin == .ironMan || palette.heroSkin == .batman) ? .monospaced : .rounded)).textFieldStyle(.plain)
                    .foregroundStyle(palette.ink)
                    .placeholder(store.titleIncludesDate ? Draft.titlePlaceholder(date: Date(), pattern: store.titleDateFormat) : L("起个标题（留空就用正文第一行）"),
                                 shown: store.draft.title.isEmpty, color: palette.muted, alignment: .topLeading).lineLimit(1...2).disabled(store.locked).accessibilityLabel(L("笔记标题"))
                    .padding(.bottom, 8)
            }
            ZStack(alignment: .topLeading) {
                PaperEditor(
                    text: binding(\.body),
                    editable: !store.locked,
                    mediaDirectory: store.disk.media,
                    inkColor: palette.nsInk,
                    highlightsFlomoTags: store.service == .flomo || store.service == .obsidian,
                    maximumLength: ShortNotePolicy.limit,
                    onImagePasted: {
                        store.flush()
                        store.message = LF("已插入图片，保存时会添加到 %@", store.destinationName)
                        store.isError = false
                    },
                    acceptsLocalImages: store.acceptsLocalImages,
                    onImageError: { message in store.message = message; store.isError = true }
                )
            }
            .frame(minHeight: 100)
            if store.showsLink {
                NoteLinkInput(text: binding(\.link), palette: palette, locked: store.locked)
                    .padding(.top, 8)
            }
            if store.isError || store.draft.awaitingConfirmation {
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.message).font(.system(size: 10.5)).foregroundStyle(store.isError ? palette.danger : palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if store.draft.appleImport != nil && !store.busy && store.draft.savedURL == nil {
                        Button(L("取消导入后恢复编辑")) { confirmImportReset = true }
                            .buttonStyle(.link).font(.system(size: 11))
                    }
                }.padding(.top, 8)
            }
        }
        .padding(.horizontal, contentSideInset)
        .padding(.vertical, noteSectionGap)
        .alert(L("确认没有导入这篇笔记？"), isPresented: $confirmImportReset) {
            Button(L("取消"), role: .cancel) {}
            Button(L("恢复编辑")) { store.clearPendingAfterVerification() }
        } message: { Text(L("请先在备忘录中取消导入，并确认目标文件夹和「导入的备忘录」中都没有这篇。")) }
        .task { await store.refreshTargetCapabilities() }
    }

    private var bottomFooterBar: some View {
        Group {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 4) {
                    NoteCompanion(palette: palette, writing: writingActivity.isWriting, colorMode: theme.companionColorMode)
                        .frame(width: 20, height: 20)
                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(LF("%d / 1000 字", store.draft.textCount))
                            .fontWeight((palette.isTiga || palette.heroSkin != nil) ? .medium : .regular)
                        if store.draft.textCount >= ShortNotePolicy.limit {
                            Text(LF("长内容请到 %@ 编辑", store.destinationName)).font(.system(size: 10))
                        } else if palette.isTiga || palette.heroSkin != nil {
                            CollabCapacityBar(palette: palette, count: store.draft.textCount, limit: ShortNotePolicy.limit)
                        }
                    }
                    .font(palette.isShinchan ? ShinchanArtwork.font(12.5) : .system(size: 11, design: (palette.heroSkin == .ironMan || palette.heroSkin == .batman) ? .monospaced : palette.heroSkin == .wukong ? .serif : palette.isTiga ? .rounded : .default))
                    .foregroundStyle(store.draft.textCount >= ShortNotePolicy.limit ? palette.danger : palette.muted)
                }.frame(height: 30, alignment: .center)
                Spacer(minLength: 0)
                Button { Task { await store.save() } } label: {
                    HStack(spacing: 5) {
                        if store.busy {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(palette.onAccent)
                        }
                        Text(store.busy ? L("收好中…") : store.draft.savedURL != nil ? L("完成保存") : store.draft.awaitingConfirmation ? L("确认结果") : L("收好"))
                        if !store.busy {
                            if palette.isTiga {
                                TigaDiamondGlyph(size: 10, color: palette.onAccent, glow: TigaColors.cyan)
                            } else if palette.heroSkin == .ironMan {
                                StarkArcGlyph(size: 11.5, color: palette.onAccent)
                            } else if palette.heroSkin == .wukong {
                                WukongCrestGlyph(size: 11, color: palette.onAccent)
                            } else if palette.heroSkin == .batman {
                                BatmanGlyph(width: 14, color: palette.onAccent)
                            } else {
                                PhosphorIcon("arrow-up-right", size: 12).font(.system(size: 12, weight: .semibold))
                            }
                        }
                    }
                }
                .buttonStyle(PressedButton(heroSkin: palette.heroSkin, accent: palette.accent, onAccent: palette.onAccent, enabled: canSave))

                    .accessibilityLabel(store.draft.awaitingConfirmation ? L("确认保存结果") : LF("保存到 %@", store.destinationName))
                    .disabled(!canSave).keyboardShortcut("s", modifiers: .command)
            }
        }
    }
}

/// A fixed-height single-line field: placeholder and AppKit field editor must
/// never compete with the flexible body editor for vertical space.
struct NoteLinkInput: View {
    @Binding var text: String
    var palette: ThemePalette
    var locked: Bool
    var body: some View {
        HStack(spacing: 7) {
            linkLeadIcon
            TextField(L("原文链接"), text: $text, prompt: Text(""))
                .textFieldStyle(.plain)
                .font(palette.isShinchan ? ShinchanArtwork.font(13.5) : .system(size: 12, design: (palette.heroSkin == .ironMan || palette.heroSkin == .batman) ? .monospaced : palette.heroSkin == .wukong ? .serif : palette.isTiga ? .rounded : .default))
                .foregroundStyle(palette.ink)
                .placeholder(L("贴一个链接…"), shown: text.isEmpty, color: palette.muted)
                .disabled(locked).accessibilityLabel(L("原文链接"))
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            if palette.isTiga {
                let shape = TigaPodShape(corner: 8)
                shape
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(hex: 0x131930), Color(hex: 0x1B2340)]
                                : [Color(hex: 0xF3F6FD), Color(hex: 0xFFFFFF)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        shape.inset(by: 0.9)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.black.opacity(palette.isDark ? 0.45 : 0.10),
                                        .clear,
                                        Color.white.opacity(palette.isDark ? 0.10 : 0.75)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1
                            )
                    )
            } else if palette.heroSkin == .ironMan {
                let shape = StarkArmorShape(chamfer: 6)
                shape
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(hex: 0x0E1826), Color(hex: 0x162438)]
                                : [Color(hex: 0xECF2F8), Color(hex: 0xFFFFFF)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        shape.inset(by: 0.9)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.black.opacity(palette.isDark ? 0.50 : 0.14),
                                        .clear,
                                        (palette.isDark ? HeroSkin.ironMan.display.opacity(0.24) : Color.white.opacity(0.85))
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1.0
                            )
                    )
            } else if palette.heroSkin == .wukong {
                let shape = WukongPlaqueShape(notch: 4)
                shape
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(hex: 0x221912), Color(hex: 0x1A130E)]
                                : [Color(hex: 0xFFFDF5), Color(hex: 0xF7E8C4)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            } else if palette.heroSkin == .batman {
                let shape = BatmanWingShape(bevel: 6.5)
                shape
                    .fill(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color(hex: 0x0E121A), Color(hex: 0x171D28)]
                                : [Color(hex: 0xECEFF5), Color(hex: 0xFFFFFF)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        shape.inset(by: 0.9)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.black.opacity(palette.isDark ? 0.56 : 0.14),
                                        .clear,
                                        (palette.isDark ? HeroSkin.batman.foil.opacity(0.22) : Color.white.opacity(0.82))
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 1.0
                            )
                    )
            } else if palette.isShinchan {
                SketchRect(radius: 8, roughness: 0.7, seed: 13, passes: 1)
                    .fill(palette.isDark ? Color(hex: 0x262E45) : Color(hex: 0xFFFDF5))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(palette.accent.opacity(0.07))
            }
        }
        .overlay {
            if palette.isPixel {
                PixelOutline().strokeBorder(palette.accent.opacity(0.32), lineWidth: 1)
            } else if palette.isShinchan {
                SketchRect(radius: 8, roughness: 0.7, seed: 13)
                    .stroke(
                        palette.isDark ? Color(hex: 0xFAF2E3).opacity(0.42) : ShinchanColors.ink.opacity(0.62),
                        style: StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round)
                    )
            } else if palette.isTiga {
                TigaPodShape(corner: 8)
                    .strokeBorder(
                        LinearGradient(
                            colors: palette.isDark
                                ? [TigaColors.cyan.opacity(0.55), TigaColors.gold.opacity(0.45), TigaColors.violet.opacity(0.45)]
                                : [TigaColors.gold.opacity(0.72), TigaColors.violet.opacity(0.36)],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        lineWidth: 1.05
                    )
            } else if palette.heroSkin == .ironMan {
                let hud = palette.isDark ? HeroSkin.ironMan.display : Color(hex: 0x167D9E)
                ZStack {
                    StarkArmorShape(chamfer: 6)
                        .strokeBorder(
                            LinearGradient(
                                colors: palette.isDark
                                    ? [HeroSkin.ironMan.display.opacity(0.55), HeroSkin.ironMan.foil.opacity(0.44)]
                                    : [Color(hex: 0xAF1B22).opacity(0.34), HeroSkin.ironMan.foil.opacity(0.78)],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            lineWidth: 1.05
                        )
                    // Crisp HUD corner targeting brackets
                    Canvas { context, size in
                        let w = size.width, h = size.height
                        var brackets = Path()
                        brackets.move(to: CGPoint(x: 4, y: 9)); brackets.addLine(to: CGPoint(x: 4, y: 4)); brackets.addLine(to: CGPoint(x: 11, y: 4))
                        brackets.move(to: CGPoint(x: w - 11, y: h - 4)); brackets.addLine(to: CGPoint(x: w - 4, y: h - 4)); brackets.addLine(to: CGPoint(x: w - 4, y: h - 9))
                        context.stroke(brackets, with: .color(hud.opacity(palette.isDark ? 0.55 : 0.40)), lineWidth: 0.9)
                    }
                    .allowsHitTesting(false)
                }
            } else if palette.heroSkin == .wukong {
                let gold = HeroSkin.wukong.foil
                let shape = WukongPlaqueShape(notch: 4)
                ZStack {
                    shape.strokeBorder(gold.opacity(palette.isDark ? 0.56 : 0.78), lineWidth: 1.05)
                    shape.inset(by: 2.0).strokeBorder(gold.opacity(palette.isDark ? 0.28 : 0.42), lineWidth: 0.6)
                    // Miniature golden scroll-roller caps flanking left & right ends
                    HStack {
                        scrollRollerCap(gold: gold)
                        Spacer()
                        scrollRollerCap(gold: gold)
                    }
                    .padding(.horizontal, 2)
                }
                .allowsHitTesting(false)
            } else if palette.heroSkin == .batman {
                let gold = HeroSkin.batman.foil
                ZStack {
                    BatmanWingShape(bevel: 6.5)
                        .strokeBorder(
                            LinearGradient(
                                colors: palette.isDark
                                    ? [gold.opacity(0.58), Color(hex: 0x6A7A92).opacity(0.42)]
                                    : [Color(hex: 0x1E2534).opacity(0.38), gold.opacity(0.80)],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            lineWidth: 1.05
                        )
                    Canvas { context, size in
                        let w = size.width, h = size.height
                        var ticks = Path()
                        ticks.move(to: CGPoint(x: 4.5, y: 9.5)); ticks.addLine(to: CGPoint(x: 4.5, y: 4.5)); ticks.addLine(to: CGPoint(x: 11.5, y: 4.5))
                        ticks.move(to: CGPoint(x: w - 11.5, y: h - 4.5)); ticks.addLine(to: CGPoint(x: w - 4.5, y: h - 4.5)); ticks.addLine(to: CGPoint(x: w - 4.5, y: h - 9.5))
                        context.stroke(ticks, with: .color(gold.opacity(palette.isDark ? 0.58 : 0.72)), lineWidth: 0.9)
                    }
                    .allowsHitTesting(false)
                }
            } else {
                RoundedRectangle(cornerRadius: 8).stroke(palette.accent.opacity(0.16), lineWidth: 0.7)
            }
        }
    }

    @ViewBuilder
    private var linkLeadIcon: some View {
        if palette.isTiga {
            ZStack {
                TigaPodShape(corner: 5)
                    .fill((palette.isDark ? TigaColors.cyan : TigaColors.violet).opacity(palette.isDark ? 0.16 : 0.10))
                    .overlay(
                        TigaPodShape(corner: 5)
                            .strokeBorder(TigaColors.gold.opacity(palette.isDark ? 0.45 : 0.60), lineWidth: 0.75)
                    )
                PhosphorIcon("link", size: 11.5)
                    .foregroundStyle(palette.isDark ? TigaColors.cyan : TigaColors.violet)
            }
            .frame(width: 18, height: 18)
        } else if palette.heroSkin == .ironMan {
            let hud = palette.isDark ? HeroSkin.ironMan.display : Color(hex: 0x167D9E)
            ZStack {
                StarkArmorShape(chamfer: 3.5)
                    .fill(hud.opacity(palette.isDark ? 0.16 : 0.10))
                    .overlay(StarkArmorShape(chamfer: 3.5).strokeBorder(hud.opacity(0.45), lineWidth: 0.75))
                PhosphorIcon("link", size: 11.5)
                    .foregroundStyle(hud)
            }
            .frame(width: 18, height: 18)
        } else if palette.heroSkin == .wukong {
            let tint = palette.isDark ? HeroSkin.wukong.foil : Color(hex: 0xA6231B)
            ZStack {
                WukongPlaqueShape(notch: 2.5)
                    .fill(HeroSkin.wukong.foil.opacity(palette.isDark ? 0.16 : 0.14))
                    .overlay(WukongPlaqueShape(notch: 2.5).strokeBorder(HeroSkin.wukong.foil.opacity(0.65), lineWidth: 0.75))
                PhosphorIcon("link", size: 11.5)
                    .foregroundStyle(tint)
            }
            .frame(width: 18, height: 18)
        } else if palette.heroSkin == .batman {
            let gold = HeroSkin.batman.foil
            ZStack {
                BatmanWingShape(bevel: 4)
                    .fill((palette.isDark ? gold : Color(hex: 0x1E2534)).opacity(palette.isDark ? 0.16 : 0.10))
                    .overlay(BatmanWingShape(bevel: 4).strokeBorder(gold.opacity(palette.isDark ? 0.65 : 0.85), lineWidth: 0.8))
                PhosphorIcon("link", size: 11.5)
                    .foregroundStyle(palette.isDark ? gold : Color(hex: 0x1E2534))
            }
            .frame(width: 18, height: 18)
        } else {
            PhosphorIcon("link", size: 14)
                .foregroundStyle(palette.muted.opacity(0.9))
        }
    }

    private func scrollRollerCap(gold: Color) -> some View {
        Capsule()
            .fill(
                LinearGradient(
                    colors: [Color(hex: 0xFFF3B2), gold, Color(hex: 0x8C5D12)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: 3, height: 18)
            .overlay(Capsule().stroke(Color(hex: 0x6E4208).opacity(0.45), lineWidth: 0.4))
    }
}

extension View {
    /// macOS 的 plain 输入框会把占位文字也染成 foregroundStyle 的墨色，看着像已填写；
    /// 改为空值时叠一层淡色文字，不挡点击。
    func placeholder(_ text: String, shown: Bool, color: Color, alignment: Alignment = .leading) -> some View {
        overlay(alignment: alignment) {
            if shown {
                Text(text)
                    .foregroundStyle(color.opacity(0.8))
                    .lineLimit(1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

extension Notification.Name { static let pinNote = Notification.Name("Dengzai.Pin") }

struct PhosphorScreenTexture: View {
    var body: some View {
        Canvas { context, size in
            var lines = Path()
            for y in stride(from: CGFloat(0), to: size.height, by: 3) {
                lines.move(to: CGPoint(x: 0, y: y)); lines.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(lines, with: .color(.black.opacity(0.16)), lineWidth: 1)
        }.accessibilityHidden(true)
    }
}
