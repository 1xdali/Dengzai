import AppKit
import SwiftUI

@MainActor final class AnswerBookWindow: NSObject, NSWindowDelegate, AuxiliaryWindowControlling {
    static let shared = AnswerBookWindow()
    static var title: String { L("答案之书 · 灯仔") }
    private static let size = NSSize(width: 548, height: 450)
    /// Where the answers come from; the app points this at the installed `answer-book` plugin.
    static var catalog: (@Sendable () async throws -> [BookAnswer])?

    private(set) var window: NSWindow?
    private var model: AnswerBookModel?
    var isKey: Bool { window?.isKeyWindow == true || window?.attachedSheet?.isKeyWindow == true }

    init(model: AnswerBookModel? = nil) { self.model = model; super.init() }

    var settingsModel: AnswerBookModel {
        if let model { return model }
        let model = AnswerBookModel(disk: AnswerBookDisk(file: DengzaiData.current.directory(.answerBook).appendingPathComponent("book.json"))) {
            try await Self.catalog?() ?? []
        }
        self.model = model
        return model
    }

    func show() { show(model: settingsModel) }

    func show(model: AnswerBookModel) {
        self.model = model
        let window = self.window ?? makeWindow()
        window.title = Self.title
        if window.contentViewController == nil {
            let host = NSHostingController(rootView: AnswerBookView(model: model) { [weak self] in self?.window?.close() })
            host.sizingOptions = []
            host.view.wantsLayer = true
            host.view.layer?.cornerRadius = 15
            host.view.layer?.masksToBounds = true
            window.contentViewController = host
            window.setContentSize(Self.size)
        }
        model.open()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func makeWindow() -> NSWindow {
        let window = ControlFloatingPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                                          styleMask: [.borderless], backing: .buffered, defer: false)
        window.title = Self.title
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        return window
    }

    func closeIfKey() -> Bool {
        guard isKey, let window else { return false }
        if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .cancel) }
        else { window.close() }
        return true
    }

    func windowWillClose(_ notification: Notification) {
        model?.dismiss()
        if let window, let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .cancel) }
        window?.contentViewController = nil
        window?.contentView = NSView()
    }

    func finish() async {
        window?.close()
        await model?.finish()
    }

    /// Before the plugin is removed or replaced: close the book and drop the loaded answers so a
    /// reinstall reads the library again from the new package.
    func unload() async {
        await finish()
        model?.resetCatalog()
    }
}

private struct BookAction: ButtonStyle {
    var primary = false
    var minWidth: CGFloat? = nil
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 16).frame(minWidth: minWidth).frame(height: 32)
            .foregroundStyle(primary ? BookPalette.ink : BookPalette.cream)
            .background(primary ? BookPalette.gold.opacity(configuration.isPressed ? 0.75 : 1) : .white.opacity(configuration.isPressed ? 0.16 : 0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(BookPalette.gold.opacity(primary ? 0 : 0.25), lineWidth: 1))
            .opacity(enabled ? 1 : 0.48)
            .contentShape(Capsule())
    }
}

private struct BookToolbarAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 10)
            .frame(minWidth: 74).frame(height: 28)
            .background(.white.opacity(configuration.isPressed ? 0.16 : 0.08), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
    }
}

/// What is printed on the right-hand page: the answer in Chinese, its English line beneath, and
/// the folio at the foot, set like a printed page rather than a card.
struct BookPageInk: View {
    let reading: BookReading
    let script: BookScript
    var language: AppLanguage = AppLocalization.shared.current

    private var prefersEnglishPrimary: Bool {
        language == .english && !reading.answer.english.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(spacing: 12) {
                if prefersEnglishPrimary {
                    Text(reading.answer.english)
                        .font(.custom("Baskerville", size: reading.answer.english.count > 28 ? 18 : 22, relativeTo: .body))
                        .foregroundStyle(BookPalette.ink).lineSpacing(4)
                    Text(script.display(reading.answer.text))
                        .font(BookPalette.serif(13, script: script))
                        .foregroundStyle(BookPalette.ink.opacity(0.62)).lineSpacing(2)
                } else {
                    Text(script.display(reading.answer.text)).font(BookPalette.serif(reading.answer.text.count > 12 ? 20 : 24, script: script))
                        .foregroundStyle(BookPalette.ink).lineSpacing(5)
                    if !reading.answer.english.isEmpty {
                        Text(reading.answer.english).font(.custom("Baskerville-Italic", size: 13.5, relativeTo: .body))
                            .foregroundStyle(BookPalette.ink.opacity(0.72)).lineSpacing(2)
                    }
                }
            }.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 26).offset(y: -6)
            Spacer(minLength: 0)
            Text("\(reading.answer.page)").font(.custom("Baskerville", size: 9, relativeTo: .caption2))
                .foregroundStyle(Color(red: 0.33, green: 0.24, blue: 0.16).opacity(0.7)).frame(height: 40, alignment: .center)
        }.frame(width: BookGeometry.leaf.width, height: BookGeometry.leaf.height)
            .accessibilityElement(children: .combine)
    }
}

struct AnswerBookView: View {
    private enum Page: Equatable { case book, question, history, detail(BookQuestion) }
    @ObservedObject var model: AnswerBookModel
    @ObservedObject private var languageStore = AppLanguageStore.shared
    let hide: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = Page.book
    @State private var question = ""
    @State private var deleting: BookQuestion?
    @State private var peek = false
    @FocusState private var editing: Bool
    private func text(_ value: String) -> String { model.script.display(value) }
    private func ui(_ localized: String) -> String {
        languageStore.effective == .simplifiedChinese ? model.script.display(localized) : localized
    }

    var body: some View {
        VStack(spacing: 6) {
            toolbar
            if page == .book { book } else { secondary }
        }
        .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            RadialGradient(colors: [Color(red: 0.23, green: 0.155, blue: 0.112), BookPalette.room], center: .center, startRadius: 45, endRadius: 415)
        }
        .foregroundStyle(BookPalette.cream)
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in model.refreshDate() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.refreshDate() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in model.refreshDate() }
        .onChange(of: model.script) { _ in peek = false }
        .onChange(of: languageStore.effective) { _ in peek = false }
        .onChange(of: model.questions) { entries in
            if case .detail(let entry) = page, !entries.contains(where: { $0.id == entry.id }) { page = .history }
        }
        .background(confirmationAnchor)
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            if page != .book {
                Button(ui(page == .history || page == .question ? L("返回书页") : L("返回记录"))) {
                    if case .detail = page { page = .history } else { page = .book }
                }.buttonStyle(BookToolbarAction()).disabled(model.writing)
            }
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                ForEach(BookScript.allCases) { script in
                    Button {
                        model.script = script
                    } label: {
                        Text(script.label).font(.system(size: 11, weight: .medium)).frame(width: 36, height: 24)
                            .foregroundStyle(script == model.script ? BookPalette.gold : BookPalette.muted)
                            .background(.white.opacity(script == model.script ? 0.11 : 0), in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityAddTraits(script == model.script ? .isSelected : [])
                }
            }.padding(2).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .disabled(!model.canChangeScript)
            Button(ui(L("收起")), action: foldOrHide).buttonStyle(BookToolbarAction())
                .keyboardShortcut(.cancelAction)
        }
    }

    private func foldOrHide() {
        if page == .book, case .revealed = model.face, !model.writing {
            model.closeBook()
        } else { hide() }
    }

    private func finished(_ token: UUID) {
        let folding = model.face == .closing(token)
        model.animationFinished(token)
        if folding { hide() }
    }

    /// Invisible hands on the book: the cover lifts under the pointer and opens on a click; on an
    /// open book the right page lifts its corner and turns forward, the left page turns back.
    @ViewBuilder private var pageHandles: some View {
        let leaf = BookGeometry.leaf
        switch model.face {
        case .closed:
            Button(action: { peek = false; model.turn() }) { Color.clear.frame(width: BookGeometry.board.width, height: BookGeometry.board.height).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel(ui(L("翻开答案之书"))).disabled(!model.ready)
                .onHover { hovering in peek = hovering && model.ready; (hovering ? NSCursor.pointingHand : NSCursor.arrow).set() }
                .offset(x: 0, y: BookGeometry.answerOffset.height)
        case .revealed:
            HStack(spacing: 0) {
                pageHandle(.backward, label: ui(L("向前翻页"))).frame(width: leaf.width, height: leaf.height)
                pageHandle(.forward, label: ui(L("向后翻页"))).frame(width: leaf.width, height: leaf.height)
                    .onHover { peek = $0 && model.canTurnPage(.forward) }
            }.offset(y: BookGeometry.answerOffset.height)
        default: EmptyView()
        }
    }

    private func pageHandle(_ direction: AnswerBookModel.Direction, label: String) -> some View {
        let available = model.canTurnPage(direction)
        return Color.clear.contentShape(Rectangle())
            .onHover { ($0 && available ? NSCursor.pointingHand : NSCursor.arrow).set() }
            .gesture(DragGesture(minimumDistance: 0).onEnded { drag in
                let pushed = direction == .forward ? drag.translation.width < -18 : drag.translation.width > 18
                let tapped = hypot(drag.translation.width, drag.translation.height) < 5
                guard pushed || tapped, !model.writing else { return }
                peek = false
                model.turn(direction)
            })
            .accessibilityElement().accessibilityLabel(label).accessibilityAddTraits(.isButton)
            .accessibilityAction { if available { peek = false; model.turn(direction) } }
            .disabled(!available)
    }

    private var isAnimating: Bool {
        switch model.face { case .turning, .closing: return true; default: return false }
    }

    private var book: some View {
        VStack(spacing: 0) {
            ZStack {
                BookScene(face: model.face, script: model.script, reduceMotion: reduceMotion, peek: peek, finished: finished)
                    .id("\(model.script.rawValue)-\(languageStore.effective.rawValue)")
                    .accessibilityHidden(true)
                pageHandles
                if case .revealed(let reading) = model.face {
                    // The answer is printed by the page layer; this only exposes it to VoiceOver.
                    Color.clear.frame(width: 1, height: 1).allowsHitTesting(false)
                        .accessibilityElement().accessibilityLabel("\(text(reading.answer.text)) \(reading.answer.english)")
                        .accessibilityAddTraits(.isStaticText)
                }
            }.frame(width: BookSceneView.width, height: BookSceneView.height)
            VStack(spacing: 8) {
                switch model.face {
                case .closed:
                    Text(ui(L("心中默念你的问题，然后翻开书。"))).font(languageStore.effective == .english ? .custom("Baskerville", size: 15, relativeTo: .body) : BookPalette.serif(15, script: model.script)).foregroundStyle(BookPalette.cream)
                    Button(ui(L("翻阅"))) { model.turn() }.buttonStyle(.link).tint(BookPalette.gold).keyboardShortcut(.defaultAction).disabled(!model.ready)
                case .turning, .closing:
                    Text(" ").accessibilityHidden(true)
                case .revealed:
                    HStack(spacing: 10) {
                        Button { model.turn() } label: {
                            Label(ui(L("再翻一次")), systemImage: "book")
                        }
                        .buttonStyle(BookAction(primary: true, minWidth: 112))
                        .disabled(!model.ready || model.writing)
                        if model.offerRecord {
                            Button { question = ""; page = .question } label: {
                                Label(ui(L("记录问题")), systemImage: "square.and.pencil")
                            }
                            .buttonStyle(BookAction(minWidth: 112))
                            .disabled(model.writing)
                        }
                    }.padding(.top, 6)
                }
            }.frame(height: 53, alignment: .top)
            if let error = model.error { Text(ui(error)).font(.system(size: 11)).foregroundStyle(.orange).frame(height: 18) }
            else {
                HStack(spacing: 8) {
                    Text(ui(LF("今日翻阅 %d 次", model.count)))
                    Text("·")
                    Button(ui(L("问题记录"))) { page = .history }.buttonStyle(.link).tint(BookPalette.muted).disabled(isAnimating || model.writing)
                }.font(.system(size: 11)).foregroundStyle(BookPalette.muted).frame(height: 18)
            }
            Spacer(minLength: 0)
        }
    }

    private var secondary: some View {
        VStack(alignment: .leading, spacing: 13) {
            switch page {
            case .book: EmptyView()
            case .question:
                title(ui(L("记录问题")), subtitle: ui(L("写下刚才默念的问题，答案会一起保存。")))
                TextEditor(text: $question).font(.system(size: 16)).focused($editing).scrollContentBackground(.hidden)
                    .padding(9).frame(height: 112).background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel(ui(L("刚才的问题"))).onAppear { editing = true }
                if case .revealed(let reading) = model.face { quote(reading.answer) }
                HStack {
                    Button(ui(L("取消"))) { page = .book }.buttonStyle(BookAction()).disabled(model.writing)
                    Button(ui(L("保存问题"))) { model.saveQuestion(question) { if $0 { page = .book; question = "" } } }
                        .buttonStyle(BookAction(primary: true)).disabled(model.writing || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            case .history:
                title(ui(L("问题记录")), subtitle: ui(LF("仅保存在这台 Mac · %d 条", model.questions.count)))
                if model.questions.isEmpty {
                    Text(ui(L("还没有问题记录"))).font(languageStore.effective == .english ? .custom("Baskerville", size: 19, relativeTo: .body) : BookPalette.serif(19, script: model.script)).foregroundStyle(BookPalette.muted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 7) {
                            ForEach(model.questions) { entry in
                                Button { page = .detail(entry) } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(date(entry.revealedAt)).font(.system(size: 11)).foregroundStyle(BookPalette.muted)
                                            Text(entry.question).font(.system(size: 14, weight: .medium)).lineLimit(1)
                                            if languageStore.effective == .english && !entry.answer.english.isEmpty {
                                                Text(entry.answer.english).font(.custom("Baskerville", size: 13, relativeTo: .body)).foregroundStyle(BookPalette.muted).lineLimit(1)
                                            } else {
                                                Text(text(entry.answer.text)).font(BookPalette.serif(13, script: model.script)).foregroundStyle(BookPalette.muted).lineLimit(1)
                                            }
                                        }
                                        Spacer(); Image(systemName: "chevron.right").font(.system(size: 10)).accessibilityHidden(true)
                                    }.padding(10).contentShape(Rectangle())
                                }.buttonStyle(.plain).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 7))
                                    .accessibilityLabel(entry.question).accessibilityHint(ui(L("查看完整记录")))
                            }
                        }
                    }
                }
            case .detail(let entry):
                title(ui(L("完整记录")), subtitle: date(entry.revealedAt))
                ScrollView {
                    VStack(alignment: .leading, spacing: 13) {
                        Text(entry.question).font(.system(size: 16)).textSelection(.enabled)
                        quote(entry.answer)
                        Text(ui(LF("第 %d 页", entry.answer.page))).font(.system(size: 11)).foregroundStyle(BookPalette.muted)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                Button(ui(L("删除记录"))) { deleting = entry }.buttonStyle(BookAction()).disabled(model.writing)
            }
            if let error = model.error { Text(ui(error)).font(.system(size: 11)).foregroundStyle(.orange) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(.top, 12)
    }

    private func title(_ label: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(languageStore.effective == .english ? .custom("Baskerville", size: 26, relativeTo: .title) : BookPalette.serif(28, script: model.script))
            Text(subtitle).font(.system(size: 12)).foregroundStyle(BookPalette.muted)
        }
    }

    private func quote(_ answer: BookAnswer) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if languageStore.effective == .english && !answer.english.isEmpty {
                Text(answer.english).font(.custom("Baskerville", size: 17, relativeTo: .body))
                Text(text(answer.text)).font(BookPalette.serif(13, script: model.script)).opacity(0.72)
            } else {
                Text(text(answer.text)).font(BookPalette.serif(18, script: model.script))
                if !answer.english.isEmpty {
                    Text(answer.english).font(.custom("Baskerville-Italic", size: 13, relativeTo: .body)).opacity(0.72)
                }
            }
        }.textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(BookPalette.cream, in: RoundedRectangle(cornerRadius: 8)).foregroundStyle(BookPalette.ink)
    }

    private var confirmationAnchor: some View {
        BookConfirmations(model: model, deleting: $deleting) { entry in
            model.deleteQuestion(entry.id) { if $0 { page = .history } }
        }.frame(width: 0, height: 0)
    }

    private func date(_ date: Date) -> String {
        let locale = languageStore.effective == .simplifiedChinese ? model.script.locale : languageStore.locale
        return date.formatted(Date.FormatStyle(date: .numeric, time: .shortened, locale: locale))
    }
}

@MainActor private struct BookConfirmations: NSViewRepresentable {
    @ObservedObject var model: AnswerBookModel
    @Binding var deleting: BookQuestion?
    let delete: (BookQuestion) -> Void

    private func ui(_ localized: String) -> String {
        AppLocalization.shared.current == .simplifiedChinese ? model.script.display(localized) : localized
    }

    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) {
        guard model.needsConfirmation || deleting != nil else { return }
        DispatchQueue.main.async { [weak view] in
            guard let window = view?.window, window.isVisible, window.attachedSheet == nil else { return }
            if model.needsConfirmation {
                let alert = NSAlert()
                alert.messageText = ui(L("你确定还要再问一次答案之书吗？"))
                alert.informativeText = ui(LF("今天已经翻阅了 %d 次，这将是今天的第 %d 次。", model.count, model.count + 1))
                alert.addButton(withTitle: ui(L("继续翻阅")))
                alert.addButton(withTitle: ui(L("暂时算了"))).keyEquivalent = "\u{1b}"
                alert.beginSheetModal(for: window) { model.confirm($0 == .alertFirstButtonReturn) }
            } else if let entry = deleting {
                let alert = NSAlert()
                alert.messageText = ui(L("删除这条问题记录？"))
                alert.informativeText = ui(L("删除后无法恢复，不影响今日翻阅次数。"))
                alert.addButton(withTitle: ui(L("取消"))).keyEquivalent = "\u{1b}"
                alert.addButton(withTitle: ui(L("删除记录"))).hasDestructiveAction = true
                alert.beginSheetModal(for: window) { response in
                    deleting = nil
                    if response == .alertSecondButtonReturn { delete(entry) }
                }
            }
        }
    }
}
