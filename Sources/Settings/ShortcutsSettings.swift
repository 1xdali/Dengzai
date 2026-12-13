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
        VStack(alignment: .leading, spacing: 14) {
            SettingsSection(title: "全局快捷键", palette: palette) {
                AppShortcutControl(palette: palette, store: .creation, title: "创作模式", detail: "唤出或收起笔记窗口")
                AppShortcutControl(palette: palette, store: .notionForm, title: "表格速记", detail: "唤出或收起表格窗口")
                AppShortcutControl(palette: palette, store: .cardToaster, title: "吐卡机", detail: "唤出或收起卡片浮窗")
            }
            SettingsSection(title: "应用内快捷键", palette: palette) {
                ForEach(InAppShortcutItem.all) { item in
                    HStack(spacing: 12) {
                        HStack(spacing: 6) {
                            Text(L(item.title))
                                .font(SettingsMetrics.body)
                                .foregroundStyle(SettingsMetrics.ink)
                            Text(L(item.scope))
                                .font(.system(size: 11))
                                .foregroundStyle(SettingsMetrics.muted)
                        }
                        Spacer(minLength: 8)
                        ShortcutKeycapGroup(keys: item.keys)
                    }
                    .frame(minHeight: SettingsMetrics.rowHeight)
                }
            }
        }
    }
}

private struct ShortcutKeycapGroup: View {
    let keys: String

    private var combos: [[String]] {
        keys.split(separator: "/").map { part in
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            if trimmed == "Esc" { return ["Esc"] }
            return trimmed.map { String($0) }
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(combos.enumerated()), id: \.offset) { idx, caps in
                if idx > 0 {
                    Text("/")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(SettingsMetrics.muted.opacity(0.6))
                }
                HStack(spacing: 3) {
                    ForEach(Array(caps.enumerated()), id: \.offset) { _, token in
                        Text(token)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(SettingsMetrics.ink.opacity(0.88))
                            .frame(minWidth: token.count > 1 ? 28 : 22, minHeight: 22)
                            .padding(.horizontal, token.count > 1 ? 4 : 0)
                            .background(
                                LinearGradient(
                                    colors: [SettingsMetrics.card, SettingsMetrics.raised],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(SettingsMetrics.ink.opacity(0.14), lineWidth: 0.65)
                            )
                            .shadow(color: .black.opacity(0.08), radius: 0.5, y: 1.2)
                    }
                }
            }
        }
    }
}
