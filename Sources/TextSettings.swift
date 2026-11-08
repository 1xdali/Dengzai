import SwiftUI
import AppKit

private let contentSideInset: CGFloat = 20
private let settingsRowFont = Font.system(size: 12.5, weight: .medium)
private let settingsAccessorySize: CGFloat = 10.5

final class ConnectionForm: ObservableObject {
    @Published var token = ""
    @Published var choices: [NotionTargetChoice] = []
    @Published var selectedID = ""
    var listToken = ""
    var requestID = UUID()
    @Published var checking = false
    @Published var status = ""
    @Published var succeeded = false
    @Published var confirmReset = false
    /// 已连接时点「更换密钥」才展开输入区
    @Published var editingKey = false
}

/// 设置页：紧凑分组列表，默认窗口内一屏放下；连接步骤只在需要时展开。
struct SettingsView: View {
    @AppStorage("LearningNotes.Text.notebookLines") private var notebookLines = false
    var embedded = false
    @ObservedObject var store: NoteStore
    @ObservedObject private var theme = ThemeStore.shared
    @StateObject private var form = ConnectionForm()
    private var palette: ThemePalette { theme.palette }
    private var showsKeyForm: Bool { !store.connected || form.editingKey }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 8) {
                if !embedded {
                HStack(alignment: .center) {
                    Text("设置")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.ink)
                    Spacer(minLength: 0)
                    Button("完成") { store.showSettings = false }
                        .buttonStyle(GhostButton(ink: palette.ink, accent: palette.accent, compact: true))
                        .keyboardShortcut(.cancelAction)

                }
                }

                group {
                    row {
                        label("显示网格线", detail: "每行文字下方显示横线，像笔记本一样")
                        Spacer(minLength: 0)
                        Toggle("显示网格线", isOn: $notebookLines).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(palette.accent)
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
                            .buttonStyle(GhostButton(ink: palette.ink, accent: palette.accent, compact: true))
                        }
                    }
                    if showsKeyForm {
                        separator
                        keyForm.padding(.vertical, 10)
                    }
                }

                group {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text("目标库")
                                .font(settingsRowFont)
                                .foregroundStyle(palette.ink.opacity(0.9))
                                .fixedSize()
                            Menu {
                                ForEach(form.choices) { choice in
                                    Button(choiceLabel(choice)) { form.selectedID = choice.id }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(form.choices.first(where: { $0.id == form.selectedID }).map(choiceLabel) ?? (form.selectedID.isEmpty ? "选择目标库" : store.target.name))
                                        .lineLimit(1).truncationMode(.tail)
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: settingsAccessorySize, weight: .medium))
                                        .foregroundStyle(palette.muted)
                                }
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(palette.ink.opacity(0.75))
                                .frame(minHeight: 30, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .layoutPriority(1)
                            .fixedSize(horizontal: false, vertical: true)
                            .disabled(!store.canChangeTarget || form.checking || form.choices.isEmpty)
                            Button { Task { await loadTargets() } } label: {
                                if form.checking { ProgressView().controlSize(.mini).frame(width: 22, height: 28) }
                                else { Image(systemName: "arrow.clockwise").font(.system(size: settingsAccessorySize, weight: .medium)).frame(width: 22, height: 28) }
                            }
                            .buttonStyle(.plain).foregroundStyle(palette.muted)
                            .accessibilityLabel("刷新目标库")
                            .disabled(form.checking || !hasCredential)
                            Button("使用") { verify() }
                                .buttonStyle(GhostButton(ink: palette.ink, accent: palette.accent, enabled: canVerify, compact: true))
                                .fixedSize()
                                .disabled(!canVerify)
                        }
                        if !store.canChangeTarget {
                            Text("确认当前保存结果后可更换目标库")
                                .font(.system(size: 10.5)).foregroundStyle(palette.muted)
                        }
                        if !showsKeyForm && !form.status.isEmpty {
                            Text(form.status).font(.system(size: 11))
                                .foregroundStyle(form.succeeded ? palette.muted : palette.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }.padding(.vertical, 5)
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
                            .buttonStyle(GhostButton(ink: palette.ink, accent: palette.accent, compact: true))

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
        .task(id: form.token) {
            if form.token.isEmpty && store.connected && !form.choices.isEmpty && form.listToken == Secret.read() { return }
            form.requestID = UUID()
            form.choices = []; form.selectedID = ""; form.listToken = ""
            form.checking = false; form.status = ""
            guard hasCredential else { return }
            do {
                if !form.token.isEmpty { try await Task.sleep(nanoseconds: 600_000_000) }
                try Task.checkCancellation()
                await loadTargets()
            } catch {}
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
            step(2, "在目标库 ··· → 连接 里添加它", link: ("打开", store.target.url))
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
                    .onSubmit { Task { await loadTargets() } }
                Button { Task { await loadTargets() } } label: {
                    HStack(spacing: 5) {
                        if form.checking { ProgressView().controlSize(.mini).tint(palette.onAccent) }
                        Text(verifyTitle)
                    }
                }
                .buttonStyle(PressedButton(accent: palette.accent, onAccent: palette.onAccent, enabled: hasCredential && !form.checking))
                .disabled(!hasCredential || form.checking)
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
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.ink.opacity(0.06), lineWidth: 0.8))
    }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 6, content: content)
            .frame(minHeight: 40)
    }

    private func label(_ title: String, detail: String?, color: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(settingsRowFont)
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
        HStack(spacing: 6) {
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

    private var hasCredential: Bool {
        store.connected || !form.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var verifyTitle: String { form.checking ? "读取中…" : "读取目标库" }
    private var canVerify: Bool {
        !form.checking && !store.busy && !form.selectedID.isEmpty && !form.listToken.isEmpty
            && (store.canChangeTarget || !form.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
    private func choiceLabel(_ choice: NotionTargetChoice) -> String {
        let duplicates = form.choices.filter { $0.name == choice.name }
        guard duplicates.count > 1 else { return choice.name }
        let index = duplicates.firstIndex(where: { $0.id == choice.id }) ?? 0
        return choice.name + "（同名 \(index + 1)）"
    }
    @MainActor private func loadTargets() async {
        let requestID = UUID(); form.requestID = requestID
        let candidate = form.token.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = candidate.isEmpty ? Secret.read() : candidate
        guard !token.isEmpty else { return }
        form.checking = true; form.status = ""; form.choices = []; form.listToken = ""
        defer { if form.requestID == requestID { form.checking = false } }
        do {
            let choices = try await NotionClient(token: token).availableTargets()
            try Task.checkCancellation()
            guard form.requestID == requestID else { return }
            form.choices = choices; form.listToken = token
            let current = store.draft.notionTarget?.dataSource ?? store.target.dataSource
            form.selectedID = choices.contains(where: { $0.id == current }) ? current : ""
            if candidate.isEmpty { await store.refreshTargetCapabilities() }
            guard form.requestID == requestID else { return }
            form.succeeded = !choices.isEmpty
            form.status = choices.isEmpty ? "没有找到目标库。请在 Notion 目标库的「连接」中添加这个集成，再刷新。" : ""
        } catch {
            guard form.requestID == requestID, !Task.isCancelled else { return }
            form.succeeded = false; form.status = error.localizedDescription
        }
    }
    private func verify() {
        guard canVerify else { return }
        let token = form.listToken, selectedID = form.selectedID, requestID = UUID()
        form.requestID = requestID; form.checking = true; form.status = ""
        Task { @MainActor in
            defer { if form.requestID == requestID { form.checking = false } }
            do {
                let client = NotionClient(token: token, target: NotionTarget(dataSource: selectedID, name: "", titleProperty: "", linkProperty: nil))
                let destination = try await client.destination()
                guard form.requestID == requestID else { return }
                guard !store.busy else { throw NoteError(message: "请等待当前保存结束。") }
                if !store.canChangeTarget {
                    let pending = store.draft.notionTarget ?? .legacy
                    guard destination.dataSource == pending.dataSource else { throw NoteError(message: "请先确认当前保存结果，再更换目标库。") }
                }
                try Secret.write(token)
                if store.canChangeTarget { try store.setTarget(destination) }
                store.connected = true; form.editingKey = false; form.token = ""
                form.succeeded = true; form.status = "已使用「\(destination.name)」"
            } catch {
                guard form.requestID == requestID else { return }
                form.succeeded = false; form.status = error.localizedDescription
            }
        }
    }
}
