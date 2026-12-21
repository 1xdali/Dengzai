import SwiftUI
import AppKit
import UniformTypeIdentifiers
private let titlebarSideInset: CGFloat = 20
private let titlebarIconSize: CGFloat = 18
private let contentSideInset: CGFloat = 22
private let noteSectionGap: CGFloat = 8
struct TitlebarIcon: View { let systemName: String
    var active = false
    var ink: Color = Color(red: 0.30, green: 0.26, blue: 0.20)
    var accent: Color? = nil
    var body: some View { Group {
            if systemName == "tablecells" { CompanionNotionFormGlyph(size: titlebarIconSize - 2) }
            else { PhosphorIcon(systemName == "gearshape" ? "gear" : systemName == "pin.fill" ? "push-pin-fill" : systemName.hasPrefix("pin") ? "push-pin" : systemName, size: titlebarIconSize)
                .font(.system(size: titlebarIconSize, weight: .medium)) }
        }.symbolRenderingMode(.monochrome).foregroundStyle((accent ?? ink).opacity(active ? 0.95 : 0.78))
            .shadow(color: (accent ?? ink).opacity(active ? 0.35 : 0), radius: active ? 2.5 : 0).frame(width: titlebarHit, height: titlebarHeight).contentShape(Rectangle()) } }
struct NotebookView: View {
    @ObservedObject var store: NoteStore
    @ObservedObject var modes: ModeState
    @ObservedObject private var formStore = NotionFormStore.shared
    var openNotionForm: (() -> Void)? = nil
    var openCardToaster: (() -> Void)? = nil
    @StateObject private var writingActivity = WritingActivity()
    @State private var confirmImportReset = false
    @State private var draggingImage = false
    @AppStorage(CreationZenPreferences.storageKey) private var zenMode = false
    @State private var hoveredEdge: CreationChrome = []
    @State private var hoveringTopBar = false
    @State private var hoveringSettings = false
    @State private var hoveringSaveButton = false
    @State private var themePopoverOpen = false
    @State private var justSaved = false
    @State private var saveResetTask: Task<Void, Never>?
    @State private var formPane: NotionFormSubPane = .write
    @State private var tableNotesExpanded = true
    @State private var showSubmissionResolution = false
    @State private var showPropertiesShell = false
    @State private var showPropertyRows = false
    @State private var morphTask: Task<Void, Never>?
    @FocusState private var titleFocused: Bool
    @State private var titleTabMonitor: Any?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var chrome: CreationChromeState
    private let updateChrome: (CreationChrome) -> Void
    @ObservedObject var theme = ThemeStore.shared
    @ObservedObject private var languageStore = AppLanguageStore.shared
    private var isTableMode: Bool { modes.creationSubmode == .table }
    private var topChromeProgress: CGFloat { max(0, min(1, (chrome.insets.top - CreationChrome.foldedEdgeHeight) / max(1, titlebarHeight - CreationChrome.foldedEdgeHeight))) }
    private var bottomChromeProgress: CGFloat { max(0, min(1, (chrome.insets.bottom - CreationChrome.foldedEdgeHeight) / max(1, CreationChrome.footerHeight - CreationChrome.foldedEdgeHeight))) }
    private var ambientDim: Bool { !zenMode && writingActivity.isWriting && !themePopoverOpen && !store.busy && !formStore.submitting && !justSaved }
    @MainActor init(store: NoteStore, modes: ModeState, theme: ThemeStore? = nil, chrome: CreationChromeState? = nil, updateChrome: @escaping (CreationChrome) -> Void = { _ in }, openNotionForm: (() -> Void)? = nil, openCardToaster: (() -> Void)? = nil) {
        self.store = store; self.modes = modes
        self.chrome = chrome ?? CreationChromeState()
        self.updateChrome = updateChrome
        self.theme = theme ?? ThemeStore.shared
        self.openNotionForm = openNotionForm
        self.openCardToaster = openCardToaster }
    var binding: (WritableKeyPath<Draft, String>) -> Binding<String> { { key in Binding(get: { store.draft[keyPath: key] }, set: { let current = store.draft[keyPath: key]
            let value = key == \.body ? ShortNotePolicy.constrain($0, current: current, maximum: ShortNotePolicy.limit) : $0
            guard current != value else { return }
            writingActivity.recordEdit()
            store.edit(key, value) }) } }
    private var palette: ThemePalette { theme.palette }
    var body: some View { let _ = languageStore.effective
        ZStack {
            CreationBackdropView(palette: palette, material: theme.material, grain: theme.grain, textureHueBucket: theme.textureHueBucket)
            VStack(alignment: .leading, spacing: 0) { HStack(spacing: 2) { HStack(spacing: 6) {
                        CreationSubmodeButton(submode: modes.creationSubmode, ink: palette.ink) {
                            withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84)) {
                                modes.toggleCreationSubmode()
                            }
                        }
                        ModeJumpControl(ink: palette.ink, clock: { NotchPreferences.shared.enabled = false; modes.showClock(store)
                        }, notch: { NotchPreferences.shared.enabled = true; modes.showClock(store) })
                    }
                    Spacer(minLength: 4).frame(height: titlebarHeight).overlay { CreationTitlebarEmblemView(palette: palette) }
                    HStack(spacing: 2) {
                    CardToasterTitlebarButton(ink: palette.ink, accent: palette.accent) {
                        if let openCardToaster { openCardToaster() } else { CardToasterWindow.shared.toggle() }
                    }
                    ThemeOrbButton(theme: theme) { open in
                        themePopoverOpen = open
                        if zenMode { updateChrome(open ? .top : hoveredEdge) } }
                    Button { modes.openPreferences(.creation)
                    } label: {
                        TitlebarIcon(systemName: "gearshape", active: false, ink: palette.ink, accent: palette.accent)
                            .rotationEffect(.degrees(hoveringSettings && !reduceMotion ? 28 : 0))
                            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72), value: hoveringSettings)
                    }.buttonStyle(SiliconeIconButtonStyle()).onHover { hoveringSettings = $0 }.accessibilityLabel(L("创作设置")).keyboardShortcut(",", modifiers: .command)
                    }.background { if palette.isSilicone { SiliconeKeySurface(palette: palette, radius: 13).padding(.vertical, 7).padding(.horizontal, -4)
                        } else if palette.isPixel { PixelControlSurface(palette: palette).padding(.vertical, 7).padding(.horizontal, -4)
                        } else if palette.isBlueprint { BlueprintControlSurface(palette: palette).padding(.vertical, 7).padding(.horizontal, -4)
                        } else if palette.isShinchan { ShinchanControlSurface(palette: palette, radius: 13).padding(.vertical, 7).padding(.horizontal, -4)
                        } else if palette.isTiga { TigaControlSurface(palette: palette, radius: 13).padding(.vertical, 7).padding(.horizontal, -4)
                        } else if let skin = palette.heroSkin { HeroControlSurface(skin: skin, palette: palette, radius: 13).padding(.vertical, 7).padding(.horizontal, -4)
                        } else { Capsule().fill(palette.ink.opacity(0.055)).overlay(Capsule().strokeBorder(palette.ink.opacity(0.06), lineWidth: 0.5)).padding(.vertical, 7).padding(.horizontal, -4) } }
                }.padding(.leading, contentSideInset).padding(.trailing, titlebarSideInset).frame(height: titlebarHeight, alignment: .center)
                .offset(y: (1 - topChromeProgress) * -4)
                .frame(height: chrome.insets.top, alignment: .top).clipped()
                .opacity(Double(topChromeProgress) * ((ambientDim && !hoveringTopBar) ? 0.36 : 1))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.30), value: ambientDim && !hoveringTopBar)
                .onHover { hoveringTopBar = $0 }
                .accessibilityHidden(chrome.insets.top < titlebarHeight).allowsHitTesting(chrome.insets.top == titlebarHeight)
                unifiedContentBody
                    .overlay(alignment: .bottomTrailing) {
                        if justSaved && !reduceMotion && (isTableMode ? !formStore.hasAnyInput : store.draft.body.isEmpty) {
                            Image(systemName: "doc.badge.checkmark").font(.system(size: 22))
                                .foregroundStyle(palette.accent).padding(.trailing, 40).padding(.bottom, 8)
                                .transition(.asymmetric(insertion: .offset(y: -22).combined(with: .opacity), removal: .scale(scale: 0.5).combined(with: .opacity)))
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                if isTableMode || showPropertiesShell {
                    NotionFormStatusBanner(store: formStore, palette: palette, showResolution: $showSubmissionResolution)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 4)
                        .animation(.easeOut(duration: 0.2), value: formStore.statusMessage)
                }
                if !isTableMode || (formStore.hasToken && formPane == .write) {
                    bottomFooterBar.padding(.horizontal, contentSideInset).frame(height: CreationChrome.footerHeight, alignment: .top)
                        .offset(y: (1 - bottomChromeProgress) * 4)
                        .frame(height: chrome.insets.bottom, alignment: .bottom).clipped()
                        .opacity(Double(bottomChromeProgress))
                        .accessibilityHidden(chrome.insets.bottom < CreationChrome.footerHeight).allowsHitTesting(chrome.insets.bottom == CreationChrome.footerHeight)
                } }
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        }.frame(minWidth: CreationChrome.minimumWidth, maxWidth: .infinity, minHeight: chrome.insets.minimumHeight, maxHeight: .infinity).overlay { if theme.mono == .terminal { PhosphorScreenTexture().allowsHitTesting(false) }
        }.environment(\.siliconePalette, palette.isSilicone ? palette : nil).environment(\.blueprintPalette, palette.isBlueprint ? palette : nil)
        .environment(\.pixelPalette, palette.isPixel ? palette : nil).environment(\.shinchanPalette, palette.isShinchan ? palette : nil)
        .environment(\.tigaPalette, palette.isTiga ? palette : nil).environment(\.heroPalette, palette.heroSkin != nil ? palette : nil).overlay(ZenHoverSensor(enabled: zenMode, insets: chrome.insets) { edge in
                hoveredEdge = edge
                updateChrome(themePopoverOpen ? .top : edge)
            }).overlay(EditorResizeEdges(minimumSize: chrome.insets.minimumSize)).preferredColorScheme(palette.isDark ? .dark : .light).onChange(of: zenMode) { enabled in
            hoveredEdge = []
            updateChrome(enabled ? [] : .all)
        }.onAppear {
            installTitleTabMonitor()
            if isTableMode {
                formStore.onAppear()
                showPropertiesShell = true
                showPropertyRows = true
            }
        }.onDisappear {
            removeTitleTabMonitor()
        }.onChange(of: modes.creationSubmode) { next in
            runSubmodeChoreography(to: next)
        }.onChange(of: store.savedPulseCount) { _ in
            triggerSavedPulse()
        }.onChange(of: formStore.savedPulseCount) { _ in
            triggerSavedPulse()
        }.onReceive(NotificationCenter.default.publisher(for: .saveTableEntry)) { _ in
            if isTableMode { Task { await submitTableEntry() } }
        }.onExitCommand {
            if isTableMode && formPane != .write {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) { formPane = .write }
            }
        }.confirmationDialog(L("请先在 Notion 核对目标表格"), isPresented: $showSubmissionResolution) {
            Button(L("已写入，清空表单"), role: .destructive) { formStore.resolvePendingSubmission(keepDraft: false) }
            Button(L("确认未写入，保留表单")) { formStore.resolvePendingSubmission(keepDraft: true) }
            Button(L("取消"), role: .cancel) {}
        } message: {
            Text(L("如果已经找到对应页面，请勿再次提交。"))
        } }
    private var titleFont: Font {
        palette.isShinchan ? ShinchanArtwork.font(20) : .system(size: 19, weight: .semibold, design: palette.heroSkin == .wukong ? .serif : (palette.heroSkin == .ironMan || palette.heroSkin == .batman) ? .monospaced : .rounded)
    }
    private var canSave: Bool { !store.busy && !store.loadFailed && store.draft.body.contains(where: { !$0.isWhitespace }) }
    private var counterColor: Color {
        if store.draft.textCount >= ShortNotePolicy.limit { return palette.danger }
        if store.draft.textCount >= Int(Double(ShortNotePolicy.limit) * 0.85) { return Color(hex: 0xD97724) }
        return palette.muted
    }
    private var tableBodyHeight: CGFloat {
        let lines = max(3, formStore.bodyMarkdown.components(separatedBy: .newlines).count + 1)
        return max(78, CGFloat(lines) * 25 + 16)
    }
    private var tableBodyBinding: Binding<String> {
        Binding(
            get: { formStore.bodyMarkdown },
            set: { newValue in
                guard formStore.bodyMarkdown != newValue else { return }
                writingActivity.recordEdit()
                formStore.setBodyMarkdown(newValue)
            }
        )
    }
    private var hasTableFormInput: Bool { formStore.hasAnyInput }
    private var canSaveTable: Bool {
        formStore.canSubmit && formStore.schema != nil && formStore.hasAnyInput
    }
    private func runSubmodeChoreography(to next: CreationSubmode) {
        morphTask?.cancel()
        if next == .table {
            formPane = .write
            formStore.clearStatus()
            formStore.onAppear()
        }
        if reduceMotion {
            let on = next == .table
            showPropertiesShell = on
            showPropertyRows = on
            return
        }
        if next == .table {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                showPropertiesShell = true
            }
            morphTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 55_000_000)
                guard !Task.isCancelled else { return }
                showPropertyRows = true
            }
        } else {
            showPropertyRows = false
            morphTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 80_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                    showPropertiesShell = false
                }
            }
        }
    }
    private var unifiedContentBody: some View {
        ZStack(alignment: .topLeading) {
            if isTableMode && (!formStore.hasToken || formPane != .write) {
                NotionFormSubPaneContent(
                    store: formStore,
                    palette: palette,
                    pane: $formPane,
                    openNotionSettings: { modes.openPreferences(.creation) }
                )
                .padding(.horizontal, 16)
                .padding(.top, noteSectionGap)
                .padding(.bottom, 12)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else if isTableMode || showPropertiesShell {
                let editable = formStore.canEditForm
                let p = TactileMonoPalette(theme: palette)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 10) {
                        NotionFormSheet(
                            store: formStore,
                            palette: palette,
                            pane: $formPane,
                            revealRows: showPropertyRows,
                            onEdit: { writingActivity.recordEdit() }
                        )
                        .compositingGroup()
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .top)),
                            removal: .opacity.combined(with: .move(edge: .top))
                        ))

                        // Lightweight optional Page Notes section
                        VStack(alignment: .leading, spacing: 0) {
                            Button {
                                withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                                    tableNotesExpanded.toggle()
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "doc.text")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(formStore.bodyMarkdown.isEmpty ? p.inkMuted : p.accent)
                                    Text(L("页面正文"))
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(formStore.bodyMarkdown.isEmpty ? p.inkSecondary : p.ink)
                                    Text(L("选填"))
                                        .font(.system(size: 10))
                                        .foregroundStyle(p.inkMuted)
                                        .padding(.horizontal, 5.5)
                                        .padding(.vertical, 1)
                                        .background(p.surface, in: Capsule())
                                    Spacer()
                                    if !formStore.bodyMarkdown.isEmpty {
                                        Text("\(formStore.bodyMarkdown.count)/\(ShortNotePolicy.limit)")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(formStore.bodyMarkdown.count >= ShortNotePolicy.limit ? palette.danger : p.inkMuted)
                                            .monospacedDigit()
                                    }
                                    Image(systemName: tableNotesExpanded ? "chevron.up" : "chevron.down")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(p.inkMuted)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(p.headerStripBg.opacity(0.8))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if tableNotesExpanded {
                                Rectangle()
                                    .fill(p.gridLine)
                                    .frame(height: 0.5)
                                ZStack(alignment: .topLeading) {
                                    PaperEditor(
                                        text: tableBodyBinding,
                                        editable: editable,
                                        mediaDirectory: formStore.bodyMediaDirectory,
                                        inkColor: palette.nsInk,
                                        highlightsFlomoTags: false,
                                        maximumLength: ShortNotePolicy.limit,
                                        placeholderLines: [L("补充正文或拖入图片…")],
                                        onImagePasted: {
                                            formStore.showStatus(L("已插入图片，写入时会附到页面正文"))
                                        },
                                        acceptsLocalImages: true,
                                        onImageError: { message in
                                            formStore.errorMessage = message
                                        },
                                        onImageDragging: { draggingImage = $0 }
                                    )
                                    if draggingImage {
                                        ZStack(alignment: .bottomTrailing) {
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(palette.accent.opacity(0.045))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                        .strokeBorder(palette.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                                                )
                                            HStack(spacing: 6) {
                                                Image(systemName: "photo.badge.plus")
                                                    .font(.system(size: 12, weight: .medium))
                                                Text(LF("松开插入图片 · 单张不能超过 %d MB", MediaFiles.maximumMegabytes))
                                            }
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(palette.ink)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.accent.opacity(0.32), lineWidth: 1))
                                            .padding(8)
                                        }
                                        .allowsHitTesting(false)
                                        .transition(.opacity)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .frame(minHeight: tableBodyHeight)
                                .animation(.easeOut(duration: 0.14), value: draggingImage)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(p.surfaceElevated.opacity(palette.isDark ? 0.48 : 0.62))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(p.border.opacity(0.8), lineWidth: 0.75)
                        )
                        .disabled(!editable)
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 16)
                    .padding(.top, noteSectionGap)
                    .padding(.bottom, 16)
                }
                .mask(
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 14)
                    }
                )
            } else {
                let shouldShowTitle = store.showsTitle
                let titlePlaceholderText = store.titleIncludesDate ? Draft.titlePlaceholder(date: Date(), pattern: store.titleDateFormat) : L("起个标题（留空就用正文第一行）")
                let acceptsImages = store.acceptsLocalImages
                let editable = !store.locked
                GeometryReader { geo in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 0) {
                            if shouldShowTitle {
                                TextField(L("笔记标题"), text: binding(\.title), prompt: Text(""), axis: .vertical)
                                    .textFieldStyle(.plain)
                                    .foregroundStyle(palette.ink)
                                    .placeholder(titlePlaceholderText, shown: store.draft.title.isEmpty, color: palette.muted, alignment: .topLeading)
                                    .font(titleFont)
                                    .focused($titleFocused)
                                    .lineLimit(1...2)
                                    .disabled(!editable)
                                    .accessibilityLabel(L("笔记标题"))
                                    .padding(.top, 4)
                                    .padding(.bottom, 12)
                            }

                            ZStack(alignment: .topLeading) {
                                PaperEditor(
                                    text: binding(\.body),
                                    editable: editable,
                                    mediaDirectory: store.disk.media,
                                    inkColor: palette.nsInk,
                                    highlightsFlomoTags: store.service == .flomo || store.service == .obsidian,
                                    maximumLength: ShortNotePolicy.limit,
                                    onImagePasted: {
                                        store.flush()
                                        store.message = LF("已插入图片，保存时会添加到 %@", store.destinationName)
                                        store.isError = false
                                    },
                                    acceptsLocalImages: acceptsImages,
                                    onImageError: { message in
                                        store.message = message; store.isError = true
                                    },
                                    onImageDragging: { draggingImage = $0 }
                                )
                                if draggingImage {
                                    if acceptsImages {
                                        ZStack(alignment: .bottomTrailing) {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(palette.accent.opacity(0.045))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .strokeBorder(palette.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                                                )
                                            HStack(spacing: 6) {
                                                Image(systemName: "photo.badge.plus")
                                                    .font(.system(size: 12, weight: .medium))
                                                Text(LF("松开插入图片 · 单张不能超过 %d MB", MediaFiles.maximumMegabytes))
                                            }
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(palette.ink)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.accent.opacity(0.32), lineWidth: 1))
                                            .padding(8)
                                        }
                                        .allowsHitTesting(false)
                                        .transition(.opacity)
                                    } else {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(palette.paper.opacity(0.74))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .strokeBorder(palette.danger.opacity(0.38), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                                                )
                                            VStack(spacing: 5) {
                                                HStack(spacing: 6) {
                                                    PhosphorIcon("warning-circle", size: 15)
                                                        .foregroundStyle(palette.danger)
                                                    Text(LF("%@ 暂不支持图片", store.destinationName))
                                                        .font(.system(size: 12.5, weight: .semibold))
                                                        .foregroundStyle(palette.ink)
                                                }
                                                Text(L("切换到 Notion 或 Obsidian 后可拖入"))
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(palette.muted)
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.danger.opacity(0.28), lineWidth: 1))
                                            .shadow(color: Color.black.opacity(palette.isDark ? 0.28 : 0.08), radius: 10, y: 3)
                                        }
                                        .allowsHitTesting(false)
                                        .transition(.opacity)
                                    }
                                }
                            }
                            .frame(minHeight: max(100, geo.size.height - (shouldShowTitle ? 54 : 16) - (store.showsLink ? 44 : 0)))
                            .animation(.easeOut(duration: 0.14), value: draggingImage)
                            .onChange(of: store.service) { _ in draggingImage = false }

                            if store.showsLink {
                                NoteLinkInput(text: binding(\.link), palette: palette, locked: store.locked)
                                    .padding(.top, 8)
                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                            if store.isError || store.draft.awaitingConfirmation {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(store.message).font(.system(size: 10.5)).foregroundStyle(store.isError ? palette.danger : palette.muted).fixedSize(horizontal: false, vertical: true)
                                    if store.draft.appleImport != nil && !store.busy && store.draft.savedURL == nil {
                                        Button(L("取消导入后恢复编辑")) { confirmImportReset = true }.buttonStyle(.link).font(.system(size: 11))
                                    }
                                }.padding(.top, 8)
                            }
                        }
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading)
                        .padding(.horizontal, contentSideInset)
                        .padding(.top, noteSectionGap)
                        .padding(.bottom, noteSectionGap)
                    }
                }
                .alert(L("确认没有导入这篇笔记？"), isPresented: $confirmImportReset) {
                    Button(L("取消"), role: .cancel) {}
                    Button(L("恢复编辑")) { store.clearPendingAfterVerification() }
                } message: {
                    Text(L("请先在备忘录中取消导入，并确认目标文件夹和「导入的备忘录」中都没有这篇。"))
                }
                .task { await store.refreshTargetCapabilities() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    private func installTitleTabMonitor() {
        guard titleTabMonitor == nil else { return }
        titleTabMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard event.keyCode == 48, mods.isEmpty else { return event }
            let handled = MainActor.assumeIsolated {
                guard !isTableMode, titleFocused, !store.locked, store.draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
                store.edit(\.title, Draft.datePrefix(Date(), pattern: store.titleDateFormat))
                return true
            }
            return handled ? nil : event
        }
    }
    private func removeTitleTabMonitor() {
        if let monitor = titleTabMonitor {
            NSEvent.removeMonitor(monitor)
            titleTabMonitor = nil
        }
    }
    private func triggerSavedPulse() {
        saveResetTask?.cancel()
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.78)) { justSaved = true }
        saveResetTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_250_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { justSaved = false }
        }
    }
    private func submitTableEntry() async {
        guard canSaveTable else { return }
        _ = await formStore.submit()
    }
    private func clearTableDraft() {
        formStore.clearForm()
    }
    private var bottomFooterBar: some View { Group { HStack(alignment: .center, spacing: 8) { HStack(spacing: 4) {
                    NoteCompanion(palette: palette, writing: writingActivity.isWriting, colorMode: theme.companionColorMode).frame(width: 20, height: 20)
                    if isTableMode {
                        let totalFields = formStore.formFields.count
                        let filledFields = formStore.filledFieldCount
                        let hasBody = formStore.bodyMarkdown.contains(where: { !$0.isWhitespace })
                        let formTone = filledFields > 0 || hasBody ? palette.accent : palette.muted
                        VStack(alignment: .leading, spacing: 2.5) {
                            Text(filledFields > 0
                                 ? LF("已填 %d/%d", filledFields, totalFields)
                                 : (hasBody ? L("已填正文") : L("等待填写")))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .contentTransition(.numericText())
                                .fontWeight((palette.isTiga || palette.heroSkin != nil) ? .medium : .regular)
                            if totalFields > 0 {
                                CreationCapacityMeter(palette: palette, count: filledFields, limit: max(1, totalFields), counterColor: formTone)
                            }
                        }
                        .font(palette.isShinchan ? ShinchanArtwork.font(12.5) : .system(size: 11, design: (palette.heroSkin == .ironMan || palette.heroSkin == .batman) ? .monospaced : palette.heroSkin == .wukong ? .serif : palette.isTiga ? .rounded : .default))
                        .foregroundStyle(formTone)
                    } else {
                        VStack(alignment: .leading, spacing: 2.5) {
                            Text(LF("%d / 1000 字", store.draft.textCount))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .contentTransition(.numericText())
                                .fontWeight((palette.isTiga || palette.heroSkin != nil) ? .medium : .regular)
                            if store.draft.textCount >= ShortNotePolicy.limit {
                                Text(LF("长内容请到 %@ 编辑", store.destinationName)).font(.system(size: 10))
                            } else if palette.isTiga || palette.heroSkin != nil {
                                CollabCapacityBar(palette: palette, count: store.draft.textCount, limit: ShortNotePolicy.limit)
                            } else {
                                CreationCapacityMeter(palette: palette, count: store.draft.textCount, limit: ShortNotePolicy.limit, counterColor: counterColor)
                            }
                        }
                        .font(palette.isShinchan ? ShinchanArtwork.font(12.5) : .system(size: 11, design: (palette.heroSkin == .ironMan || palette.heroSkin == .batman) ? .monospaced : palette.heroSkin == .wukong ? .serif : palette.isTiga ? .rounded : .default))
                        .foregroundStyle(counterColor)
                    }
                }.frame(height: 30, alignment: .center)
                Spacer(minLength: 0)
                let busy = isTableMode ? formStore.submitting : store.busy
                let enabled = isTableMode ? (canSaveTable || justSaved) : (canSave || justSaved)
                let destinationHint = isTableMode ? "\(formStore.schema?.name ?? "Notion") · ⌘↩" : "\(store.destinationName) · ⌘S"
                if hoveringSaveButton && !busy && !justSaved && !(isTableMode && hasTableFormInput && formStore.canEditForm) {
                    Text(destinationHint)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.muted.opacity(0.88))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(palette.ink.opacity(palette.isDark ? 0.08 : 0.05)))
                        .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 4)), removal: .opacity))
                        .allowsHitTesting(false)
                }
                if isTableMode && hasTableFormInput && formStore.canEditForm {
                    Button(L("清空")) { clearTableDraft() }
                        .buttonStyle(GhostButton(heroSkin: palette.heroSkin, isDark: palette.isDark, ink: palette.ink, accent: palette.accent, compact: true))
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }
                Button {
                    guard !justSaved else { return }
                    Task {
                        if isTableMode {
                            guard canSaveTable else { return }
                            await submitTableEntry()
                        } else {
                            guard canSave else { return }
                            await store.save()
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        if busy {
                            ProgressView().controlSize(.mini).tint(palette.onAccent)
                        } else if justSaved {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .transition(.scale.combined(with: .opacity))
                        }
                        Text(isTableMode
                             ? (busy ? L("写入中…") : justSaved ? L("已写入") : L("写入"))
                             : (busy ? L("收好中…") : justSaved ? L("已收好") : store.draft.savedURL != nil ? L("完成保存") : store.draft.awaitingConfirmation ? L("确认结果") : L("收好")))
                            .contentTransition(.opacity)
                        if !busy && !justSaved {
                            if palette.isTiga { TigaDiamondGlyph(size: 10, color: palette.onAccent, glow: TigaColors.cyan)
                            } else if palette.heroSkin == .ironMan { StarkArcGlyph(size: 11.5, color: palette.onAccent)
                            } else if palette.heroSkin == .wukong { WukongCrestGlyph(size: 11, color: palette.onAccent)
                            } else if palette.heroSkin == .batman { BatmanGlyph(width: 14, color: palette.onAccent)
                            } else { PhosphorIcon("arrow-up-right", size: 12).font(.system(size: 12, weight: .semibold)) }
                        }
                    }
                }
                .buttonStyle(PressedButton(heroSkin: palette.heroSkin, accent: palette.accent, onAccent: palette.onAccent, ink: palette.ink, isDark: palette.isDark, enabled: enabled))
                .onHover { over in
                    withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.82)) {
                        hoveringSaveButton = over
                    }
                }
                .scaleEffect(justSaved && !reduceMotion ? 1.02 : 1)
                .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.78), value: justSaved)
                .accessibilityLabel(isTableMode ? LF("保存到 %@", formStore.schema?.name ?? "Notion") : (store.draft.awaitingConfirmation ? L("确认保存结果") : LF("保存到 %@", store.destinationName)))
                .disabled(!enabled)
                .keyboardShortcut(isTableMode ? .return : KeyEquivalent("s"), modifiers: .command) } } } }
struct NoteLinkInput: View {
    @Binding var text: String
    var palette: ThemePalette
    var locked: Bool
    var body: some View { HStack(spacing: 7) { linkLeadIcon
            TextField(L("原文链接"), text: $text, prompt: Text("")).textFieldStyle(.plain)
                .font(palette.isShinchan ? ShinchanArtwork.font(13.5) : .system(size: 12, design: (palette.heroSkin == .ironMan || palette.heroSkin == .batman) ? .monospaced : palette.heroSkin == .wukong ? .serif : palette.isTiga ? .rounded : .default))
                .foregroundStyle(palette.ink).placeholder(L("贴一个链接…"), shown: text.isEmpty, color: palette.muted).disabled(locked).accessibilityLabel(L("原文链接"))
        }.padding(.horizontal, 10).frame(height: 32).fixedSize(horizontal: false, vertical: true).background { if palette.isTiga { let shape = TigaPodShape(corner: 8)
                shape.fill(LinearGradient(colors: palette.isDark
                                ? [Color(hex: 0x131930), Color(hex: 0x1B2340)]
                                : [Color(hex: 0xF3F6FD), Color(hex: 0xFFFFFF)], startPoint: .top, endPoint: .bottom)).overlay(shape.inset(by: 0.9).strokeBorder(LinearGradient(
                                    colors: [Color.black.opacity(palette.isDark ? 0.45 : 0.10), .clear, Color.white.opacity(palette.isDark ? 0.10 : 0.75)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            } else if palette.heroSkin == .ironMan { let shape = StarkArmorShape(chamfer: 6)
                shape.fill(LinearGradient(colors: palette.isDark
                                ? [Color(hex: 0x0E1826), Color(hex: 0x162438)]
                                : [Color(hex: 0xECF2F8), Color(hex: 0xFFFFFF)], startPoint: .top, endPoint: .bottom)).overlay(shape.inset(by: 0.9).strokeBorder(LinearGradient(
                                    colors: [Color.black.opacity(palette.isDark ? 0.50 : 0.14), .clear,
                                        (palette.isDark ? HeroSkin.ironMan.display.opacity(0.24) : Color.white.opacity(0.85))], startPoint: .top, endPoint: .bottom), lineWidth: 1.0))
            } else if palette.heroSkin == .wukong { let shape = WukongPlaqueShape(notch: 4)
                shape.fill(LinearGradient(colors: palette.isDark
                                ? [Color(hex: 0x221912), Color(hex: 0x1A130E)]
                                : [Color(hex: 0xFFFDF5), Color(hex: 0xF7E8C4)], startPoint: .top, endPoint: .bottom))
            } else if palette.heroSkin == .batman { let shape = BatmanWingShape(bevel: 6.5)
                shape.fill(LinearGradient(colors: palette.isDark
                                ? [Color(hex: 0x0E121A), Color(hex: 0x171D28)]
                                : [Color(hex: 0xECEFF5), Color(hex: 0xFFFFFF)], startPoint: .top, endPoint: .bottom)).overlay(shape.inset(by: 0.9).strokeBorder(LinearGradient(
                                    colors: [Color.black.opacity(palette.isDark ? 0.56 : 0.14), .clear,
                                        (palette.isDark ? HeroSkin.batman.foil.opacity(0.22) : Color.white.opacity(0.82))], startPoint: .top, endPoint: .bottom), lineWidth: 1.0))
            } else if palette.isShinchan { SketchRect(radius: 8, roughness: 0.7, seed: 13, passes: 1).fill(palette.isDark ? Color(hex: 0x262E45) : Color(hex: 0xFFFDF5))
            } else { RoundedRectangle(cornerRadius: 8).fill(palette.accent.opacity(0.07)) }
        }.overlay { if palette.isPixel { PixelOutline().strokeBorder(palette.accent.opacity(0.32), lineWidth: 1)
            } else if palette.isShinchan { SketchRect(radius: 8, roughness: 0.7, seed: 13).stroke(palette.isDark ? Color(hex: 0xFAF2E3).opacity(0.42) : ShinchanColors.ink.opacity(0.62),
                        style: StrokeStyle(lineWidth: 1.05, lineCap: .round, lineJoin: .round))
            } else if palette.isTiga { TigaPodShape(corner: 8).strokeBorder(LinearGradient(colors: palette.isDark
                                ? [TigaColors.cyan.opacity(0.55), TigaColors.gold.opacity(0.45), TigaColors.violet.opacity(0.45)]
                                : [TigaColors.gold.opacity(0.72), TigaColors.violet.opacity(0.36)], startPoint: .leading, endPoint: .trailing), lineWidth: 1.05)
            } else if palette.heroSkin == .ironMan { let hud = palette.isDark ? HeroSkin.ironMan.display : Color(hex: 0x167D9E)
                ZStack { StarkArmorShape(chamfer: 6).strokeBorder(LinearGradient(colors: palette.isDark
                                    ? [HeroSkin.ironMan.display.opacity(0.55), HeroSkin.ironMan.foil.opacity(0.44)]
                                    : [Color(hex: 0xAF1B22).opacity(0.34), HeroSkin.ironMan.foil.opacity(0.78)], startPoint: .leading, endPoint: .trailing), lineWidth: 1.05)
                    Canvas { context, size in
                        let w = size.width, h = size.height
                        var brackets = Path()
                        brackets.move(to: CGPoint(x: 4, y: 9)); brackets.addLine(to: CGPoint(x: 4, y: 4)); brackets.addLine(to: CGPoint(x: 11, y: 4))
                        brackets.move(to: CGPoint(x: w - 11, y: h - 4)); brackets.addLine(to: CGPoint(x: w - 4, y: h - 4)); brackets.addLine(to: CGPoint(x: w - 4, y: h - 9))
                        context.stroke(brackets, with: .color(hud.opacity(palette.isDark ? 0.55 : 0.40)), lineWidth: 0.9)
                    }.allowsHitTesting(false) }
            } else if palette.heroSkin == .wukong { let gold = HeroSkin.wukong.foil
                let shape = WukongPlaqueShape(notch: 4)
                ZStack { shape.strokeBorder(gold.opacity(palette.isDark ? 0.56 : 0.78), lineWidth: 1.05)
                    shape.inset(by: 2.0).strokeBorder(gold.opacity(palette.isDark ? 0.28 : 0.42), lineWidth: 0.6)
                    HStack { scrollRollerCap(gold: gold)
                        Spacer()
                        scrollRollerCap(gold: gold)
                    }.padding(.horizontal, 2)
                }.allowsHitTesting(false)
            } else if palette.heroSkin == .batman { let gold = HeroSkin.batman.foil
                ZStack { BatmanWingShape(bevel: 6.5).strokeBorder(LinearGradient(colors: palette.isDark
                                    ? [gold.opacity(0.58), Color(hex: 0x6A7A92).opacity(0.42)]
                                    : [Color(hex: 0x1E2534).opacity(0.38), gold.opacity(0.80)], startPoint: .leading, endPoint: .trailing), lineWidth: 1.05)
                    Canvas { context, size in
                        let w = size.width, h = size.height
                        var ticks = Path()
                        ticks.move(to: CGPoint(x: 4.5, y: 9.5)); ticks.addLine(to: CGPoint(x: 4.5, y: 4.5)); ticks.addLine(to: CGPoint(x: 11.5, y: 4.5))
                        ticks.move(to: CGPoint(x: w - 11.5, y: h - 4.5)); ticks.addLine(to: CGPoint(x: w - 4.5, y: h - 4.5)); ticks.addLine(to: CGPoint(x: w - 4.5, y: h - 9.5))
                        context.stroke(ticks, with: .color(gold.opacity(palette.isDark ? 0.58 : 0.72)), lineWidth: 0.9)
                    }.allowsHitTesting(false) }
            } else { RoundedRectangle(cornerRadius: 8).stroke(palette.accent.opacity(0.16), lineWidth: 0.7) } } }
    @ViewBuilder
    private var linkLeadIcon: some View { if palette.isTiga { ZStack { TigaPodShape(corner: 5).fill((palette.isDark ? TigaColors.cyan : TigaColors.violet).opacity(palette.isDark ? 0.16 : 0.10)).overlay(TigaPodShape(corner: 5)
                            .strokeBorder(TigaColors.gold.opacity(palette.isDark ? 0.45 : 0.60), lineWidth: 0.75))
                PhosphorIcon("link", size: 11.5).foregroundStyle(palette.isDark ? TigaColors.cyan : TigaColors.violet)
            }.frame(width: 18, height: 18)
        } else if palette.heroSkin == .ironMan { let hud = palette.isDark ? HeroSkin.ironMan.display : Color(hex: 0x167D9E)
            ZStack { StarkArmorShape(chamfer: 3.5).fill(hud.opacity(palette.isDark ? 0.16 : 0.10)).overlay(StarkArmorShape(chamfer: 3.5).strokeBorder(hud.opacity(0.45), lineWidth: 0.75))
                PhosphorIcon("link", size: 11.5).foregroundStyle(hud)
            }.frame(width: 18, height: 18)
        } else if palette.heroSkin == .wukong { let tint = palette.isDark ? HeroSkin.wukong.foil : Color(hex: 0xA6231B)
            ZStack { WukongPlaqueShape(notch: 2.5).fill(HeroSkin.wukong.foil.opacity(palette.isDark ? 0.16 : 0.14)).overlay(WukongPlaqueShape(notch: 2.5).strokeBorder(HeroSkin.wukong.foil.opacity(0.65), lineWidth: 0.75))
                PhosphorIcon("link", size: 11.5).foregroundStyle(tint)
            }.frame(width: 18, height: 18)
        } else if palette.heroSkin == .batman { let gold = HeroSkin.batman.foil
            ZStack { BatmanWingShape(bevel: 4).fill((palette.isDark ? gold : Color(hex: 0x1E2534)).opacity(palette.isDark ? 0.16 : 0.10))
                    .overlay(BatmanWingShape(bevel: 4).strokeBorder(gold.opacity(palette.isDark ? 0.65 : 0.85), lineWidth: 0.8))
                PhosphorIcon("link", size: 11.5).foregroundStyle(palette.isDark ? gold : Color(hex: 0x1E2534))
            }.frame(width: 18, height: 18)
        } else { PhosphorIcon("link", size: 14).foregroundStyle(palette.muted.opacity(0.9)) } }
    private func scrollRollerCap(gold: Color) -> some View { Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFF3B2), gold, Color(hex: 0x8C5D12)], startPoint: .top, endPoint: .bottom)).frame(width: 3, height: 18)
            .overlay(Capsule().stroke(Color(hex: 0x6E4208).opacity(0.45), lineWidth: 0.4)) } }
extension View { func placeholder(_ text: String, shown: Bool, color: Color, alignment: Alignment = .leading) -> some View {
        overlay(alignment: alignment) { if shown { Text(text).foregroundStyle(color.opacity(0.8)).lineLimit(1).allowsHitTesting(false).accessibilityHidden(true) } } } }
extension Notification.Name {
    static let saveTableEntry = Notification.Name("Dengzai.SaveTableEntry")
}
struct PhosphorScreenTexture: View { var body: some View { Canvas { context, size in
            var lines = Path()
            for y in stride(from: CGFloat(0), to: size.height, by: 3) { lines.move(to: CGPoint(x: 0, y: y)); lines.addLine(to: CGPoint(x: size.width, y: y)) }
            context.stroke(lines, with: .color(.black.opacity(0.16)), lineWidth: 1)
        }.accessibilityHidden(true) } }
