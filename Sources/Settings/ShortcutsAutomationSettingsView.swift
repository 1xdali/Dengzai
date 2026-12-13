import AppKit
import SwiftUI

struct ShortcutsAutomationSettingsView: View {
    let palette: ThemePalette

    @State private var selectedGroup: SchemeGroup = .all
    @State private var copiedSchemeID: String?
    @State private var copyResetTask: Task<Void, Never>?

    private enum SchemeGroup: String, CaseIterable, Identifiable {
        case all, workspace, card, health
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return L("全部")
            case .workspace: return L("界面")
            case .card: return L("吐卡机")
            case .health: return L("健康")
            }
        }
    }

    private struct URLSchemePreset: Identifiable {
        let id: String
        let group: SchemeGroup
        let title: String
        let subtitle: String
        let url: String
        let runnableURL: String?
    }

    private static let presets: [URLSchemePreset] = [
        .init(
            id: "note",
            group: .workspace,
            title: "速记短笔记",
            subtitle: "打开创作并预填剪贴板正文",
            url: "dengzai://note?text={clipboard}",
            runnableURL: "dengzai://note"
        ),
        .init(
            id: "table",
            group: .workspace,
            title: "Notion 表格速记",
            subtitle: "直接唤出表格速记浮窗",
            url: "dengzai://notion-form",
            runnableURL: "dengzai://notion-form"
        ),
        .init(
            id: "tweet",
            group: .card,
            title: "推文一键制卡",
            subtitle: "读取剪贴板 X 链接自动抓取",
            url: "dengzai://tweet?url={clipboard}",
            runnableURL: nil
        ),
        .init(
            id: "draw",
            group: .card,
            title: "吐卡机抽一签",
            subtitle: "拉杆随机弹出藏品小卡",
            url: "dengzai://card/draw",
            runnableURL: "dengzai://card/draw"
        ),
        .init(
            id: "drink",
            group: .health,
            title: "记录喝水一次",
            subtitle: "静默记杯并结束当前提醒",
            url: "dengzai://health/drink",
            runnableURL: "dengzai://health/drink"
        ),
        .init(
            id: "breath",
            group: .health,
            title: "深呼吸光环预览",
            subtitle: "立即点亮全屏边缘柔光",
            url: "dengzai://health/preview?scene=deep-breath",
            runnableURL: "dengzai://health/preview?scene=deep-breath"
        )
    ]

    private var visiblePresets: [URLSchemePreset] {
        guard selectedGroup != .all else { return Self.presets }
        return Self.presets.filter { $0.group == selectedGroup }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                GeneralShortcutsSection(palette: palette)
                urlSchemeSection
            }
            .padding(.horizontal, SettingsMetrics.pageInset)
            .padding(.top, 8)
            .padding(.bottom, SettingsMetrics.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onDisappear {
            copyResetTask?.cancel()
        }
    }

    private var urlSchemeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Text(L("URL Scheme 与快捷自动化"))
                    .font(SettingsMetrics.sectionTitle)
                    .foregroundStyle(SettingsMetrics.ink.opacity(0.86))
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    ForEach(SchemeGroup.allCases) { group in
                        let selected = selectedGroup == group
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                selectedGroup = group
                            }
                        } label: {
                            Text(group.title)
                                .font(.system(size: 11, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? SettingsMetrics.ink : SettingsMetrics.muted)
                                .padding(.horizontal, 9)
                                .frame(height: 23)
                                .background(
                                    selected ? SettingsMetrics.card : Color.clear,
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(selected ? SettingsMetrics.border : Color.clear, lineWidth: 0.5)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(SettingsMetrics.ink.opacity(0.05), in: Capsule())
            }
            .padding(.horizontal, 4)

            // Allo-inspired obsidian dark command card with crisp white action pills
            VStack(spacing: 0) {
                ForEach(Array(visiblePresets.enumerated()), id: \.element.id) { index, preset in
                    darkCommandRow(preset)
                    if index < visiblePresets.count - 1 {
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                            .frame(height: 0.5)
                            .padding(.horizontal, 14)
                    }
                }
            }
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x16171B), Color(hex: 0x101114)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: RoundedRectangle(cornerRadius: 13, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.7)
            )
            .shadow(color: .black.opacity(0.14), radius: 6, y: 2)
        }
    }

    private func darkCommandRow(_ preset: URLSchemePreset) -> some View {
        let copied = copiedSchemeID == preset.id
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2.5) {
                Text(L(preset.title))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.95))
                    .lineLimit(1)
                Text(preset.url)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.52))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                if let runnable = preset.runnableURL, let url = URL(string: runnable) {
                    Button {
                        if let delegate = NSApp.delegate as? AppDelegate {
                            delegate.handleIncomingURL(url)
                        } else {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Color.white.opacity(0.82))
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(L("试跑"))
                }
                Button {
                    copyScheme(preset)
                } label: {
                    HStack(spacing: 4) {
                        Text(copied ? L("已复制") : L("复制"))
                            .font(.system(size: 11, weight: .semibold))
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(copied ? Color.white : Color(hex: 0x121316))
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(
                        copied ? Color(hex: 0x16A34A) : Color.white.opacity(0.95),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func copyScheme(_ preset: URLSchemePreset) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(preset.url, forType: .string)
        withAnimation(.easeInOut(duration: 0.15)) {
            copiedSchemeID = preset.id
        }
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.15)) {
                    if copiedSchemeID == preset.id { copiedSchemeID = nil }
                }
            }
        }
    }
}
