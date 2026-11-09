import AppKit
import SwiftUI

struct NotchGeometry: Equatable {
    let gap: CGFloat
    let height: CGFloat
    let wing: CGFloat
    var rightWing: CGFloat? = nil
    var expansionHeight: CGFloat = 0
    var size: NSSize { NSSize(width: wing + (rightWing ?? wing) + gap, height: height + expansionHeight) }
    func expanded(_ expanded: Bool) -> Self {
        guard expanded else { return self }
        var result = self
        let extra = max(0, 540 - size.width) / 2
        result = .init(gap: gap, height: height, wing: wing + extra, rightWing: (rightWing ?? wing) + extra, expansionHeight: 32)
        return result
    }
    static func metrics(width: CGFloat, cameraGap: CGFloat, safeTop: CGFloat, menuHeight: CGFloat, showsMusic: Bool, showsMarket: Bool, showsSeconds: Bool = false, expandable: Bool = false) -> Self {
        let gap = safeTop > 0 ? cameraGap : 0
        let height = safeTop > 0 ? safeTop : max(32, menuHeight)
        if expandable {
            let wing: CGFloat = showsSeconds ? 180 : 156
            return .init(gap: gap, height: height, wing: wing, rightWing: wing)
        }
        let left: CGFloat = (showsMusic ? 342 : showsMarket ? 256 : 156) + (showsSeconds ? 28 : 0)
        let right: CGFloat = showsMusic ? 316 : 198
        return .init(gap: gap, height: height, wing: min(left, (width - gap - 24) / 2), rightWing: min(right, (width - gap - 24) / 2))
    }
    static func resolve(screen: NSScreen?, showsMusic: Bool = true, showsMarket: Bool = true, showsSeconds: Bool = false, expandable: Bool = false) -> Self {
        guard let screen else { return metrics(width: 1440, cameraGap: 0, safeTop: 0, menuHeight: 32, showsMusic: showsMusic, showsMarket: showsMarket, showsSeconds: showsSeconds, expandable: expandable) }
        let left = screen.auxiliaryTopLeftArea, right = screen.auxiliaryTopRightArea
        let gap = left != nil && right != nil ? max(0, screen.frame.width - left!.width - right!.width) : 200
        return metrics(width: screen.frame.width, cameraGap: gap, safeTop: screen.safeAreaInsets.top, menuHeight: NSStatusBar.system.thickness, showsMusic: showsMusic, showsMarket: showsMarket, showsSeconds: showsSeconds, expandable: expandable)
    }
    func frame(on screen: NSRect) -> NSRect {
        let x = gap > 0 ? screen.midX - gap / 2 - wing : screen.midX - size.width / 2
        return NSRect(x: x, y: screen.maxY - size.height, width: size.width, height: size.height)
    }
}

struct NotchView: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    @ObservedObject var music: AppleMusicStore
    let market: MarketStore?
    let geometry: NotchGeometry
    let write: () -> Void
    let settings: () -> Void
    @State private var panel: ClockControlPanel?
    private let accent = Color(hex: 0x91D4DF)
    private var timeOnly: Bool { !preferences.showsMusic && !preferences.showsMarket }
    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                if preferences.showsMarket, let market { NotchMarketView(store: market) }
                if preferences.showsMusic {
                    if music.connected {
                        Button { music.openApplication() } label: {
                            HStack(spacing: 6) {
                                MusicArtworkView(image: music.artwork)
                                MarqueeSongTitle(title: music.snapshot.title.isEmpty ? "Apple Music" : music.snapshot.title, artist: music.snapshot.artist)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("在 Apple Music 中打开当前音乐")
                    } else {
                        Button { music.connect() } label: { Label(music.busy ? "连接中" : "连接音乐", systemImage: "music.note") }
                            .buttonStyle(.plain).font(.system(size: 10)).disabled(music.busy)
                    }
                }
                if !timeOnly { Spacer(minLength: 0) }
                NotchTimeButton(model:model,showsSession:true,alignment:timeOnly ? .leading : .trailing)
                    .fixedSize(horizontal:true,vertical:false).layoutPriority(2)
                if timeOnly { Spacer(minLength: 0) }
            }.padding(.leading, 24).padding(.trailing, 10).frame(width: geometry.wing)
            Color.clear.frame(width: geometry.gap).allowsHitTesting(false).accessibilityLabel("摄像头避让区域")
            HStack(spacing: 3) {
                if preferences.showsMusic {
                    HStack(spacing: 0) {
                        musicTool("skip-back", "上一首") { music.perform(.previous) }
                        musicTool(music.snapshot.playing ? "pause" : "play", "播放或暂停") { music.perform(.playPause) }
                        musicTool("skip-forward", "下一首") { music.perform(.next) }
                    }.disabled(!music.connected)
                    MusicPlaylistButton(music: music).frame(width: 24, height: 24)
                    Divider().frame(height: 16).padding(.horizontal, 3)
                }
                tool(model.soundSuppressed ? "speaker-slash" : "speaker-high", "时钟声音") { music.toggleClockSound(model) }
                FlightControl { panel = panel == .sitting ? nil : .sitting }
                    .background(panelAnchor(.sitting))
                tool("gear", "陪伴设置", action: settings)
                Button { NotchPreferences.shared.enabled = false } label: {
                    FloatingClockIcon(size: 17).frame(width: 25, height: 24).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("切换到经典时钟")
                tool("pencil-simple", "展开灯仔，编辑笔记", action: write)
            }.padding(.leading, 16).padding(.trailing, 14).frame(width: geometry.rightWing ?? geometry.wing)
        }.frame(width: geometry.size.width, height: geometry.height)
            .foregroundStyle(.white.opacity(0.85)).background(.black)
            .clipShape(UnevenNotchShape())
            .preferredColorScheme(.dark)
    }
    private func musicTool(_ name: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { PhosphorIcon(name, size: 15).frame(width: 22, height: 24).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(title)
    }
    private func tool(_ name: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { PhosphorIcon(name, size: 17).frame(width: 25, height: 24).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(title)
    }
    private func panelAnchor(_ kind: ClockControlPanel) -> some View {
        ArrowlessControlPanel(selection: Binding(get: { panel == kind ? kind : nil }, set: { if $0 == nil && panel == kind { panel = nil } }), content: AnyView(controlPanel), placement: .anchor)
    }
    @ViewBuilder private var controlPanel: some View {
        FlightPanel(model: model) { panel = nil }
    }
}
/// Concave top shoulders attach to the screen edge; convex lower corners form the lip.
struct UnevenNotchShape: Shape {
    func path(in rect: CGRect) -> Path {
        let shoulder = min(12, rect.height / 3)
        let bottom = min(12, rect.height / 3)
        let left = rect.minX + shoulder, right = rect.maxX - shoulder
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: right, y: rect.minY + shoulder), control: CGPoint(x: right, y: rect.minY))
        p.addLine(to: CGPoint(x: right, y: rect.maxY - bottom))
        p.addQuadCurve(to: CGPoint(x: right - bottom, y: rect.maxY), control: CGPoint(x: right, y: rect.maxY))
        p.addLine(to: CGPoint(x: left + bottom, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: left, y: rect.maxY - bottom), control: CGPoint(x: left, y: rect.maxY))
        p.addLine(to: CGPoint(x: left, y: rect.minY + shoulder))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY), control: CGPoint(x: left, y: rect.minY))
        p.closeSubpath()
        return p
    }
}
struct NotchMarketView: View {
    @ObservedObject var store: MarketStore
    var open: () async -> String? = { await TradingViewLauncher.open() }
    @State private var notice: String?
    var body: some View {
        Button {
            Task { notice = await open() }
        } label: {
            HStack(spacing: 8) {
                NotchBitcoinIcon(size: 17)
                PixelClockText(text: store.btcQuote.map { MarketFormat.price($0.price, asset: .btc) } ?? "—", pixel: 1.5)
                    .fixedSize()
            }.frame(minHeight: 26).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("BTC 价格，打开 TradingView")

            .alert("无法打开 TradingView", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) { Button("好") { notice = nil } } message: { Text(notice ?? "") }
    }
}

struct MusicArtworkView: View {
    let image: NSImage?
    var body: some View {
        Group {
            if let image { Image(nsImage: image).resizable().scaledToFill() }
            else { Image(systemName: "music.note").font(.system(size: 11)).foregroundStyle(.gray).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.white.opacity(0.08)) }
        }.frame(width: 20, height: 20).clipShape(RoundedRectangle(cornerRadius: 3)).accessibilityLabel("音乐封面")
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

/// Notch is a nonactivating panel: its controls must accept the initial click from another app.
final class NotchHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct NotchTimeButton: View {
    @ObservedObject var model: ClockModel
    @ObservedObject private var flights = FlightStore.shared
    @State private var flightShowsWallClock = false
    var showsSession = false
    var alignment: HorizontalAlignment = .trailing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var reminder: String? { flights.scheduled ? flights.actionText : (model.postureDue ? model.postureReminderText : nil) }
    private var wallTime: String { NotchTimeDisplay.text(date:model.date,use24Hour:model.use24Hour,showsSeconds:model.numberVisibility == .full) }
    private var displayedTime: String { flights.scheduled && !flightShowsWallClock ? flights.countdown : wallTime }
    private var color: Color {
        let index = NotchMinuteColor.index(at:model.date)
        return Color(hex:model.theme.isPhosphor ? (index % 2 == 0 ? 0x74DC8F : 0x5DFF8A) : NotchMinuteColor.colors[index])
    }
    private var help: String {
        if flights.scheduled { return flights.clockHelp + "；剩余 " + flights.countdown + "；当前时间 " + wallTime }
        return reminder != nil ? "点击切换工作／活动状态" : "点击切换 12／24 小时制"
    }
    private func click() {
        if let action = flights.actionText {
            flights.advance()
            model.celebrate(action == "起来活动" ? "动一动，松一松" : "本轮完成，继续加油 ✓",at:Date())
        }
        else if flights.scheduled {
            flightShowsWallClock.toggle()
            model.celebrate(flightShowsWallClock ? "已切换为当前时间" : (flights.resting ? "已切换为休息倒计时" : "已切换为专注倒计时"),at:Date())
        }
        else if model.postureDue { model.togglePosture() }
        else { model.use24Hour.toggle() }
    }
    var body: some View {
        Button(action:click) {
            VStack(alignment:alignment,spacing:0) {
                if let reminder { PixelReminderText(text:reminder).frame(width:72.25,height:17) }
                else { PixelClockText(text:displayedTime) }
                if showsSession && !flights.scheduled && model.focusActive {
                    Text(model.focusRemaining).font(.system(size:9)).monospacedDigit()
                } else if showsSession && !flights.scheduled && model.stopwatchActive {
                    StopwatchReadout(model:model,size:9)
                }
            }
            .foregroundStyle(color)
            .frame(minWidth:72.25,minHeight:26,alignment:alignment == .leading ? .leading : .trailing)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).help(help)
            .accessibilityLabel(reminder ?? (flights.scheduled ? "航班剩余 " + flights.countdown : "当前时间 " + wallTime))
            .accessibilityHint(help)
    }
}
