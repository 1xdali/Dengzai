import SwiftUI

struct ClockModeView: View {
    @ObservedObject var model: ClockModel
    var showsBorder = true
    var market: MarketStore? = nil
    // Each mounted surface keeps its geometry during a native window transition.
    // Runtime time/flight/quote data remains live.
    var flightDisplayOverride: Bool? = nil
    var marketDisplayOverride: Bool? = nil
    var weather: WeatherStore = .shared
    var installedPluginsOverride: Set<String>? = nil
    @ObservedObject private var plugins = PluginManager.shared
    @ObservedObject private var flights = FlightStore.shared
    @ObservedObject private var languageStore = AppLanguageStore.shared
    /// Same tracker that drives the edge companion; the snake face reads it, never its own sampler.
    var hissory: HissoryTracker? = nil
    let write: () -> Void
    let settings: () -> Void
    private let scale: CGFloat = 1
    private var instrumentStyle: ClockInstrumentStyle { model.theme.instrument }
    var body: some View {
        let _ = languageStore.effective
        VStack(spacing: ClockInstrumentLayout.rowGap * scale) {
            if let market { ClockMarketMarquee(store: market, width: displayWidth - 4, enabledOverride: marketDisplayOverride) }
            HStack(alignment: .center, spacing: ClockInstrumentLayout.screenGap * scale) {
                if showsFlight {
                    ClockAuxiliaryScreen(model: model, weather: weather, installed: installedScreens) { panel, visible in
                        switch panel {
                        case .flight: flightScreen(active: visible)
                        case .snake: snakeScreen(active: visible)
                        case .weather: ClockWeatherScreen(store: weather, settings: settings)
                        }
                    }
                }
                ClockView(showsBorder: showsBorder).environmentObject(model)
            }
            ClockControlDeck(muted: model.muted, callActive: model.callActive, actions: .init(
                write: write, companion: showCompanion, toggleSound: toggleSound, settings: settings,
                setSound: { enabled in if enabled != !model.muted { toggleSound() } }
            ))
        }
        .frame(width: displayWidth)
        .fixedSize()
        .modifier(ClockCabinet(scale: scale, showsBorder: showsBorder))
        .environment(\.clockInstrumentStyle, instrumentStyle)
    }
    private var displayWidth: CGFloat {
        showsFlight ? ClockInstrumentLayout.contentWidth : ClockInstrumentLayout.mainWidth
    }
    private var showsFlight: Bool { flightDisplayOverride ?? model.showsFlightDisplay }
    /// Faces whose plugin is missing are left out of the rotation entirely.
    private var installedScreens: [ClockScreenPanel] {
        ClockScreenPanel.installed(in: installedPluginsOverride ?? plugins.installed)
    }
    private func flightScreen(active visible: Bool) -> some View {
        Button(action: openFlight) {
            ClockFlightDisplay(scale: scale,
                status: !plugins.installed.contains("flight") ? L("未安装") : flights.isLoading ? L("读取中") : flights.storageError != nil ? L("暂不可用") : flights.title,
                readout: !plugins.installed.contains("flight") || flights.isLoading || flights.storageError != nil ? "—" : flights.scheduled ? flights.countdown : flights.elapsedText,
                active: plugins.installed.contains("flight") && flights.flying && !flights.waiting,
                route: !plugins.installed.contains("flight") ? L("点击安装") : flights.isLoading ? L("正在加载") : flights.storageError != nil ? L("点击查看") : flights.departure.id + " → " + flights.destination.id,
                chrome: false)
        }.buttonStyle(.plain).clockPointerAction(openFlight, enabled: visible)
            .accessibilityLabel(L("专注航程"))
            .accessibilityValue(plugins.installed.contains("flight") ? flights.title + " " + (flights.scheduled ? flights.countdown : flights.elapsedText) : L("未安装，点击打开插件设置"))
    }
    private func snakeScreen(active visible: Bool) -> some View {
        Button(action: openSnake) {
            ClockSnakeDisplay(tracker: hissory, installed: installedScreens.contains(.snake), scale: scale, animating: visible)
        }.buttonStyle(.plain).clockPointerAction(openSnake, enabled: visible)
            .accessibilityLabel(L("时间小蛇"))
            .accessibilityValue(snakeValue)
    }
    private var snakeValue: String {
        guard installedScreens.contains(.snake) else { return L("未安装，点击打开插件设置") }
        guard let hissory else { return L("正在加载") }
        if hissory.isLoading { return L("正在加载") }
        if hissory.storageError != nil { return L("记录暂不可用") }
        return ClockSnakeReadout.text(total: ClockSnakeReadout.total(hissory)) + "，" + (hissory.idle ? L("打盹") : hissory.current)
    }
    private func toggleSound() { AppleMusicStore.shared.toggleClockSound(model) }
    private func openFlight() {
        if plugins.installed.contains("flight") { FlightWindowController.shared.toggle() }
        else { (NSApp.delegate as? AppDelegate)?.showFlightFromMenu() }
    }
    private func openSnake() { (NSApp.delegate as? AppDelegate)?.toggleHissoryRecords() }
    private func showCompanion() { NotchPreferences.shared.enabled = true }

}

private struct ClockAuxiliaryScreen<Content: View>: View {
    let model: ClockModel
    @ObservedObject var weather: WeatherStore
    let installed: [ClockScreenPanel]
    @ViewBuilder let content: (ClockScreenPanel, Bool) -> Content

    var body: some View {
        let configured = weather.city != nil
        let rotates = model.screenContent.rotates
            && model.screenContent.displayPanels(installed: installed, weatherConfigured: configured).count > 1
        ClockScreenRotator(panel: model.screenPanel(installed: installed, weatherConfigured: configured), rotates: rotates, content: content)
    }
}

struct ClockControlDeck: View {
    struct Actions {
        let write: () -> Void
        let companion: () -> Void
        let toggleSound: () -> Void
        let settings: () -> Void
        let setSound: (Bool) -> Void
    }

    private static let keyHeight: CGFloat = 10
    private static let captionGap: CGFloat = 3
    private static let controlSize: CGFloat = 22
    static let height = max(controlSize, keyHeight + captionGap + ClockEngravedText.height)

    @Environment(\.clockInstrumentStyle) private var style
    var muted = false
    var callActive = false
    var actions: Actions? = nil

    var body: some View {
        HStack(spacing: ClockInstrumentLayout.keyGap) {
            modeKey(L("创作"), label: L("开始创作"), primary: true, action: actions?.write)
            modeKey(L("陪伴"), label: L("切换到陪伴"), primary: false, action: actions?.companion)
            Spacer(minLength: 4)
            HStack(spacing: ClockInstrumentLayout.controlGap) {
                if let actions {
                    HStack(spacing: 0) {
                        Button(action: actions.toggleSound) { speaker }
                            .buttonStyle(.plain).clockPointerAction(actions.toggleSound)
                            .accessibilityLabel(muted ? L("开启声音") : L("关闭声音"))
                        ClockSoundSwitch(isOn: !muted, changed: actions.setSound)
                            .frame(width: Self.controlSize, height: Self.controlSize).clockNativeControl()
                    }.accessibilityHint(callActive ? L("通话中暂时静音") : L("向右开启声音，向左关闭"))
                    Button(action: actions.settings) { gear }
                        .buttonStyle(ClockRecessedKeyStyle()).clockPointerAction(actions.settings)
                        .accessibilityLabel(L("时钟设置"))
                } else {
                    HStack(spacing: 0) {
                        speaker
                        ClockSoundSwitchArtwork(isOn: !muted).frame(width: Self.controlSize, height: Self.controlSize)
                    }
                    gear.modifier(ClockRecessedKeyFace())
                }
            }
        }.foregroundStyle(Color(hex: style.ink))
    }

    private func modeKey(_ caption: String, label: String, primary: Bool, action: (() -> Void)?) -> some View {
        let face = Color.clear.frame(width: (ClockInstrumentLayout.screenSide - ClockInstrumentLayout.keyGap) / 2, height: Self.keyHeight)
        return VStack(spacing: Self.captionGap) {
            if let action {
                Button(action: action) { face }.buttonStyle(ClockCapsuleKeyStyle(primary: primary))
                    .clockPointerAction(action).accessibilityLabel(label)
            } else {
                face.modifier(ClockCapsuleKeyFace(primary: primary))
            }
            ClockEngravedText(text: caption).accessibilityHidden(true)
        }
    }

    private var speaker: some View {
        ClockEngravedIcon(name: muted ? "speaker-slash" : "speaker-high", size: 12)
            .frame(width: 12, height: Self.controlSize).contentShape(Rectangle())
    }

    private var gear: some View {
        ClockEngravedIcon(name: "gear", size: 13).frame(width: Self.controlSize, height: Self.controlSize)
    }
}

struct ClockToolButtonStyle: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.white.opacity(filled ? (configuration.isPressed ? 0.16 : 0.055) : 0), in: RoundedRectangle(cornerRadius: 7))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
