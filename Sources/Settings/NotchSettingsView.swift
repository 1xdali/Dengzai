import SwiftUI
import Combine

struct NotchDisplaySettingsCard: View {
    let palette: ThemePalette
    @ObservedObject var model: ClockModel
    var market: MarketStore? = nil

    @State private var artworks: [MarketAsset: CGImage] = [:]
    @ObservedObject var preferences = NotchPreferences.shared
    var music: AppleMusicStore = .shared
    @State private var selectedProvider: MusicProvider?
    @State private var musicBusy = false
    @State private var musicIconURLs: [MusicProvider: URL] = [:]
    @State private var musicIcons: [MusicProvider: NSImage] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .center, spacing: 12) {
                    Text(L("外观风格"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(palette.ink)
                    Spacer(minLength: 8)
                    CompanionStyleSwitcher(selection: $preferences.appearanceStyle)
                }

                CompanionToolbarEditor(
                    preferences: preferences,
                    provider: selectedProvider ?? music.provider,
                    palette: palette,
                    use24Hour: model.use24Hour,
                    marketArtwork: artworks[preferences.marketAsset]
                )
                .onReceive(market?.$artworks.removeDuplicates().eraseToAnyPublisher() ?? Just([:]).eraseToAnyPublisher()) {
                    if artworks != $0 { artworks = $0 }
                }
            }
            .padding(.horizontal, SettingsMetrics.cardInset)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)
                    .strokeBorder(SettingsMetrics.border, lineWidth: 0.5)
            )

            SettingsSection(title: "显示与行为", palette: palette) {
                SettingsToggleRow(
                    title: "自动隐藏",
                    detail: "指针触及屏幕顶部时显示",
                    value: $preferences.autoHide
                )
                SettingsToggleRow(
                    title: "全屏时自动隐藏",
                    detail: "陪伴栏所在屏幕进入全屏时隐藏，退出全屏后恢复",
                    value: $preferences.hideInFullscreen
                )
                SettingsRow(title: "临时收起时长", detail: "点按陪伴栏「临时收起」后自动恢复的秒数") {
                    HStack(spacing: 6) {
                        HStack(spacing: 3) {
                            ForEach([3, 5, 10, 30], id: \.self) { sec in
                                let selected = preferences.temporaryHideDuration == sec
                                Button {
                                    preferences.temporaryHideDuration = sec
                                } label: {
                                    Text("\(sec)s")
                                        .font(.system(size: 11, weight: selected ? .semibold : .medium, design: .monospaced))
                                        .foregroundStyle(selected ? palette.onAccent : palette.muted)
                                        .padding(.horizontal, 7)
                                        .frame(height: 22)
                                        .background(selected ? palette.accent : palette.ink.opacity(0.06), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Stepper(
                            "",
                            value: $preferences.temporaryHideDuration,
                            in: 1...60
                        )
                        .labelsHidden()
                        .controlSize(.small)
                        Text(LF("%d 秒", preferences.temporaryHideDuration))
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced).monospacedDigit())
                            .foregroundStyle(palette.ink)
                            .frame(minWidth: 34, alignment: .trailing)
                    }
                }
            }

            SettingsSection(
                title: "音乐与行情",
                footer: market != nil ? "陪伴栏显示单个交易对，点击可快速切换。" : nil,
                palette: palette
            ) {
                SettingsRow(title: "音乐播放器", detail: "用于播放控制与歌单切换") {
                    if musicIcons.isEmpty {
                        Text(L("未安装支持的播放器")).foregroundStyle(.secondary)
                    } else {
                        HStack(spacing: SettingsAppIconChoice.spacing) {
                            ForEach(MusicProvider.allCases, id: \.self) { provider in
                                if let icon = musicIcons[provider] {
                                    let selected = provider == (selectedProvider ?? music.provider)
                                    Button { music.selectProvider(provider) } label: {
                                        SettingsAppIconArtwork(image: icon)
                                    }
                                    .buttonStyle(SettingsAppIconChoice(selected: selected, accent: palette.accent))
                                    .help(provider.name)
                                    .accessibilityLabel(provider.name)
                                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                                }
                            }
                        }
                        .disabled(musicBusy)
                    }
                }

                if let market {
                    CompanionMarketRow(store: market)
                }

                CompanionAIUsageRow()
            }
        }
        .font(SettingsMetrics.body)
        .tint(palette.accent)
        .toggleStyle(.switch)
        .controlSize(.regular)
        .onReceive(music.$provider.removeDuplicates()) { if selectedProvider != $0 { selectedProvider = $0 } }
        .onReceive(music.$busy.removeDuplicates()) { if musicBusy != $0 { musicBusy = $0 } }
        .onReceive(music.$installedApplications.removeDuplicates()) { applications in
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

private struct CompanionAIUsageRow: View {
    @ObservedObject private var store = AIUsageStore.shared
    @State private var choosing = false

    var body: some View {
        let current = store.selectedProvider
        let currentReadout = store.snapshot(for: current)
            .compactReadout(mode: store.displayMode, windowPreference: store.preferredWindow)

        SettingsRow(
            title: "AI 用量",
            detail: "拖入「AI 用量」到陪伴栏后，点按可轮换 Codex / Claude / Antigravity / Grok"
        ) {
            Button { choosing = true } label: {
                HStack(spacing: 6) {
                    AIProviderBadge(provider: current, size: 16, onLightSurface: true)
                    Text("\(current.name) (\(currentReadout))")
                        .foregroundStyle(SettingsMetrics.ink)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(SettingsMetrics.muted)
                }
            }
            .buttonStyle(SettingsActionStyle(horizontalPadding: 10))
            .popover(isPresented: $choosing, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(store.enabledProviders) { provider in
                        let readout = store.snapshot(for: provider)
                            .compactReadout(mode: store.displayMode, windowPreference: store.preferredWindow)
                        let selected = provider == store.selectedProvider
                        Button {
                            store.selectedProvider = provider
                            choosing = false
                        } label: {
                            HStack(spacing: 8) {
                                AIProviderBadge(provider: provider, size: 18, onLightSurface: true)
                                Text(provider.name)
                                    .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                                    .foregroundStyle(SettingsMetrics.ink)
                                Spacer(minLength: 14)
                                Text(readout)
                                    .font(.system(size: 12, weight: .medium, design: .monospaced).monospacedDigit())
                                    .foregroundStyle(SettingsMetrics.muted)
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .opacity(selected ? 1 : 0)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                selected ? Color.black.opacity(0.06) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(6)
                .frame(minWidth: 200)
            }
        }
    }
}

private struct CompanionStyleSwitcher: View {
    @Binding var selection: CompanionAppearanceStyle
    var body: some View {
        SettingsSegmentedControl(options: CompanionAppearanceStyle.allCases, selection: $selection) { style in
            HStack(spacing: 6) {
                swatch(for: style)
                    .overlay(Circle().strokeBorder(SettingsMetrics.ink.opacity(0.25), lineWidth: 0.5))
                    .accessibilityHidden(true)
                Text(style.title)
            }
        }
    }

    @ViewBuilder
    private func swatch(for style: CompanionAppearanceStyle) -> some View {
        switch style {
        case .classic:
            Circle()
                .fill(Color.black)
                .frame(width: 9, height: 9)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5))
        case .braunCharcoal:
            ZStack {
                Circle()
                    .fill(Color(hex: 0x222226))
                    .frame(width: 9, height: 9)
                Circle()
                    .fill(Color(hex: 0xF56B24))
                    .frame(width: 3.5, height: 3.5)
            }
        case .obsidianGlass:
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x10131C), Color(hex: 0x2F394D)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 9, height: 9)
                .overlay(
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.65), Color.white.opacity(0.12)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.9
                        )
                )
        }
    }
}
