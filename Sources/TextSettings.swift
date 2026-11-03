import SwiftUI
import AppKit

private let contentSideInset: CGFloat = 20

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
    var embedded = false
    @ObservedObject var store: NoteStore
    @ObservedObject private var theme = ThemeStore.shared
    @StateObject private var form = ConnectionForm()
    private var palette: ThemePalette { theme.palette }
    private var showsKeyForm: Bool { !store.connected || form.editingKey }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                if !embedded {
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
                HStack(spacing: 5) { PhosphorIcon(form.succeeded ? "check-circle" : "warning-circle", size: 13); Text(form.status) }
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
                        PhosphorIcon("arrow-up-right", size: 12).font(.system(size: 8.5, weight: .bold))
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

