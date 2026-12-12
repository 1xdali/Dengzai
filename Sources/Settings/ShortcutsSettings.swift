import SwiftUI

struct InAppShortcutItem: Identifiable, Equatable {
    let id: String
    let title: String
    let scope: String
    let keys: String

    static let all: [InAppShortcutItem] = [
        .init(id: "save-note", title: "保存笔记（收好）", scope: "仅创作模式", keys: "⌘S"),
        .init(id: "notion-form-submit", title: "提交表格（收好）", scope: "表格模式", keys: "⌘S / ⌘↵"),
        .init(id: "dismiss-panel", title: "收起子面板或设置", scope: "表格与设置", keys: "Esc"),
        .init(id: "open-settings", title: "打开设置", scope: "应用内", keys: "⌘,")
    ]
}

struct GeneralShortcutsSection: View {
    let palette: ThemePalette

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsSection(title: "快捷键", detail: "管理全局快捷键与查看应用内快捷键", palette: palette) {
                AppShortcutControl(palette: palette, store: .creation, title: "创作模式", detail: "全局 · 唤出或收起创作窗口（笔记模式）")
                AppShortcutControl(palette: palette, store: .notionForm, title: "表格速记", detail: "全局 · 唤出或收起创作窗口（表格模式）")
                AppShortcutControl(palette: palette, store: .cardToaster, title: "卡片（吐卡机）", detail: "全局 · 唤出或收起吐卡机浮窗")
            }
            SettingsSection(title: "应用内快捷键", detail: "仅在对应窗口处于前台时生效", palette: palette) {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8)
                    ],
                    spacing: 8
                ) {
                    ForEach(InAppShortcutItem.all) { item in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L(item.title))
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(SettingsMetrics.ink)
                                    .lineLimit(1)
                                Text(L(item.scope))
                                    .font(.system(size: 11))
                                    .foregroundStyle(SettingsMetrics.muted)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Text(item.keys)
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(SettingsMetrics.ink.opacity(0.85))
                                .padding(.horizontal, 8)
                                .frame(minHeight: 24)
                                .background(
                                    LinearGradient(
                                        colors: [SettingsMetrics.raised, SettingsMetrics.card],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Color.black.opacity(0.14), lineWidth: 0.7)
                                )
                                .shadow(color: Color.black.opacity(0.08), radius: 0, x: 0, y: 1.5)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(SettingsMetrics.raised.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.06), lineWidth: 0.6)
                        )
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}
