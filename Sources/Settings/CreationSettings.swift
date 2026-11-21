import SwiftUI
import AppKit

private let contentSideInset: CGFloat = SettingsMetrics.pageInset
private let settingsRowFont = SettingsMetrics.body
private let settingsAccessorySize: CGFloat = 12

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
    @Published var flomoURL = ""
    @Published var flomoStatus = ""
    @Published var editingFlomoURL = false
    @Published var confirmFlomoCompleted = false
    /// 已连接时点「更换密钥」才展开输入区
    @Published var editingKey = false

    // Apple Notes
    @Published var appleFolders: [AppleNotesFolder] = []
    @Published var selectedAppleFolderID = ""
    @Published var selectedAppleFolderName = ""
    @Published var selectedAppleAccountName = ""
    @Published var checkingAppleNotes = false
    @Published var appleNotesStatus = ""
    @Published var appleNotesSucceeded = false
    @Published var confirmAppleCompleted = false
    var appleRequestID=UUID()
}

/// 设置页：紧凑分组列表，默认窗口内一屏放下；连接步骤只在需要时展开。
struct CreationSettingsView: View {
    @AppStorage("LearningNotes.Text.notebookLines") private var notebookLines = false
    let palette: ThemePalette
    @ObservedObject var store: NoteStore
    @StateObject private var form = ConnectionForm()
    @State private var obsidianError = ""
    private var showsKeyForm: Bool { !store.connected || form.editingKey }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                sectionHeader("保存目标")
                group {
                    row {
                        Text("保存到")
                            .font(settingsRowFont)
                            .foregroundStyle(palette.ink.opacity(0.9))
                        Spacer(minLength: 12)
                        HStack(spacing: 2) {
                            ForEach(NoteService.allCases, id: \.self) { service in
                                Button { try? store.setService(service) } label: {
                                    NoteServiceIcon(service: service, size: 22)
                                        .frame(width: 34)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(SettingsSegmentStyle(selected: store.service == service))
                                .help(service.displayName)
                                .accessibilityLabel(service.displayName)
                                .accessibilityAddTraits(store.service == service ? .isSelected : [])
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(3)
                        .background(Color.black.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                        .disabled(!store.canChangeTarget)
                    }
                }

                switch store.service {
                case .notion: notionSettings
                case .appleNotes: appleNotesSettings
                case .flomo: flomoSettings
                case .obsidian: obsidianSettings
                }

                sectionHeader("编辑与草稿").padding(.top,10)
                // Shared editing preferences
                group {
                    row {
                        label("标题自动带日期", detail: store.titleIncludesDate ? "新笔记的标题以当天日期开头" : "关闭后，未填写标题时使用正文第一行")
                        Spacer(minLength: 0)
                        Toggle("标题自动带日期", isOn: Binding(
                            get: { store.titleIncludesDate },
                            set: { on in
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    store.setTitleIncludesDate(on)
                                }
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.regular)
                        .tint(palette.accent)
                    }
                    if store.titleIncludesDate {
                        separator
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text("日期格式")
                                    .font(settingsRowFont)
                                    .foregroundStyle(palette.ink.opacity(0.9))
                                    .fixedSize()
                                Spacer(minLength:16)
                                TextField("YYYY-MM-DD · ", text: Binding(
                                    get: { store.titleDateFormat },
                                    set: { store.setTitleDateFormat($0) }
                                ))
                                .textFieldStyle(.plain)
                                .font(.system(size: 12).monospaced())
                                .foregroundStyle(palette.ink)
                                .padding(.horizontal, 8)
                                .frame(width:SettingsMetrics.accessoryWidth,height:28)
                                .background(palette.paper.opacity(palette.isFlat ? 1 : 0.7), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(palette.ink.opacity(0.16), lineWidth: 0.8))
                            }
                            HStack(spacing: 4) {
                                Spacer(minLength:0)
                                Text("标题预览")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.muted)
                                Text(Draft.titlePlaceholder(date: Date(), pattern: store.titleDateFormat))
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.ink.opacity(0.75))
                                    .lineLimit(1)
                            }
                            .padding(.top, 1)
                        }
                        .padding(.vertical, 8)
                    }
                    separator
                    row {
                        label("显示书写横线", detail: "正文区域显示笔记本式横线")
                        Spacer(minLength: 0)
                        Toggle("显示书写横线", isOn: $notebookLines).labelsHidden().toggleStyle(.switch).controlSize(.regular).tint(palette.accent)
                    }
                    separator
                    AppShortcutControl(palette:palette).padding(.vertical,8)
                    separator
                    row {
                        label("本地草稿", detail: "编辑内容自动存在本机，保存成功后清除副本")
                        Spacer(minLength: 0)
                        Button("在访达中显示") { NSWorkspace.shared.open(store.disk.directory) }
                            .buttonStyle(SettingsActionStyle())
                    }
                }

                if store.draft.awaitingConfirmation {
                    group {
                        if store.service == .appleNotes {
                            Button("已核对完整保存，完成收好") { form.confirmAppleCompleted=true }
                                .disabled(store.busy)
                        }
                        if store.service == .flomo {
                            Button("已在 flomo 核对，完成收好") { form.confirmFlomoCompleted = true }
                                .disabled(store.busy)
                        }
                        row {
                            label("保存结果待确认", detail: store.service == .appleNotes ? "先核对备忘录正文与所有图片" : "核对 \(store.destinationName) 里确实没有这篇后再解除", color: palette.danger)
                            Spacer(minLength: 0)
                            Button("解除等待") { form.confirmReset = true }
                                .buttonStyle(GhostButton(ink: palette.danger, accent: palette.danger, enabled: !store.busy))
                                .disabled(store.busy)
                        }
                    }
                }
            }
            .padding(.horizontal, contentSideInset)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .task(id: store.service.rawValue+"|"+form.token) {
            guard store.service == .notion else { return }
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
        .task(id: store.service) {
            if store.service == .appleNotes && form.appleFolders.isEmpty {
                await loadAppleFolders()
            }
        }
        .alert("已确认 \(store.destinationName) 中没有这篇笔记？", isPresented: $form.confirmReset) {
            Button("取消", role: .cancel) {}
            Button("确认未保存，恢复编辑") { store.clearPendingAfterVerification() }
        } message: { Text("请先在保存目标中核对确实没有这篇，再解除等待，以免重复保存。") }
        .alert("确认备忘录已完整保存？",isPresented:$form.confirmAppleCompleted) {
            Button("取消",role:.cancel) {}
            Button("确认，清理本地草稿与图片") { store.confirmAppleNotesSaved() }
        } message: { Text("请核对正文和每张附件均已存在；确认后将清理本地副本。") }
        .alert("确认 flomo 已保存这篇笔记？",isPresented:$form.confirmFlomoCompleted) {
            Button("取消",role:.cancel) {}
            Button("确认，清理本地草稿") { store.confirmFlomoSaved() }
        } message: { Text("确认后将清理本地副本，不会重新提交。") }

    }

    private var obsidianSettings: some View {
        group {
            row {
                label("Obsidian", detail: "将 Markdown 存到仓库内的文件夹，无需 API 密钥")
                Spacer(minLength: 12)
                Button(store.obsidianDirectory == nil ? "选择文件夹…" : "更换文件夹…", action: chooseObsidianDirectory)
                    .buttonStyle(SettingsActionStyle())
                    .disabled(!store.canChangeTarget)
            }
            if let directory = store.obsidianDirectory {
                separator
                row {
                    label("目标文件夹", detail: directory.path)
                    Spacer(minLength: 12)
                    Button("在访达中显示") { NSWorkspace.shared.open(directory) }
                        .buttonStyle(SettingsActionStyle())
                }
            }
            if !obsidianError.isEmpty {
                Text(obsidianError).font(SettingsMetrics.caption).foregroundStyle(palette.danger)
            }
        }
    }

    private func chooseObsidianDirectory() {
        guard let window = NSApp.keyWindow else { return }
        let panel = NSOpenPanel()
        panel.message = "选择 Obsidian 仓库或仓库内接收笔记的文件夹"
        panel.prompt = "选择"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = store.obsidianDirectory
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let directory = panel.url else { return }
            do { try store.setObsidianDirectory(directory); obsidianError = "" }
            catch { obsidianError = error.localizedDescription }
        }
    }

    private var flomoSettings: some View {
        group {
            row {
                label("flomo", detail: "记录 API 需要 PRO 权益；只发送文本，不上传本地图片。")
                Spacer(minLength: 12)
                if !store.connected || form.editingFlomoURL {
                    Link("获取 API 地址", destination: FlomoClient.setup)
                }
                if store.connected {
                    Text("已配置").font(SettingsMetrics.caption).foregroundStyle(palette.success)
                    Button(form.editingFlomoURL ? "收起" : "更换地址") {
                        form.editingFlomoURL.toggle()
                        form.flomoURL = ""
                        form.flomoStatus = ""
                    }
                    .buttonStyle(SettingsActionStyle())
                    .disabled(!store.canChangeTarget)
                }
            }
            if !store.connected || form.editingFlomoURL {
                separator
                row {
                    SecureField("粘贴 flomo 记录 API 地址", text: $form.flomoURL)
                        .accessibilityLabel("flomo 记录 API 地址")
                        .disabled(!store.canChangeTarget)
                    Button("使用") {
                        do {
                            try store.setFlomoURL(form.flomoURL)
                            form.flomoURL = ""
                            form.editingFlomoURL = false
                            form.flomoStatus = ""
                        } catch {
                            form.flomoStatus = error.localizedDescription
                        }
                    }
                    .buttonStyle(SettingsActionStyle())
                    .disabled(!store.canChangeTarget || form.flomoURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            if !form.flomoStatus.isEmpty {
                Text(form.flomoStatus).font(SettingsMetrics.caption).foregroundStyle(palette.danger)
            }
        }
        .onDisappear { form.flomoURL = ""; form.flomoStatus = ""; form.editingFlomoURL = false }
    }

    // MARK: Notion 设置

    @ViewBuilder
    private var notionSettings: some View {
        group {
            row {
                label("Notion", detail: "保存到所选的 Notion 数据库")
                Spacer(minLength:16)
                statusBadge
                if store.connected {
                    Button(form.editingKey ? "收起" : "更新密钥") {
                        withAnimation(.easeInOut(duration: 0.15)) { form.editingKey.toggle(); form.status = "" }
                    }
                    .buttonStyle(SettingsActionStyle())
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
                    Text("目标数据库")
                        .font(settingsRowFont)
                        .foregroundStyle(palette.ink.opacity(0.9))
                        .fixedSize()
                    Spacer(minLength:16)
                    SettingsMenuPicker(title:"保存数据库",selection:$form.selectedID) {
                        if !form.choices.contains(where:{ $0.id == form.selectedID }) {
                            Text(form.selectedID.isEmpty ? "选择数据库" : store.target.name).tag(form.selectedID)
                        }
                        ForEach(form.choices) { choice in Text(choiceLabel(choice)).tag(choice.id) }
                    }
                    .disabled(!store.canChangeTarget || form.checking || form.choices.isEmpty)

                    Button { Task { await loadTargets() } } label: {
                        if form.checking { ProgressView().controlSize(.regular).frame(width: 22, height: 28) }
                        else { Image(systemName: "arrow.clockwise").font(.system(size: settingsAccessorySize, weight: .medium)).frame(width: 22, height: 28) }
                    }
                    .buttonStyle(.plain).foregroundStyle(palette.muted)
                    .accessibilityLabel("刷新数据库列表")
                    .disabled(form.checking || !hasCredential)

                    Button("使用") { verify() }
                        .buttonStyle(SettingsActionStyle())
                        .fixedSize()
                        .disabled(!canVerify)
                }
                if !store.canChangeTarget {
                    Text("请先核对当前保存结果，再更换数据库。")
                        .font(.system(size: 12)).foregroundStyle(palette.muted)
                }
                if !showsKeyForm && !form.status.isEmpty {
                    Text(form.status).font(.system(size: 12))
                        .foregroundStyle(form.succeeded ? palette.muted : palette.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.padding(.vertical, 5)
        }
    }

    // MARK: Apple Notes 设置

    @ViewBuilder
    private var appleNotesSettings: some View {
        group {
            row {
                label("Apple 备忘录", detail: "保存到所选文件夹，同步由备忘录 App 负责")
                Spacer(minLength:16)
                statusBadge
                Button("打开备忘录") {
                    AppleNotesClient.openNotesApp()
                }
                .buttonStyle(SettingsActionStyle())
            }
        }

        group {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("目标文件夹")
                        .font(settingsRowFont)
                        .foregroundStyle(palette.ink.opacity(0.9))
                        .fixedSize()
                    Spacer(minLength:16)
                    SettingsMenuPicker(title:"保存文件夹",selection:appleFolderSelection) {
                        Text("默认文件夹").tag("")
                        if !form.selectedAppleFolderID.isEmpty && !form.appleFolders.contains(where:{ $0.id == form.selectedAppleFolderID }) {
                            Text(displaySelectedAppleFolder).tag(form.selectedAppleFolderID)
                        }
                        ForEach(form.appleFolders) { folder in Text(folder.displayName).tag(folder.id) }
                    }
                    .disabled(!store.canChangeTarget || form.checkingAppleNotes)

                    Button {
                        Task { await loadAppleFolders() }
                    } label: {
                        if form.checkingAppleNotes {
                            ProgressView().controlSize(.regular).frame(width: 22, height: 28)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: settingsAccessorySize, weight: .medium))
                                .frame(width: 22, height: 28)
                        }
                    }
                    .buttonStyle(.plain).foregroundStyle(palette.muted)
                    .accessibilityLabel("刷新备忘录文件夹")
                    .disabled(form.checkingAppleNotes)

                    Button("使用") {
                        applyAppleFolder()
                    }
                    .buttonStyle(SettingsActionStyle())
                    .fixedSize()
                    .disabled(!canApplyAppleFolder)
                }
                if !store.canChangeTarget {
                    Text("请先核对当前保存结果，再更换文件夹。")
                        .font(.system(size: 12)).foregroundStyle(palette.muted)
                }
                if !form.appleNotesStatus.isEmpty {
                    Text(form.appleNotesStatus).font(.system(size: 12))
                        .foregroundStyle(form.appleNotesSucceeded ? palette.muted : palette.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 5)
        }
    }

    /// 三步各占一行，链接贴在行尾；密钥框和按钮同一行。
    private var keyForm: some View {
        VStack(alignment: .leading, spacing: 7) {
            step(1, "创建内部集成，允许读取和插入内容", link: ("创建", "https://www.notion.so/profile/integrations"))
            step(2, "在数据库的「连接」中添加此集成", link: ("打开", store.target.url))
            step(3, "粘贴集成密钥（仅保存在本机钥匙串）", link: nil)
            HStack(spacing: 8) {
                SecureField("Notion 集成密钥", text: $form.token, prompt: Text(""))
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(palette.ink)
                    .placeholder("ntn_…", shown: form.token.isEmpty, color: palette.muted)
                    .padding(.horizontal,SettingsMetrics.cardInset)
                    .frame(height: 30)
                    .background(palette.paper.opacity(palette.isFlat ? 1 : 0.7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.ink.opacity(0.16), lineWidth: 0.8))
                    .onSubmit { Task { await loadTargets() } }
                Button { Task { await loadTargets() } } label: {
                    HStack(spacing: 5) {
                        if form.checking { ProgressView().controlSize(.regular).tint(palette.onAccent) }
                        Text(verifyTitle)
                    }
                }
                .buttonStyle(PressedButton(accent: palette.accent, onAccent: palette.onAccent, enabled: hasCredential && !form.checking))
                .disabled(!hasCredential || form.checking)
            }
            .padding(.top, 2)
            if !form.status.isEmpty {
                HStack(spacing: 5) { PhosphorIcon(form.succeeded ? "check-circle" : "warning-circle", size: 13); Text(form.status) }
                    .font(.system(size: 12))
                    .foregroundStyle(form.succeeded ? palette.success : palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 组件

    private func sectionHeader(_ title: String) -> some View {
        Text(title).font(SettingsMetrics.sectionTitle).foregroundStyle(palette.ink).padding(.horizontal,SettingsMetrics.cardInset)
    }

    private var separator: some View {
        Rectangle().fill(SettingsMetrics.divider).frame(height: 0.5)
    }

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(.horizontal,SettingsMetrics.cardInset).padding(.vertical,4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SettingsMetrics.card,in:RoundedRectangle(cornerRadius:SettingsMetrics.cardRadius,style:.continuous))
    }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 16, content: content)
            .frame(minHeight:SettingsMetrics.rowHeight)
            .padding(.vertical, SettingsMetrics.rowPadding)
    }

    private func label(_ title: String, detail: String?, color: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(settingsRowFont)
                .foregroundStyle(color ?? palette.ink)
            if let detail {
                Text(detail)
                    .font(SettingsMetrics.caption)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal:false,vertical:true)
            }
        }
    }

    private var statusBadge: some View {
        let isConnected = store.service == .appleNotes ? true : store.connected
        let text = store.service == .appleNotes ? "就绪" : (store.connected ? "已连接" : "未连接")
        return HStack(spacing: 6) {
            Circle()
                .fill(isConnected ? palette.success : palette.muted.opacity(0.6))
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isConnected ? palette.success : palette.muted)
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
        store.service == .notion && (store.connected || !form.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
    private var verifyTitle: String { form.checking ? "读取中…" : "读取数据库" }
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

    private var displaySelectedAppleFolder: String {
        if !form.selectedAppleFolderName.isEmpty {
            if form.selectedAppleAccountName.isEmpty || form.selectedAppleAccountName == "iCloud" {
                return form.selectedAppleFolderName
            }
            return "\(form.selectedAppleFolderName) (\(form.selectedAppleAccountName))"
        }
        return store.appleNotesTarget.displayName
    }

    private var appleFolderSelection: Binding<String> {
        Binding(get: { form.selectedAppleFolderID }, set: { id in
            if let folder = form.appleFolders.first(where: { $0.id == id }) {
                form.selectedAppleFolderID = folder.id
                form.selectedAppleFolderName = folder.name
                form.selectedAppleAccountName = folder.account
            } else if id.isEmpty {
                form.selectedAppleFolderID = ""
                form.selectedAppleFolderName = "默认文件夹"
                form.selectedAppleAccountName = ""
            }
        })
    }

    private var canApplyAppleFolder: Bool {
        !form.checkingAppleNotes && !store.busy && store.canChangeTarget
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
            form.status = choices.isEmpty ? "没有找到可用的数据库。请在 Notion 数据库的「连接」中添加此集成后刷新。" : ""
        } catch {
            guard form.requestID == requestID, !Task.isCancelled else { return }
            form.succeeded = false; form.status = error.localizedDescription
        }
    }

    @MainActor private func loadAppleFolders() async {
        let requestID=UUID()
        form.appleRequestID=requestID
        form.checkingAppleNotes = true
        form.appleNotesStatus = ""
        defer { if form.appleRequestID == requestID { form.checkingAppleNotes = false } }
        do {
            let folders = try await store.makeAppleNotesClient().availableFolders()
            try Task.checkCancellation()
            guard form.appleRequestID == requestID,store.service == .appleNotes else { return }
            form.appleFolders = folders
            form.appleNotesSucceeded = true
            if form.selectedAppleFolderID.isEmpty && !store.appleNotesTarget.folderID.isEmpty {
                form.selectedAppleFolderID = store.appleNotesTarget.folderID
                form.selectedAppleFolderName = store.appleNotesTarget.folderName
                form.selectedAppleAccountName = store.appleNotesTarget.accountName
            }
        } catch {
            guard !Task.isCancelled,form.appleRequestID == requestID else { return }
            form.appleNotesSucceeded = false
            form.appleNotesStatus = error.localizedDescription
        }
    }

    private func applyAppleFolder() {
        guard canApplyAppleFolder else { return }
        let target = AppleNotesTarget(
            folderID: form.selectedAppleFolderID,
            folderName: form.selectedAppleFolderName.isEmpty ? "默认文件夹" : form.selectedAppleFolderName,
            accountName: form.selectedAppleAccountName
        )
        do {
            try store.setAppleNotesTarget(target)
            form.appleNotesSucceeded = true
            form.appleNotesStatus = "已使用「\(target.displayName)」"
        } catch {
            form.appleNotesSucceeded = false
            form.appleNotesStatus = error.localizedDescription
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

struct NoteServiceIcon: View {
    let service: NoteService
    let size: CGFloat

    var body: some View {
        let icon = Self.destinationIcons[service].map { Image(nsImage: $0) } ?? Image(systemName: "app")
        icon.resizable().renderingMode(.original).scaledToFit().frame(width: size, height: size)
    }

    private static let destinationIcons: [NoteService: NSImage] = {
        var icons: [NoteService: NSImage] = [
            .appleNotes: NSWorkspace.shared.icon(forFile: "/System/Applications/Notes.app")
        ]
        for service in NoteService.allCases where service != .appleNotes {
            if let url = Bundle.main.url(forResource: service.rawValue, withExtension: "png", subdirectory: "NoteServiceIcons"),
               let icon = NSImage(contentsOf: url) {
                icons[service] = icon
            }
        }
        return icons
    }()
}
