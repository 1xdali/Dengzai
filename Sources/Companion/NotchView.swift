import AppKit
import SwiftUI

struct NotchGeometry: Equatable {
    let gap: CGFloat
    let height: CGFloat
    let wing: CGFloat
    var rightWing: CGFloat? = nil
    var expansionHeight: CGFloat = 0
    var size: NSSize { NSSize(width: wing + (rightWing ?? wing) + gap, height: height + expansionHeight) }

    func expanded(_ expanded: Bool, layout: CompanionLayout? = nil, panelHeight: CGFloat = 32, style: CompanionAppearanceStyle = .classic) -> Self {
        guard expanded else { return self }
        let right = rightWing ?? wing
        let targetWing = max(
            wing,
            right,
            (560 - gap) / 2,
            (layout?.trayWidth(.trayLeft, style: style) ?? 0) - gap / 2,
            (layout?.trayWidth(.trayRight, style: style) ?? 0) - gap / 2
        )
        return .init(gap: gap, height: height, wing: targetWing, rightWing: targetWing, expansionHeight: panelHeight)
    }

    static func metrics(width: CGFloat, cameraGap: CGFloat, safeTop: CGFloat, menuHeight: CGFloat, showsMusic: Bool, showsMarket: Bool, showsSeconds: Bool = false, expandable: Bool = false, use24Hour: Bool = true) -> Self {
        metrics(width: width, cameraGap: cameraGap, safeTop: safeTop, menuHeight: menuHeight, layout: expandable ? .compact : .standard(music: showsMusic, market: showsMarket), showsSeconds: showsSeconds, use24Hour: use24Hour)
    }

    static func metrics(width: CGFloat, cameraGap: CGFloat, safeTop: CGFloat, menuHeight: CGFloat, layout: CompanionLayout, showsSeconds: Bool = false, use24Hour: Bool = true, compactWidth: Double = 0, style: CompanionAppearanceStyle = .classic, contentWidths: [CompanionZone: CGFloat] = [:]) -> Self {
        let gap = safeTop > 0 ? cameraGap : 0
        let height = safeTop > 0 ? safeTop : max(32, menuHeight)
        let wings = layout.wingWidths(showsSeconds: showsSeconds, use24Hour: use24Hour, style: style, hasCameraGap: gap > 0)
        let limit = max(0, (width - gap - 24) / 2)
        let insets = CompanionLayout.outerPadding(for: style) + CompanionLayout.innerPadding(hasCameraGap: gap > 0)
        func wingWidth(_ side: CompanionZone, fallback: CGFloat) -> CGFloat {
            guard gap > 0, !layout[side].contains(.nowPlaying), let content = contentWidths[side] else { return min(fallback, limit) }
            return min(max(CompanionLayout.minimumWing, content + insets), limit)
        }
        let left = wingWidth(.left, fallback: wings.left), right = wingWidth(.right, fallback: wings.right)
        let extra = layout.expandable ? min(100, limit - max(left, right)) * compactWidth : 0
        return .init(gap: gap, height: height, wing: left + extra, rightWing: right + extra)
    }

    static func resolve(screen: NSScreen?, showsMusic: Bool = true, showsMarket: Bool = true, showsSeconds: Bool = false, expandable: Bool = false, use24Hour: Bool = true) -> Self {
        resolve(screen: screen, layout: expandable ? .compact : .standard(music: showsMusic, market: showsMarket), showsSeconds: showsSeconds, use24Hour: use24Hour)
    }

    static func resolve(screen: NSScreen?, layout: CompanionLayout, showsSeconds: Bool = false, use24Hour: Bool = true, compactWidth: Double = 0, style: CompanionAppearanceStyle = .classic, contentWidths: [CompanionZone: CGFloat] = [:]) -> Self {
        guard let screen else {
            return metrics(width: 1440, cameraGap: 0, safeTop: 0, menuHeight: 32, layout: layout, showsSeconds: showsSeconds, use24Hour: use24Hour, compactWidth: compactWidth, style: style)
        }
        return metrics(width: screen.frame.width, cameraGap: cameraGap(screen), safeTop: screen.safeAreaInsets.top, menuHeight: NSStatusBar.system.thickness, layout: layout, showsSeconds: showsSeconds, use24Hour: use24Hour, compactWidth: compactWidth, style: style, contentWidths: contentWidths)
    }

    static func cameraGap(_ screen: NSScreen) -> CGFloat {
        let left = screen.auxiliaryTopLeftArea, right = screen.auxiliaryTopRightArea
        return left != nil && right != nil ? max(0, screen.frame.width - left!.width - right!.width) : 200
    }

    func frame(on screen: NSRect) -> NSRect {
        let x = gap > 0 ? screen.midX - gap / 2 - wing : screen.midX - size.width / 2
        return NSRect(x: x, y: screen.maxY - size.height, width: size.width, height: size.height)
    }
}

struct NotchView: View {
    let model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    let music: AppleMusicStore
    let market: MarketStore?
    let geometry: NotchGeometry
    var expansion: NotchExpansionState? = nil
    let write: () -> Void
    let settings: () -> Void
    @ObservedObject private var languageStore = AppLanguageStore.shared

    var body: some View {
        let _ = languageStore.effective
        VStack(spacing: 0) {
            CompanionBarContent(
                model: model,
                preferences: preferences,
                music: music,
                market: market,
                geometry: geometry,
                layout: preferences.layout,
                write: { expansion?.collapse(); write() },
                settings: { expansion?.collapse(); settings() },
                close: { expansion?.collapse() }
            )
            .frame(height: geometry.height)

            if geometry.expansionHeight > 0, let expansion {
                CompanionActiveDrawer(
                    expansion: expansion,
                    style: preferences.appearanceStyle,
                    width: geometry.size.width
                )
            }
        }
        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        .foregroundStyle(preferences.appearanceStyle.barForegroundColor(expandable: false))
        .companionSilhouette(style: preferences.appearanceStyle, barHeight: geometry.height)
        .preferredColorScheme(.dark)
        .background {
            if let expansion {
                NotchOutsideDismiss(expansion: expansion)
            }
        }
    }
}

struct CompanionBarContent: View {
    let model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    let music: AppleMusicStore
    let market: MarketStore?
    let geometry: NotchGeometry
    let layout: CompanionLayout
    let write: () -> Void
    let settings: () -> Void
    let close: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            wing(layout, side: .left, width: geometry.wing)
            Color.clear.frame(width: geometry.gap).allowsHitTesting(false).accessibilityLabel(L("摄像头避让区域"))
            wing(layout, side: .right, width: geometry.rightWing ?? geometry.wing)
        }.frame(height: geometry.height)
    }

    private func wing(_ layout: CompanionLayout, side: CompanionZone, width: CGFloat) -> some View {
        CompanionWing(
            layout: layout,
            side: side,
            width: width,
            style: preferences.appearanceStyle,
            hasCameraGap: geometry.gap > 0,
            isExpanded: geometry.expansionHeight > 0
        ) { item, _, timeLeading in
            CompanionItemView(
                item: item,
                context: .bar,
                model: model,
                preferences: preferences,
                music: music,
                market: market,
                timeLeading: timeLeading,
                write: write,
                settings: settings,
                close: close
            )
        }
    }
}

struct CompanionWing<Content: View>: View {
    let layout: CompanionLayout
    let side: CompanionZone
    let width: CGFloat
    var style: CompanionAppearanceStyle = .classic
    var hasCameraGap = false
    var isExpanded = false
    @ViewBuilder let content: (CompanionItem, Int, Bool) -> Content

    var body: some View {
        let items = layout[side]
        let outer = CompanionLayout.outerPadding(for: style)
        let inner = CompanionLayout.innerPadding(hasCameraGap: hasCameraGap)
        let alignLeading = side.isLeft != (hasCameraGap && !isExpanded)
        return HStack(spacing: CompanionLayout.barItemSpacing) {
            ForEach(Array(items.enumerated()), id: \.element) { index, item in
                content(item, index, side == .left && items == [.time])
            }
        }
        .background {
            if hasCameraGap && !isExpanded {
                GeometryReader { proxy in
                    Color.clear.preference(key: CompanionBarContentWidths.self, value: [side: ceil(proxy.size.width)])
                }
            }
        }
        .frame(width: max(0, width - outer - inner), alignment: alignLeading ? .leading : .trailing)
        .padding(.leading, side.isLeft ? outer : inner)
        .padding(.trailing, side.isLeft ? inner : outer)
        .frame(width: width, alignment: side.isLeft ? .leading : .trailing)
    }
}

struct CompanionBarContentWidths: PreferenceKey {
    static let defaultValue: [CompanionZone: CGFloat] = [:]
    static func reduce(value: inout [CompanionZone: CGFloat], nextValue: () -> [CompanionZone: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

struct CompanionBarMeasurement: Equatable {
    let layout: CompanionLayout
    let style: CompanionAppearanceStyle
    let widths: [CompanionZone: CGFloat]
}

struct CompanionItemView: View {
    enum Context { case bar, tray }
    let item: CompanionItem
    let context: Context
    @ObservedObject var model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    @ObservedObject var music: AppleMusicStore
    let market: MarketStore?
    var timeLeading = false
    let write: () -> Void
    let settings: () -> Void
    let close: () -> Void
    var followsNowPlaying = false
    private var bar: Bool { context == .bar }

    var body: some View {
        switch item {
        case .market:
            if let market { NotchMarketView(store: market, close: close) } else { Color.clear.frame(width: 0) }
        case .aiUsage:
            NotchAIUsageView(preferences: preferences)
        case .weather:
            NotchWeatherView(style: preferences.appearanceStyle, openSettings: { close(); settings() })
        case .stock:
            NotchStockView(style: preferences.appearanceStyle)
        case .fx:
            NotchFXView(style: preferences.appearanceStyle)
        case .countdown:
            NotchCountdownView(style: preferences.appearanceStyle)
        case .hydration:
            NotchHydrationView(style: preferences.appearanceStyle)
        case .nowPlaying:
            Group {
                if music.connected || !bar {
                    let waiting = music.waitingForMyGoTrack
                    let waitingLabel = L("等待 MyGo 数据")
                    let myGoIcon = waiting ? music.installedApplications[.mygoMusic].map { NSWorkspace.shared.icon(forFile: $0.path) } : nil
                    Button { music.openApplication() } label: {
                        if waiting {
                            HStack(spacing: bar ? 6 : 7) {
                                MusicArtworkView(image: myGoIcon).accessibilityHidden(true)
                                Text(waitingLabel).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.8)
                            }.frame(maxWidth: bar ? nil : .infinity, alignment: .leading).contentShape(Rectangle())
                        } else {
                            CompanionNowPlaying(image: music.artwork, title: music.snapshot.title.isEmpty ? music.provider.name : music.snapshot.title,
                                                artist: music.snapshot.artist, context: context,
                                                scrollsOnHover: music.connected, fitsTrayContent: !music.connected)
                        }
                    }.buttonStyle(.plain).accessibilityLabel(waiting ? waitingLabel : LF("在 %@ 中打开当前音乐", music.provider.name))
                } else {
                    Button { music.connect() } label: {
                        HStack(spacing: 4) {
                            Image(systemName: music.busy ? "hourglass" : "headphones").accessibilityHidden(true)
                            Text(music.busy ? L("连接中") : LF("连接 %@", music.provider.name)).lineLimit(1).minimumScaleFactor(0.82)
                        }.frame(minHeight: 18).contentShape(Rectangle())
                    }.buttonStyle(CompanionPressStyle()).font(.system(size: 11, weight: .medium)).disabled(music.busy).help(music.message ?? LF("连接 %@", music.provider.name))
                }
            }.companionMusicSlot(context, stretchesInTray: music.connected)
        case .musicControls:
            if !bar && !music.connected {
                let actionLabel = music.busy ? L("连接中") : LF("连接 %@", music.provider.name)
                Button(followsNowPlaying && !music.busy ? L("连接") : actionLabel) { music.connect() }
                    .buttonStyle(CompanionPressStyle()).font(.system(size: 11)).disabled(music.busy)
                    .help(music.message ?? actionLabel)
                    .accessibilityLabel(actionLabel)
                    .padding(.leading, followsNowPlaying ? 6 : 0)
            } else if preferences.appearanceStyle == .braunCharcoal {
                HStack(spacing: 3) {
                    BraunMusicKeyGroup {
                        braunMusicTool("skip-back", music.provider == .podcasts ? L("后退") : L("上一首"), systemIcon: music.provider == .podcasts ? "gobackward" : nil) { music.perform(.previous) }
                        braunMusicTool(music.snapshot.playing ? "pause" : "play", L("播放或暂停"), accent: true) { music.perform(.playPause) }
                        braunMusicTool("skip-forward", music.provider == .podcasts ? L("快进") : L("下一首"), systemIcon: music.provider == .podcasts ? "goforward" : nil) { music.perform(.next) }
                    }.disabled(!music.connected)
                    if music.provider.supportsPlaylists { MusicPlaylistButton(music: music, iconSize: bar ? 16 : 15).frame(width: 22, height: bar ? 22 : 24).background(PhosphorInk("playlist", size: bar ? 16 : 15)) }
                }
            } else if preferences.appearanceStyle == .obsidianGlass {
                HStack(spacing: 3) {
                    ObsidianMusicKeyGroup {
                        obsidianMusicTool("skip-back", music.provider == .podcasts ? L("后退") : L("上一首"), systemIcon: music.provider == .podcasts ? "gobackward" : nil) { music.perform(.previous) }
                        obsidianMusicTool(music.snapshot.playing ? "pause" : "play", L("播放或暂停"), accent: true) { music.perform(.playPause) }
                        obsidianMusicTool("skip-forward", music.provider == .podcasts ? L("快进") : L("下一首"), systemIcon: music.provider == .podcasts ? "goforward" : nil) { music.perform(.next) }
                    }.disabled(!music.connected)
                    if music.provider.supportsPlaylists { MusicPlaylistButton(music: music, iconSize: bar ? 16 : 15).frame(width: 22, height: bar ? 22 : 24).background(PhosphorInk("playlist", size: bar ? 16 : 15)) }
                }
            } else {
                HStack(spacing: 0) {
                    HStack(spacing: 0) {
                        classicMusicTool("skip-back", music.provider == .podcasts ? L("后退") : L("上一首"), systemIcon: music.provider == .podcasts ? "gobackward" : nil) { music.perform(.previous) }
                        classicMusicTool(music.snapshot.playing ? "pause" : "play", L("播放或暂停")) { music.perform(.playPause) }
                        classicMusicTool("skip-forward", music.provider == .podcasts ? L("快进") : L("下一首"), systemIcon: music.provider == .podcasts ? "goforward" : nil) { music.perform(.next) }
                    }.disabled(!music.connected).foregroundStyle(.white.opacity(bar ? 0.85 : 0.95))
                    if music.provider.supportsPlaylists { MusicPlaylistButton(music: music, iconSize: bar ? 17 : 16).frame(width: 24, height: bar ? 24 : 26).background(PhosphorInk("playlist", size: bar ? 17 : 16)) }
                }
            }
        case .time:
            NotchTimeButton(model: model, alignment: timeLeading ? .leading : .trailing, style: preferences.appearanceStyle).fixedSize(horizontal: true, vertical: false)
        case .audioOutput:
            CompanionAudioOutputButton(context: context, style: preferences.appearanceStyle)
        case .sound:
            iconButton(muted: model.soundSuppressed) { music.toggleClockSound(model) }
        case .keepAwake:
            CompanionKeepAwakeButton(context: context, style: preferences.appearanceStyle)
        case .temporaryHide:
            iconButton { close(); (NSApp.delegate as? AppDelegate)?.temporarilyHideCompanion() }
        case .notionForm:
            iconButton { close(); (NSApp.delegate as? AppDelegate)?.showNotionForm() }
        case .cardToaster:
            iconButton { close(); (NSApp.delegate as? AppDelegate)?.toggleCardToaster() }
        case .settings:
            iconButton { close(); settings() }
        case .clock:
            iconButton { preferences.enabled = false; close() }
        case .write:
            iconButton { close(); write() }
        }
    }

    private func classicMusicTool(_ name: String, _ title: String, systemIcon: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let systemIcon { Image(systemName: systemIcon).font(.system(size: 13)) }
                else { PhosphorIcon(name, size: 15).background(PhosphorInk(name, size: 15)) }
            }.frame(width: bar ? 22 : 24, height: bar ? 24 : 26).contentShape(Rectangle())
        }.buttonStyle(CompanionPressStyle()).accessibilityLabel(title).help(title)
    }

    private func braunMusicTool(_ name: String, _ title: String, systemIcon: String? = nil, accent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            BraunMusicKeycap(symbol: name, systemSymbol: systemIcon, inBar: bar, accent: accent)
        }
        .buttonStyle(BraunKeycapPressStyle())
        .accessibilityLabel(title)
    }

    private func obsidianMusicTool(_ name: String, _ title: String, systemIcon: String? = nil, accent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ObsidianMusicKeycap(symbol: name, systemSymbol: systemIcon, inBar: bar, accent: accent)
        }
        .buttonStyle(BraunKeycapPressStyle())
        .accessibilityLabel(title)
    }

    private func iconButton(muted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            CompanionToolbarIcon(item: item, context: context, asset: preferences.marketAsset, muted: muted, style: preferences.appearanceStyle).contentShape(Rectangle())
        }.buttonStyle(CompanionPressStyle()).accessibilityLabel(item.title).help(item.detail)
    }
}

struct CompanionPressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.93 : 1)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(.white.opacity(configuration.isPressed ? 0.21 : hovered && enabled ? 0.12 : 0)))
            .opacity(enabled ? 1 : 0.55)
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: configuration.isPressed)
    }
}

struct CompanionNowPlaying: View {
    let image: NSImage?
    let title: String
    let artist: String
    let context: CompanionItemView.Context
    var scrollsOnHover = true
    var fitsTrayContent = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let fitsContent = context == .bar || fitsTrayContent
        HStack(spacing: context == .bar ? 6 : 7) {
            MusicArtworkView(image: image)
            MarqueeSongTitle(title: title, artist: artist, scrollsOnHover: scrollsOnHover, fitsContent: fitsContent)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: title)
        }.frame(maxWidth: fitsContent ? nil : .infinity, alignment: .leading).contentShape(Rectangle())
    }
}

extension View {
    @ViewBuilder func companionMusicSlot(_ context: CompanionItemView.Context, stretchesInTray: Bool = true) -> some View {
        if context == .bar {
            padding(.horizontal, 4).clipped()
        } else {
            frame(minWidth: 64, maxWidth: stretchesInTray ? .infinity : nil, alignment: .leading).clipped()
        }
    }
}

struct UnevenNotchShape: Shape {
    var includesTopEdge = true
    func path(in rect: CGRect) -> Path {
        let shoulder = min(12, rect.height / 3)
        let bottom = min(12, rect.height / 3)
        let left = rect.minX + shoulder, right = rect.maxX - shoulder
        var p = Path()
        if includesTopEdge {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        } else {
            p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
        p.addQuadCurve(to: CGPoint(x: right, y: rect.minY + shoulder), control: CGPoint(x: right, y: rect.minY))
        p.addLine(to: CGPoint(x: right, y: rect.maxY - bottom))
        p.addQuadCurve(to: CGPoint(x: right - bottom, y: rect.maxY), control: CGPoint(x: right, y: rect.maxY))
        p.addLine(to: CGPoint(x: left + bottom, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: left, y: rect.maxY - bottom), control: CGPoint(x: left, y: rect.maxY))
        p.addLine(to: CGPoint(x: left, y: rect.minY + shoulder))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY), control: CGPoint(x: left, y: rect.minY))
        if includesTopEdge { p.closeSubpath() }
        return p
    }
}

struct NotchMarketView: View {
    @ObservedObject var store: MarketStore
    var open: () async -> String? = { await TradingViewLauncher.open() }
    var close: () -> Void = {}
    @ObservedObject private var preferences = NotchPreferences.shared
    @State private var notice: String?
    @State private var hovering = false

    var body: some View {
        let trigger: (NSView) -> Void = { _ in
            close()
            Task { @MainActor in
                notice = await open()
            }
        }
        CompanionMarketLabel(asset: preferences.marketAsset, price: store.quotes[preferences.marketAsset]?.price, artwork: store.artworks[preferences.marketAsset], style: preferences.appearanceStyle)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(hovering ? 0.12 : 0)))
            .overlay { CompanionAnchorButtonOverlay(onLeftClick: trigger) }
            .onHover { hovering = $0 }
            .help(CompanionItem.market.detail)
            .accessibilityValue(store.quotes[preferences.marketAsset].map { MarketFormat.price($0.price, asset: preferences.marketAsset) } ?? "—")
            .accessibilityLabel(LF("%@ 价格，来源 Binance 币安 USDT 永续合约，打开 TradingView", preferences.marketAsset.name))
            .alert(L("无法打开 TradingView"), isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button(L("好")) { notice = nil }
            } message: { Text(notice ?? "") }
    }
}

struct NotchAIUsageView: View {
    @ObservedObject var preferences: NotchPreferences
    @ObservedObject private var aiUsage = AIUsageStore.shared

    var body: some View {
        let provider = aiUsage.selectedProvider
        let snapshot = aiUsage.snapshot(for: provider)
        let mode = aiUsage.displayMode
        let windowPref = aiUsage.preferredWindow
        Button {
            aiUsage.cycleSelectedProvider()
        } label: {
            CompanionAIUsageLabel(
                provider: provider,
                readout: snapshot.compactReadout(mode: mode, windowPreference: windowPref),
                displayPercent: snapshot.displayPercent(mode: mode, windowPreference: windowPref),
                displayMode: mode,
                style: preferences.appearanceStyle
            )
        }
        .buttonStyle(CompanionPressStyle())
        .help("\(provider.name) · \(snapshot.detailLine(mode: mode, windowPreference: windowPref))")
        .accessibilityLabel("\(provider.name) \(snapshot.detailLine(mode: mode, windowPreference: windowPref))")
        .contextMenu {
            ForEach(aiUsage.enabledProviders) { item in
                Button("\(item.name) · \(aiUsage.snapshot(for: item).detailLine(mode: mode, windowPreference: windowPref))") {
                    aiUsage.selectedProvider = item
                }
            }
            Divider()
            Button(windowPref == .fiveHour ? L("切换为当周") : L("切换为 5 小时")) { aiUsage.togglePreferredWindow() }
            Button(mode == .used ? L("切换为显示剩余") : L("切换为显示已用")) { aiUsage.toggleDisplayMode() }
            Button(L("立即刷新 AI 用量")) { aiUsage.refresh(force: true) }
        }
    }
}

struct CompanionAIUsageLabel: View {
    let provider: AIUsageProvider
    let readout: String
    var displayPercent: Int? = nil
    var displayMode: AIUsageDisplayMode = .used
    var style: CompanionAppearanceStyle = .classic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            if style == .obsidianGlass {
                AIProviderBadge(
                    provider: provider,
                    size: 17,
                    onLightSurface: true
                )
                .shadow(color: .black.opacity(0.28), radius: 2, y: 0.6)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: provider)
            } else {
                AIProviderBadge(
                    provider: provider,
                    size: 16,
                    monochromeTint: style == .braunCharcoal ? Color(hex: 0xF2F0E8) : nil
                )
                .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: provider)
            }
            if style == .obsidianGlass {
                HStack(spacing: 4) {
                    Text(readout)
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.95))
                        .shadow(color: .black.opacity(0.45), radius: 1.5, y: 0.6)
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: readout)
                    if let pct = displayPercent {
                        miniBar(percent: pct)
                    }
                }
                .fixedSize()
            } else {
                CompanionThemedMetricText(
                    text: readout == "--" ? "—" : readout,
                    style: style
                )
            }
        }
        .padding(.horizontal, 3)
        .frame(minHeight: 26)
        .contentShape(Rectangle())
    }

    private func miniBar(percent: Int) -> some View {
        let ratio = CGFloat(max(0, min(100, percent))) / 100.0
        let danger = displayMode == .used ? (percent >= 85) : (percent <= 15)
        let fill = danger ? Color(hex: 0xFB7185) : Color(hex: provider.brandHex)
        return ZStack(alignment: .leading) {
            Capsule().fill(Color.white.opacity(0.22))
            Capsule().fill(fill).frame(width: 18 * ratio)
        }
        .frame(width: 18, height: 3.5)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: percent)
    }
}

struct CompanionMarketLabel: View {
    let asset: MarketAsset
    let price: Double?
    var artwork: CGImage? = nil
    var style: CompanionAppearanceStyle = .classic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var dotMatrix: Bool { style == .braunCharcoal }
    var body: some View {
        let formatted = price.map { MarketFormat.price($0, asset: asset) } ?? "—"
        HStack(spacing: style == .obsidianGlass ? 6 : 7) {
            if style == .obsidianGlass {
                MarketAssetIcon(asset: asset, size: 17, artwork: artwork)
                priceText(formatted, size: 12.5, design: .rounded)
                    .shadow(color: .black.opacity(0.45), radius: 1.5, y: 0.6)
                    .contentTransition(.numericText())
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: formatted)
            } else {
                NotchPixelAssetIcon(asset: asset, size: 17, artwork: artwork)
                ViewThatFits(in: .horizontal) {
                    PixelClockText(text: formatted, pixel: dotMatrix ? 1.6 : 1.5, dotMatrix: dotMatrix).fixedSize()
                    priceText(formatted, size: 11.5, design: .monospaced)
                }
            }
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: CompanionItem.market.slotWidth(style: style), minHeight: 26)
        .fixedSize(horizontal: true, vertical: false)
        .contentShape(Rectangle())
    }

    private func priceText(_ value: String, size: CGFloat, design: Font.Design) -> some View {
        Text(value)
            .font(.system(size: size, weight: .semibold, design: design).monospacedDigit())
            .foregroundStyle(.white.opacity(0.95))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
    }
}

struct MusicArtworkView: View {
    let image: NSImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Group {
            if let image { Image(nsImage: image).resizable().scaledToFill().transition(.opacity) }
            else { Image(systemName: "music.note").font(.system(size: 11)).foregroundStyle(.gray).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.white.opacity(0.08)) }
        }.frame(width: 20, height: 20).clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.white.opacity(0.16), lineWidth: 0.5))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: image != nil)
            .accessibilityLabel(L("音乐封面"))
    }
}

enum NotchTimeDisplay {
    private static let formats: [String: DateFormatter] = {
        var result: [String: DateFormatter] = [:]
        for pattern in ["HH:mm", "HH:mm:ss", "h:mm a", "h:mm:ss a"] {
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = .autoupdatingCurrent; f.dateFormat = pattern
            result[pattern] = f
        }
        return result
    }()
    static func text(date: Date, use24Hour: Bool, showsSeconds: Bool) -> String {
        let pattern = use24Hour ? (showsSeconds ? "HH:mm:ss" : "HH:mm") : (showsSeconds ? "h:mm:ss a" : "h:mm a")
        return formats[pattern]!.string(from: date)
    }
}

final class NotchHostingView<Content: View>: NSHostingView<Content> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }

struct NotchTimeButton: View {
    @ObservedObject var model: ClockModel
    var alignment: HorizontalAlignment = .trailing
    var style: CompanionAppearanceStyle = .classic
    private var reminder: String? { model.postureDue ? model.postureReminderText : nil }
    private var wallTime: String { NotchTimeDisplay.text(date: model.date, use24Hour: model.use24Hour, showsSeconds: false) }
    private var color: Color {
        switch style {
        case .braunCharcoal: return Color(hex: 0xF2F0E8)
        case .obsidianGlass: return .white.opacity(0.96)
        case .classic: return NotchMinuteColor.tint(at: model.date, phosphor: model.theme.isPhosphor)
        }
    }
    private var help: String { reminder != nil ? L("点击切换工作／活动状态") : L("点击切换 12／24 小时制") }
    private func click() {
        if model.postureDue { model.togglePosture() } else { model.use24Hour.toggle() }
    }
    var body: some View {
        Button(action: click) {
            CompanionTimeLabel(time: wallTime, reminder: reminder, color: color, alignment: alignment, style: style)
        }.buttonStyle(.plain).accessibilityLabel(reminder ?? LF("当前时间 %@", wallTime)).accessibilityHint(help)
    }
}

struct CompanionTimeLabel: View {
    let time: String
    var reminder: String? = nil
    let color: Color
    let alignment: HorizontalAlignment
    var style: CompanionAppearanceStyle = .classic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            if style == .obsidianGlass {
                if let reminder {
                    Text(reminder)
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .shadow(color: .black.opacity(0.45), radius: 1.5, y: 0.6)
                        .transition(.opacity)
                } else {
                    Text(time)
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .fixedSize()
                        .shadow(color: .black.opacity(0.45), radius: 1.5, y: 0.6)
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: time)
                        .transition(.opacity)
                }
            } else {
                if let reminder { PixelReminderText(text: reminder, pixel: 1) }
                else { PixelClockText(text: time, dotMatrix: style == .braunCharcoal) }
            }
        }
        .foregroundStyle(color)
        .padding(.horizontal, 3)
        .frame(minHeight: 26, alignment: alignment == .leading ? .leading : .trailing)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: reminder != nil)
        .contentShape(Rectangle())
    }
}
