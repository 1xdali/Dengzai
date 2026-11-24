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
    @State private var musicIconURLs: [MusicProvider: URL] = [:]
    @State private var musicIcons: [MusicProvider: NSImage] = [:]
    var body: some View {
        SettingsSection(title: "陪伴栏", detail: "预览使用示例数据。拖动展开区的分隔线可调整左右空间。拖回项目库即可移除，也可以右键选择位置。", divided: false, palette: palette) {
            SettingsToggleRow(title: "自动隐藏", detail: "鼠标移到陪伴栏正上方的屏幕边缘时显示。", value: $preferences.autoHide)
            CompanionToolbarEditor(provider: selectedProvider ?? music.provider, palette: palette, marketArtwork: artworks[preferences.marketAsset])
                .onReceive(market?.$artworks.removeDuplicates().eraseToAnyPublisher() ?? Just([:]).eraseToAnyPublisher()) {
                    if artworks != $0 { artworks = $0 }
                }
        }.font(SettingsMetrics.body).tint(palette.accent).toggleStyle(.switch).controlSize(.regular)
        SettingsSection(title: "音乐", palette: palette) {
            SettingsRow(title: "音乐播放器") {
                if musicIcons.isEmpty {
                    Text("未安装支持的播放器").foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 4) {
                        ForEach(MusicProvider.allCases, id: \.self) { provider in
                            if let icon = musicIcons[provider] {
                                let selected = provider == (selectedProvider ?? music.provider)
                                Button { music.selectProvider(provider) } label: {
                                    Image(nsImage: icon).resizable().scaledToFit().frame(width: 24, height: 24)
                                        .frame(width: 34, height: 32)
                                        .background(palette.accent.opacity(selected ? 0.18 : 0), in: RoundedRectangle(cornerRadius: 7))
                                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(palette.accent.opacity(selected ? 0.8 : 0)))
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain).help(provider.name)
                                    .accessibilityLabel(provider.name)
                                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                            }
                        }
                    }.disabled(musicBusy)
                }
            }
        }.font(SettingsMetrics.body)
            .onReceive(music.$provider.removeDuplicates()) { if selectedProvider != $0 { selectedProvider = $0 } }
            .onReceive(music.$busy.removeDuplicates()) { if musicBusy != $0 { musicBusy = $0 } }
            .onReceive(music.$installedApplications.removeDuplicates()) { applications in
                // A new SwiftUI subscription can replay the same URLs. Keep the existing images.
                guard musicIconURLs != applications else { return }
                musicIconURLs = applications
                musicIcons = applications.mapValues { NSWorkspace.shared.icon(forFile: $0.path) }
            }
            .onAppear { music.refreshInstalledApplications() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                music.refreshInstalledApplications()
            }
    }
}
