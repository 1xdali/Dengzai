import SwiftUI

struct NotchDisplaySettingsCard: View {
    let palette: ThemePalette
    @ObservedObject private var preferences = NotchPreferences.shared
    var body: some View {
        SettingsSection(title: "Notch 显示", palette: palette) {
            switchRow("简洁模式", value: $preferences.allowsExpansion)
            switchRow("显示音乐控件", value: Binding(get: { preferences.displaysMusic }, set: { preferences.showsMusic = $0 }))
                .disabled(preferences.allowsExpansion).opacity(preferences.allowsExpansion ? 0.5 : 1)
            switchRow("显示 BTC 行情", value: Binding(get: { preferences.displaysMarket }, set: { preferences.showsMarket = $0 }))
                .disabled(preferences.allowsExpansion).opacity(preferences.allowsExpansion ? 0.5 : 1)
        }.font(.system(size: 12)).tint(palette.accent).toggleStyle(.switch).controlSize(.small)
    }
    private func switchRow(_ title: String, value: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Text(title).foregroundStyle(palette.ink.opacity(0.85))
            Spacer(minLength: 8)
            Toggle(title, isOn: value).labelsHidden().fixedSize()
        }.frame(maxWidth: .infinity)
    }
}
