import SwiftUI
import Combine

struct NotchDisplaySettingsCard: View {
    let palette: ThemePalette
    var market: MarketStore? = nil
    @State private var artworks: [MarketAsset: CGImage] = [:]
    @ObservedObject private var preferences = NotchPreferences.shared
    @ObservedObject var music: AppleMusicStore = .shared
    var body: some View {
        SettingsSection(title: "陪伴栏", detail: "预览使用示例数据。拖动展开区的分隔线可调整左右空间。拖回项目库即可移除，也可以右键选择位置。", divided: false, palette: palette) {
            CompanionToolbarEditor(provider: music.provider, palette: palette, marketArtwork: artworks[preferences.marketAsset])
                .onReceive(market?.$artworks.eraseToAnyPublisher() ?? Just([:]).eraseToAnyPublisher()) { artworks = $0 }
        }.font(SettingsMetrics.body).tint(palette.accent).toggleStyle(.switch).controlSize(.regular)
        SettingsSection(title: "音乐", palette: palette) {
            SettingsRow(title: "音乐播放器") {
                Picker("音乐播放器", selection: Binding(get: { music.provider }, set: { music.selectProvider($0) })) {
                    ForEach(MusicProvider.allCases, id: \.self) { provider in Text(provider.name).tag(provider) }
                }.labelsHidden().pickerStyle(.segmented).fixedSize().disabled(music.busy)
            }
        }.font(SettingsMetrics.body)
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
