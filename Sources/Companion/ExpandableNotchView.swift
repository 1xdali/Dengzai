import SwiftUI
import AppKit

enum NotchExpansionMode: Equatable {
    case collapsed
    case tray
    case audio
    case countdown
}

final class NotchExpansionState: ObservableObject {
    @Published var mode: NotchExpansionMode = .collapsed
    @Published var audioDrawerHeight: CGFloat = 176
    @Published var countdownDrawerHeight: CGFloat = 88
    private var returnToTray = false
    var expanded: Bool {
        get { mode != .collapsed }
        set { mode = newValue ? .tray : .collapsed }
    }
    @MainActor func toggleTray() {
        mode = mode == .tray ? .collapsed : .tray
    }
    @MainActor func toggleAudio() {
        toggleDrawer(.audio) {
            self.audioDrawerHeight = CompanionAudioOutputDrawer.estimatedHeight(for: .shared)
        }
    }
    @MainActor func toggleCountdown() {
        toggleDrawer(.countdown)
    }
    @MainActor private func toggleDrawer(_ target: NotchExpansionMode, prepare: () -> Void = {}) {
        if mode == target {
            mode = returnToTray ? .tray : .collapsed
        } else {
            if mode == .tray || mode == .collapsed { returnToTray = (mode == .tray) }
            prepare()
            mode = target
        }
    }
    @MainActor func updateAudioDrawerHeight(_ height: CGFloat) {
        let clamped = min(340, max(100, ceil(height)))
        if abs(audioDrawerHeight - clamped) > 1 {
            audioDrawerHeight = clamped
        }
    }
    @MainActor func updateCountdownDrawerHeight(_ height: CGFloat) {
        let clamped = min(180, max(72, ceil(height)))
        if abs(countdownDrawerHeight - clamped) > 1 {
            countdownDrawerHeight = clamped
        }
    }
    func collapse() {
        returnToTray = false
        mode = .collapsed
    }
}

private struct NotchExpansionKey: EnvironmentKey {
    static let defaultValue: NotchExpansionState? = nil
}

extension EnvironmentValues {
    var notchExpansion: NotchExpansionState? {
        get { self[NotchExpansionKey.self] }
        set { self[NotchExpansionKey.self] = newValue }
    }
}

struct NotchPresentationView: View {
    let model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    let music: AppleMusicStore
    let market: MarketStore?
    var geometry: NotchGeometry
    @ObservedObject var expansion = NotchExpansionState()
    @ObservedObject var autoHide = CompanionAutoHide()
    let write: () -> Void
    let settings: () -> Void
    var onBarMeasure: (CompanionBarMeasurement) -> Void = { _ in }

    var body: some View {
        Group {
            if preferences.layout.expandable {
                ExpandableNotchView(
                    model: model,
                    preferences: preferences,
                    music: music,
                    market: market,
                    geometry: geometry,
                    expansion: expansion,
                    write: write,
                    settings: settings
                )
            } else {
                NotchView(
                    model: model,
                    preferences: preferences,
                    music: music,
                    market: market,
                    geometry: geometry,
                    expansion: expansion,
                    write: write,
                    settings: settings
                )
            }
        }
        .environment(\.notchExpansion, expansion)
        .offset(y: autoHide.retracted ? -geometry.size.height : 0)
        .clipped()
        .accessibilityHidden(autoHide.retracted)
        .ignoresSafeArea()
        .onPreferenceChange(CompanionBarContentWidths.self) { widths in
            guard !widths.isEmpty else { return }
            onBarMeasure(CompanionBarMeasurement(layout: preferences.layout, style: preferences.appearanceStyle, widths: widths))
        }
    }
}

struct ExpandableNotchView: View {
    let model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    let music: AppleMusicStore
    let market: MarketStore?
    let geometry: NotchGeometry
    @ObservedObject var expansion = NotchExpansionState()
    let write: () -> Void
    let settings: () -> Void
    @ObservedObject private var languageStore = AppLanguageStore.shared

    var body: some View {
        let _ = languageStore.effective
        let shown = preferences.layout
        VStack(spacing: 0) {
            ZStack {
                if shown.expandable {
                    Button { expansion.toggleTray() } label: {
                        Color.clear.frame(width: geometry.size.width, height: geometry.height).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(expansion.expanded ? L("收起陪伴控制") : L("展开陪伴控制"))
                }
                CompanionBarContent(
                    model: model,
                    preferences: preferences,
                    music: music,
                    market: market,
                    geometry: geometry,
                    layout: shown,
                    write: { expansion.collapse(); write() },
                    settings: { expansion.collapse(); settings() },
                    close: { expansion.collapse() }
                )
            }
            .frame(height: geometry.height)
            .fixedSize(horizontal: false, vertical: true)

            if geometry.expansionHeight > 0 {
                NotchExpandedPanel(
                    model: model,
                    preferences: preferences,
                    music: music,
                    market: market,
                    width: geometry.size.width,
                    write: { expansion.collapse(); write() },
                    settings: { expansion.collapse(); settings() },
                    close: { expansion.collapse() }
                )
            }

            if geometry.expansionHeight > 32 {
                CompanionActiveDrawer(
                    expansion: expansion,
                    style: preferences.appearanceStyle,
                    width: geometry.size.width
                )
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        .foregroundStyle(preferences.appearanceStyle.barForegroundColor(expandable: true))
        .companionSilhouette(style: preferences.appearanceStyle, barHeight: geometry.height)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
        .background(NotchOutsideDismiss(expansion: expansion))
    }
}

struct NotchExpandedPanel: View {
    let model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    let music: AppleMusicStore
    let market: MarketStore?
    var width: CGFloat = 440
    let write: () -> Void
    let settings: () -> Void
    let close: () -> Void
    @State private var contentWidths: [CompanionZone: TrayWingMeasure] = [:]

    var body: some View {
        let layout = preferences.layout.expandable ? preferences.layout : .compact
        let style = preferences.appearanceStyle
        let divider = layout.trayDivider(width: width, fraction: preferences.trayDividerFraction, measured: contentWidths, style: style)
        HStack(spacing: 0) {
            trayWing(.trayLeft, layout: layout, width: divider, style: style)
            trayWing(.trayRight, layout: layout, width: width - divider, style: style)
        }
        .overlay(alignment: .top) {
            if style != .classic {
                CompanionDrawerTopSeparator(style: style)
            }
        }
        .overlay(alignment: .leading) {
            CompanionTrayDivider().offset(x: divider - 0.5).allowsHitTesting(false).accessibilityHidden(true)
        }
        .background(style == .classic ? Color.black : Color.clear)
        .preferredColorScheme(.dark)
    }

    private func trayWing(_ zone: CompanionZone, layout: CompanionLayout, width: CGFloat, style: CompanionAppearanceStyle) -> some View {
        CompanionTrayWing(
            items: layout[zone],
            zone: zone,
            width: width,
            style: style,
            measured: { if $0.differs(from: contentWidths[zone]) { contentWidths[zone] = $0 } }
        ) { item, index in
            CompanionItemView(
                item: item,
                context: .tray,
                model: model,
                preferences: preferences,
                music: music,
                market: market,
                write: write,
                settings: settings,
                close: close,
                followsNowPlaying: index > 0 && layout[zone][index - 1] == .nowPlaying
            )
        }
    }
}

struct CompanionActiveDrawer: View {
    @ObservedObject var expansion: NotchExpansionState
    let style: CompanionAppearanceStyle
    let width: CGFloat

    var body: some View {
        switch expansion.mode {
        case .audio:
            CompanionAudioOutputDrawer(
                store: CompanionAudioOutputStore.shared,
                style: style,
                width: width,
                onMeasureHeight: { expansion.updateAudioDrawerHeight($0) }
            )
            .transition(.opacity)
        case .countdown:
            CompanionCountdownDrawer(
                store: CompanionCountdownStore.shared,
                style: style,
                width: width,
                onMeasureHeight: { expansion.updateCountdownDrawerHeight($0) }
            )
            .transition(.opacity)
        case .collapsed, .tray:
            EmptyView()
        }
    }
}

struct CompanionDrawerTopSeparator: View {
    let style: CompanionAppearanceStyle

    var body: some View {
        Group {
            if style == .braunCharcoal {
                VStack(spacing: 0) {
                    Rectangle().fill(Color.black.opacity(0.42)).frame(height: 0.6)
                    Rectangle().fill(Color(hex: 0xF2F0E8).opacity(0.075)).frame(height: 0.5)
                }
            } else {
                Rectangle()
                    .fill(Color.white.opacity(0.14))
                    .frame(height: 0.5)
            }
        }
        .padding(.horizontal, CompanionLayout.outerPadding(for: style))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct CompanionDrawerHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}

extension View {
    func companionDrawerShell(
        style: CompanionAppearanceStyle,
        width: CGFloat,
        onMeasureHeight: @escaping (CGFloat) -> Void
    ) -> some View {
        let outer = CompanionLayout.outerPadding(for: style)
        return self
            .padding(.horizontal, outer)
            .padding(.top, 9)
            .padding(.bottom, 12)
            .frame(width: width, alignment: .topLeading)
            .overlay(alignment: .top) { CompanionDrawerTopSeparator(style: style) }
            .background(style == .classic ? Color.black : Color.clear)
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(key: CompanionDrawerHeightKey.self, value: proxy.size.height)
                }
            )
            .onPreferenceChange(CompanionDrawerHeightKey.self) { height in
                DispatchQueue.main.async { onMeasureHeight(height) }
            }
            .preferredColorScheme(.dark)
    }
}

struct CompanionTrayDivider: View {
    var highlighted = false
    var body: some View {
        Rectangle().fill(Color(hex: 0xF2F0E8).opacity(highlighted ? 0.65 : 0.18)).frame(width: 1, height: 14)
    }
}

struct CompanionTrayWing<Content: View>: View {
    let items: [CompanionItem]
    let zone: CompanionZone
    let width: CGFloat
    var style: CompanionAppearanceStyle = .classic
    var measured: (TrayWingMeasure) -> Void = { _ in }
    @ViewBuilder let content: (CompanionItem, Int) -> Content

    var body: some View {
        let flexible = items.contains(.nowPlaying)
        let split = zone.isLeft && !flexible ? (items.firstIndex(of: .musicControls) ?? 0) : 0
        let entries = Array(items.enumerated())
        let outer = CompanionLayout.outerPadding(for: style)
        return HStack(spacing: CompanionLayout.barItemSpacing) {
            if !zone.isLeft && !flexible { Spacer(minLength: 0) }
            ForEach(entries[..<split], id: \.element) { index, item in measuredItem(item, index) }
            if zone.isLeft && !flexible { Spacer(minLength: 0) }
            ForEach(entries[split...], id: \.element) { index, item in measuredItem(item, index) }
        }
        .padding(.leading, zone.isLeft ? outer : flexible ? CompanionLayout.trayDividerGap : 0)
        .padding(.trailing, zone.isLeft ? CompanionLayout.trayDividerGap : outer)
        .onPreferenceChange(TrayItemMetrics.self) { metrics in
            let content = metrics.reduce(0) { $0 + $1.width } + CGFloat(max(0, metrics.count - 1)) * CompanionLayout.barItemSpacing
            let edge = zone.isLeft ? metrics.last?.trailing : metrics.first?.leading
            measured(TrayWingMeasure(content: flexible ? nil : content, edgeInset: edge ?? 0))
        }
        .frame(width: width, height: 32, alignment: zone.isLeft ? .leading : .trailing)
        .foregroundStyle(style.trayForegroundColor)
        .buttonStyle(.plain)
    }

    private func measuredItem(_ item: CompanionItem, _ index: Int) -> some View {
        content(item, index)
            .coordinateSpace(name: TrayInk.space)
            .backgroundPreferenceValue(TrayInk.self) { inks in
                GeometryReader { proxy in
                    let width = proxy.size.width
                    Color.clear.preference(
                        key: TrayItemMetrics.self,
                        value: [TrayItemMetric(
                            width: width,
                            leading: max(0, inks.map(\.minX).min() ?? 0),
                            trailing: max(0, width - (inks.map(\.maxX).max() ?? width))
                        )]
                    )
                }
            }
            .transformPreference(TrayInk.self) { $0 = [] }
    }
}

private struct TrayItemMetric: Equatable {
    var width: CGFloat
    var leading: CGFloat
    var trailing: CGFloat
}

private struct TrayItemMetrics: PreferenceKey {
    static let defaultValue: [TrayItemMetric] = []
    static func reduce(value: inout [TrayItemMetric], nextValue: () -> [TrayItemMetric]) { value += nextValue() }
}

struct TrayInk: PreferenceKey {
    static let space = "companion-tray-item"
    static let defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) { value += nextValue() }
}

extension View {
    func trayInk() -> some View {
        background(GeometryReader { proxy in
            Color.clear.preference(key: TrayInk.self, value: [proxy.frame(in: .named(TrayInk.space))])
        })
    }
}

struct PhosphorInk: View {
    let name: String
    let size: CGFloat
    init(_ name: String, size: CGFloat) { self.name = name; self.size = size }
    var body: some View {
        let bounds = PhosphorShape(name: name).path(in: CGRect(x: 0, y: 0, width: size, height: size)).boundingRect
        Color.clear.frame(width: size, height: size).overlay(alignment: .topLeading) {
            Color.clear.frame(width: bounds.width, height: bounds.height).trayInk().padding(.leading, bounds.minX).padding(.top, bounds.minY)
        }.allowsHitTesting(false).accessibilityHidden(true)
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
                let handled = MainActor.assumeIsolated {
                    guard let self, !self.trackingMenu, let window = self.view?.window else { return false }
                    if event.type == .keyDown {
                        if event.keyCode == 53, event.window === window {
                            self.expansion.collapse()
                            return true
                        }
                    } else if event.window !== window && event.window?.parent !== window {
                        self.expansion.collapse()
                    }
                    return false
                }
                return handled ? nil : event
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
