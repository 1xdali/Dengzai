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
    @Published var editingKey = false
    @Published var appleFolders: [AppleNotesFolder] = []
    @Published var checkingAppleNotes = false
    @Published var appleNotesStatus = ""
    @Published var appleNotesSucceeded = false
    @Published var confirmAppleCompleted = false
    var appleRequestID = UUID()
}

struct CreationSettingsView: View {
    @AppStorage("Dengzai.Text.notebookLines") private var notebookLines = false
    @AppStorage(CreationZenPreferences.storageKey) private var zenMode = false
    let palette: ThemePalette
    @ObservedObject var store: NoteStore
    var openNotionForm: (() -> Void)? = nil
    @StateObject private var form = ConnectionForm()
    @State private var obsidianError = ""
    private var showsKeyForm: Bool { !store.connected || form.editingKey }
    private let serviceColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: Spacing.md) {
                if store.draft.awaitingConfirmation {
                    pendingConfirmationBanner
                }

                // MARK: - 1. 实时纸面工作台（标题日期 / 书写横线 / 禅模式即时预览）
                writingWorkbenchCard

                // MARK: - 2. 保存目标（优雅 Dock 路由 + 连接配置）
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    sectionHeader(L("保存目标"))
                    group {
                        serviceSelectorGrid
                            .padding(.vertical, Spacing.xs)
                        separator
                        switch store.service {
                        case .notion: notionSettings
                        case .appleNotes: appleNotesSettings
                        case .flomo: flomoSettings
                        case .obsidian: obsidianSettings
                        case .cardToaster: cardToasterSettings
                        }
                    }
                }

                // MARK: - 3. 静默本地草稿底栏
                HStack(spacing: Spacing.xs) {
                    Text(L("本地草稿"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(SettingsMetrics.ink.opacity(0.75))
                    Text("·")
                        .foregroundStyle(SettingsMetrics.muted)
                    Text(L("编辑内容自动存在本机，保存成功后清除副本"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(SettingsMetrics.muted)
                        .lineLimit(1)
                    Spacer(minLength: Spacing.xs)
                    Button(L("在访达中显示")) { NSWorkspace.shared.open(store.disk.directory) }
                        .buttonStyle(SettingsActionStyle(horizontalPadding: Spacing.sm))
                }
                .padding(.horizontal, Spacing.xxs)
            }
            .padding(.horizontal, contentSideInset)
            .padding(.top, Spacing.xs)
            .padding(.bottom, SettingsMetrics.pageInset)
        }
        .task(id: store.service.rawValue + "|" + form.token) {
            guard store.service == .notion else { return }
            if form.token.isEmpty && store.connected && !form.choices.isEmpty && form.listToken == Secret.read() { return }
            form.requestID = UUID()
            form.choices = []
            form.selectedID = ""
            form.listToken = ""
            form.checking = false
            form.status = ""
            guard hasCredential else { return }
            do {
                if !form.token.isEmpty { try await Task.sleep(nanoseconds: 600_000_000) }
                try Task.checkCancellation()
                await loadTargets()
            } catch {}
        }
        .task(id: store.service) {
            if store.service == .appleNotes && form.appleFolders.isEmpty { await loadAppleFolders() }
        }
        .alert(LF("已确认 %@ 中没有这篇笔记？", store.destinationName), isPresented: $form.confirmReset) {
            Button(L("取消"), role: .cancel) {}
            Button(L("确认未保存，恢复编辑")) { store.clearPendingAfterVerification() }
        } message: {
            Text(L("请先在保存目标中核对确实没有这篇，再解除等待，以免重复保存。"))
        }
        .alert(L("确认备忘录已完整保存？"), isPresented: $form.confirmAppleCompleted) {
            Button(L("取消"), role: .cancel) {}
            Button(L("确认，清理本地草稿与图片")) { store.confirmAppleNotesSaved() }
        } message: {
            Text(L("请核对正文和每张附件均已存在；确认后将清理本地副本。"))
        }
        .alert(L("确认 flomo 已保存这篇笔记？"), isPresented: $form.confirmFlomoCompleted) {
            Button(L("取消"), role: .cancel) {}
            Button(L("确认，清理本地草稿")) { store.confirmFlomoSaved() }
        } message: {
            Text(L("确认后将清理本地副本，不会重新提交。"))
        }
    }

    // MARK: - Authentic Miniature Creation Window Workbench

    private var writingWorkbenchCard: some View {
        let cardShape = RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius + 2, style: .continuous)

        return HStack(alignment: .center, spacing: Spacing.md) {
            // Left: 1:1 faithful miniature of the actual Creation window using live palette
            miniatureCreationWindow
                .frame(width: 224)

            // Right: Direct switches controlling the live preview
            VStack(alignment: .leading, spacing: 0) {
                workbenchToggleRow(
                    title: L("标题自动带日期"),
                    isOn: Binding(
                        get: { store.titleIncludesDate },
                        set: { on in
                            withAnimation(.easeOut(duration: 0.18)) { store.setTitleIncludesDate(on) }
                        }
                    )
                )

                if store.titleIncludesDate {
                    HStack(spacing: 8) {
                        Text(L("日期格式"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(SettingsMetrics.muted)
                        Spacer(minLength: 6)
                        TextField("yyyy-MM-dd · ", text: Binding(
                            get: { store.titleDateFormat },
                            set: { store.setTitleDateFormat($0) }
                        ))
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(SettingsMetrics.ink)
                        .padding(.horizontal, 8)
                        .frame(width: 146, height: 24)
                        .background(SettingsMetrics.raised, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(SettingsMetrics.border, lineWidth: 0.6)
                        )
                    }
                    .padding(.bottom, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                Rectangle().fill(SettingsMetrics.divider).frame(height: 0.5)

                workbenchToggleRow(
                    title: L("显示书写横线"),
                    isOn: $notebookLines
                )

                Rectangle().fill(SettingsMetrics.divider).frame(height: 0.5)

                workbenchToggleRow(
                    title: L("禅模式"),
                    detail: L("收起上下两栏，移至边缘展开"),
                    isOn: $zenMode
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.md)
        .background(SettingsMetrics.card, in: cardShape)
        .overlay(cardShape.strokeBorder(SettingsMetrics.border, lineWidth: 0.5))
        .shadow(color: .black.opacity(palette.isDark ? 0 : 0.03), radius: 2, y: 1)
    }

    private var miniatureCreationWindow: some View {
        let winShape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        let chromeBg = palette.ink.opacity(palette.isDark ? 0.10 : 0.06)
        let ruleColor = palette.ink.opacity(palette.isDark ? 0.10 : 0.085)
        let datePrefix = Draft.titlePlaceholder(date: Date(), pattern: store.titleDateFormat)
            .components(separatedBy: L("想给它起个什么标题？")).first ?? ""

        return VStack(alignment: .leading, spacing: 0) {
            // Real Creation window top 3-capsule toolbar (no traffic lights; retracts in Zen Mode)
            HStack(spacing: 5) {
                Image(systemName: "doc.plaintext")
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(palette.ink.opacity(0.72))
                    .frame(width: 22, height: 17)
                    .background(chromeBg, in: Capsule())

                HStack(spacing: 5) {
                    Image(systemName: "clock")
                    Rectangle().fill(palette.ink.opacity(0.14)).frame(width: 0.5, height: 8)
                    Image(systemName: "rectangle.topthird.inset.filled")
                }
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(palette.ink.opacity(0.65))
                .padding(.horizontal, 6)
                .frame(height: 17)
                .background(chromeBg, in: Capsule())

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    Image(systemName: "printer")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(palette.ink.opacity(0.65))
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [palette.accent, palette.muted],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 9, height: 9)
                    Image(systemName: "gearshape")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(palette.ink.opacity(0.65))
                }
                .padding(.horizontal, 6)
                .frame(height: 17)
                .background(chromeBg, in: Capsule())
            }
            .padding(.horizontal, 10)
            .padding(.top, 9)
            .padding(.bottom, 8)
            .opacity(zenMode ? 0.08 : 1)
            .offset(y: zenMode ? -5 : 0)
            .animation(.easeOut(duration: 0.2), value: zenMode)

            // Real Creation window title + body + optional ruled lines
            ZStack(alignment: .topLeading) {
                if notebookLines {
                    Canvas { ctx, size in
                        var rules = Path()
                        var y: CGFloat = 22
                        while y < size.height - 2 {
                            rules.move(to: CGPoint(x: 0, y: y))
                            rules.addLine(to: CGPoint(x: size.width, y: y))
                            y += 18
                        }
                        ctx.stroke(rules, with: .color(ruleColor), lineWidth: 0.65)
                    }
                    .drawingGroup()
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }

                VStack(alignment: .leading, spacing: 6) {
                    if store.titleIncludesDate {
                        Text(datePrefix.trimmingCharacters(in: .whitespaces).isEmpty ? "2026-12-14 ·" : datePrefix)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                    } else {
                        Text(L("无标题"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.muted.opacity(0.55))
                            .lineLimit(1)
                    }

                    Text(L("刚刚想到什么？"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.muted.opacity(0.75))
                        .lineLimit(1)

                    Text(L("先放在这里。"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.muted.opacity(0.55))
                        .lineLimit(1)
                }
                .padding(.top, 1)
            }
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
            .padding(.horizontal, 12)
            .animation(.easeOut(duration: 0.18), value: notebookLines)

            // Real Creation window bottom bar (0 / 1000 + 收好 ↗; retracts in Zen Mode)
            HStack(spacing: 6) {
                Circle()
                    .strokeBorder(palette.ink.opacity(0.32), lineWidth: 1.4)
                    .frame(width: 10, height: 10)
                Text("0 / 1000")
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced).monospacedDigit())
                    .foregroundStyle(palette.muted)
                Spacer(minLength: 4)
                HStack(spacing: 2) {
                    Text(L("收好"))
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 7.5, weight: .bold))
                }
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(palette.onAccent)
                .padding(.horizontal, 9)
                .frame(height: 19)
                .background(palette.accent, in: Capsule())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .opacity(zenMode ? 0.08 : 1)
            .offset(y: zenMode ? 5 : 0)
            .animation(.easeOut(duration: 0.2), value: zenMode)
        }
        .background(palette.paper, in: winShape)
        .overlay(winShape.strokeBorder(palette.ink.opacity(palette.isDark ? 0.14 : 0.10), lineWidth: 0.7))
        .shadow(color: Color.black.opacity(palette.isDark ? 0.35 : 0.10), radius: 8, y: 3)
        .allowsHitTesting(false)
    }

    private func workbenchToggleRow(title: String, detail: String? = nil, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SettingsMetrics.ink)
                    .lineLimit(1)
                if let detail {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(SettingsMetrics.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(palette.accent)
        }
        .padding(.vertical, 10)
    }

    // MARK: - Service Selector Dock

    private var serviceSelectorGrid: some View {
        HStack(spacing: 4) {
            ForEach(NoteService.allCases, id: \.self) { service in
                let selected = store.service == service
                let pillShape = RoundedRectangle(cornerRadius: 9, style: .continuous)
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        try? store.setService(service)
                    }
                } label: {
                    VStack(spacing: 5) {
                        NoteServiceIcon(service: service, size: 24)
                        HStack(spacing: 4) {
                            if selected {
                                Circle()
                                    .fill(SettingsMetrics.accent)
                                    .frame(width: 4.5, height: 4.5)
                            }
                            Text(service == .appleNotes ? L("备忘录") : L(service.displayName))
                                .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? SettingsMetrics.ink : SettingsMetrics.muted)
                                .lineLimit(1)
                        }
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity)
                    .background(
                        selected ? SettingsMetrics.selection : Color.clear,
                        in: pillShape
                    )
                    .overlay(
                        pillShape.strokeBorder(
                            selected ? SettingsMetrics.border : Color.clear,
                            lineWidth: 0.5
                        )
                    )
                    .shadow(color: selected && !palette.isDark ? .black.opacity(0.05) : .clear, radius: 2, y: 1)
                    .contentShape(pillShape)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L(service.displayName))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(SettingsMetrics.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .disabled(!store.canChangeTarget)
        .opacity(store.canChangeTarget ? 1 : 0.55)
    }

    private var pendingConfirmationBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(palette.danger)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("保存结果待确认"))
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(palette.danger)
                    Text(
                        store.service == .appleNotes
                            ? L("先核对备忘录正文与所有图片")
                            : LF("核对 %@ 里确实没有这篇后再解除", store.destinationName)
                    )
                    .font(SettingsMetrics.caption)
                    .foregroundStyle(palette.ink.opacity(0.75))
                }
                Spacer(minLength: 8)
            }

            HStack(spacing: 8) {
                if store.service == .appleNotes {
                    Button(L("已核对完整保存，完成收好")) { form.confirmAppleCompleted = true }
                        .buttonStyle(SettingsActionStyle(role: .prominent))
                        .disabled(store.busy)
                }
                if store.service == .flomo {
                    Button(L("已在 flomo 核对，完成收好")) { form.confirmFlomoCompleted = true }
                        .buttonStyle(SettingsActionStyle(role: .prominent))
                        .disabled(store.busy)
                }
                Button(L("解除等待")) { form.confirmReset = true }
                    .buttonStyle(SettingsActionStyle(role: .destructive))
                    .disabled(store.busy)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.danger.opacity(0.07), in: RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)
                .strokeBorder(palette.danger.opacity(0.24), lineWidth: 0.8)
        )
    }

    // MARK: - Service-Specific Configuration Rows

    @ViewBuilder
    private var cardToasterSettings: some View {
        row {
            label(
                L("吐卡机"),
                detail: L("以纯文本和最多 3 张图片保存到本地吐卡机（自动去除 Markdown 格式，无需联网）")
            )
            Spacer(minLength: 12)
            Button(L("打开吐卡机")) {
                CardToasterWindow.shared.show()
            }
            .buttonStyle(SettingsActionStyle())
        }
    }

    @ViewBuilder
    private var obsidianSettings: some View {
        row {
            label("Obsidian", detail: L("将 Markdown 存到仓库内的文件夹，无需 API 密钥"))
            Spacer(minLength: 12)
            Button(store.obsidianDirectory == nil ? L("选择文件夹…") : L("更换文件夹…"), action: chooseObsidianDirectory)
                .buttonStyle(SettingsActionStyle())
                .disabled(!store.canChangeTarget)
        }
        if let directory = store.obsidianDirectory {
            separator
            row {
                label(L("目标文件夹"), detail: directory.path)
                Spacer(minLength: 12)
                Button(L("在访达中显示")) { NSWorkspace.shared.open(directory) }
                    .buttonStyle(SettingsActionStyle())
            }
        }
        if !obsidianError.isEmpty {
            Text(obsidianError)
                .font(SettingsMetrics.caption)
                .foregroundStyle(palette.danger)
                .padding(.bottom, 6)
        }
    }

    private func chooseObsidianDirectory() {
        guard let window = NSApp.keyWindow else { return }
        let panel = NSOpenPanel()
        panel.message = L("选择 Obsidian 仓库或仓库内接收笔记的文件夹")
        panel.prompt = L("选择")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = store.obsidianDirectory
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let directory = panel.url else { return }
            do {
                try store.setObsidianDirectory(directory)
                obsidianError = ""
            } catch {
                obsidianError = error.localizedDescription
            }
        }
    }

    @ViewBuilder
    private var flomoSettings: some View {
        Group {
            row {
                label("flomo", detail: L("记录 API 需要 PRO 权益；只发送文本，不上传本地图片。"))
                Spacer(minLength: 12)
                if !store.connected || form.editingFlomoURL {
                    Link(L("获取 API 地址"), destination: FlomoClient.setup)
                }
                if store.connected {
                    Text(L("已配置"))
                        .font(SettingsMetrics.caption)
                        .foregroundStyle(palette.success)
                    Button(form.editingFlomoURL ? L("收起") : L("更换地址")) {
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
                    SecureField(L("粘贴 flomo 记录 API 地址"), text: $form.flomoURL)
                        .accessibilityLabel(L("flomo 记录 API 地址"))
                        .disabled(!store.canChangeTarget)
                    Button(L("使用")) {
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
                Text(form.flomoStatus)
                    .font(SettingsMetrics.caption)
                    .foregroundStyle(palette.danger)
                    .padding(.bottom, 6)
            }
        }
        .onDisappear {
            form.flomoURL = ""
            form.flomoStatus = ""
            form.editingFlomoURL = false
        }
    }

    @ViewBuilder
    private var notionSettings: some View {
        row {
            label("Notion", detail: L("保存到所选的 Notion 数据库"))
            Spacer(minLength: 16)
            statusBadge
            if store.connected {
                Button(form.editingKey ? L("收起") : L("更新密钥")) {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        form.editingKey.toggle()
                        form.status = ""
                    }
                }
                .buttonStyle(SettingsActionStyle())
            }
        }
        if showsKeyForm {
            separator
            keyForm.padding(.vertical, 10)
        }
        separator
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(L("目标数据库"))
                    .font(settingsRowFont)
                    .foregroundStyle(palette.ink.opacity(0.9))
                    .fixedSize()
                Spacer(minLength: 16)
                SettingsMenuPicker(title: "保存数据库", selection: notionTargetSelection) {
                    if !form.choices.contains(where: { $0.id == form.selectedID }) {
                        Text(form.selectedID.isEmpty ? L("选择数据库") : store.target.name).tag(form.selectedID)
                    }
                    ForEach(form.choices) { choice in Text(choiceLabel(choice)).tag(choice.id) }
                }
                .disabled(!store.canChangeTarget || form.checking || form.choices.isEmpty || store.busy)
                Button { Task { await loadTargets() } } label: {
                    if form.checking {
                        ProgressView().controlSize(.small).frame(width: 24, height: 28)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: settingsAccessorySize, weight: .medium))
                            .frame(width: 24, height: 28)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.muted)
                .accessibilityLabel(L("刷新数据库列表"))
                .disabled(form.checking || !hasCredential)
            }
            if !store.canChangeTarget {
                Text(L("请先核对当前保存结果，再更换数据库。"))
                    .font(.system(size: 12))
                    .foregroundStyle(palette.muted)
            }
            if !showsKeyForm && !form.status.isEmpty {
                Text(form.status)
                    .font(.system(size: 12))
                    .foregroundStyle(form.succeeded ? palette.muted : palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 7)
    }

    @ViewBuilder
    private var appleNotesSettings: some View {
        row {
            label(L("备忘录"), detail: L("保存到所选文件夹，同步由备忘录 App 负责"))
            Spacer(minLength: 16)
            statusBadge
            Button(L("打开备忘录")) { AppleNotesClient.openNotesApp() }
                .buttonStyle(SettingsActionStyle())
        }
        separator
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(L("目标文件夹"))
                    .font(settingsRowFont)
                    .foregroundStyle(palette.ink.opacity(0.9))
                    .fixedSize()
                Spacer(minLength: 16)
                SettingsMenuPicker(title: "保存文件夹", selection: appleFolderSelection) {
                    Text(L("默认文件夹")).tag("")
                    if !store.appleNotesTarget.folderID.isEmpty && !form.appleFolders.contains(where: { $0.id == store.appleNotesTarget.folderID }) {
                        Text(store.appleNotesTarget.displayName).tag(store.appleNotesTarget.folderID)
                    }
                    ForEach(form.appleFolders) { folder in Text(folder.displayName).tag(folder.id) }
                }
                .disabled(!store.canChangeTarget || form.checkingAppleNotes || store.busy)
                Button { Task { await loadAppleFolders() } } label: {
                    if form.checkingAppleNotes {
                        ProgressView().controlSize(.small).frame(width: 24, height: 28)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: settingsAccessorySize, weight: .medium))
                            .frame(width: 24, height: 28)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.muted)
                .accessibilityLabel(L("刷新备忘录文件夹"))
                .disabled(form.checkingAppleNotes)
            }
            if !store.canChangeTarget {
                Text(L("请先核对当前保存结果，再更换文件夹。"))
                    .font(.system(size: 12))
                    .foregroundStyle(palette.muted)
            }
            if !form.appleNotesStatus.isEmpty {
                Text(form.appleNotesStatus)
                    .font(.system(size: 12))
                    .foregroundStyle(form.appleNotesSucceeded ? palette.muted : palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 7)
    }

    private var keyForm: some View {
        VStack(alignment: .leading, spacing: 7) {
            step(1, L("创建内部集成，允许读取和插入内容"), link: (L("创建"), "https://www.notion.so/profile/integrations"))
            step(2, L("在数据库的「连接」中添加此集成"), link: (L("打开"), store.target.url))
            step(3, L("粘贴集成密钥（仅加密保存在本机）"), link: nil)
            HStack(spacing: 8) {
                SecureField(L("Notion 集成密钥"), text: $form.token, prompt: Text(""))
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(palette.ink)
                    .placeholder("ntn_…", shown: form.token.isEmpty, color: palette.muted)
                    .padding(.horizontal, SettingsMetrics.cardInset)
                    .frame(height: 30)
                    .background(SettingsMetrics.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.ink.opacity(0.16), lineWidth: 0.8))
                    .onSubmit { Task { await loadTargets() } }
                Button { Task { await loadTargets() } } label: {
                    HStack(spacing: 5) {
                        if form.checking { ProgressView().controlSize(.small).tint(palette.onAccent) }
                        Text(verifyTitle)
                    }
                }
                .buttonStyle(PressedButton(accent: palette.accent, onAccent: palette.onAccent, enabled: hasCredential && !form.checking))
                .disabled(!hasCredential || form.checking)
            }
            .padding(.top, 2)
            if !form.status.isEmpty {
                HStack(spacing: 5) {
                    PhosphorIcon(form.succeeded ? "check-circle" : "warning-circle", size: 13)
                    Text(form.status)
                }
                .font(.system(size: 12))
                .foregroundStyle(form.succeeded ? palette.success : palette.danger)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(SettingsMetrics.sectionTitle)
                .foregroundStyle(palette.ink)
            if let detail {
                Text(detail)
                    .font(SettingsMetrics.caption)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, SettingsMetrics.cardInset)
    }

    private var separator: some View {
        Rectangle().fill(SettingsMetrics.divider).frame(height: 0.5)
    }

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(.horizontal, SettingsMetrics.cardInset)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous))
    }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 16, content: content)
            .frame(minHeight: SettingsMetrics.rowHeight)
            .padding(.vertical, SettingsMetrics.rowPadding)
    }

    private func label(_ title: String, detail: String?, color: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(settingsRowFont).foregroundStyle(color ?? palette.ink)
            if let detail {
                Text(detail)
                    .font(SettingsMetrics.caption)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var statusBadge: some View {
        let isConnected = store.service == .appleNotes ? true : store.connected
        let text = store.service == .appleNotes ? L("就绪") : (store.connected ? L("已连接") : L("未连接"))
        return HStack(spacing: 5) {
            Circle()
                .fill(isConnected ? palette.success : palette.muted.opacity(0.6))
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isConnected ? palette.success : palette.muted)
        }
        .padding(.horizontal, 8)
        .frame(height: 22)
        .background((isConnected ? palette.success : palette.muted).opacity(0.1), in: Capsule())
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
                .foregroundStyle(SettingsMetrics.link)
                .tint(SettingsMetrics.link)
            }
        }
    }

    private var hasCredential: Bool {
        store.service == .notion && (store.connected || !form.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
    private var verifyTitle: String { form.checking ? L("读取中…") : L("读取数据库") }

    private var notionTargetSelection: Binding<String> {
        Binding(get: { form.selectedID }, set: { id in
            guard id != form.selectedID, !id.isEmpty, !form.listToken.isEmpty else { return }
            form.selectedID = id
            verify(token: form.listToken, selectedID: id)
        })
    }

    private func choiceLabel(_ choice: NotionTargetChoice) -> String {
        let duplicates = form.choices.filter { $0.name == choice.name }
        guard duplicates.count > 1 else { return choice.name }
        let index = duplicates.firstIndex(where: { $0.id == choice.id }) ?? 0
        return LF("%@（同名 %d）", choice.name, index + 1)
    }

    private var appleFolderSelection: Binding<String> {
        Binding(get: { store.appleNotesTarget.folderID }, set: { id in
            guard id != store.appleNotesTarget.folderID else { return }
            let target: AppleNotesTarget
            if id.isEmpty {
                target = .default
            } else if let folder = form.appleFolders.first(where: { $0.id == id }) {
                target = AppleNotesTarget(folderID: folder.id, folderName: folder.name, accountName: folder.account)
            } else {
                return
            }
            do {
                try store.setAppleNotesTarget(target)
                form.appleNotesSucceeded = true
                form.appleNotesStatus = ""
            } catch {
                form.appleNotesSucceeded = false
                form.appleNotesStatus = error.localizedDescription
            }
        })
    }

    @MainActor private func loadTargets() async {
        let requestID = UUID()
        form.requestID = requestID
        let candidate = form.token.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = candidate.isEmpty ? Secret.read() : candidate
        guard !token.isEmpty else { return }
        form.checking = true
        form.status = ""
        form.choices = []
        form.listToken = ""
        defer { if form.requestID == requestID { form.checking = false } }
        do {
            let choices = try await NotionClient(token: token).availableTargets()
            try Task.checkCancellation()
            guard form.requestID == requestID, store.service == .notion else { return }
            form.choices = choices
            form.listToken = token
            let current = store.draft.notionTarget?.dataSource ?? store.target.dataSource
            let hasCurrent = choices.contains(where: { $0.id == current })
            form.selectedID = hasCurrent ? current : ""
            if candidate.isEmpty { await store.refreshTargetCapabilities() }
            guard form.requestID == requestID, store.service == .notion else { return }
            if !candidate.isEmpty && hasCurrent {
                verify(token: token, selectedID: current)
                return
            }
            if !candidate.isEmpty && !store.canChangeTarget {
                form.succeeded = false
                form.status = L("新密钥无法访问当前待确认的数据库。请先核对保存结果，或授权原数据库。")
                return
            }
            form.succeeded = !choices.isEmpty
            form.status = choices.isEmpty ? L("没有找到可用的数据库。请在 Notion 数据库的「连接」中添加此集成后刷新。") : ""
        } catch {
            guard form.requestID == requestID, !Task.isCancelled else { return }
            form.succeeded = false
            form.status = error.localizedDescription
        }
    }

    @MainActor private func loadAppleFolders() async {
        let requestID = UUID()
        form.appleRequestID = requestID
        form.checkingAppleNotes = true
        form.appleNotesStatus = ""
        defer { if form.appleRequestID == requestID { form.checkingAppleNotes = false } }
        do {
            let folders = try await store.makeAppleNotesClient().availableFolders()
            try Task.checkCancellation()
            guard form.appleRequestID == requestID, store.service == .appleNotes else { return }
            form.appleFolders = folders
            form.appleNotesSucceeded = true
        } catch {
            guard !Task.isCancelled, form.appleRequestID == requestID, store.service == .appleNotes else { return }
            form.appleNotesSucceeded = false
            form.appleNotesStatus = error.localizedDescription
        }
    }

    private func verify(token: String, selectedID: String) {
        guard !store.busy, !selectedID.isEmpty, !token.isEmpty else { return }
        let requestID = UUID()
        form.requestID = requestID
        form.checking = true
        form.status = ""
        Task { @MainActor in
            defer { if form.requestID == requestID { form.checking = false } }
            do {
                let client = NotionClient(token: token, target: NotionTarget(dataSource: selectedID, name: "", titleProperty: "", linkProperty: nil))
                let destination = try await client.destination()
                guard form.requestID == requestID, store.service == .notion else { return }
                guard !store.busy else { throw NoteError(message: L("请等待当前保存结束。")) }
                if !store.canChangeTarget {
                    let pending = store.draft.notionTarget ?? .legacy
                    guard destination.dataSource == pending.dataSource else {
                        throw NoteError(message: L("请先确认当前保存结果，再更换目标库。"))
                    }
                }
                try Secret.write(token)
                if store.canChangeTarget { try store.setTarget(destination) }
                store.connected = true
                form.editingKey = false
                form.token = ""
                form.succeeded = true
                form.status = LF("已使用「%@」", destination.name)
            } catch {
                guard form.requestID == requestID else { return }
                let fallback = store.draft.notionTarget?.dataSource ?? store.target.dataSource
                form.selectedID = store.connected && form.choices.contains(where: { $0.id == fallback }) ? fallback : ""
                form.succeeded = false
                form.status = error.localizedDescription
            }
        }
    }
}

struct NoteServiceIcon: View {
    let service: NoteService
    let size: CGFloat
    var body: some View {
        if service == .cardToaster {
            CardToasterMiniIcon(size: size)
        } else {
            SettingsAppIconArtwork(image: Self.destinationIcons[service], size: size)
        }
    }
    private static let destinationIcons: [NoteService: NSImage] = {
        var icons: [NoteService: NSImage] = [.appleNotes: NSWorkspace.shared.icon(forFile: "/System/Applications/Notes.app")]
        for service in NoteService.allCases where service != .appleNotes {
            if let url = Bundle.main.url(forResource: service.rawValue, withExtension: "png", subdirectory: "NoteServiceIcons"),
               let icon = NSImage(contentsOf: url) {
                icons[service] = icon
            }
        }
        return icons
    }()
}

/// Miniature Braun-inspired CardToaster hardware icon (popped ivory card + charcoal chassis + orange pull lever).
private struct CardToasterMiniIcon: View {
    let size: CGFloat

    var body: some View {
        Canvas { ctx, sz in
            let s = min(sz.width, sz.height)
            let ox = (sz.width - s) * 0.5
            let oy = (sz.height - s) * 0.5
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
            func rc(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: ox + x * s, y: oy + y * s, width: w * s, height: h * s)
            }

            // 1. Popped ivory Specimen card emerging from top slot
            let cardRect = rc(0.20, 0.06, 0.52, 0.46)
            let cardPath = Path(roundedRect: cardRect, cornerRadius: s * 0.09, style: .continuous)
            ctx.fill(
                cardPath,
                with: .linearGradient(
                    Gradient(colors: [Color(hex: 0xFFFDF8), Color(hex: 0xEFECE4)]),
                    startPoint: pt(0.20, 0.06),
                    endPoint: pt(0.20, 0.52)
                )
            )
            ctx.stroke(cardPath, with: .color(Color.black.opacity(0.16)), lineWidth: max(0.7, s * 0.032))

            // Specimen accent dot + crisp mini typography lines on the popped card
            let dotRect = rc(0.28, 0.145, 0.095, 0.095)
            ctx.fill(Path(ellipseIn: dotRect), with: .color(Color(hex: 0xF04A1A)))

            let line1 = Path(roundedRect: rc(0.42, 0.165, 0.22, 0.055), cornerRadius: s * 0.025)
            ctx.fill(line1, with: .color(Color(hex: 0x2A2B30).opacity(0.62)))
            let line2 = Path(roundedRect: rc(0.28, 0.29, 0.34, 0.052), cornerRadius: s * 0.025)
            ctx.fill(line2, with: .color(Color(hex: 0x2A2B30).opacity(0.32)))

            // 2. Right-side metallic pull lever + Braun orange knob
            let leverTrack = Path(roundedRect: rc(0.83, 0.52, 0.07, 0.24), cornerRadius: s * 0.03)
            ctx.fill(leverTrack, with: .color(Color(hex: 0x8E929B)))
            let knobRect = rc(0.80, 0.43, 0.16, 0.16)
            ctx.fill(
                Path(ellipseIn: knobRect),
                with: .radialGradient(
                    Gradient(colors: [Color(hex: 0xFF7B47), Color(hex: 0xE64316)]),
                    center: pt(0.86, 0.48),
                    startRadius: 0.5,
                    endRadius: s * 0.10
                )
            )
            ctx.stroke(Path(ellipseIn: knobRect), with: .color(Color.black.opacity(0.22)), lineWidth: max(0.5, s * 0.025))

            // 3. Recessed dark slot lip
            let slotPath = Path(roundedRect: rc(0.15, 0.38, 0.62, 0.09), cornerRadius: s * 0.04)
            ctx.fill(slotPath, with: .color(Color(hex: 0x0B0C0F)))

            // 4. Matte charcoal toaster chassis with top machined specular edge
            let bodyRect = rc(0.08, 0.42, 0.76, 0.50)
            let bodyPath = Path(roundedRect: bodyRect, cornerRadius: s * 0.14, style: .continuous)
            ctx.fill(
                bodyPath,
                with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x35373E), Color(hex: 0x1E2025), Color(hex: 0x131418)]),
                    startPoint: pt(0.08, 0.42),
                    endPoint: pt(0.08, 0.92)
                )
            )
            ctx.stroke(
                bodyPath,
                with: .linearGradient(
                    Gradient(colors: [Color.white.opacity(0.28), Color.black.opacity(0.35)]),
                    startPoint: pt(0.08, 0.42),
                    endPoint: pt(0.08, 0.92)
                ),
                lineWidth: max(0.7, s * 0.032)
            )

            // 5. Front machined vent groove + warm LED indicator
            let groove = Path(roundedRect: rc(0.22, 0.64, 0.34, 0.065), cornerRadius: s * 0.03)
            ctx.fill(groove, with: .color(Color.white.opacity(0.12)))
            let led = Path(ellipseIn: rc(0.64, 0.625, 0.095, 0.095))
            ctx.fill(led, with: .color(Color(hex: 0xFF6B3D)))
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.16), radius: 2, y: 1)
    }
}
