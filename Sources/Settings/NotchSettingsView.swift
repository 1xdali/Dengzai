import SwiftUI
import Combine

struct NotchDisplaySettingsCard: View {
    let palette: ThemePalette
    var market: MarketStore? = nil
    @State private var artworks: [MarketAsset: CGImage] = [:]
    @ObservedObject private var preferences = NotchPreferences.shared
    var music: AppleMusicStore = .shared
    @State private var selectedProvider: MusicProvider?
    @State private var musicBusy = false
    var body: some View {
        SettingsSection(title: "陪伴栏", detail: "预览使用示例数据。拖动展开区的分隔线可调整左右空间。拖回项目库即可移除，也可以右键选择位置。", divided: false, palette: palette) {
            CompanionToolbarEditor(provider: selectedProvider ?? music.provider, palette: palette, marketArtwork: artworks[preferences.marketAsset])
                .onReceive(market?.$artworks.removeDuplicates().eraseToAnyPublisher() ?? Just([:]).eraseToAnyPublisher()) { artworks = $0 }
        }.font(SettingsMetrics.body).tint(palette.accent).toggleStyle(.switch).controlSize(.regular)
        SettingsSection(title: "音乐", palette: palette) {
            SettingsRow(title: "音乐播放器") {
                Picker("音乐播放器", selection: Binding(get: { selectedProvider ?? music.provider }, set: { music.selectProvider($0) })) {
                    ForEach(MusicProvider.allCases, id: \.self) { provider in Text(provider.name).tag(provider) }
                }.labelsHidden().pickerStyle(.segmented).fixedSize().disabled(musicBusy)
            }
        }.font(SettingsMetrics.body)
            .onReceive(music.$provider.removeDuplicates()) { selectedProvider = $0 }
            .onReceive(music.$busy.removeDuplicates()) { musicBusy = $0 }
    }
}
