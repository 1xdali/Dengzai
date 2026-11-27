import SwiftUI

struct InAppShortcutItem: Identifiable, Equatable {
    let id: String
    let title: String
    let scope: String
    let keys: String
    let pluginID: FeaturePluginID?

    init(id: String, title: String, scope: String, keys: String, pluginID: FeaturePluginID? = nil) {
        self.id = id
        self.title = title
        self.scope = scope
        self.keys = keys
        self.pluginID = pluginID
    }

    static let all: [InAppShortcutItem] = [
        .init(id: "save-note", title: "保存笔记（收好）", scope: "仅创作模式", keys: "⌘S"),
        .init(id: "dismiss-panel", title: "收起浮窗或设置", scope: "浮窗与设置", keys: "Esc"),
        .init(id: "open-settings", title: "打开设置", scope: "应用内", keys: "⌘,"),
        .init(id: "calc-pad-new", title: "新建算稿", scope: "投资算盘", keys: "⌘N", pluginID: .calcPad),
        .init(id: "calc-pad-help", title: "快捷键说明", scope: "投资算盘", keys: "⌘/", pluginID: .calcPad),
    ]

    static func visible(installedPlugins: Set<String>) -> [InAppShortcutItem] {
        all.filter { item in
            guard let pluginID = item.pluginID else { return true }
            return installedPlugins.contains(pluginID)
        }
    }
}

/// Unified keyboard shortcut management at the bottom of Settings -> General.
struct GeneralShortcutsSection: View {
    let palette: ThemePalette
    let launcherShortcut: AppShortcutStore
    let installedPlugins: Set<String>

    private var dispatchInstalled: Bool { installedPlugins.contains(.dispatch) }
    private var appShortcuts: [InAppShortcutItem] { InAppShortcutItem.visible(installedPlugins: installedPlugins) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsSection(title: "快捷键", detail: "统一管理全局快捷键与查看应用内快捷键", palette: palette) {
                AppShortcutControl(
                    palette: palette,
                    store: launcherShortcut,
                    title: "插件启动器",
                    detail: "全局 · 在指针旁展开已安装的插件"
                )
                AppShortcutControl(
                    palette: palette,
                    store: .dispatch,
                    title: "随手投递",
                    detail: dispatchInstalled ? "全局 · 唤出随手投递输入框" : "全局 · 安装「随手投递」插件后生效"
                )
            }
            SettingsSection(title: "应用内快捷键", detail: "仅在对应窗口处于前台时生效", palette: palette) {
                ForEach(appShortcuts) { item in
                    SettingsRow(title: item.title, detail: item.scope) {
                        Text(item.keys)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.ink.opacity(0.82))
                            .padding(.horizontal, 8)
                            .frame(minHeight: 24)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(palette.ink.opacity(0.12), lineWidth: 0.5)
                            )
                    }
                }
            }
        }
    }
}
