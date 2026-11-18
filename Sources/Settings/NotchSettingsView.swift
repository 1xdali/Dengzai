import SwiftUI

struct NotchDisplaySettingsCard: View {
    let palette: ThemePalette
    @ObservedObject private var preferences = NotchPreferences.shared
    @ObservedObject var music: AppleMusicStore = .shared
    var body: some View {
        SettingsSection(title: "陪伴显示", divided: false, palette: palette) {
            switchRow("简洁模式", value: $preferences.allowsExpansion)
            switchRow("显示音乐控件", value: Binding(get: { preferences.displaysMusic }, set: { preferences.showsMusic = $0 }))
                .disabled(preferences.allowsExpansion).opacity(preferences.allowsExpansion ? 0.5 : 1)
            SettingsRow(title: "音乐播放器") {
                Picker("音乐播放器", selection: Binding(get: { music.provider }, set: { music.selectProvider($0) })) {
                    ForEach(MusicProvider.allCases, id: \.self) { provider in Text(provider.name).tag(provider) }
                }.labelsHidden().pickerStyle(.segmented).fixedSize().disabled(music.busy)
            }
            switchRow("显示行情", value: Binding(get: { preferences.displaysMarket }, set: { preferences.showsMarket = $0 }))
                .disabled(preferences.allowsExpansion).opacity(preferences.allowsExpansion ? 0.5 : 1)
        }.font(SettingsMetrics.body).tint(palette.accent).toggleStyle(.switch).controlSize(.regular)
    }
    private func switchRow(_ title: String, detail: String? = nil, value: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).foregroundStyle(palette.ink)
                if let detail { Text(detail).font(SettingsMetrics.caption).foregroundStyle(palette.muted) }
            }
            Spacer(minLength: 8)
            Toggle(title, isOn: value).labelsHidden().fixedSize()
        }.frame(maxWidth: .infinity,minHeight:SettingsMetrics.rowHeight)
    }
}
