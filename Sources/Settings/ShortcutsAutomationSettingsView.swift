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
        SettingsSection(
            title: "URL Scheme 与快捷自动化",
            detail: "可直接用于 Raycast Quicklinks、Apple 快捷指令或终端 open 命令",
            palette: palette
        ) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 6) {
                    ForEach(SchemeGroup.allCases) { group in
                        let selected = selectedGroup == group
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                selectedGroup = group
                            }
                        } label: {
                            Text(group.title)
                                .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? SettingsMetrics.ink : SettingsMetrics.muted)
                                .padding(.horizontal, 10)
                                .frame(height: 25)
                                .background(
                                    selected ? SettingsMetrics.raised : SettingsMetrics.ink.opacity(0.045),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            selected ? Color.black.opacity(0.14) : Color.black.opacity(0.05),
                                            lineWidth: selected ? 0.9 : 0.5
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                    Text("dengzai://")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(SettingsMetrics.link)
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .background(SettingsMetrics.link.opacity(0.09), in: Capsule())
                }

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8)
                    ],
                    spacing: 8
                ) {
                    ForEach(visiblePresets) { preset in
                        presetCard(preset)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func presetCard(_ preset: URLSchemePreset) -> some View {
        let copied = copiedSchemeID == preset.id
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(L(preset.title))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(SettingsMetrics.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let runnable = preset.runnableURL, let url = URL(string: runnable) {
                    Button {
                        if let delegate = NSApp.delegate as? AppDelegate {
                            delegate.handleIncomingURL(url)
                        } else {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 8))
                            Text(L("试跑"))
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(SettingsMetrics.link)
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .background(SettingsMetrics.link.opacity(0.09), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    copyScheme(preset)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9, weight: .semibold))
                        Text(copied ? L("已复制") : L("复制"))
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(copied ? Color(hex: 0x16A34A) : SettingsMetrics.muted)
                    .padding(.horizontal, 7)
                    .frame(height: 20)
                    .background(
                        copied ? Color(hex: 0x16A34A).opacity(0.11) : Color.black.opacity(0.05),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }

            Text(preset.url)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(SettingsMetrics.adaptive(0xA55030, 0xF6AE89))
                .lineLimit(1)
                .truncationMode(.middle)

            Text(L(preset.subtitle))
                .font(.system(size: 11))
                .foregroundStyle(SettingsMetrics.muted)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SettingsMetrics.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    copied ? Color(hex: 0x16A34A).opacity(0.45) : Color.black.opacity(0.07),
                    lineWidth: copied ? 1.0 : 0.65
                )
        )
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
