import SwiftUI
import AppKit
import UniformTypeIdentifiers

private let titlebarSideInset: CGFloat = 18
private let titlebarIconSize: CGFloat = 12
private let contentSideInset: CGFloat = 20

struct TitlebarIcon: View {
    let systemName: String
    var active = false
    var ink: Color = Color(red: 0.30, green: 0.26, blue: 0.20)
    var accent: Color? = nil
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: titlebarIconSize, weight: .medium))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(active ? (accent ?? ink).opacity(0.9) : ink.opacity(0.40))
            .frame(width: titlebarHit, height: titlebarHeight)
            .offset(y: 0.5)
            .contentShape(Rectangle())
    }
}

/// 主按钮：底色取主题 accent，字色取按对比度算好的 onAccent，深浅主题都清晰。
struct PressedButton: ButtonStyle {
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
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(accent.opacity(configuration.isPressed ? 0.86 : 1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(onAccent.opacity(0.16), lineWidth: 1)
                    .padding(0.5)
            )
            .shadow(color: accent.opacity(enabled && !configuration.isPressed ? 0.22 : 0.06), radius: configuration.isPressed ? 1 : 4, y: 1)
            .offset(y: configuration.isPressed ? 1 : 0)
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}

/// 次按钮：浅底描边，字色用正文墨色，和主按钮同高。
struct GhostButton: ButtonStyle {
    var ink: Color
    var accent: Color
    var enabled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(ink.opacity(configuration.isPressed ? 1 : 0.85))
            .tint(ink)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minHeight: 30)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(ink.opacity(configuration.isPressed ? 0.12 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(ink.opacity(0.14), lineWidth: 0.8)
            )
            .offset(y: configuration.isPressed ? 1 : 0)
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}

struct NotebookView: View {
    @ObservedObject var store: NoteStore
    @ObservedObject private var theme = ThemeStore.shared
    var binding: (WritableKeyPath<Draft, String>) -> Binding<String> {
        { key in Binding(get: { store.draft[keyPath: key] }, set: { store.edit(key, $0) }) }
    }
    private var palette: ThemePalette { theme.palette }
    var body: some View {
        ZStack {
            palette.paper
            // 纯白/纯黑是平整纸面：不叠渐变与纸纹
            if !palette.isFlat {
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
                    Spacer(minLength: 78)
                    Button {
                        store.pinned.toggle()
                        NotificationCenter.default.post(name: .pinNote, object: store.pinned)
                    } label: {
                        TitlebarIcon(systemName: store.pinned ? "pin.fill" : "pin", active: store.pinned, ink: palette.ink, accent: palette.accent)
                    }
                    .buttonStyle(.plain)
                    .help("切换窗口置顶")
                    .accessibilityLabel("置顶")

                    ThemeOrbButton(theme: theme)

                    Button { store.showSettings.toggle() } label: {
                        TitlebarIcon(systemName: "gearshape", active: store.showSettings, ink: palette.ink, accent: palette.accent)
                    }
                    .buttonStyle(.plain)
                    .help("连接 Notion 与设置")
                    .accessibilityLabel("设置")
                    .keyboardShortcut(",", modifiers: .command)
                }
                .padding(.trailing, titlebarSideInset)
                .frame(height: titlebarHeight, alignment: .center)

                if store.showSettings {
                    SettingsView(store: store)
                } else {
                    noteBody
                }
            }
        }
        .frame(minWidth: 320, minHeight: 380)
        .preferredColorScheme(palette.isDark ? .dark : .light)
    }

    private var canSave: Bool {
        !store.busy && !store.loadFailed && store.draft.body.contains(where: { !$0.isWhitespace })
    }

    private var noteBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("笔记标题", text: binding(\.title), prompt: Text(""), axis: .vertical)
                .font(.system(size: 18, weight: .medium, design: .rounded)).textFieldStyle(.plain)
                .foregroundStyle(palette.ink)
                .placeholder(store.titleIncludesDate ? "日期 · 想给它起个什么标题？" : "起个标题（留空就用正文第一行）",
                             shown: store.draft.title.isEmpty, color: palette.muted, alignment: .topLeading).lineLimit(1...2).disabled(store.locked).accessibilityLabel("笔记标题")
                .padding(.bottom, 8)
            ZStack(alignment: .topLeading) {
                PaperEditor(
                    text: binding(\.body),
                    editable: !store.locked,
                    mediaDirectory: store.disk.media,
                    inkColor: palette.nsInk,
                    onImagePasted: {
                        store.flush()
                        store.message = "已插入图片，保存时会上传到 Notion"
                        store.isError = false
                    }
                )
            }
            .frame(minHeight: 100)
            HStack(spacing: 7) {
                Image(systemName: "link")
                    .font(.system(size: titlebarIconSize, weight: .regular))
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(palette.muted.opacity(0.9))
                TextField("原文链接", text: binding(\.link), prompt: Text("")).textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(palette.ink)
                    .placeholder("贴一个链接…", shown: store.draft.link.isEmpty, color: palette.muted).disabled(store.locked).accessibilityLabel("原文链接")
            }.padding(.vertical, 8).padding(.horizontal, 10)
                .background(palette.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.accent.opacity(0.16), lineWidth: 0.7))
                .padding(.top, 8)
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 4) {
                    Circle().fill(store.isError ? palette.danger : palette.accent).frame(width: 4, height: 4)
                    Text(store.draft.body.isEmpty ? "等一个小念头" : "\(store.draft.body.count) 字 · 草稿在这里")
                        .font(.system(size: 11)).foregroundStyle(palette.muted)
                }.frame(height: 34, alignment: .center).help(store.message)
                Spacer(minLength: 0)
                Button { Task { await store.save() } } label: {
                    HStack(spacing: 5) {
                        if store.busy {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(palette.onAccent)
                        }
                        Text(store.busy ? "收好中…" : store.draft.savedURL != nil ? "完成保存" : store.draft.awaitingConfirmation ? "确认结果" : "收好")
                        if !store.busy { Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold)) }
                    }
                }
                .buttonStyle(PressedButton(accent: palette.accent, onAccent: palette.onAccent, enabled: canSave))
                .help("保存到 Notion")
                    .accessibilityLabel(store.draft.awaitingConfirmation ? "确认保存结果" : "保存到 Notion")
                    .disabled(!canSave).keyboardShortcut("s", modifiers: .command)
            }.padding(.top, 12)
            if store.isError || store.draft.awaitingConfirmation {
                Text(store.message).font(.system(size: 10.5)).foregroundStyle(palette.danger)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
        }
        .padding(.horizontal, contentSideInset)
        .padding(.top, 4)
        .padding(.bottom, 18)
    }
}

final class ConnectionForm: ObservableObject {
    @Published var token = ""
    @Published var checking = false
    @Published var status = ""
    @Published var succeeded = false
    @Published var confirmReset = false
    /// 已连接时点「更换密钥」才展开输入区
    @Published var editingKey = false
}

/// 设置页：紧凑分组列表，默认窗口内一屏放下；连接步骤只在需要时展开。
struct SettingsView: View {
    @ObservedObject var store: NoteStore
    @ObservedObject private var theme = ThemeStore.shared
    @StateObject private var form = ConnectionForm()
    private var palette: ThemePalette { theme.palette }
    private var showsKeyForm: Bool { !store.connected || form.editingKey }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    Text("设置")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.ink)
                    Spacer(minLength: 0)
                    Button("完成") { store.showSettings = false }
                        .buttonStyle(GhostButton(ink: palette.ink, accent: palette.accent))
                        .keyboardShortcut(.cancelAction)
                        .help("回到笔记（Esc）")
                }

                group {
                    row {
                        label("Notion", detail: nil)
                        statusBadge
                        Spacer(minLength: 0)
                        if store.connected {
                            Button(form.editingKey ? "收起" : "更换密钥") {
                                withAnimation(.easeInOut(duration: 0.15)) { form.editingKey.toggle(); form.status = "" }
                            }
                            .buttonStyle(GhostButton(ink: palette.ink, accent: palette.accent))
                        }
                    }
                    if showsKeyForm {
                        separator
                        keyForm.padding(.vertical, 10)
                    }
                }

                group {
                    row {
                        label("标题自动带日期", detail: store.titleIncludesDate ? Draft.datePrefix(Date()) + "…" : "关闭时用正文第一行")
                        Spacer(minLength: 0)
                        Toggle("标题自动带日期", isOn: Binding(get: { store.titleIncludesDate }, set: { store.setTitleIncludesDate($0) }))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .tint(palette.accent)
                    }
                    separator
                    row {
                        label("本地草稿", detail: "收好后自动清空草稿与图片")
                        Spacer(minLength: 0)
                        Button("打开") { NSWorkspace.shared.open(store.disk.directory) }
                            .buttonStyle(GhostButton(ink: palette.ink, accent: palette.accent))
                            .help("在访达中打开草稿文件夹")
                    }
                }

                if store.draft.awaitingConfirmation {
                    group {
                        row {
                            label("保存结果待确认", detail: "核对 Notion 里确实没有这篇后再解除", color: palette.danger)
                            Spacer(minLength: 0)
                            Button("解除等待") { form.confirmReset = true }
                                .buttonStyle(GhostButton(ink: palette.danger, accent: palette.danger, enabled: !store.busy))
                                .disabled(store.busy)
                        }
                    }
                }
            }
            .padding(.horizontal, contentSideInset)
            .padding(.top, 2)
            .padding(.bottom, 16)
        }
        .alert("已确认 Notion 中没有这篇笔记？", isPresented: $form.confirmReset) {
            Button("取消", role: .cancel) {}
            Button("确认未保存，恢复编辑") { store.clearPendingAfterVerification() }
        } message: { Text("请先在数据库里核对确实没有这篇，再解除等待，以免重复保存。") }
    }

    /// 三步各占一行，链接贴在行尾；密钥框和按钮同一行。
    private var keyForm: some View {
        VStack(alignment: .leading, spacing: 7) {
            step(1, "创建内部集成，开读取和插入权限", link: ("创建", "https://www.notion.so/profile/integrations"))
            step(2, "在「学习笔记」··· → 连接 里添加它", link: ("打开", Notebook.databaseURL))
            step(3, "粘贴密钥（只存本机钥匙串）", link: nil)
            HStack(spacing: 8) {
                SecureField("Notion 集成密钥", text: $form.token, prompt: Text(""))
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(palette.ink)
                    .placeholder("ntn_…", shown: form.token.isEmpty, color: palette.muted)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(palette.paper.opacity(palette.isFlat ? 1 : 0.7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.ink.opacity(0.16), lineWidth: 0.8))
                    .onSubmit(verify)
                Button(action: verify) {
                    HStack(spacing: 5) {
                        if form.checking { ProgressView().controlSize(.mini).tint(palette.onAccent) }
                        Text(verifyTitle)
                    }
                }
                .buttonStyle(PressedButton(accent: palette.accent, onAccent: palette.onAccent, enabled: canVerify))
                .disabled(!canVerify)
            }
            .padding(.top, 2)
            if !form.status.isEmpty {
                Label(form.status, systemImage: form.succeeded ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(form.succeeded ? palette.success : palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 组件

    private var separator: some View {
        Rectangle().fill(palette.ink.opacity(0.07)).frame(height: 0.7)
    }

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.ink.opacity(0.06), lineWidth: 0.8))
    }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 8, content: content)
            .frame(minHeight: 44)
    }

    private func label(_ title: String, detail: String?, color: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(color ?? palette.ink.opacity(0.9))
            if let detail {
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
            }
        }
    }

    private var statusBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(store.connected ? palette.success : palette.muted.opacity(0.6))
                .frame(width: 6, height: 6)
            Text(store.connected ? "已连接" : "未连接")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(store.connected ? palette.success : palette.muted)
        }
    }

    private func step(_ number: Int, _ text: String, link: (String, String)?) -> some View {
        HStack(alignment: .center, spacing: 7) {
            Text("\(number)")
                .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                .foregroundStyle(palette.onAccent)
                .frame(width: 15, height: 15)
                .background(palette.accent.opacity(0.85), in: Circle())
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.ink.opacity(0.82))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            if let link, let url = URL(string: link.1) {
                Link(destination: url) {
                    HStack(spacing: 1) {
                        Text(link.0)
                        Image(systemName: "arrow.up.right").font(.system(size: 8.5, weight: .bold))
                    }
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accent)
                .tint(palette.accent)
            }
        }
    }

    // MARK: 动作

    private var verifyTitle: String {
        if form.checking { return "验证中…" }
        if !store.connected { return "连接" }
        return form.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "重新验证" : "更新"
    }

    private var canVerify: Bool {
        !form.checking && !store.busy
            && (store.connected || !form.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private func verify() {
        guard canVerify else { return }
        form.checking = true; form.status = ""
        Task {
            do {
                let value = form.token.trimmingCharacters(in: .whitespacesAndNewlines)
                let candidate = value.isEmpty ? Secret.read() : value
                guard !candidate.isEmpty else { throw NoteError(message: "请先粘贴集成密钥。") }
                try await NotionClient(token: candidate).checkConnection()
                try Secret.write(candidate)
                form.token = ""; store.connected = true; form.editingKey = false
                form.succeeded = true; form.status = ""
            } catch {
                form.succeeded = false; form.status = error.localizedDescription
            }
            form.checking = false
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

extension Notification.Name { static let pinNote = Notification.Name("LearningNotes.Pin") }
