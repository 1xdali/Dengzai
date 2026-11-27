import SwiftUI
import AppKit

enum NotchExpansionMode: Equatable {
    case collapsed
    case tray
    case waterDrop
}

final class NotchExpansionState: ObservableObject {
    @Published var mode: NotchExpansionMode = .collapsed
    var expanded: Bool {
        get { mode != .collapsed }
        set { mode = newValue ? .tray : .collapsed }
    }
    @MainActor func toggleTray() {
        let next: NotchExpansionMode = mode == .tray ? .collapsed : .tray
        mode = next
        if next != .collapsed && WaterDropPlanetPreferences.shared.enabled {
            WaterDropPlanetFloatingController.shared.hide()
        }
    }
    @MainActor func toggleWaterDrop() {
        let next: NotchExpansionMode = mode == .waterDrop ? .collapsed : .waterDrop
        if next == .waterDrop {
            WaterDropPlanetFloatingController.shared.hide()
        }
        mode = next
    }
    func collapse() { mode = .collapsed }
}

struct NotchPresentationView: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    @ObservedObject var music: AppleMusicStore
    let market: MarketStore?
    var geometry: NotchGeometry
    @ObservedObject var expansion = NotchExpansionState()
    @ObservedObject var autoHide = CompanionAutoHide()
    let write: () -> Void
    let settings: () -> Void
    @ObservedObject var plugins = PluginManager.shared
    @ObservedObject private var planetPrefs = WaterDropPlanetPreferences.shared
    var body: some View {
        let shown = preferences.layout.visible(installed: plugins.installed)
        let hasPlanet = plugins.installed.contains("water-drop")
        Group {
            if shown.expandable || (hasPlanet && (planetPrefs.enabled || expansion.mode == .waterDrop)) || shown.contains(.waterDrop) {
                ExpandableNotchView(model: model, preferences: preferences, music: music, market: market, geometry: geometry, expansion: expansion, write: write, settings: settings, plugins: plugins)
            } else {
                NotchView(model: model, preferences: preferences, music: music, market: market, geometry: geometry, write: write, settings: settings,
                          toggleWaterDrop: { expansion.toggleWaterDrop() }, plugins: plugins)
            }
        }
        .offset(y: autoHide.retracted ? -geometry.size.height : 0)
        .clipped()
        .accessibilityHidden(autoHide.retracted)
        .ignoresSafeArea()
    }
}

/// Bar with a click-to-expand row or Water Drop Planet aquarium dropdown.
struct ExpandableNotchView: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    @ObservedObject var music: AppleMusicStore
    let market: MarketStore?
    let geometry: NotchGeometry
    @ObservedObject var expansion = NotchExpansionState()
    let write: () -> Void
    let settings: () -> Void
    @ObservedObject var plugins = PluginManager.shared
    @ObservedObject private var planetPrefs = WaterDropPlanetPreferences.shared
    @ObservedObject private var languageStore = AppLanguageStore.shared
    var body: some View {
        let _ = languageStore.effective
        let shown = preferences.layout.visible(installed: plugins.installed)
        let hasPlanet = plugins.installed.contains("water-drop")
        let planetByDefault = hasPlanet && planetPrefs.enabled
        let showsPlanetOnExpand = planetByDefault || (hasPlanet && expansion.mode == .waterDrop)
        VStack(spacing: 0) {
            ZStack {
                if shown.expandable || planetByDefault {
                    Button {
                        if planetByDefault { expansion.toggleWaterDrop() } else { expansion.toggleTray() }
                    } label: {
                        Color.clear.frame(width: geometry.size.width, height: geometry.height).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(expansion.expanded ? L("收起陪伴控制") : L("展开陪伴控制"))
                }
                CompanionBarContent(model: model, preferences: preferences, music: music, market: market, geometry: geometry,
                                    layout: preferences.layout, showsSession: !shown.expandable,
                                    write: { expansion.collapse(); write() }, settings: { expansion.collapse(); settings() },
                                    close: { expansion.collapse() },
                                    toggleWaterDrop: { expansion.toggleWaterDrop() }, plugins: plugins)
            }.frame(height: geometry.height).fixedSize(horizontal: false, vertical: true)
            if geometry.expansionHeight > 0 {
                if showsPlanetOnExpand {
                    WaterDropPlanetCompactView(
                        width: geometry.size.width,
                        surface: .notch,
                        popOut: {
                            expansion.collapse()
                            WaterDropPlanetFloatingController.shared.show()
                        },
                        openSettings: {
                            expansion.collapse()
                            settings()
                        },
                        openWorld: {
                            expansion.collapse()
                            WaterDropPlanetWindow.shared.show()
                        }
                    )
                    .onAppear {
                        WaterDropPlanetFloatingController.shared.hide()
                    }
                } else {
                    NotchExpandedPanel(model: model, preferences: preferences, music: music, market: market, width: geometry.size.width,
                        activity: { FlightWindowController.shared.show() },
                        write: { expansion.collapse(); write() }, settings: { expansion.collapse(); settings() },
                        close: { expansion.collapse() }, toggleWaterDrop: { expansion.toggleWaterDrop() }, plugins: plugins)
                }
            }
        }.fixedSize(horizontal: false, vertical: true)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            .foregroundStyle(.white.opacity(0.9))
            .companionSilhouette(daylight: preferences.showsDaylight, at: model.date)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
            .preferredColorScheme(.dark)
            .background(NotchOutsideDismiss(expansion: expansion))
    }
}

/// The expanded row: the layout's tray items, music flexing to fill the leading space.
struct NotchExpandedPanel: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var preferences: NotchPreferences
    @ObservedObject var music: AppleMusicStore
    let market: MarketStore?
    var width: CGFloat = 440
    let activity: () -> Void
    let write: () -> Void
    let settings: () -> Void
    let close: () -> Void
    var toggleWaterDrop: () -> Void = {}
    @ObservedObject var plugins = PluginManager.shared
    @State private var contentWidths: [CompanionZone: TrayWingMeasure] = [:]
    var body: some View {
        let layout = (preferences.layout.expandable ? preferences.layout : .compact).visible(installed: plugins.installed)
        let divider = layout.trayDivider(width: width, fraction: preferences.trayDividerFraction, measured: contentWidths)
        HStack(spacing: 0) {
            trayWing(.trayLeft, layout: layout, width: divider)
            trayWing(.trayRight, layout: layout, width: width - divider)
        }
        .overlay(alignment: .leading) {
            CompanionTrayDivider().offset(x: divider - 0.5, y: -3)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
        .background(.black)
        .preferredColorScheme(.dark)
    }

    private func trayWing(_ zone: CompanionZone, layout: CompanionLayout, width: CGFloat) -> some View {
        CompanionTrayWing(items: layout[zone], zone: zone, width: width, measured: { if $0.differs(from: contentWidths[zone]) { contentWidths[zone] = $0 } }) { item, _ in
            CompanionItemView(item: item, context: .tray, model: model, preferences: preferences, music: music, market: market,
                              showsSession: false, write: write, settings: settings, close: close, toggleWaterDrop: toggleWaterDrop)
        }
    }
}

struct CompanionTrayDivider: View {
    var highlighted = false

    var body: some View {
        Rectangle().fill(.white.opacity(highlighted ? 0.65 : 0.25)).frame(width: 1, height: 14)
    }
}

/// Left tray icons hug the divider and right tray icons hug the outer edge; a flexible item absorbs the slack.
struct CompanionTrayWing<Content: View>: View {
    let items: [CompanionItem]
    let zone: CompanionZone
    let width: CGFloat
    var measured: (TrayWingMeasure) -> Void = { _ in }
    @ViewBuilder let content: (CompanionItem, Int) -> Content

    var body: some View {
        let flexible = items.contains(.nowPlaying)
        // Items before the music controls stay at the outer edge; the controls and everything after follow the divider.
        let split = zone.isLeft && !flexible ? (items.firstIndex(of: .musicControls) ?? 0) : 0
        let entries = Array(items.enumerated())
        HStack(spacing: CompanionLayout.barItemSpacing) {
            if !zone.isLeft && !flexible { Spacer(minLength: 0) }
            ForEach(entries[..<split], id: \.element) { index, item in measuredItem(item, index) }
            if zone.isLeft && !flexible { Spacer(minLength: 0) }
            ForEach(entries[split...], id: \.element) { index, item in measuredItem(item, index) }
        }
            // Right icons are pinned to the edge and the divider range keeps them clear of it; a fixed inset here would
            // overflow the wing once the optical correction lets the divider come closer than `trayDividerGap`.
            .padding(.leading, zone.isLeft ? CompanionLayout.outerPadding : flexible ? CompanionLayout.trayDividerGap : 0)
            .padding(.trailing, zone.isLeft ? CompanionLayout.trayDividerGap : CompanionLayout.outerPadding)
            .onPreferenceChange(TrayItemMetrics.self) { metrics in
                let content = metrics.reduce(0) { $0 + $1.width } + CGFloat(max(0, metrics.count - 1)) * CompanionLayout.barItemSpacing
                let edge = zone.isLeft ? metrics.last?.trailing : metrics.first?.leading
                measured(TrayWingMeasure(content: flexible ? nil : content, edgeInset: edge ?? 0))
            }
            .frame(width: width, height: 26)
            .padding(.bottom, 6)
            .foregroundStyle(.white.opacity(0.65)).buttonStyle(.plain)
    }

    private func measuredItem(_ item: CompanionItem, _ index: Int) -> some View {
        content(item, index)
            .coordinateSpace(name: TrayInk.space)
            .backgroundPreferenceValue(TrayInk.self) { inks in
                GeometryReader { proxy in
                    let width = proxy.size.width
                    Color.clear.preference(key: TrayItemMetrics.self, value: [TrayItemMetric(
                        width: width,
                        leading: max(0, inks.map(\.minX).min() ?? 0),
                        trailing: max(0, width - (inks.map(\.maxX).max() ?? width)))])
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

/// Visible glyph bounds inside a tray item. Items that report none count as filling their frame.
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

/// Marks the filled area of a Phosphor glyph drawn into a `size` square.
struct PhosphorInk: View {
    let name: String
    let size: CGFloat
    init(_ name: String, size: CGFloat) { self.name = name; self.size = size }
    var body: some View {
        let bounds = PhosphorShape(name: name).path(in: CGRect(x: 0, y: 0, width: size, height: size)).boundingRect
        Color.clear.frame(width: size, height: size).overlay(alignment: .topLeading) {
            Color.clear.frame(width: bounds.width, height: bounds.height).trayInk()
                .padding(.leading, bounds.minX).padding(.top, bounds.minY)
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
                    } else if event.window !== window && event.window?.parent !== window { self.expansion.collapse() }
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
