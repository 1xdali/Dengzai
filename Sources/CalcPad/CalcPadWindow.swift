import AppKit
import Combine
import SwiftUI

// MARK: - Window Controller

@MainActor final class CalcPadWindow: NSObject, NSWindowDelegate, AuxiliaryWindowControlling {
    static let shared = CalcPadWindow()

    static let minimumSize = NSSize(width: 380, height: 380)
    static let defaultSize = minimumSize
    /// Versioned so the compact default replaces frames saved by the earlier, larger layout.
    private static let frameName = "DengzaiCalcPadWindow.v2"

    private(set) var window: NSWindow?

    var isKey: Bool { window?.isKeyWindow == true }

    @discardableResult func closeIfKey() -> Bool {
        guard isKey else { return false }
        window?.close()
        return true
    }

    func show(market: MarketStore? = nil) {
        CalcPadStore.shared.prepare()
        CalcPadStore.shared.resumeRates(market: market)
        if let existing = window {
            if !existing.isVisible { shrinkToMinimum(existing) }
            applyTheme(to: existing, dark: CalcPadStore.shared.isDarkTheme)
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let win = CollapsibleWindow(
            contentRect: NSRect(origin: .zero, size: Self.defaultSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = L("投资算盘")
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.minSize = Self.minimumSize
        win.isReleasedWhenClosed = false
        win.delegate = self
        // Like the flight log: stays above other apps and follows across Spaces.
        win.level = .floating
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        win.hidesOnDeactivate = false
        win.standardWindowButton(.closeButton)?.isHidden = true
        win.standardWindowButton(.miniaturizeButton)?.isHidden = true
        win.standardWindowButton(.zoomButton)?.isHidden = true
        applyTheme(to: win, dark: CalcPadStore.shared.isDarkTheme)
        let restored = win.setFrameUsingName(Self.frameName)
        // Setting the autosave name re-applies the saved frame, so shrink only afterwards.
        win.setFrameAutosaveName(Self.frameName)
        if restored { shrinkToMinimum(win) } else { win.center() }
        win.collapse = { [weak self] in self?.collapse() }
        let hosting = NSHostingView(rootView: CalcPadRootView(
            store: CalcPadStore.shared,
            onThemeChanged: { [weak self, weak win] dark in
                guard let win else { return }
                self?.applyTheme(to: win, dark: dark)
            },
            onCollapse: { [weak self] in self?.collapse() }
        ))
        if #available(macOS 13.3, *) { hosting.safeAreaRegions = [] }
        win.contentView = hosting
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = win
    }

    /// Every open starts compact; the saved frame only keeps where the window sat (its top-left corner).
    private func shrinkToMinimum(_ win: NSWindow) {
        var frame = win.frame
        frame.origin.y = frame.maxY - Self.minimumSize.height
        frame.size = Self.minimumSize
        win.setFrame(frame, display: false)
    }

    private func collapse() {
        CalcPadStore.shared.shutdown()
        window?.orderOut(nil)
    }

    private func applyTheme(to win: NSWindow, dark: Bool) {
        win.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        win.backgroundColor = SoulverTheme.paperNS(dark: dark)
    }

    func unload() async {
        CalcPadStore.shared.shutdown()
        window?.close()
        window = nil
    }

    func windowWillClose(_ notification: Notification) {
        CalcPadStore.shared.shutdown()
    }
}

// MARK: - Theme Palette (Soulver Light Default + Optional Dark)

private struct SoulverTheme {
    let dark: Bool

    /// One continuous sheet of warm paper (or ink in dark mode); no separate answer column.
    var paper: Color { Color(nsColor: Self.paperNS(dark: dark)) }
    static func paperNS(dark: Bool) -> NSColor {
        dark ? NSColor(srgbRed: 0.078, green: 0.078, blue: 0.086, alpha: 1) : NSColor(srgbRed: 0.984, green: 0.979, blue: 0.965, alpha: 1)
    }
    var divider: Color { dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07) }
    /// The answer column sits on a slightly deeper tone of the same paper instead of a divider.
    var column: Color { dark ? Color.white.opacity(0.035) : Color(red: 0.36, green: 0.30, blue: 0.18).opacity(0.045) }
    var primaryText: Color { dark ? Color(hex: 0xECEAE6) : Color(hex: 0x1F1E1B) }
    var secondaryText: Color { dark ? Color.white.opacity(0.52) : Color.black.opacity(0.45) }
    var controlBG: Color { dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05) }
    var answerText: Color { dark ? Color(hex: 0xECEAE6) : Color(hex: 0x1F1E1B) }
    /// Signal orange, the plugin's signature: caret, selection, pills and the active leader.
    var accent: Color { Color(nsColor: Self.accentNS(dark: dark)) }
    static func accentNS(dark: Bool) -> NSColor {
        dark ? NSColor(srgbRed: 1.0, green: 0.48, blue: 0.24, alpha: 1) : NSColor(srgbRed: 0.91, green: 0.35, blue: 0.05, alpha: 1)
    }
    /// Same tones as the editor's current-line and hover bands so both panes read as one row.
    var currentLine: Color { dark ? Color.white.opacity(0.045) : Color.black.opacity(0.035) }
    var hoverRow: Color { dark ? Color.white.opacity(0.09) : Color.black.opacity(0.065) }
    /// Pressed state: a deeper gray than hover, matching the row's hover band.
    var flash: Color { dark ? Color.white.opacity(0.16) : Color.black.opacity(0.12) }
    var subtotalRule: Color { dark ? Color.white.opacity(0.18) : Color.black.opacity(0.16) }
    var toastBG: Color { dark ? Color.white.opacity(0.92) : Color.black.opacity(0.82) }
    var toastText: Color { dark ? Color.black.opacity(0.85) : Color.white }

    static func currentLineNS(dark: Bool) -> NSColor { dark ? NSColor.white.withAlphaComponent(0.045) : NSColor.black.withAlphaComponent(0.035) }
    static func hoverRowNS(dark: Bool) -> NSColor { dark ? NSColor.white.withAlphaComponent(0.09) : NSColor.black.withAlphaComponent(0.065) }
}

// MARK: - Editor / Answer Sync

/// Shared between the AppKit editor and the SwiftUI answer column. Only the answer column observes it,
/// so scrolling and hovering never rebuild the editor's representable.
@MainActor private final class CalcPadEditorSync: ObservableObject {
    /// Rows are culled per bucket of scroll distance; between buckets scrolling only moves an AppKit view.
    static let bucketSize: CGFloat = 240

    /// Not published, so scrolling never re-renders SwiftUI; `onScroll` moves the answer rows directly.
    var scrollY: CGFloat = 0 {
        didSet {
            guard scrollY != oldValue else { return }
            onScroll?(scrollY)
            let bucket = Int(max(0, scrollY) / Self.bucketSize)
            if bucket != scrollBucket { scrollBucket = bucket }
        }
    }
    @Published private(set) var scrollBucket = 0
    var onScroll: ((CGFloat) -> Void)?
    @Published var lineOffsets: [Int: CGFloat] = [:]
    @Published var lineBand: CGFloat = 18
    @Published var caretLine: Int?
    @Published var editorHoverLine: Int?
    @Published var answerHoverLine: Int? {
        didSet { if oldValue != answerHoverLine { onAnswerHover?(answerHoverLine) } }
    }
    @Published var flashLine: Int?
    @Published var optionHeld = false
    @Published var toast: String?

    var onAnswerHover: ((Int?) -> Void)?
    private var toastWork: DispatchWorkItem?
    private var flashWork: DispatchWorkItem?

    func flash(_ line: Int) {
        flashWork?.cancel()
        flashLine = line
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.35)) { self?.flashLine = nil }
        }
        flashWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    func showToast(_ text: String) {
        toastWork?.cancel()
        withAnimation(.easeOut(duration: 0.16)) { toast = text }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.easeIn(duration: 0.22)) { self?.toast = nil }
        }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }
}

// MARK: - Soulver Root View

private enum CalcSidePanel: Equatable {
    case formula
    case detail(Int)
}

private struct CalcPadRootView: View {
    @ObservedObject var store: CalcPadStore
    @ObservedObject private var languageStore = AppLanguageStore.shared
    let onThemeChanged: (Bool) -> Void
    let onCollapse: () -> Void

    @State private var sync = CalcPadEditorSync()
    @State private var pendingInsertRef: (id: UUID, lineNo: Int)?
    @State private var panel: CalcSidePanel?
    @State private var beamHover = false
    @State private var showSheetMenu = false
    @State private var renaming = false
    @State private var renameDraft = ""
    @FocusState private var renameFocused: Bool

    private var theme: SoulverTheme { SoulverTheme(dark: store.isDarkTheme) }

    private var lineDisplayMap: [Int: String] {
        var map: [Int: String] = [:]
        for line in store.evaluation.lines where (line.kind == .computed || line.kind == .subtotal) && !line.displayText.isEmpty {
            map[line.lineIndex + 1] = line.displayText
        }
        return map
    }

    var body: some View {
        GeometryReader { geo in
            // Detail rows need room for label and amount side by side, so the open panel borrows width from the editor.
            let sidebarWidth = panel == nil ? min(210, max(150, geo.size.width * 0.38)) : min(250, max(190, geo.size.width * 0.5))
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        leftTopBar
                        ZStack(alignment: .topLeading) {
                            SoulverTextView(
                                text: Binding(
                                    get: { store.activeSheet?.content ?? "" },
                                    set: { store.updateContent($0) }
                                ),
                                isDarkTheme: store.isDarkTheme,
                                definedVariables: store.evaluation.definedVariables,
                                lineDisplayMap: lineDisplayMap,
                                pendingInsertRef: $pendingInsertRef,
                                showLineNumbers: store.showLineNumbers,
                                caretToEndToken: store.caretToEndToken,
                                sync: sync
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                            if (store.activeSheet?.content ?? "").isEmpty {
                                Text(L("试试：10万 存 30天 12% APR"))
                                    .font(.system(size: SoulverTextView.fontSize))
                                    .foregroundStyle(theme.secondaryText.opacity(0.7))
                                    .padding(.leading, 17 + (store.showLineNumbers ? SoulverNSTextView.gutterWidth(lineCount: 1) : 0))
                                    .padding(.top, 6)
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    VStack(spacing: 0) {
                        rightTopBar
                        GeometryReader { ansGeo in
                            ZStack {
                                AnswerPane(
                                    store: store,
                                    sync: sync,
                                    dark: store.isDarkTheme,
                                    width: sidebarWidth,
                                    height: ansGeo.size.height,
                                    onInsert: { lineNo in
                                        pendingInsertRef = (UUID(), lineNo)
                                        sync.flash(lineNo - 1)
                                    },
                                    onCopy: copy,
                                    onInspect: { index in store.inspectRequest = index }
                                )
                                .opacity(panel == nil ? 1 : 0)
                                .allowsHitTesting(panel == nil)

                                if let panel {
                                    sidePanel(panel)
                                        .transition(.opacity.combined(with: .offset(x: 8)))
                                }
                            }
                        }
                    }
                    .frame(width: sidebarWidth)
                    .frame(maxHeight: .infinity)
                    .background(theme.column)
                }
                .overlay(alignment: .bottomTrailing) {
                    CopyToast(sync: sync, theme: theme)
                        .frame(width: sidebarWidth)
                        .padding(.bottom, 10)
                        .allowsHitTesting(false)
                }

                if store.archiveUnreadable {
                    Text(L("无法读取算稿。原文件已保留，本次编辑不会保存。"))
                        .font(.system(size: 11)).foregroundStyle(theme.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).padding(.vertical, 4)
                }
                receiptFooter
            }
            .background(theme.paper)
            .overlay(alignment: .topLeading) { sheetMenuLayer }
        }
        .background(shortcuts)
        .onChange(of: store.inspectRequest) { index in
            guard let index else { return }
            withAnimation(.easeOut(duration: 0.18)) { panel = .detail(index) }
            store.inspectRequest = nil
        }
        .onChange(of: languageStore.effective) { _ in
            store.recompute()
            CalcPadWindow.shared.window?.title = L("投资算盘")
        }
        .ignoresSafeArea(.all, edges: .top)
        .preferredColorScheme(store.isDarkTheme ? .dark : .light)
    }

    /// Keyboard-only action: ⌘N new sheet.
    private var shortcuts: some View {
        ZStack {
            Button("") { _ = store.addSheet() }
                .keyboardShortcut("n", modifiers: .command)
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func copy(_ text: String) {
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        sync.showToast(LF("已复制 %@", text))
    }

    // MARK: Sheet Title + Themed Dropdown

    private var leftTopBar: some View {
        HStack(spacing: 6) {
            Button {
                store.showLineNumbers.toggle()
            } label: {
                AbacusGlyph(color: theme.accent)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ChromePressStyle(theme: theme))
            .help(store.showLineNumbers ? L("隐藏行号") : L("显示行号"))
            .accessibilityLabel(store.showLineNumbers ? L("隐藏行号") : L("显示行号"))
            if renaming {
                TextField("", text: $renameDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(theme.primaryText)
                    .focused($renameFocused)
                    .onSubmit(commitRename)
                    .onChange(of: renameFocused) { focused in if !focused { commitRename() } }
                    .padding(.horizontal, 6)
                    .frame(width: 150, height: 22)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(theme.accent.opacity(0.6), lineWidth: 1))
            } else {
                Button {
                    withAnimation(.easeOut(duration: 0.14)) { showSheetMenu.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Text(store.activeSheet?.title ?? L("投资算盘"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(theme.primaryText)
                            .lineLimit(1)
                        PhosphorIcon("caret-down", size: 10)
                            .foregroundStyle(theme.secondaryText)
                            .rotationEffect(.degrees(showSheetMenu ? 180 : 0))
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 22)
                    .contentShape(Rectangle())
                }
                .buttonStyle(ChromePressStyle(theme: theme))
                .help(L("切换、新建或重命名算稿"))
            }
            Spacer()
        }
        .padding(.leading, 14)
        .frame(height: 34)
    }

    @ViewBuilder private var sheetMenuLayer: some View {
        if showSheetMenu {
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.001)
                    .onTapGesture { closeSheetMenu() }
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(store.sheets) { sheet in
                        MenuRow(theme: theme, title: sheet.title, icon: nil, selected: sheet.id == store.activeSheet?.id) {
                            store.selectSheet(sheet.id)
                            closeSheetMenu()
                        }
                    }
                    Rectangle().fill(theme.divider).frame(height: 1).padding(.vertical, 4).padding(.horizontal, 8)
                    MenuRow(theme: theme, title: L("新建算稿"), icon: "plus", hint: "⌘N") {
                        _ = store.addSheet()
                        closeSheetMenu()
                    }
                    MenuRow(theme: theme, title: L("重命名"), icon: "pencil-simple") {
                        renameDraft = store.activeSheet?.title ?? ""
                        closeSheetMenu()
                        renaming = true
                        DispatchQueue.main.async { renameFocused = true }
                    }
                    if store.sheets.count > 1, let active = store.activeSheet {
                        MenuRow(theme: theme, title: L("删除当前算稿"), icon: "trash", destructive: true) {
                            store.deleteSheet(active.id)
                            closeSheetMenu()
                        }
                    }
                }
                .padding(5)
                .frame(width: 188)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(theme.paper)
                        .shadow(color: .black.opacity(store.isDarkTheme ? 0.5 : 0.12), radius: 14, y: 6)
                )
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(theme.divider, lineWidth: 1))
                .padding(.leading, 30)
                .padding(.top, 32)
                .transition(.opacity.combined(with: .offset(y: -4)))
            }
        }
    }

    private func closeSheetMenu() {
        withAnimation(.easeOut(duration: 0.12)) { showSheetMenu = false }
    }

    private func commitRename() {
        guard renaming else { return }
        renaming = false
        let name = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = store.activeSheet?.id, !name.isEmpty { store.renameSheet(id, to: name) }
    }

    // MARK: Answer Column Top Bar

    private var rightTopBar: some View {
        HStack(spacing: 2) {
            Spacer()
            ChromeButton(theme: theme, help: L("公式与写法  ⌘/"), active: panel == .formula) {
                withAnimation(.easeOut(duration: 0.18)) { panel = panel == .formula ? nil : .formula }
            } label: {
                PhosphorIcon("function", size: 15).frame(width: 24)
            }
            .keyboardShortcut("/", modifiers: .command)
            ChromeButton(theme: theme, help: store.isDarkTheme ? L("切换浅色") : L("切换深色")) {
                withAnimation(.easeInOut(duration: 0.22)) {
                    store.isDarkTheme.toggle()
                }
                onThemeChanged(store.isDarkTheme)
            } label: {
                PhosphorIcon(store.isDarkTheme ? "sun" : "moon", size: 14).frame(width: 24)
            }
            Button {
                onCollapse()
            } label: {
                Text(L("收起"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.primaryText.opacity(0.8))
                    .padding(.horizontal, 9)
                    .frame(height: 20)
                    .background(Capsule().stroke(theme.secondaryText.opacity(0.35), lineWidth: 0.8))
                    .contentShape(Capsule())
            }
            .buttonStyle(ChromePressStyle(theme: theme))
            .help(L("收起窗口  esc"))
            .padding(.leading, 3)
        }
        .padding(.trailing, 10)
        .frame(height: 34)
        .contentShape(Rectangle())
        .zIndex(1)
    }

    // MARK: Side Panel (formulas, line details) in the answer column

    private func sidePanel(_ panel: CalcSidePanel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(panelTitle(panel))
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(theme.secondaryText)
                Spacer()
                ChromeButton(theme: theme, help: L("返回结果")) {
                    withAnimation(.easeOut(duration: 0.18)) { self.panel = nil }
                } label: {
                    PhosphorIcon("x", size: 11).frame(width: 22)
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .frame(height: 26)

            ScrollView(.vertical, showsIndicators: false) {
                switch panel {
                case .formula: formulaList
                case .detail(let index): detailView(index)
                }
            }
        }
    }

    private func panelTitle(_ panel: CalcSidePanel) -> String {
        switch panel {
        case .formula: return "FORMULAS"
        case .detail(let index): return "DETAIL · L\(index + 1)"
        }
    }

    private var formulaList: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(CalcPadTemplate.all) { tpl in
                Button {
                    store.insertTemplate(tpl)
                    withAnimation(.easeOut(duration: 0.18)) { panel = nil }
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(tpl.title)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.primaryText)
                        Text(tpl.subtitle)
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.secondaryText)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(QuickInsertRowStyle())
            }

            Text("SYNTAX")
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(theme.secondaryText)
                .padding(.horizontal, 8)
                .padding(.top, 12)
                .padding(.bottom, 4)
            ForEach([
                ("12% APR to APY", L("年化互转")),
                ("0.05% 日化 to 月化", L("周期换算")),
                ("100 usd to cny", L("汇率币价")),
                ("100 to 120 as %", L("涨跌幅")),
                ("胜率 40% 盈亏比 2:1", L("交易期望")),
                ("亏损 30% 回本", L("回本涨幅")),
                ("本金 = 10万", L("变量")),
                (L("dca 再按 Tab 键"), L("逐项填写参数")),
            ], id: \.0) { example, note in
                VStack(alignment: .leading, spacing: 0) {
                    Text(example)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.primaryText)
                        .textSelection(.enabled)
                    Text(note)
                        .font(.system(size: 10))
                        .foregroundStyle(theme.secondaryText)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
            }
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 10)
    }

    private func detailLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5))
            .foregroundStyle(theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func detailValue(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(theme.primaryText)
            .lineLimit(1)
            .fixedSize()
    }

    @ViewBuilder private func detailView(_ index: Int) -> some View {
        if let line = store.evaluation.lines.first(where: { $0.lineIndex == index }), line.value != nil {
            VStack(alignment: .leading, spacing: 8) {
                Text(line.displayText)
                    .font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let sub = line.subtitle {
                    Text(sub)
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.secondaryText)
                }
                VStack(spacing: 6) {
                    ForEach(line.details) { row in
                        VStack(alignment: .leading, spacing: 1) {
                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .firstTextBaseline, spacing: 4) {
                                    detailLabel(row.label).fixedSize()
                                    DottedLeader(color: theme.secondaryText.opacity(0.28)).frame(minWidth: 6).frame(height: 2)
                                    detailValue(row.value)
                                }
                                // Too long for one line: label on top, value on its own line at the right.
                                VStack(alignment: .trailing, spacing: 1) {
                                    detailLabel(row.label).frame(maxWidth: .infinity, alignment: .leading)
                                    detailValue(row.value)
                                }
                            }
                            if let note = row.note {
                                Text(note)
                                    .font(.system(size: 10))
                                    .foregroundStyle(theme.secondaryText.opacity(0.8))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                            }
                        }
                    }
                }                .padding(.top, 4)
                Button(L("复制结果")) { copy(line.copyText) }
                    .buttonStyle(ChromePressStyle(theme: theme))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        } else {
            Text(L("这一行已没有结果"))
                .font(.system(size: 11))
                .foregroundStyle(theme.secondaryText)
                .padding(14)
        }
    }

    // MARK: Receipt Footer

    /// A perforated tear line with the sheet total underneath, like the foot of a receipt.
    private var receiptFooter: some View {
        let total = store.evaluation.numericSumText
        return VStack(spacing: 0) {
            Perforation(color: theme.secondaryText.opacity(store.isDarkTheme ? 0.35 : 0.3))
                .frame(height: 6)
                .padding(.horizontal, 10)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("TOTAL")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .tracking(1.6)
                    .foregroundStyle(theme.secondaryText)
                Text(total == nil ? L("暂无金额") : (beamHover ? LF("%d 项 · 点按复制", store.evaluation.numericCount) : LF("%d 项", store.evaluation.numericCount)))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.secondaryText.opacity(0.75))
                    .animation(.easeOut(duration: 0.14), value: beamHover)
                Spacer(minLength: 8)
                Text(total ?? "0")
                    .font(.system(size: 18, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(total == nil ? theme.secondaryText.opacity(0.5) : theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .modifier(NumericTextTransition())
                    .animation(.easeOut(duration: 0.18), value: total)
            }
            .padding(.leading, 17)
            .padding(.trailing, 14)
            .frame(height: 36)
        }
        .padding(.bottom, 2)
        .contentShape(Rectangle())
        .onHover { inside in
            beamHover = inside && total != nil
            (beamHover ? NSCursor.pointingHand : NSCursor.arrow).set()
        }
        .onTapGesture { copy(store.evaluation.numericSumCopy ?? "") }
        .help(L("点按复制合计（均价、R 值和比率不计入）"))
    }
}

private struct MenuRow: View {
    let theme: SoulverTheme
    let title: String
    var icon: String?
    var hint: String?
    var selected = false
    var destructive = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Group {
                    if let icon {
                        PhosphorIcon(icon, size: 12)
                    } else {
                        Circle().fill(selected ? theme.accent : Color.clear).frame(width: 5, height: 5)
                    }
                }
                .frame(width: 14)
                Text(title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let hint {
                    Text(hint)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(theme.secondaryText)
                }
            }
            .foregroundStyle(destructive ? Color(red: 0.86, green: 0.25, blue: 0.2) : theme.primaryText)
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(hovering ? theme.hoverRow : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
/// Borderless toolbar control: quiet by default, a soft fill on hover and press.
private struct ChromeButton<Label: View>: View {
    let theme: SoulverTheme
    let help: String
    var active = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            label()
                .foregroundStyle(active ? theme.accent : (hovering ? theme.primaryText : theme.secondaryText))
                .frame(height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(hovering || active ? theme.controlBG : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(ChromePressStyle(theme: theme))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(help)
    }
}

private struct ChromePressStyle: ButtonStyle {
    let theme: SoulverTheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(configuration.isPressed ? theme.hoverRow : Color.clear)
            )
    }
}

/// The plugin's mark: a 3×2 dot abacus with two beads pushed to the beam.
private struct AbacusGlyph: View {
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let lit: Set<Int> = [0, 4]
            for row in 0..<2 {
                for col in 0..<3 {
                    let rect = CGRect(x: CGFloat(col) * 5, y: CGFloat(row) * 5 + 1, width: 3.5, height: 3.5)
                    ctx.fill(Path(ellipseIn: rect), with: .color(lit.contains(row * 3 + col) ? color : color.opacity(0.28)))
                }
            }
        }
        .frame(width: 14, height: 11)
    }
}
private struct QuickInsertRowStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.1 : (hovering ? 0.06 : 0)))
            )
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

private struct NumericTextTransition: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content.contentTransition(.numericText())
        } else {
            content
        }
    }
}

private struct CopyToast: View {
    @ObservedObject var sync: CalcPadEditorSync
    let theme: SoulverTheme

    var body: some View {
        ZStack {
            if let toast = sync.toast {
                Text(toast)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(theme.toastText)
                    .padding(.horizontal, 12)
                    .frame(height: 26)
                    .background(Capsule().fill(theme.toastBG))
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                    .padding(.horizontal, 12)
                    .transition(.opacity.combined(with: .offset(y: 6)))
            }
        }
    }
}

// MARK: - Answer Column

private struct AnswerPane: View {
    @ObservedObject var store: CalcPadStore
    @ObservedObject var sync: CalcPadEditorSync
    let dark: Bool
    let width: CGFloat
    let height: CGFloat
    let onInsert: (Int) -> Void
    let onCopy: (String) -> Void
    let onInspect: (Int) -> Void

    var body: some View {
        let bucketSize = CalcPadEditorSync.bucketSize
        let top = max(0, CGFloat(sync.scrollBucket - 1) * bucketSize)
        let bottom = CGFloat(sync.scrollBucket + 1) * bucketSize + height + bucketSize
        let rowHeight = sync.lineBand + 6
        let offsets = sync.lineOffsets
        // Only rows near the viewport reach SwiftUI, so diffing stays small on long sheets.
        var rows: [AnswerRowsLayer.Row] = []
        for line in store.evaluation.lines where line.kind == .computed || line.kind == .subtotal || line.kind == .empty {
            if let y = offsets[line.lineIndex], y + rowHeight > top, y < bottom {
                rows.append(.init(line: line, y: y - top))
            }
        }
        return AnswerScrollMirror(
            sync: sync,
            contentRange: top..<bottom,
            rows: AnswerRowsLayer(
                rows: rows,
                band: sync.lineBand,
                width: width,
                dark: dark,
                caretLine: sync.caretLine,
                editorHoverLine: sync.editorHoverLine,
                answerHoverLine: sync.answerHoverLine,
                flashLine: sync.flashLine,
                optionHeld: sync.optionHeld,
                actions: AnswerActions(
                    insert: onInsert,
                    copy: onCopy,
                    inspect: onInspect,
                    toggleSubtotal: { store.toggleSubtotal(at: $0) },
                    hover: { [weak sync] index, inside in
                        guard let sync else { return }
                        if inside {
                            sync.answerHoverLine = index
                        } else if sync.answerHoverLine == index {
                            sync.answerHoverLine = nil
                        }
                    }
                )
            )
        )
        .frame(width: width, height: height, alignment: .topLeading)
        .contentShape(Rectangle())
    }
}

/// Hosts the answer rows in their own AppKit view so scrolling moves a layer instead of re-rendering SwiftUI.
private struct AnswerScrollMirror: NSViewRepresentable {
    let sync: CalcPadEditorSync
    let contentRange: Range<CGFloat>
    let rows: AnswerRowsLayer

    func makeNSView(context: Context) -> AnswerMirrorView {
        let view = AnswerMirrorView(rootView: rows.equatable())
        sync.onScroll = { [weak view] y in view?.scrollY = y }
        return view
    }

    func updateNSView(_ view: AnswerMirrorView, context: Context) {
        view.hosting.rootView = rows.equatable()
        view.contentRange = contentRange
        view.scrollY = sync.scrollY
    }
}

private final class AnswerMirrorView: NSView {
    let hosting: NSHostingView<EquatableView<AnswerRowsLayer>>
    var contentRange: Range<CGFloat> = 0..<0 { didSet { if contentRange != oldValue { place() } } }
    var scrollY: CGFloat = 0 { didSet { if scrollY != oldValue { place() } } }

    init(rootView: EquatableView<AnswerRowsLayer>) {
        hosting = NSHostingView(rootView: rootView)
        super.init(frame: .zero)
        wantsLayer = true
        // Rows scrolled above the pane must neither draw over nor take clicks meant for the top bar.
        if #available(macOS 14.0, *) { clipsToBounds = true }
        if #available(macOS 13.3, *) { hosting.safeAreaRegions = [] }
        hosting.sizingOptions = []
        addSubview(hosting)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        place()
    }

    private func place() {
        let frame = NSRect(x: 0, y: contentRange.lowerBound - scrollY, width: bounds.width,
                           height: contentRange.upperBound - contentRange.lowerBound)
        if hosting.frame != frame { hosting.frame = frame }
    }
}

private struct DottedLeader: View {
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let y = size.height / 2
            var x: CGFloat = size.width - 1
            while x > 0 {
                ctx.fill(Path(ellipseIn: CGRect(x: x - 1, y: y - 0.75, width: 1.5, height: 1.5)), with: .color(color))
                x -= 5
            }
        }
    }
}

/// Dashed tear line with small notches at both ends.
private struct Perforation: View {
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let y = size.height / 2
            var x: CGFloat = 8
            while x < size.width - 8 {
                ctx.fill(Path(roundedRect: CGRect(x: x, y: y - 0.5, width: 4, height: 1), cornerRadius: 0.5), with: .color(color))
                x += 8
            }
            for cx in [CGFloat(0), size.width] {
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 3, y: y - 3, width: 6, height: 6)), with: .color(color))
            }
        }
    }
}

private struct AnswerActions {
    var insert: (Int) -> Void
    var copy: (String) -> Void
    var inspect: (Int) -> Void
    var toggleSubtotal: (Int) -> Void
    var hover: (Int, Bool) -> Void
}

private struct AnswerRowsLayer: View, Equatable {
    struct Row: Equatable, Identifiable {
        var id: Int { line.lineIndex }
        let line: CalcLineResult
        let y: CGFloat
    }

    let rows: [Row]
    let band: CGFloat
    let width: CGFloat
    let dark: Bool
    let caretLine: Int?
    let editorHoverLine: Int?
    let answerHoverLine: Int?
    let flashLine: Int?
    let optionHeld: Bool
    let actions: AnswerActions


    static func == (a: AnswerRowsLayer, b: AnswerRowsLayer) -> Bool {
        a.rows == b.rows && a.band == b.band && a.width == b.width && a.dark == b.dark && a.caretLine == b.caretLine && a.editorHoverLine == b.editorHoverLine
            && a.answerHoverLine == b.answerHoverLine && a.flashLine == b.flashLine && a.optionHeld == b.optionHeld
    }

    private var theme: SoulverTheme { SoulverTheme(dark: dark) }
    private var rowHeight: CGFloat { band + 6 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(rows) { row in
                if row.line.kind == .empty {
                    blankRow(row.line.lineIndex)
                        .frame(width: width, height: rowHeight)
                        .offset(y: row.y - 3)
                } else {
                    answerRow(row.line)
                        .frame(width: width, height: rowHeight)
                        .offset(y: row.y - 3)
                        .transition(.opacity.animation(.easeOut(duration: 0.16)))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func rowFill(_ index: Int) -> Color {
        if flashLine == index { return theme.flash }
        if answerHoverLine == index { return theme.hoverRow }
        if editorHoverLine == index || caretLine == index { return theme.currentLine }
        return .clear
    }

    private func answerRow(_ line: CalcLineResult) -> some View {
        let index = line.lineIndex
        let lineNo = index + 1
        let isSubtotal = line.kind == .subtotal
        let hovered = answerHoverLine == index
        let active = hovered || caretLine == index || editorHoverLine == index

        return ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(rowFill(index))
                .padding(.horizontal, 6)
            HStack(spacing: 6) {
                if isSubtotal && hovered {
                    Button {
                        actions.toggleSubtotal(index)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(theme.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .help(L("移除小计"))
                } else if optionHeld || hovered {
                    Text("L\(lineNo)")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.secondaryText)
                }
                // Receipt-style leader from the edge of the column to the answer.
                DottedLeader(color: active ? theme.accent.opacity(0.85) : theme.secondaryText.opacity(dark ? 0.28 : 0.24))
                    .frame(height: 2)
                    .frame(minWidth: 10)
                Text(line.displayText)
                    .font(.system(size: 13, weight: isSubtotal ? .semibold : .regular, design: .monospaced))
                    .foregroundStyle(theme.answerText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    // The leader yields first; the answer shrinks before it is ever cut off.
                    .layoutPriority(1)
                    .modifier(NumericTextTransition())
                    .animation(.easeOut(duration: 0.18), value: line.displayText)
            }
            .padding(.leading, 12)
            .padding(.trailing, 16)
        }
        .overlay(alignment: .top) {
            if isSubtotal {
                Rectangle()
                    .fill(theme.subtotalRule)
                    .frame(height: 1)
                    .padding(.horizontal, 12)
            }
        }
        .contentShape(Rectangle())
        .onHover { inside in
            actions.hover(index, inside)
            (inside ? NSCursor.pointingHand : NSCursor.arrow).set()
        }
        .onTapGesture { actions.insert(lineNo) }
        .contextMenu {
            Button(L("引用到左侧")) { actions.insert(lineNo) }
            Button(L("复制结果")) { actions.copy(line.copyText) }
            if isSubtotal {
                Button(L("移除小计")) { actions.toggleSubtotal(index) }
            }
            if !line.details.isEmpty {
                Divider()
                Button(L("查看分层明细")) { actions.inspect(index) }
            }
        }
        .help(line.subtitle.map { LF("%@\n点按引用到左侧，右键复制或看明细", $0) } ?? L("点按引用到左侧，右键复制或看明细"))
    }

    private func blankRow(_ index: Int) -> some View {
        let hovered = answerHoverLine == index
        return ZStack(alignment: .trailing) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(hovered ? theme.currentLine : Color.clear)
                .padding(.horizontal, 6)
            if hovered {
                Text(L("双击添加小计"))
                    .font(.system(size: 11))
                    .foregroundStyle(theme.secondaryText)
                    .padding(.trailing, 14)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .contentShape(Rectangle())
        .onHover { inside in actions.hover(index, inside) }
        .onTapGesture(count: 2) { actions.toggleSubtotal(index) }
    }
}

// MARK: - Soulver Live Value Pill Attachment

private final class LineRefAttachment: NSTextAttachment {
    /// 1-based line this pill reads from; 0 once that line was deleted.
    var targetLine: Int
    private(set) var displayText: String
    private(set) var isDarkTheme: Bool

    init(targetLine: Int, displayText: String, dark: Bool) {
        self.targetLine = targetLine
        self.displayText = displayText
        self.isDarkTheme = dark
        super.init(data: nil, ofType: nil)
        rebuildImage()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    func update(displayText: String, dark: Bool) -> Bool {
        guard self.displayText != displayText || self.isDarkTheme != dark else { return false }
        self.displayText = displayText
        self.isDarkTheme = dark
        rebuildImage()
        return true
    }

    private func rebuildImage() {
        // Neutral chip so pills stay distinct from the blue numbers around them.
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        let textColor = isDarkTheme
            ? NSColor(srgbRed: 0.92, green: 0.93, blue: 0.95, alpha: 1.0)
            : NSColor(srgbRed: 0.20, green: 0.21, blue: 0.24, alpha: 1.0)
        let bgColor = isDarkTheme ? NSColor.white.withAlphaComponent(0.12) : NSColor.black.withAlphaComponent(0.06)
        let borderColor = SoulverTheme.accentNS(dark: isDarkTheme).withAlphaComponent(isDarkTheme ? 0.45 : 0.40)
        let text = displayText

        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: textColor]
        let textSize = (text as NSString).size(withAttributes: attrs)
        let hPad: CGFloat = 7
        let height: CGFloat = 18
        let size = NSSize(width: ceil(textSize.width) + hPad * 2, height: height)

        // The drawing handler captures only values, not the attachment, so pills are freed with their text.
        let img = NSImage(size: size, flipped: false) { rect in
            let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
            bgColor.setFill()
            path.fill()
            borderColor.setStroke()
            path.lineWidth = 1
            path.stroke()
            let textY = (rect.height - textSize.height) / 2.0 + 0.5
            (text as NSString).draw(at: NSPoint(x: hPad, y: textY), withAttributes: attrs)
            return true
        }
        self.image = img
        self.bounds = NSRect(x: 0, y: -3.5, width: size.width, height: size.height)
    }
}

// MARK: - Editor Text View (ghost hints, Tab navigation, line bands)

private final class SoulverNSTextView: NSTextView {
    var isDarkTheme = false
    var bandHeight: CGFloat = 18
    var answerHoverLine: Int? {
        didSet { if oldValue != answerHoverLine { needsDisplay = true } }
    }
    var onHoverLine: ((Int?) -> Void)?
    /// UTF-16 offsets where each "\n"-separated line starts, matching the engine's line split.
    private(set) var lineStarts: [Int] = [0]
    private var hoverArea: NSTrackingArea?
    private var lastHoverLine: Int?

    func rebuildLineStarts() {
        defer { updateGutter() }
        let ns = string as NSString
        var starts = [0]
        starts.reserveCapacity(lineStarts.count + 1)
        let length = ns.length
        var range = NSRange(location: 0, length: length)
        while range.length > 0 {
            let found = ns.range(of: "\n", options: .literal, range: range)
            guard found.location != NSNotFound else { break }
            starts.append(found.location + 1)
            range = NSRange(location: found.location + 1, length: length - found.location - 1)
        }
        lineStarts = starts
    }

    func lineIndex(forCharacter location: Int) -> Int {
        var lo = 0
        var hi = lineStarts.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if lineStarts[mid] <= location { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    var caretLine: Int { lineIndex(forCharacter: selectedRange().location) }

    override func didChangeText() {
        rebuildLineStarts()
        super.didChangeText()
    }

    // MARK: Line bands

    func bandRect(forLine line: Int) -> NSRect? {
        guard let lm = layoutManager, line >= 0, line < lineStarts.count else { return nil }
        let length = (string as NSString).length
        let start = lineStarts[line]
        let top: CGFloat
        let lastTop: CGFloat
        if start >= length {
            let extra = lm.extraLineFragmentRect
            guard extra.height > 0 else { return nil }
            top = extra.minY
            lastTop = extra.minY
        } else {
            let contentEnd = line + 1 < lineStarts.count ? lineStarts[line + 1] - 1 : length
            let lastChar = contentEnd > start ? contentEnd - 1 : start
            top = lm.lineFragmentRect(forGlyphAt: lm.glyphIndexForCharacter(at: start), effectiveRange: nil).minY
            lastTop = lm.lineFragmentRect(forGlyphAt: lm.glyphIndexForCharacter(at: lastChar), effectiveRange: nil).minY
        }
        let origin = textContainerOrigin
        return NSRect(x: 6, y: origin.y + top - 3, width: max(0, bounds.width - 12), height: lastTop - top + bandHeight + 6)
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        let focused = window?.isKeyWindow == true && window?.firstResponder === self
        if focused, selectedRange().length == 0, let band = bandRect(forLine: caretLine), band.intersects(rect) {
            SoulverTheme.currentLineNS(dark: isDarkTheme).setFill()
            NSBezierPath(roundedRect: band, xRadius: 6, yRadius: 6).fill()
        }
        if let line = answerHoverLine, let band = bandRect(forLine: line), band.intersects(rect) {
            SoulverTheme.hoverRowNS(dark: isDarkTheme).setFill()
            NSBezierPath(roundedRect: band, xRadius: 6, yRadius: 6).fill()
        }
        drawLineNumbers(in: rect)
    }

    // MARK: Hover tracking (highlights the matching answer)

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard hoverArea == nil else { return }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let point = convert(event.locationInWindow, from: nil)
        var line: Int?
        if let lm = layoutManager, let tc = textContainer {
            let used = lm.usedRect(for: tc).offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
            if point.y <= max(used.maxY, lm.extraLineFragmentRect.maxY + textContainerOrigin.y) {
                line = lineIndex(forCharacter: characterIndexForInsertion(at: point))
            }
        }
        if line != lastHoverLine {
            lastHoverLine = line
            onHoverLine?(line)
        }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if lastHoverLine != nil {
            lastHoverLine = nil
            onHoverLine?(nil)
        }
    }

    // MARK: Ghost parameter hints

    private func currentSuggestion() -> CalcPadSuggestion? {
        guard selectedRange().length == 0 else { return nil }
        let loc = selectedRange().location
        let ns = string as NSString
        guard loc <= ns.length else { return nil }
        let line = lineIndex(forCharacter: loc)
        let lineStart = lineStarts[line]
        let lineEnd = line + 1 < lineStarts.count ? lineStarts[line + 1] - 1 : ns.length
        guard loc == lineEnd else { return nil }
        return CalcPadSuggestion.match(linePrefix: ns.substring(with: NSRange(location: lineStart, length: loc - lineStart)))
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let suggestion = currentSuggestion(),
              let lm = layoutManager, let tc = textContainer else { return }
        let loc = selectedRange().location
        let ns = string as NSString
        guard loc > 0 && loc <= ns.length else { return }
        let glyphIndex = lm.glyphIndexForCharacter(at: loc - 1)
        guard glyphIndex < lm.numberOfGlyphs else { return }
        let fragRect = lm.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        let lastGlyphRect = lm.boundingRect(forGlyphRange: NSRange(location: glyphIndex, length: 1), in: tc)
        let origin = textContainerOrigin
        let drawX = origin.x + lastGlyphRect.maxX
        let drawY = origin.y + fragRect.minY
        let availableWidth = max(40, bounds.width - drawX - 8)
        let drawRect = NSRect(x: drawX, y: drawY, width: availableWidth, height: fragRect.height)

        let para = NSMutableParagraphStyle()
        para.lineSpacing = 8
        para.lineBreakMode = .byClipping
        let ghostColor = isDarkTheme ? NSColor.white.withAlphaComponent(0.30) : NSColor.black.withAlphaComponent(0.28)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: SoulverTextView.font,
            .foregroundColor: ghostColor,
            .paragraphStyle: para
        ]
        NSAttributedString(string: suggestion.ghostSuffix + "  Tab", attributes: attrs).draw(in: drawRect)
    }

    /// Tab inside a natural template jumps to the next placeholder left on the line ("总金额 分 加仓次数 次 …").
    private func selectNextPlaceholder(after sel: NSRange) -> Bool {
        let ns = string as NSString
        let lineRange = ns.lineRange(for: NSRange(location: sel.location, length: 0))
        let searchStart = NSMaxRange(sel)
        guard searchStart <= NSMaxRange(lineRange) else { return false }
        let window = NSRange(location: searchStart, length: NSMaxRange(lineRange) - searchStart)
        var best: NSRange?
        for placeholder in CalcPadSuggestion.naturalPlaceholders {
            let found = ns.range(of: placeholder, options: .literal, range: window)
            if found.location != NSNotFound, found.location < (best?.location ?? .max) { best = found }
        }
        guard let best else { return false }
        setSelectedRange(best)
        needsDisplay = true
        return true
    }

    override func insertTab(_ sender: Any?) {        let sel = selectedRange()
        let ns = string as NSString

        if sel.length == 0, let item = currentSuggestion() {
            let inserted = item.isNatural ? item.ghostSuffix : "(" + item.templateParams.joined(separator: ", ") + ")"
            let insertRange = NSRange(location: sel.location, length: 0)
            if shouldChangeText(in: insertRange, replacementString: inserted) {
                replaceCharacters(in: insertRange, with: inserted)
                didChangeText()
                let first = (inserted as NSString).range(of: item.templateParams[0])
                setSelectedRange(NSRange(location: sel.location + first.location, length: first.length))
                needsDisplay = true
                return
            }
        }

        if sel.location <= ns.length, selectNextPlaceholder(after: sel) { return }
        if sel.location <= ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: sel.location, length: 0))
            let lineText = ns.substring(with: lineRange) as NSString
            let relPos = sel.location - lineRange.location
            let relEnd = NSMaxRange(sel) - lineRange.location

            var openPos = NSNotFound
            for idx in stride(from: min(relPos, lineText.length) - 1, through: 0, by: -1) {
                let ch = lineText.character(at: idx)
                if ch == 41 { break }
                if ch == 40 { openPos = idx; break }
            }
            if openPos != NSNotFound {
                var closePos = NSNotFound
                for idx in openPos..<lineText.length {
                    if lineText.character(at: idx) == 41 { closePos = idx; break }
                }
                if closePos != NSNotFound && relPos <= closePos {
                    let searchStart = min(relEnd, closePos)
                    var nextComma = NSNotFound
                    for idx in searchStart..<closePos {
                        if lineText.character(at: idx) == 44 { nextComma = idx; break }
                    }
                    if nextComma != NSNotFound {
                        var argStart = nextComma + 1
                        while argStart < closePos && lineText.character(at: argStart) == 32 { argStart += 1 }
                        var argEnd = closePos
                        for idx in argStart..<closePos {
                            if lineText.character(at: idx) == 44 { argEnd = idx; break }
                        }
                        while argEnd > argStart && lineText.character(at: argEnd - 1) == 32 { argEnd -= 1 }
                        setSelectedRange(NSRange(location: lineRange.location + argStart, length: max(0, argEnd - argStart)))
                        needsDisplay = true
                        return
                    } else {
                        setSelectedRange(NSRange(location: lineRange.location + closePos + 1, length: 0))
                        needsDisplay = true
                        return
                    }
                }
            }
        }

        super.insertTab(sender)
    }

    /// The line fragment includes the 10 pt line spacing below the text, which would make the caret
    /// hang below the glyphs; keep it to the font's own line height.
    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        var caret = rect
        caret.size.height = min(rect.height, bandHeight)
        super.drawInsertionPoint(in: caret, color: SoulverTheme.accentNS(dark: isDarkTheme), turnedOn: flag)
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting stillSelectingFlag: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        needsDisplay = true
    }

    // MARK: Line numbers

    static let baseInset: CGFloat = 12
    private static let numberFont = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)

    static func gutterWidth(lineCount: Int) -> CGFloat {
        CGFloat(max(2, String(lineCount).count)) * 6.5 + 8
    }

    var showsLineNumbers = false {
        didSet { if oldValue != showsLineNumbers { updateGutter() } }
    }
    private(set) var gutterWidth: CGFloat = 0

    /// The gutter widens the left inset only; half goes into the symmetric inset and half into the origin shift.
    func updateGutter() {
        let width = showsLineNumbers ? Self.gutterWidth(lineCount: lineStarts.count) : 0
        guard width != gutterWidth else { return }
        gutterWidth = width
        textContainerInset = NSSize(width: Self.baseInset + width / 2, height: textContainerInset.height)
        invalidateTextContainerOrigin()
        needsDisplay = true
    }

    override var textContainerOrigin: NSPoint {
        var origin = super.textContainerOrigin
        origin.x += gutterWidth / 2
        return origin
    }

    private func drawLineNumbers(in rect: NSRect) {
        guard gutterWidth > 0, let lm = layoutManager, let tc = textContainer else { return }
        let origin = textContainerOrigin
        let length = (string as NSString).length
        let glyphs = lm.glyphRange(forBoundingRect: rect.offsetBy(dx: -origin.x, dy: -origin.y), in: tc)
        let chars = lm.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let first = lineIndex(forCharacter: chars.location)
        let last = lineIndex(forCharacter: NSMaxRange(chars))
        let caret = caretLine
        let dim = isDarkTheme ? NSColor.white.withAlphaComponent(0.26) : NSColor.black.withAlphaComponent(0.24)
        let lit = isDarkTheme ? NSColor.white.withAlphaComponent(0.62) : NSColor.black.withAlphaComponent(0.55)
        for line in first...max(first, last) where line < lineStarts.count {
            let start = lineStarts[line]
            let frag: NSRect
            if start >= length {
                frag = lm.extraLineFragmentRect
                guard frag.height > 0 else { continue }
            } else {
                frag = lm.lineFragmentRect(forGlyphAt: lm.glyphIndexForCharacter(at: start), effectiveRange: nil)
            }
            let label = NSAttributedString(string: "\(line + 1)", attributes: [
                .font: Self.numberFont,
                .foregroundColor: line == caret ? lit : dim
            ])
            let size = label.size()
            label.draw(at: NSPoint(x: origin.x - 8 - size.width, y: origin.y + frag.minY + (bandHeight - size.height) / 2))
        }
    }
}
// MARK: - Syntax-Highlighted NSViewRepresentable with Live Pill Serialization

private struct SoulverTextView: NSViewRepresentable {
    @Binding var text: String
    var isDarkTheme: Bool
    var definedVariables: [String]
    var lineDisplayMap: [Int: String]
    @Binding var pendingInsertRef: (id: UUID, lineNo: Int)?
    var showLineNumbers: Bool
    var caretToEndToken: UUID?
    let sync: CalcPadEditorSync

    static let fontSize: CGFloat = 14
    static let font = NSFont.systemFont(ofSize: fontSize, weight: .regular)

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    private static func makeParagraphStyle() -> NSParagraphStyle {
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 8
        return para
    }

    static func baseAttributes(dark: Bool) -> [NSAttributedString.Key: Any] {
        let color = dark
            ? NSColor(srgbRed: 0.88, green: 0.90, blue: 0.94, alpha: 1.0)
            : NSColor(srgbRed: 0.16, green: 0.16, blue: 0.18, alpha: 1.0)
        return [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: makeParagraphStyle()
        ]
    }

    static func applyChrome(to textView: SoulverNSTextView, dark: Bool) {
        textView.isDarkTheme = dark
        let accent = SoulverTheme.accentNS(dark: dark)
        textView.insertionPointColor = accent
        textView.selectedTextAttributes = [.backgroundColor: accent.withAlphaComponent(dark ? 0.30 : 0.20)]
        textView.needsDisplay = true
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        scrollView.autohidesScrollers = true
        scrollView.contentView.postsBoundsChangedNotifications = true

        let textView = SoulverNSTextView()
        textView.delegate = context.coordinator
        textView.textStorage?.delegate = context.coordinator
        textView.isRichText = true
        textView.importsGraphics = false
        textView.drawsBackground = false
        textView.allowsUndo = true
        textView.font = Self.font
        textView.defaultParagraphStyle = Self.makeParagraphStyle()
        textView.typingAttributes = Self.baseAttributes(dark: isDarkTheme)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        Self.applyChrome(to: textView, dark: isDarkTheme)
        textView.textContainerInset = NSSize(width: SoulverNSTextView.baseInset, height: 6)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: 320, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true

        scrollView.documentView = textView
        let coordinator = context.coordinator
        coordinator.textView = textView
        coordinator.scrollView = scrollView
        coordinator.attach()

        NotificationCenter.default.addObserver(
            coordinator,
            selector: #selector(Coordinator.boundsDidChange),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
        NotificationCenter.default.addObserver(
            coordinator,
            selector: #selector(Coordinator.frameDidChange),
            name: NSView.frameDidChangeNotification,
            object: scrollView
        )
        NotificationCenter.default.addObserver(
            coordinator,
            selector: #selector(Coordinator.windowDidResignKey(_:)),
            name: NSWindow.didResignKeyNotification,
            object: nil
        )

        coordinator.loadSerializedText(text, into: textView)
        textView.showsLineNumbers = showLineNumbers
        coordinator.lastCaretToEndToken = caretToEndToken
        DispatchQueue.main.async { coordinator.syncLayoutMetrics() }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        let themeChanged = coordinator.lastDarkTheme != isDarkTheme
        let varsChanged = coordinator.lastDefinedVariables != definedVariables
        coordinator.parent = self
        guard let textView = coordinator.textView else { return }
        coordinator.isUpdating = true
        defer { coordinator.isUpdating = false }

        if themeChanged { Self.applyChrome(to: textView, dark: isDarkTheme) }
        if textView.showsLineNumbers != showLineNumbers {
            textView.showsLineNumbers = showLineNumbers
            DispatchQueue.main.async { coordinator.syncLayoutMetrics() }
        }

        // Clicking a right-hand answer inserts a live value pill at the caret; deferred so the edit
        // and its binding write happen outside SwiftUI's update pass.
        if let pending = pendingInsertRef, coordinator.lastInsertedRefID != pending.id {
            coordinator.lastInsertedRefID = pending.id
            DispatchQueue.main.async {
                coordinator.insertLineRefPill(lineNo: pending.lineNo)
                pendingInsertRef = nil
            }
        }

        // Reload only when the text changed outside the editor (sheet switch, template insert, reset).
        if text != coordinator.lastSerialized {
            let selected = textView.selectedRange()
            coordinator.loadSerializedText(text, into: textView)
            let length = (textView.string as NSString).length
            if caretToEndToken != coordinator.lastCaretToEndToken {
                // An inserted formula lands at the end of the sheet; the caret follows it.
                coordinator.lastCaretToEndToken = caretToEndToken
                textView.setSelectedRange(NSRange(location: length, length: 0))
                DispatchQueue.main.async {
                    textView.window?.makeFirstResponder(textView)
                    textView.scrollRangeToVisible(NSRange(location: length, length: 0))
                }
            } else {
                textView.setSelectedRange(NSRange(location: min(selected.location, length), length: 0))
            }
            DispatchQueue.main.async { coordinator.syncLayoutMetrics() }
            return
        }

        let pillsChanged = coordinator.refreshPillValues(in: textView)
        if themeChanged || varsChanged {
            coordinator.applyHighlighting(to: textView, dark: isDarkTheme, in: nil)
        }
        if pillsChanged || themeChanged {
            textView.needsDisplay = true
            DispatchQueue.main.async { coordinator.syncLayoutMetrics() }
        }
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
        var parent: SoulverTextView
        weak var textView: SoulverNSTextView?
        weak var scrollView: NSScrollView?
        var lastDarkTheme: Bool = false
        var lastDefinedVariables: [String] = []
        var lastInsertedRefID: UUID?
        var lastCaretToEndToken: UUID?
        /// What the editor last reported, so updates can tell external changes from our own echo.
        var lastSerialized = ""
        var isUpdating = false
        private var lastPlain = ""
        private var lastLineCount = 1
        private var isMutating = false
        private var dirtyRange: NSRange?
        private var variableRegex: NSRegularExpression?
        private var variableRegexKey: [String] = []
        private var flagsMonitor: Any?

        init(parent: SoulverTextView) {
            self.parent = parent
            self.lastDarkTheme = parent.isDarkTheme
            self.lastDefinedVariables = parent.definedVariables
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
            if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
        }

        func attach() {
            let sync = parent.sync
            sync.onAnswerHover = { [weak self] line in self?.textView?.answerHoverLine = line }
            textView?.onHoverLine = { [weak sync] line in sync?.editorHoverLine = line }
            flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak sync] event in
                let held = event.modifierFlags.contains(.option)
                if sync?.optionHeld != held { sync?.optionHeld = held }
                return event
            }
        }

        /// Writes to the shared sync object directly, or on the next turn when SwiftUI is mid-update.
        private func publish(_ change: @escaping @MainActor (CalcPadEditorSync) -> Void) {
            let sync = parent.sync
            if isUpdating {
                DispatchQueue.main.async { change(sync) }
            } else {
                change(sync)
            }
        }

        private func display(forLine lineNo: Int) -> String {
            guard lineNo > 0 else { return "—" }
            return parent.lineDisplayMap[lineNo] ?? "L\(lineNo)"
        }

        // MARK: Serialization

        /// Serializes storage to plain text, replacing LineRefAttachment (\u{FFFC}) with {{L<n>}}.
        func serialize(_ tv: NSTextView) -> String {
            guard let storage = tv.textStorage else { return tv.string }
            let ns = storage.string as NSString
            guard storage.containsAttachments(in: NSRange(location: 0, length: ns.length)) else { return storage.string }
            var out = ""
            out.reserveCapacity(ns.length)
            var i = 0
            while i < ns.length {
                if ns.character(at: i) == 0xFFFC,
                   let att = storage.attribute(.attachment, at: i, effectiveRange: nil) as? LineRefAttachment {
                    out += "{{L\(att.targetLine)}}"
                    i += 1
                } else {
                    var j = i + 1
                    while j < ns.length && ns.character(at: j) != 0xFFFC { j += 1 }
                    out += ns.substring(with: NSRange(location: i, length: j - i))
                    i = j
                }
            }
            return out
        }

        private static let pillRegex = try! NSRegularExpression(pattern: #"\{\{[Ll]([0-9]+)\}\}"#)

        /// Loads plain text, converting {{L<n>}} markers into live pills, and starts a fresh undo history.
        func loadSerializedText(_ raw: String, into tv: SoulverNSTextView) {
            guard let storage = tv.textStorage else { return }
            isMutating = true
            defer { isMutating = false }

            let result = NSMutableAttributedString()
            let baseAttrs = SoulverTextView.baseAttributes(dark: parent.isDarkTheme)
            let ns = raw as NSString
            var cursor = 0
            for m in Self.pillRegex.matches(in: raw, range: NSRange(location: 0, length: ns.length)) {
                if m.range.location > cursor {
                    let chunk = ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
                    result.append(NSAttributedString(string: chunk, attributes: baseAttrs))
                }
                if let lineNo = Int(ns.substring(with: m.range(at: 1))) {
                    let att = LineRefAttachment(targetLine: lineNo, displayText: display(forLine: lineNo), dark: parent.isDarkTheme)
                    let attStr = NSMutableAttributedString(attachment: att)
                    attStr.addAttributes(baseAttrs, range: NSRange(location: 0, length: attStr.length))
                    result.append(attStr)
                }
                cursor = NSMaxRange(m.range)
            }
            if cursor < ns.length {
                let tail = ns.substring(with: NSRange(location: cursor, length: ns.length - cursor))
                result.append(NSAttributedString(string: tail, attributes: baseAttrs))
            }

            storage.setAttributedString(result)
            dirtyRange = nil
            tv.rebuildLineStarts()
            lastPlain = tv.string
            lastLineCount = tv.lineStarts.count
            lastSerialized = raw
            // Undo steps recorded against another sheet's text would corrupt this one.
            tv.undoManager?.removeAllActions()
            applyHighlighting(to: tv, dark: parent.isDarkTheme, in: nil)
        }

        func insertLineRefPill(lineNo: Int) {
            guard let tv = textView, let storage = tv.textStorage else { return }
            let sel = tv.selectedRange()
            let ns = storage.string as NSString
            let needsLeadingSpace: Bool = {
                guard sel.location > 0 && sel.location <= ns.length else { return false }
                let prev = ns.character(at: sel.location - 1)
                return prev != 32 && prev != 10 && prev != 40
            }()
            let baseAttrs = SoulverTextView.baseAttributes(dark: parent.isDarkTheme)
            let att = LineRefAttachment(targetLine: lineNo, displayText: display(forLine: lineNo), dark: parent.isDarkTheme)

            let piece = NSMutableAttributedString()
            if needsLeadingSpace { piece.append(NSAttributedString(string: " ", attributes: baseAttrs)) }
            let attStr = NSMutableAttributedString(attachment: att)
            attStr.addAttributes(baseAttrs, range: NSRange(location: 0, length: attStr.length))
            piece.append(attStr)
            piece.append(NSAttributedString(string: " ", attributes: baseAttrs))

            // Going through shouldChangeText/didChangeText keeps the insertion on the undo stack.
            guard tv.shouldChangeText(in: sel, replacementString: piece.string) else { return }
            storage.replaceCharacters(in: sel, with: piece)
            tv.didChangeText()
            tv.setSelectedRange(NSRange(location: sel.location + piece.length, length: 0))
            tv.window?.makeFirstResponder(tv)
        }

        func refreshPillValues(in tv: NSTextView) -> Bool {
            guard let storage = tv.textStorage else { return false }
            let full = NSRange(location: 0, length: storage.length)
            guard storage.containsAttachments(in: full) else { return false }
            var changed = false
            storage.enumerateAttribute(.attachment, in: full) { val, range, _ in
                if let att = val as? LineRefAttachment {
                    if att.update(displayText: display(forLine: att.targetLine), dark: parent.isDarkTheme) {
                        changed = true
                        tv.layoutManager?.invalidateLayout(forCharacterRange: range, actualCharacterRange: nil)
                        tv.layoutManager?.invalidateDisplay(forCharacterRange: range)
                    }
                }
            }
            return changed
        }

        /// Keeps pills pointing at the same line when lines are inserted or removed above it.
        private func remapPills(from old: String, to new: String, in tv: SoulverNSTextView) {
            guard let storage = tv.textStorage else { return }
            let full = NSRange(location: 0, length: storage.length)
            guard storage.containsAttachments(in: full) else { return }
            // Undo and redo restore targets from their own registered actions; diffing the restored text
            // would treat a re-inserted line as new and leave pills pointing at the wrong line.
            let undo = tv.undoManager
            if undo?.isUndoing == true || undo?.isRedoing == true { return }
            let map = CalcPadLineMap.map(old: old.components(separatedBy: "\n"), new: new.components(separatedBy: "\n"))
            storage.enumerateAttribute(.attachment, in: full) { val, _, _ in
                guard let att = val as? LineRefAttachment, att.targetLine > 0 else { return }
                let oldIndex = att.targetLine - 1
                let mapped = oldIndex < map.count ? map[oldIndex] : nil
                setTarget(att, mapped.map { $0 + 1 } ?? 0, undo: undo)
            }
        }

        private func setTarget(_ att: LineRefAttachment, _ value: Int, undo: UndoManager?) {
            let old = att.targetLine
            guard old != value else { return }
            att.targetLine = value
            undo?.registerUndo(withTarget: att) { [weak self] att in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.setTarget(att, old, undo: undo)
                    self.pillTargetsRestored()
                }
            }
        }

        private func pillTargetsRestored() {
            guard let tv = textView else { return }
            let serialized = serialize(tv)
            guard serialized != lastSerialized else { return }
            lastSerialized = serialized
            parent.text = serialized
        }

        // MARK: Delegates

        nonisolated func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                                     range editedRange: NSRange, changeInLength delta: Int) {
            guard editedMask.contains(.editedCharacters) else { return }
            MainActor.assumeIsolated {
                guard !isMutating else { return }
                dirtyRange = dirtyRange.map { NSUnionRange($0, editedRange) } ?? editedRange
            }
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = textView, !isMutating else { return }
            let plain = tv.string
            if tv.lineStarts.count != lastLineCount {
                remapPills(from: lastPlain, to: plain, in: tv)
            }
            lastPlain = plain
            lastLineCount = tv.lineStarts.count
            let serialized = serialize(tv)
            lastSerialized = serialized
            parent.text = serialized

            let length = (plain as NSString).length
            let dirty = dirtyRange ?? NSRange(location: 0, length: length)
            dirtyRange = nil
            let location = min(dirty.location, length)
            let span = NSRange(location: location, length: min(dirty.length, length - location))
            applyHighlighting(to: tv, dark: parent.isDarkTheme, in: (plain as NSString).paragraphRange(for: span))
            tv.needsDisplay = true
            syncLayoutMetrics()
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = textView else { return }
            tv.typingAttributes = SoulverTextView.baseAttributes(dark: parent.isDarkTheme)
            let line = tv.caretLine
            if parent.sync.caretLine != line { publish { $0.caretLine = line } }
        }

        @objc func boundsDidChange() {
            guard let scrollView else { return }
            let y = scrollView.contentView.bounds.origin.y
            if parent.sync.scrollY != y { publish { $0.scrollY = y } }
        }

        @objc func frameDidChange() {
            DispatchQueue.main.async { [weak self] in
                self?.syncLayoutMetrics()
            }
        }

        @objc func windowDidResignKey(_ notification: Notification) {
            guard let window = notification.object as? NSWindow, window === textView?.window else { return }
            if parent.sync.optionHeld { publish { $0.optionHeld = false } }
            textView?.needsDisplay = true
        }

        // MARK: Highlighting

        private static let currencyRegex = try! NSRegularExpression(pattern: #"[$¥￥€£]|(?i)(?<![A-Za-z])(USD|USDT|USDC|CNY|RMB|HKD|EUR|GBP|JPY|KRW|TWD|SGD|AUD|CAD|CHF|BTC|ETH|SOL|BNB|HYPE|DOGE|XRP|XAU)(?![A-Za-z])|美元|美金|人民币|欧元|英镑|港币|日元|比特币|以太坊"#)
        private static let numberRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}_])[0-9][0-9,]*(?:\.[0-9]+)?(?:%|万|千|亿|k|K|m|M|天)?"#)
        private static let keywordRegex = try! NSRegularExpression(pattern: #"(?i)\b(APR|APY|DCA|CAGR|pyramid|avg|yield|tp|subtotal|daily|day|monthly|month|weekly|week|hourly|continuous|to|in|of)\b|年化|收益|利息|定投|均价|补仓|金字塔|止盈|胜率|盈亏比|风险回报比|保本|回本|弥补|小计|月化|日化|周化|按日|按月|按周|按季|连续|转为|转成|换算|转"#)
        private static let operatorRegex = try! NSRegularExpression(pattern: #"[+\-*/^=@:×÷→]"#)
        private static let placeholderRegex = try! NSRegularExpression(pattern: #"最高价|最低价|总金额|订单数量|加仓次数|间隔(?=%)|入场价|金额[12](?=@)|(?<=@)价格[12]|成本|现值|持有期|胜率(?=[,)])|盈亏比(?=\))|亏损%"#)

        private func variablePattern() -> NSRegularExpression? {
            let names = parent.definedVariables
            if names == variableRegexKey { return variableRegex }
            variableRegexKey = names
            guard !names.isEmpty else { variableRegex = nil; return nil }
            let escaped = names
                .sorted { $0.count > $1.count }
                .map { NSRegularExpression.escapedPattern(for: $0) }
                .joined(separator: "|")
            variableRegex = try? NSRegularExpression(pattern: escaped)
            return variableRegex
        }

        /// Restyles only `range` (whole paragraphs) when given; nil restyles the full document.
        func applyHighlighting(to tv: NSTextView, dark: Bool, in range: NSRange?) {
            guard let storage = tv.textStorage else { return }
            lastDarkTheme = dark
            lastDefinedVariables = parent.definedVariables
            let baseAttrs = SoulverTextView.baseAttributes(dark: dark)
            defer { tv.typingAttributes = baseAttrs }
            let fullText = storage.string as NSString
            let target = range.map { NSIntersectionRange($0, NSRange(location: 0, length: fullText.length)) }
                ?? NSRange(location: 0, length: fullText.length)
            guard target.length > 0 else { return }

            let wasMutating = isMutating
            isMutating = true
            defer { isMutating = wasMutating }

            let boldFont = NSFont.systemFont(ofSize: 15, weight: .semibold)
            let mediumFont = NSFont.systemFont(ofSize: 15, weight: .medium)
            let numFont = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .regular)

            let headerColor = dark ? NSColor.white : NSColor(srgbRed: 0.11, green: 0.11, blue: 0.13, alpha: 1.0)
            let hashColor = dark ? NSColor.white.withAlphaComponent(0.35) : NSColor.black.withAlphaComponent(0.32)
            let commentColor = dark ? NSColor.white.withAlphaComponent(0.36) : NSColor.black.withAlphaComponent(0.34)
            let numberColor = dark
                ? NSColor(srgbRed: 0.30, green: 0.72, blue: 1.0, alpha: 1.0)
                : NSColor(srgbRed: 0.0, green: 0.48, blue: 1.0, alpha: 1.0)
            let currencyColor = dark
                ? NSColor(srgbRed: 0.91, green: 0.48, blue: 0.98, alpha: 1.0)
                : NSColor(srgbRed: 0.78, green: 0.30, blue: 0.88, alpha: 1.0)
            let keywordColor = dark
                ? NSColor(srgbRed: 0.37, green: 0.92, blue: 0.83, alpha: 1.0)
                : NSColor(srgbRed: 0.05, green: 0.58, blue: 0.53, alpha: 1.0)
            let varColor = dark
                ? NSColor(srgbRed: 0.29, green: 0.87, blue: 0.50, alpha: 1.0)
                : NSColor(srgbRed: 0.08, green: 0.62, blue: 0.24, alpha: 1.0)
            let opColor = dark
                ? NSColor(srgbRed: 0.98, green: 0.75, blue: 0.15, alpha: 0.95)
                : NSColor(srgbRed: 0.85, green: 0.47, blue: 0.02, alpha: 0.95)

            storage.beginEditing()
            defer { storage.endEditing() }
            // addAttributes keeps the attachment attribute on pills while resetting styling.
            storage.addAttributes(baseAttrs, range: target)

            var protectedRanges: [NSRange] = []
            var lineStart = target.location
            while lineStart < NSMaxRange(target) {
                let lineRange = fullText.lineRange(for: NSRange(location: lineStart, length: 0))
                let lineStr = fullText.substring(with: lineRange)
                let trimmed = lineStr.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("#") {
                    protectedRanges.append(lineRange)
                    storage.addAttributes([.font: boldFont, .foregroundColor: headerColor], range: lineRange)
                    let hashNSRange = (lineStr as NSString).range(of: "#")
                    if hashNSRange.location != NSNotFound {
                        storage.addAttribute(.foregroundColor, value: hashColor,
                                             range: NSRange(location: lineRange.location + hashNSRange.location, length: 1))
                    }
                } else if trimmed.hasPrefix("//") {
                    protectedRanges.append(lineRange)
                    storage.addAttribute(.foregroundColor, value: commentColor, range: lineRange)
                } else {
                    let commentRange = (lineStr as NSString).range(of: "//")
                    if commentRange.location != NSNotFound {
                        let r = NSRange(location: lineRange.location + commentRange.location,
                                        length: lineRange.length - commentRange.location)
                        protectedRanges.append(r)
                        storage.addAttribute(.foregroundColor, value: commentColor, range: r)
                    }
                    if let eq = lineStr.firstIndex(of: "=") {
                        let lhs = String(lineStr[..<eq])
                        if !lhs.contains("+") && !lhs.contains("-") && !lhs.contains("*") && !lhs.contains("/") {
                            let nsLen = (lhs as NSString).length
                            if nsLen > 0 {
                                storage.addAttribute(.foregroundColor, value: varColor,
                                                     range: NSRange(location: lineRange.location, length: nsLen))
                            }
                        }
                    }
                }
                lineStart = NSMaxRange(lineRange)
            }

            func apply(_ regex: NSRegularExpression?, _ attrs: [NSAttributedString.Key: Any]) {
                guard let regex else { return }
                for m in regex.matches(in: fullText as String, range: target)
                where !protectedRanges.contains(where: { NSIntersectionRange($0, m.range).length > 0 }) {
                    storage.addAttributes(attrs, range: m.range)
                }
            }

            apply(Self.currencyRegex, [.font: mediumFont, .foregroundColor: currencyColor])
            apply(Self.numberRegex, [.font: numFont, .foregroundColor: numberColor])
            apply(Self.keywordRegex, [.font: mediumFont, .foregroundColor: keywordColor])
            apply(variablePattern(), [.font: mediumFont, .foregroundColor: varColor])
            apply(Self.operatorRegex, [.foregroundColor: opColor])
            apply(Self.placeholderRegex, [.foregroundColor: commentColor])
        }

        // MARK: Layout metrics for the answer column

        func syncLayoutMetrics() {
            guard let tv = textView, let lm = tv.layoutManager, let tc = tv.textContainer else { return }
            lm.ensureLayout(for: tc)
            let insetY = tv.textContainerInset.height
            let length = (tv.string as NSString).length
            var offsets: [Int: CGFloat] = [:]
            offsets.reserveCapacity(tv.lineStarts.count)
            for (lineIndex, start) in tv.lineStarts.enumerated() {
                if start < length {
                    let glyphIndex = lm.glyphIndexForCharacter(at: start)
                    if glyphIndex < lm.numberOfGlyphs {
                        offsets[lineIndex] = lm.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil).minY + insetY
                    }
                } else {
                    let extra = lm.extraLineFragmentRect
                    if extra.height > 0 { offsets[lineIndex] = extra.minY + insetY }
                }
            }
            let band = ceil(lm.defaultLineHeight(for: SoulverTextView.font))
            tv.bandHeight = band
            let scrollY = scrollView?.contentView.bounds.origin.y ?? 0
            let sync = parent.sync
            guard sync.lineOffsets != offsets || sync.lineBand != band || sync.scrollY != scrollY else { return }
            publish { sync in
                if sync.lineOffsets != offsets { sync.lineOffsets = offsets }
                if sync.lineBand != band { sync.lineBand = band }
                if sync.scrollY != scrollY { sync.scrollY = scrollY }
            }
        }
    }
}
