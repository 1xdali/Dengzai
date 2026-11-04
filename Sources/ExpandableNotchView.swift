import SwiftUI
import AppKit

final class NotchExpansionState: ObservableObject {
    @Published var expanded = false
}

struct NotchPresentationView: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    @ObservedObject var music: AppleMusicStore
    let market: MarketStore?
    let geometry: NotchGeometry
    @ObservedObject var expansion = NotchExpansionState()
    let write: () -> Void
    let settings: () -> Void
    var body: some View {
        if preferences.allowsExpansion {
            ExpandableNotchView(model: model, preferences: preferences, music: music, market: market, geometry: geometry, expansion: expansion, write: write, settings: settings)
        } else {
            NotchView(model: model, preferences: preferences, music: music, market: market, geometry: geometry, write: write, settings: settings)
        }
    }
}

struct ExpandableNotchView: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    @ObservedObject var music: AppleMusicStore
    let market: MarketStore?
    let geometry: NotchGeometry
    @ObservedObject var expansion = NotchExpansionState()
    let write: () -> Void
    let settings: () -> Void
    @State private var selection: ClockControlPanel?
    private var timeTint: Color { Color(hex: NotchMinuteColor.colors[NotchMinuteColor.index(at: model.date)]) }
    var body: some View {
        VStack(spacing: 0) {
        ZStack(alignment: .leading) {
        Button { expansion.expanded.toggle() } label: {
            HStack(spacing: 0) {
                HStack(spacing: 0) {
                    if preferences.displaysMarket { Spacer(minLength: 0) }
                    else { NotchModeIcon(size: 19); Spacer(minLength: 0) }
                }.padding(.horizontal, 24).frame(width: geometry.wing)
                Color.clear.frame(width: geometry.gap)
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    PixelClockText(text: NotchTimeDisplay.text(date: model.date, use24Hour: model.use24Hour, showsSeconds: model.numberVisibility == .full)).foregroundStyle(timeTint)
                        .fixedSize()
                }.padding(.horizontal, 24).frame(width: geometry.rightWing ?? geometry.wing)

            }.frame(width: geometry.size.width, height: geometry.height).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(expansion.expanded ? "收起陪伴控制" : "展开陪伴控制")
        if preferences.displaysMarket, let market {
            NotchMarketView(store: market)
                .padding(.leading, 24)
        }
        }.frame(height: geometry.height).fixedSize(horizontal: false, vertical: true)
        if geometry.expansionHeight > 0 {
            NotchExpandedPanel(model: model, preferences: preferences, music: music, market: market, width: geometry.size.width,
                focus: { selection = .timer }, activity: { selection = .sitting },
                write: { expansion.expanded = false; write() }, settings: { expansion.expanded = false; settings() }, close: { expansion.expanded = false })
        }
        }.fixedSize(horizontal: false, vertical: true)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            .foregroundStyle(.white.opacity(0.9)).background(.black).clipShape(UnevenNotchShape())
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
            .preferredColorScheme(.dark)
            .background(ArrowlessControlPanel(selection: $selection, content: AnyView(content)))
            .background(NotchOutsideDismiss(expansion: expansion))
    }
    @ViewBuilder private var content: some View {
        if selection == .timer { FocusTimerPanel(model: model) { selection = nil } }
        else { PosturePanel(model: model) { selection = nil } }
    }
}
struct NotchExpandedPanel: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    @ObservedObject var music: AppleMusicStore
    let market: MarketStore?
    var width: CGFloat = 440
    let focus: () -> Void
    let activity: () -> Void
    let write: () -> Void
    let settings: () -> Void
    let close: () -> Void
    var body: some View {
        HStack(spacing: 4) {
            if preferences.displaysMusic {
                Button { music.openApplication() } label: {
                    HStack(spacing: 7) {
                        MusicArtworkView(image: music.artwork)
                        MarqueeSongTitle(title: music.snapshot.title.isEmpty ? "Apple Music" : music.snapshot.title, artist: music.snapshot.artist)
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.frame(minWidth: 64, maxWidth: .infinity).clipped()
                    .accessibilityLabel("在 Apple Music 中打开当前音乐")
                if music.connected {
                    HStack(spacing: 0) {
                        action("skip-back", "上一首") { music.perform(.previous) }
                        action(music.snapshot.playing ? "pause" : "play", "播放或暂停") { music.perform(.playPause) }
                        action("skip-forward", "下一首") { music.perform(.next) }
                    }.foregroundStyle(.white.opacity(0.95))
                    MusicPlaylistButton(music: music, iconSize: 16).frame(width: 24, height: 26)
                } else {
                    Button(music.busy ? "连接中" : "连接音乐") { music.connect() }.font(.system(size: 11)).disabled(music.busy)
                }
                Divider().frame(height: 14).padding(.horizontal, 8)
            }
            if !preferences.displaysMusic { Spacer(minLength: 0) }
            action(model.soundSuppressed ? "speaker-slash" : "speaker-high", "时钟声音") { music.toggleClockSound(model) }
            action("timer", "专注与秒表", action: focus)
            Button(action: activity) {
                Group {
                if model.isStanding { MovingStandingFigure(moving: true, tint: nil).frame(width: 24, height: 26) }
                else { AnimatedHourglass(startedAt: model.sessionStart, size: 14).frame(width: 24, height: 26) }
                }.contentShape(Rectangle())
            }.accessibilityLabel("工作与活动")
            action("gear", "陪伴设置", action: settings)
            Button { preferences.enabled = false; close() } label: { FloatingClockIcon(size: 17).frame(width: 24, height: 26).contentShape(Rectangle()) }.accessibilityLabel("经典时钟")
            action("pencil-simple", "进入创作", action: write)
        }.padding(.horizontal, 24).frame(width: width, height: 26)
            .padding(.bottom, 6)
            .foregroundStyle(.white.opacity(0.65)).buttonStyle(.plain)
            .background(.black)
            .preferredColorScheme(.dark)
    }
    private func action(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { PhosphorIcon(icon, size: 15).frame(width: 24, height: 26).contentShape(Rectangle()) }.accessibilityLabel(label)
    }
}

struct NotchOutsideDismiss: NSViewRepresentable {
    @ObservedObject var expansion: NotchExpansionState
    func makeCoordinator() -> Coordinator { Coordinator(expansion) }
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) { context.coordinator.update(view: view, active: expansion.expanded) }
    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.stop() }
    @MainActor final class Coordinator {
        let expansion: NotchExpansionState
        weak var view: NSView?
        var monitor: Any?
        var globalMonitor: Any?
        var observers: [NSObjectProtocol] = []
        var trackingMenu = false
        init(_ expansion: NotchExpansionState) { self.expansion = expansion }
        func update(view: NSView, active: Bool) {
            self.view = view
            guard active else { stop(); return }
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
                MainActor.assumeIsolated {
                    guard let self, !self.trackingMenu else { return }
                    let window = self.view?.window
                    if event.type == .keyDown {
                        if event.keyCode == 53, event.window === window { self.expansion.expanded = false }
                    } else if event.window !== window && event.window?.parent !== window { self.expansion.expanded = false }
                }
                return event
            }
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, !self.trackingMenu else { return }
                    self.expansion.expanded = false
                }
            }
            for name in [NSMenu.didBeginTrackingNotification, NSMenu.didEndTrackingNotification, NSApplication.didResignActiveNotification, NSApplication.didHideNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        if note.name == NSMenu.didBeginTrackingNotification { self.trackingMenu = true }
                        else if note.name == NSMenu.didEndTrackingNotification { self.trackingMenu = false }
                        else { self.expansion.expanded = false }
                    }
                })
            }
        }
        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil
            if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }; globalMonitor = nil
            observers.forEach(NotificationCenter.default.removeObserver); observers = []; trackingMenu = false
        }
    }
}
