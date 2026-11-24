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
            .frame(width: titlebarHit, height: titlebarHeight)
            .contentShape(Rectangle())
    }
}

/// 主按钮：底色取主题 accent，字色取按对比度算好的 onAccent，深浅主题都清晰。
struct PressedButton: ButtonStyle {
    @Environment(\.pixelPalette) private var pixel
    @Environment(\.blueprintPalette) private var blueprint
    @Environment(\.siliconePalette) private var silicone
    var accent: Color
    var onAccent: Color
    /// ButtonStyle 读不到 disabled，由调用方传入，用来把按钮压暗
    var enabled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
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
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(accent.opacity(configuration.isPressed ? 0.86 : 1))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(onAccent.opacity(silicone == nil && blueprint == nil && pixel == nil ? 0.16 : 0), lineWidth: 1)
                    .padding(0.5)
            )
            .shadow(color: accent.opacity(silicone == nil && blueprint == nil && pixel == nil ? (enabled && !configuration.isPressed ? 0.22 : 0.06) : 0), radius: configuration.isPressed ? 1 : 4, y: 1)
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
    @ObservedObject var theme = ThemeStore.shared
    @MainActor init(store: NoteStore, modes: ModeState, foreignExchange: ForeignExchangeStore? = nil, theme: ThemeStore? = nil) {
        self.store = store; self.modes = modes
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
        ZStack {
            palette.paper
            // 纯白/纯黑是平整纸面：不叠渐变与纸纹
            if palette.isPixel {
                PixelBackdrop(palette: palette)
            } else if palette.isBlueprint {
                BlueprintBackdrop(palette: palette)
            } else if palette.isSilicone {
                SiliconeBackdrop(palette: palette)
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
                    if plugins.installed.contains("exchange"), let foreignExchange {
                        ForeignExchangeCapsule(store: foreignExchange, palette: palette)
                            .padding(.leading, 4)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 2) {
                    Button {
                        store.pinned.toggle()
                        NotificationCenter.default.post(name: .pinNote, object: store.pinned)
                    } label: {
                        TitlebarIcon(systemName: store.pinned ? "pin.fill" : "pin", active: store.pinned, ink: palette.ink, accent: palette.accent)
                    }
                    .buttonStyle(SiliconeIconButtonStyle())

                    .accessibilityLabel("置顶")
                    .accessibilityValue(store.pinned ? "已置顶" : "未置顶")

                    ThemeOrbButton(theme: theme)

                    Button {
                        modes.openPreferences(.creation)
                    } label: {
                        TitlebarIcon(systemName: "gearshape", active: false, ink: palette.ink, accent: palette.accent)
                    }
                    .buttonStyle(SiliconeIconButtonStyle())

                    .accessibilityLabel("创作设置")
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
                        }
                    }
                }
                .padding(.leading, contentSideInset)
                .padding(.trailing, titlebarSideInset)
                .frame(height: titlebarHeight, alignment: .center)

                noteBody
            }
        }
        .frame(minWidth: 280, minHeight: 380)
        .overlay {
            if theme.mono == .terminal { PhosphorScreenTexture().allowsHitTesting(false) }
        }
        .environment(\.siliconePalette, palette.isSilicone ? palette : nil)
        .environment(\.blueprintPalette, palette.isBlueprint ? palette : nil)
        .environment(\.pixelPalette, palette.isPixel ? palette : nil)
        .overlay(EditorResizeEdges())
        .preferredColorScheme(palette.isDark ? .dark : .light)
    }

    private var canSave: Bool {
        !store.busy && !store.loadFailed && store.draft.body.contains(where: { !$0.isWhitespace })
    }

    private var noteBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.showsTitle {
                TextField("笔记标题", text: binding(\.title), prompt: Text(""), axis: .vertical)
                    .font(.system(size: 18, weight: .medium, design: .rounded)).textFieldStyle(.plain)
                    .foregroundStyle(palette.ink)
                    .placeholder(store.titleIncludesDate ? Draft.titlePlaceholder(date: Date(), pattern: store.titleDateFormat) : "起个标题（留空就用正文第一行）",
                                 shown: store.draft.title.isEmpty, color: palette.muted, alignment: .topLeading).lineLimit(1...2).disabled(store.locked).accessibilityLabel("笔记标题")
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
                        store.message = "已插入图片，保存时会添加到 \(store.destinationName)"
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
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 4) {
                    NoteCompanion(palette: palette, writing: writingActivity.isWriting, colorMode: theme.companionColorMode)
                        .frame(width: 20, height: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(store.draft.textCount) / 1000 字")
                        if store.draft.textCount >= ShortNotePolicy.limit {
                            Text("长内容请到 \(store.destinationName) 编辑").font(.system(size: 10))
                        }
                    }
                    .font(.system(size: 11))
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
                        Text(store.busy ? "收好中…" : store.draft.savedURL != nil ? "完成保存" : store.draft.awaitingConfirmation ? "确认结果" : "收好")
                        if !store.busy { PhosphorIcon("arrow-up-right", size: 12).font(.system(size: 12, weight: .semibold)) }
                    }
                }
                .buttonStyle(PressedButton(accent: palette.accent, onAccent: palette.onAccent, enabled: canSave))

                    .accessibilityLabel(store.draft.awaitingConfirmation ? "确认保存结果" : "保存到 \(store.destinationName)")
                    .disabled(!canSave).keyboardShortcut("s", modifiers: .command)
            }.padding(.top, noteSectionGap)
            if store.isError || store.draft.awaitingConfirmation {
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.message).font(.system(size: 10.5)).foregroundStyle(store.isError ? palette.danger : palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if store.draft.appleImport != nil && !store.busy && store.draft.savedURL == nil {
                        Button("取消导入后恢复编辑") { confirmImportReset = true }
                            .buttonStyle(.link).font(.system(size: 11))
                    }
                }.padding(.top, 8)
            }
        }
        .padding(.horizontal, contentSideInset)
        .padding(.top, noteSectionGap)
        .padding(.bottom, noteSectionGap * 2)
        .alert("确认没有导入这篇笔记？", isPresented: $confirmImportReset) {
            Button("取消", role: .cancel) {}
            Button("恢复编辑") { store.clearPendingAfterVerification() }
        } message: { Text("请先在备忘录中取消导入，并确认目标文件夹和「导入的备忘录」中都没有这篇。") }
        .task { await store.refreshTargetCapabilities() }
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
            PhosphorIcon("link", size: 14)
                .foregroundStyle(palette.muted.opacity(0.9))
            TextField("原文链接", text: $text, prompt: Text(""))
                .textFieldStyle(.plain).font(.system(size: 12))
                .foregroundStyle(palette.ink)
                .placeholder("贴一个链接…", shown: text.isEmpty, color: palette.muted)
                .disabled(locked).accessibilityLabel("原文链接")
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .fixedSize(horizontal: false, vertical: true)
        .background(palette.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            if palette.isPixel {
                PixelOutline().strokeBorder(palette.accent.opacity(0.32), lineWidth: 1)
            } else {
                RoundedRectangle(cornerRadius: 8).stroke(palette.accent.opacity(0.16), lineWidth: 0.7)
            }
        }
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
