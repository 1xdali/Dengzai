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
    let geometry: NotchGeometry
    @ObservedObject var expansion = NotchExpansionState()
    let write: () -> Void
    let settings: () -> Void
    @ObservedObject var plugins = PluginManager.shared
    @ObservedObject private var planetPrefs = WaterDropPlanetPreferences.shared
    var body: some View {
        let shown = preferences.layout.visible(installed: plugins.installed)
        let hasPlanet = plugins.installed.contains("water-drop")
        if shown.expandable || (hasPlanet && (planetPrefs.enabled || expansion.mode == .waterDrop)) || shown.contains(.waterDrop) {
            ExpandableNotchView(model: model, preferences: preferences, music: music, market: market, geometry: geometry, expansion: expansion, write: write, settings: settings, plugins: plugins)
        } else {
            NotchView(model: model, preferences: preferences, music: music, market: market, geometry: geometry, write: write, settings: settings,
                      toggleWaterDrop: { expansion.toggleWaterDrop() }, plugins: plugins)
        }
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
    var body: some View {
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
                    }.buttonStyle(.plain).accessibilityLabel(expansion.expanded ? "收起陪伴控制" : "展开陪伴控制")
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
                        leftWidth: geometry.wing + geometry.gap / 2,
                        activity: { FlightWindowController.shared.show() },
                        write: { expansion.collapse(); write() }, settings: { expansion.collapse(); settings() },
                        close: { expansion.collapse() }, toggleWaterDrop: { expansion.toggleWaterDrop() }, plugins: plugins)
                }
            }
        }.fixedSize(horizontal: false, vertical: true)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            .foregroundStyle(.white.opacity(0.9)).background(.black).clipShape(UnevenNotchShape())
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
    var leftWidth: CGFloat? = nil
    let activity: () -> Void
    let write: () -> Void
    let settings: () -> Void
    let close: () -> Void
    var toggleWaterDrop: () -> Void = {}
    @ObservedObject var plugins = PluginManager.shared
    var body: some View {
        let layout = (preferences.layout.expandable ? preferences.layout : .compact).visible(installed: plugins.installed)
        let divider = layout.trayDivider(width: width, baseline: leftWidth ?? width / 2, fraction: preferences.trayDividerFraction)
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
        CompanionTrayWing(items: layout[zone], zone: zone, width: width) { item, _ in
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

struct CompanionTrayWing<Content: View>: View {
    let items: [CompanionItem]
    let zone: CompanionZone
    let width: CGFloat
    @ViewBuilder let content: (CompanionItem, Int) -> Content

    var body: some View {
        HStack(spacing: CompanionLayout.barItemSpacing) {
            let flexible = items.contains(.nowPlaying)
            if !zone.isLeft && !flexible { Spacer(minLength: 0) }
            let controlsFollowDivider = zone.isLeft && !flexible && items.contains(.musicControls)
            ForEach(Array(items.enumerated()), id: \.element) { index, item in
                if controlsFollowDivider && item == .musicControls { Spacer(minLength: 0) }
                content(item, index)
            }
            if zone.isLeft && !flexible && !controlsFollowDivider { Spacer(minLength: 0) }
        }.padding(.leading, zone.isLeft ? CompanionLayout.outerPadding : 8)
            .padding(.trailing, zone.isLeft ? 8 : CompanionLayout.outerPadding)
            .frame(width: width, height: 26)
            .padding(.bottom, 6)
            .foregroundStyle(.white.opacity(0.65)).buttonStyle(.plain)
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
