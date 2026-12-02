import AppKit
import SwiftUI
struct NotchGeometry: Equatable { let gap: CGFloat
    let height: CGFloat
    let wing: CGFloat
    var rightWing: CGFloat? = nil
    var expansionHeight: CGFloat = 0
    var size: NSSize { NSSize(width: wing + (rightWing ?? wing) + gap, height: height + expansionHeight) }
    func expanded(_ expanded: Bool, layout: CompanionLayout? = nil, panelHeight: CGFloat = 32) -> Self { guard expanded else { return self }
        let right = rightWing ?? wing
        let extra = max(0, (560 - size.width) / 2, (layout?.trayWidth(.trayLeft) ?? 0) - wing - gap / 2, (layout?.trayWidth(.trayRight) ?? 0) - right - gap / 2)
        return .init(gap: gap, height: height, wing: wing + extra, rightWing: right + extra, expansionHeight: panelHeight) }
    static func metrics(width: CGFloat, cameraGap: CGFloat, safeTop: CGFloat, menuHeight: CGFloat, showsMusic: Bool, showsMarket: Bool, showsSeconds: Bool = false, expandable: Bool = false, use24Hour: Bool = true) -> Self {
        metrics(width: width, cameraGap: cameraGap, safeTop: safeTop, menuHeight: menuHeight, layout: expandable ? .compact : .standard(music: showsMusic, market: showsMarket), showsSeconds: showsSeconds, use24Hour: use24Hour) }
    static func metrics(width: CGFloat, cameraGap: CGFloat, safeTop: CGFloat, menuHeight: CGFloat, layout: CompanionLayout, showsSeconds: Bool = false, use24Hour: Bool = true, compactWidth: Double = 0) -> Self {
        let gap = safeTop > 0 ? cameraGap : 0
        let height = safeTop > 0 ? safeTop : max(32, menuHeight)
        let wings = layout.wingWidths(showsSeconds: showsSeconds, use24Hour: use24Hour)
        let limit = max(0, (width - gap - 24) / 2)
        let left = min(wings.left, limit), right = min(wings.right, limit)
        let extra = layout.expandable ? min(100, limit - max(left, right)) * compactWidth : 0
        return .init(gap: gap, height: height, wing: left + extra, rightWing: right + extra) }
    static func resolve(screen: NSScreen?, showsMusic: Bool = true, showsMarket: Bool = true, showsSeconds: Bool = false, expandable: Bool = false, use24Hour: Bool = true) -> Self {
        resolve(screen: screen, layout: expandable ? .compact : .standard(music: showsMusic, market: showsMarket), showsSeconds: showsSeconds, use24Hour: use24Hour) }
    static func resolve(screen: NSScreen?, layout: CompanionLayout, showsSeconds: Bool = false, use24Hour: Bool = true, compactWidth: Double = 0) -> Self {
        guard let screen else { return metrics(width: 1440, cameraGap: 0, safeTop: 0, menuHeight: 32, layout: layout, showsSeconds: showsSeconds, use24Hour: use24Hour, compactWidth: compactWidth) }
        return metrics(width: screen.frame.width, cameraGap: cameraGap(screen), safeTop: screen.safeAreaInsets.top, menuHeight: NSStatusBar.system.thickness, layout: layout, showsSeconds: showsSeconds, use24Hour: use24Hour, compactWidth: compactWidth)
    }
    static func cameraGap(_ screen: NSScreen) -> CGFloat { let left = screen.auxiliaryTopLeftArea, right = screen.auxiliaryTopRightArea
        return left != nil && right != nil ? max(0, screen.frame.width - left!.width - right!.width) : 200 }
    func frame(on screen: NSRect) -> NSRect { let x = gap > 0 ? screen.midX - gap / 2 - wing : screen.midX - size.width / 2
        return NSRect(x: x, y: screen.maxY - size.height, width: size.width, height: size.height) } }
struct NotchView: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    @ObservedObject var music: AppleMusicStore
    let market: MarketStore?
    let geometry: NotchGeometry
    let write: () -> Void
    let settings: () -> Void
    var toggleWaterDrop: () -> Void = {}
    @ObservedObject var plugins = PluginManager.shared
    @ObservedObject private var languageStore = AppLanguageStore.shared
    var body: some View { let _ = languageStore.effective
        CompanionBarContent(model: model, preferences: preferences, music: music, market: market, geometry: geometry,
                            layout: preferences.layout, showsSession: true, write: write, settings: settings, close: {}, toggleWaterDrop: toggleWaterDrop, plugins: plugins)
            .frame(width: geometry.size.width, height: geometry.height).foregroundStyle(preferences.appearanceStyle == .braunCharcoal ? Color(hex: 0xF2F0E8).opacity(0.92) : .white.opacity(0.85)).companionSilhouette(daylight: preferences.showsDaylight, style: preferences.appearanceStyle, at: model.date).preferredColorScheme(.dark) } }
struct CompanionBarContent: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    @ObservedObject var music: AppleMusicStore
    let market: MarketStore?
    let geometry: NotchGeometry
    let layout: CompanionLayout
    var showsSession = true
    let write: () -> Void
    let settings: () -> Void
    let close: () -> Void
    var toggleWaterDrop: () -> Void = {}
    @ObservedObject var plugins = PluginManager.shared
    var body: some View { let layout = self.layout.visible(installed: plugins.installed)
        HStack(spacing: 0) { wing(layout, side: .left, width: geometry.wing)
            Color.clear.frame(width: geometry.gap).allowsHitTesting(false).accessibilityLabel(L("摄像头避让区域"))
            wing(layout, side: .right, width: geometry.rightWing ?? geometry.wing)
        }.frame(height: geometry.height) }
    private func wing(_ layout: CompanionLayout, side: CompanionZone, width: CGFloat) -> some View { CompanionWing(layout: layout, side: side, width: width) { item, _, timeLeading in
            CompanionItemView(item: item, context: .bar, model: model, preferences: preferences, music: music, market: market,
                              showsSession: showsSession, timeLeading: timeLeading, write: write, settings: settings, close: close, toggleWaterDrop: toggleWaterDrop) } } }
struct CompanionWing<Content: View>: View { let layout: CompanionLayout
    let side: CompanionZone
    let width: CGFloat
    @ViewBuilder let content: (CompanionItem, Int, Bool) -> Content
    var body: some View { let items = layout[side]
        let flexible = items.contains(.nowPlaying)
        HStack(spacing: CompanionLayout.barItemSpacing) { if side == .right && !flexible { Spacer(minLength: 0) }
            ForEach(Array(items.enumerated()), id: \.element) { index, item in
                content(item, index, side == .left && items == [.time]) }
            if side == .left && !flexible { Spacer(minLength: 0) }
        }.padding(.leading, side == .left ? CompanionLayout.outerPadding : CompanionLayout.innerPadding).padding(.trailing, side == .left ? CompanionLayout.innerPadding : CompanionLayout.outerPadding).frame(width: width) } }
struct CompanionItemView: View { enum Context { case bar, tray }
    let item: CompanionItem
    let context: Context
    @ObservedObject var model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    @ObservedObject var music: AppleMusicStore
    let market: MarketStore?
    var showsSession = true
    var timeLeading = false
    let write: () -> Void
    let settings: () -> Void
    let close: () -> Void
    var toggleWaterDrop: () -> Void = {}
    private var bar: Bool { context == .bar }
    var body: some View { switch item {
        case .market: if let market { NotchMarketView(store: market)
            } else { Color.clear.frame(width: 0) }
        case .nowPlaying: Group { if music.connected || !bar { let waiting = music.waitingForMyGoTrack
                    let waitingLabel = L("等待 MyGo 数据")
                    let myGoIcon = waiting ? music.installedApplications[.mygoMusic].map { NSWorkspace.shared.icon(forFile: $0.path)
                    } : nil
                    Button { music.openApplication() } label: { if waiting { HStack(spacing: bar ? 6 : 7) { MusicArtworkView(image: myGoIcon).accessibilityHidden(true)
                                Text(waitingLabel).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.8)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        } else { CompanionNowPlaying(image: music.artwork, title: music.snapshot.title.isEmpty ? music.provider.name : music.snapshot.title, artist: music.snapshot.artist, context: context) }
                    }.buttonStyle(.plain).accessibilityLabel(waiting ? waitingLabel : LF("在 %@ 中打开当前音乐", music.provider.name))
                } else { Button { music.connect() } label: { Label(music.busy ? L("连接中") : LF("连接 %@", music.provider.name), systemImage: "music.note").lineLimit(1).minimumScaleFactor(0.85)
                    }.buttonStyle(.plain).font(.system(size: 10)).disabled(music.busy).help(music.message ?? LF("连接 %@", music.provider.name)) }
            }.companionMusicSlot(context)
        case .musicControls: if !bar && !music.connected { Button(music.busy ? L("连接中") : LF("连接 %@", music.provider.name)) { music.connect() }.buttonStyle(.plain).font(.system(size: 11)).disabled(music.busy)
                    .help(music.message ?? LF("连接 %@", music.provider.name))
            } else if preferences.appearanceStyle == .braunCharcoal { HStack(spacing: 3) { HStack(spacing: 2) { braunMusicTool("skip-back", music.provider == .podcasts ? L("后退") : L("上一首"), systemIcon: music.provider == .podcasts ? "gobackward" : nil) { music.perform(.previous) }
                        braunMusicTool(music.snapshot.playing ? "pause" : "play", L("播放或暂停"), accent: true) { music.perform(.playPause) }
                        braunMusicTool("skip-forward", music.provider == .podcasts ? L("快进") : L("下一首"), systemIcon: music.provider == .podcasts ? "goforward" : nil) { music.perform(.next) }
                    }.padding(2).background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 6, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 0.5)).disabled(!music.connected)
                    if music.provider.supportsPlaylists { MusicPlaylistButton(music: music, iconSize: bar ? 16 : 15).frame(width: 22, height: bar ? 22 : 24).background(PhosphorInk("playlist", size: bar ? 16 : 15)) } }
            } else { HStack(spacing: 0) { HStack(spacing: 0) { classicMusicTool("skip-back", music.provider == .podcasts ? L("后退") : L("上一首"), systemIcon: music.provider == .podcasts ? "gobackward" : nil) { music.perform(.previous) }
                        classicMusicTool(music.snapshot.playing ? "pause" : "play", L("播放或暂停")) { music.perform(.playPause) }
                        classicMusicTool("skip-forward", music.provider == .podcasts ? L("快进") : L("下一首"), systemIcon: music.provider == .podcasts ? "goforward" : nil) { music.perform(.next) }
                    }.disabled(!music.connected).foregroundStyle(.white.opacity(bar ? 0.85 : 0.95))
                    if music.provider.supportsPlaylists { MusicPlaylistButton(music: music, iconSize: bar ? 17 : 16).frame(width: 24, height: bar ? 24 : 26).background(PhosphorInk("playlist", size: bar ? 17 : 16)) } } }
        case .time: NotchTimeButton(model: model, showsSession: showsSession, alignment: timeLeading ? .leading : .trailing, dotMatrix: preferences.appearanceStyle == .braunCharcoal).fixedSize(horizontal: true, vertical: false)
        case .sound: iconButton(muted: model.soundSuppressed) { music.toggleClockSound(model) }
        case .flight: FlightControl(showsBackground: false) { FlightWindowController.shared.show() }
        case .hissory: HissoryNotchSnake(color: NotchMinuteColor.tint(at: model.date, phosphor: model.theme.isPhosphor)).frame(width: 24, height: bar ? 24 : 26)
        case .dispatch: iconButton { close(); (NSApp.delegate as? AppDelegate)?.showAgentDispatch() }
        case .answerBook: iconButton { close(); (NSApp.delegate as? AppDelegate)?.showAnswerBook() }
        case .waterDrop: iconButton(action: toggleWaterDrop)
        case .calcPad: iconButton { close(); (NSApp.delegate as? AppDelegate)?.showCalcPad() }
        case .notionForm: iconButton { close(); (NSApp.delegate as? AppDelegate)?.showNotionForm() }
        case .settings: iconButton { close(); settings() }
        case .clock: iconButton { preferences.enabled = false; close() }
        case .write: iconButton { close(); write() } } }
    private func classicMusicTool(_ name: String, _ title: String, systemIcon: String? = nil, action: @escaping () -> Void) -> some View { Button(action: action) { Group {
                if let systemIcon { Image(systemName: systemIcon).font(.system(size: 13)) } else { PhosphorIcon(name, size: 15).background(PhosphorInk(name, size: 15)) }
            }.frame(width: bar ? 22 : 24, height: bar ? 24 : 26).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title) }
    private func braunMusicTool(_ name: String, _ title: String, systemIcon: String? = nil, accent: Bool = false, action: @escaping () -> Void) -> some View { let keyW: CGFloat = bar ? 20 : 22; let keyH: CGFloat = bar ? 18 : 19; let top = accent ? Color(hex: 0xF56B24) : Color(hex: 0x2B2B30); let bottom = accent ? Color(hex: 0xD44B0D) : Color(hex: 0x1D1D21); let fg = accent ? Color(hex: 0x141416) : Color(hex: 0xF2F0E8).opacity(0.92)
        return Button(action: action) { Group {
                if let systemIcon { Image(systemName: systemIcon).font(.system(size: 11, weight: .semibold)) } else { PhosphorIcon(name, size: 12.5).background(PhosphorInk(name, size: 12.5)) }
            }.foregroundStyle(fg).frame(width: keyW, height: keyH)
            .background(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 4.2, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 4.2, style: .continuous).strokeBorder(LinearGradient(colors: [Color.white.opacity(accent ? 0.34 : 0.16), Color.clear], startPoint: .top, endPoint: .bottom), lineWidth: 0.6))
            .shadow(color: Color.black.opacity(0.5), radius: 1, y: 0.8)
            .contentShape(Rectangle())
        }.buttonStyle(BraunKeycapPressStyle()).accessibilityLabel(title) }
    private func iconButton(muted: Bool = false, action: @escaping () -> Void) -> some View { Button(action: action) {
            CompanionToolbarIcon(item: item, context: context, asset: preferences.marketAsset, muted: muted).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(item.title) } }
struct CompanionNowPlaying: View { let image: NSImage?
    let title: String
    let artist: String
    let context: CompanionItemView.Context
    var scrollsOnHover = true
    var body: some View { HStack(spacing: context == .bar ? 6 : 7) { MusicArtworkView(image: image)
            MarqueeSongTitle(title: title, artist: artist, scrollsOnHover: scrollsOnHover)
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) } }
extension View { func companionMusicSlot(_ context: CompanionItemView.Context) -> some View { frame(minWidth: context == .bar ? CompanionItem.nowPlaying.slotWidth() - 8 : 64, maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, context == .bar ? 4 : 0).clipped() } }
struct UnevenNotchShape: Shape { var includesTopEdge = true
    func path(in rect: CGRect) -> Path { let shoulder = min(12, rect.height / 3)
        let bottom = min(12, rect.height / 3)
        let left = rect.minX + shoulder, right = rect.maxX - shoulder
        var p = Path()
        if includesTopEdge { p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        } else { p.move(to: CGPoint(x: rect.maxX, y: rect.minY)) }
        p.addQuadCurve(to: CGPoint(x: right, y: rect.minY + shoulder), control: CGPoint(x: right, y: rect.minY))
        p.addLine(to: CGPoint(x: right, y: rect.maxY - bottom))
        p.addQuadCurve(to: CGPoint(x: right - bottom, y: rect.maxY), control: CGPoint(x: right, y: rect.maxY))
        p.addLine(to: CGPoint(x: left + bottom, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: left, y: rect.maxY - bottom), control: CGPoint(x: left, y: rect.maxY))
        p.addLine(to: CGPoint(x: left, y: rect.minY + shoulder))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY), control: CGPoint(x: left, y: rect.minY))
        if includesTopEdge { p.closeSubpath() }
        return p } }
struct NotchMarketView: View {
    @ObservedObject var store: MarketStore
    var open: () async -> String? = { await TradingViewLauncher.open() }
    @ObservedObject private var preferences=NotchPreferences.shared
    @State private var notice: String?
    var body: some View { Button { Task { notice = await open() }
        } label: { CompanionMarketLabel(asset: preferences.marketAsset, price: store.quotes[preferences.marketAsset]?.price, artwork: store.artworks[preferences.marketAsset], dotMatrix: preferences.appearanceStyle == .braunCharcoal)
        }.buttonStyle(.plain).accessibilityLabel(LF("%@ 价格，来源 Binance 币安 USDT 永续合约，打开 TradingView", preferences.marketAsset.name))
            .alert(L("无法打开 TradingView"), isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button(L("好")) { notice = nil } } message: { Text(notice ?? "") } } }
struct CompanionMarketLabel: View { let asset: MarketAsset
    let price: Double?
    var artwork: CGImage? = nil
    var dotMatrix: Bool = false
    var body: some View { HStack(spacing: 7) { NotchPixelAssetIcon(asset: asset, size: 17, artwork: artwork)
            PixelClockText(text: price.map { MarketFormat.price($0, asset: asset) } ?? "—", pixel: dotMatrix ? 1.6 : 1.5, dotMatrix: dotMatrix).fixedSize()
        }.padding(.horizontal, 3).frame(minHeight: 26).contentShape(Rectangle()) } }
struct MusicArtworkView: View { let image: NSImage?
    var body: some View { Group { if let image { Image(nsImage: image).resizable().scaledToFill() }
            else { Image(systemName: "music.note").font(.system(size: 11)).foregroundStyle(.gray).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.white.opacity(0.08)) }
        }.frame(width: 20, height: 20).clipShape(RoundedRectangle(cornerRadius: 3)).accessibilityLabel(L("音乐封面")) } }
enum NotchTimeDisplay { private static let formats: [String: DateFormatter] = { var result: [String: DateFormatter] = [:]
        for pattern in ["HH:mm", "HH:mm:ss", "h:mm a", "h:mm:ss a"] { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = .autoupdatingCurrent; f.dateFormat = pattern
            result[pattern] = f }
        return result
    }()
    static func text(date: Date, use24Hour: Bool, showsSeconds: Bool) -> String { let pattern = use24Hour ? (showsSeconds ? "HH:mm:ss" : "HH:mm") : (showsSeconds ? "h:mm:ss a" : "h:mm a")
        return formats[pattern]!.string(from: date) } }
final class NotchHostingView<Content: View>: NSHostingView<Content> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }
struct NotchTimeButton: View {
    @ObservedObject var model: ClockModel
    @ObservedObject private var flights = FlightStore.shared
    var showsSession = false
    var alignment: HorizontalAlignment = .trailing
    var dotMatrix = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var reminder: String? { flights.scheduled ? flights.actionText : (model.postureDue ? model.postureReminderText : nil) }
    private var wallTime: String { NotchTimeDisplay.text(date:model.date,use24Hour:model.use24Hour,showsSeconds:false) }
    private var displayedTime: String { wallTime }
    private var color: Color { dotMatrix ? Color(hex: 0xF2F0E8) : NotchMinuteColor.tint(at: model.date, phosphor: model.theme.isPhosphor) }
    private var help: String { if flights.scheduled { return LF("%@；剩余 %@；当前时间 %@", flights.actionText != nil ? flights.clockHelp : L("点击切换 12／24 小时制"), flights.countdown, wallTime) }
        return reminder != nil ? L("点击切换工作／活动状态") : L("点击切换 12／24 小时制") }
    private func click() { if let action = flights.actionText { flights.advance()
            model.celebrate(action == "起来活动" || action == L("起来活动") ? L("动一动，松一松") : L("本轮完成，继续加油 ✓"), at: Date())
        } else if !flights.scheduled && model.postureDue { model.togglePosture() } else { model.use24Hour.toggle() } }
    var body: some View { Button(action:click) { CompanionTimeLabel(time: displayedTime, reminder: reminder, color: color, alignment: alignment, dotMatrix: dotMatrix) }.buttonStyle(.plain)
            .accessibilityLabel(reminder ?? LF("当前时间 %@", wallTime)).accessibilityHint(help) } }
struct CompanionTimeLabel: View { let time: String
    var reminder: String? = nil
    let color: Color
    let alignment: HorizontalAlignment
    var dotMatrix: Bool = false
    var body: some View { VStack(alignment: alignment, spacing: 0) { if let reminder { PixelReminderText(text: reminder, pixel: 1) } else { PixelClockText(text: time, dotMatrix: dotMatrix) }
        }.foregroundStyle(color).padding(.horizontal, 3).frame(minHeight: 26, alignment: alignment == .leading ? .leading : .trailing).contentShape(Rectangle()) } }
