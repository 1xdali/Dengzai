import SwiftUI

enum ClockControlPanel: Equatable { case theme }
struct ClockModeView: View {
    @ObservedObject var model: ClockModel
    var showsBorder = true
    var market: MarketStore? = nil
    // Each mounted surface keeps its geometry during a native window transition.
    // Runtime time/flight/quote data remains live.
    var flightDisplayOverride: Bool? = nil
    var marketDisplayOverride: Bool? = nil
    @ObservedObject private var plugins = PluginManager.shared
    @ObservedObject private var flights = FlightStore.shared
    /// Same tracker that drives the edge companion; the snake face reads it, never its own sampler.
    var hissory: HissoryTracker? = nil
    let write: () -> Void
    let settings: () -> Void
    private let scale: CGFloat = 1
    private var instrumentStyle: ClockInstrumentStyle { model.theme.instrument }
    var body: some View {
        VStack(spacing: ClockInstrumentLayout.rowGap * scale) {
            if let market { ClockMarketMarquee(store: market, width: displayWidth - 4, enabledOverride: marketDisplayOverride) }
            HStack(alignment: .center, spacing: ClockInstrumentLayout.screenGap * scale) {
                if showsFlight {
                    ClockScreenRotator(panel: screenPanel, rotates: rotates) { panel, visible in
                        switch panel {
                        case .flight: flightScreen(active: visible)
                        case .snake: snakeScreen(active: visible)
                        }
                    }
                }
                ClockView(showsBorder: showsBorder).environmentObject(model)
            }
            HStack(spacing: ClockInstrumentLayout.keyGap * scale) {
                VStack(spacing: 3) {
                    Button(action: write) {
                        Color.clear.frame(width: (ClockInstrumentLayout.screenSide - ClockInstrumentLayout.keyGap) / 2, height: 10)
                    }.buttonStyle(ClockCapsuleKeyStyle(primary: true)).clockPointerAction(write).accessibilityLabel("开始创作")
                    ClockEngravedText(text: "创作").accessibilityHidden(true)
                }
                VStack(spacing: 3) {
                    Button(action: showCompanion) {
                        Color.clear.frame(width: (ClockInstrumentLayout.screenSide - ClockInstrumentLayout.keyGap) / 2, height: 10)
                    }.buttonStyle(ClockCapsuleKeyStyle()).clockPointerAction(showCompanion).accessibilityLabel("切换到陪伴")
                    ClockEngravedText(text: "陪伴").accessibilityHidden(true)
                }
                Spacer(minLength: 6)
                HStack(spacing: ClockInstrumentLayout.controlGap) {
                    HStack(spacing: 0) {
                        Button(action: toggleSound) {
                            ClockEngravedIcon(name: model.muted ? "speaker-slash" : "speaker-high", size: 12)
                                .frame(width: 12, height: 22).contentShape(Rectangle())
                        }.buttonStyle(.plain).clockPointerAction(toggleSound)
                            .accessibilityLabel(model.muted ? "开启声音" : "关闭声音")
                        ClockSoundSwitch(isOn: !model.muted) { enabled in
                            if enabled != !model.muted { AppleMusicStore.shared.toggleClockSound(model) }
                        }.frame(width: 22, height: 22).clockNativeControl()
                    }.help(model.callActive ? "通话中暂时静音" : "向右开启声音，向左关闭")
                    Button(action: settings) {
                        ClockEngravedIcon(name: "gear", size: 13 * scale).frame(width: 22 * scale, height: 22 * scale)
                    }.buttonStyle(ClockRecessedKeyStyle()).clockPointerAction(settings)
                        .accessibilityLabel("时钟设置")
                }
            }.foregroundStyle(Color(hex: instrumentStyle.ink))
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
    /// Rotation follows the clock's own minute, so the screen turns over exactly
    /// when the minute readout does and no separate timer is needed.
    private var screenPanel: ClockScreenPanel { model.screenPanel(available: installedScreens) }
    /// Rotating needs two faces; with one plugin installed the screen holds it still
    /// instead of turning to an install prompt.
    private var rotates: Bool { model.screenContent.rotates && installedScreens.count > 1 }
    /// Faces whose plugin is missing are left out of the rotation entirely.
    private var installedScreens: [ClockScreenPanel] {
        ClockScreenPanel.allCases.filter { panel in
            panel == .flight ? plugins.installed.contains("flight") : plugins.installed.contains("hissory")
        }
    }
    private func flightScreen(active visible: Bool) -> some View {
        Button(action: openFlight) {
            ClockFlightDisplay(scale: scale,
                status: !plugins.installed.contains("flight") ? "未安装" : flights.isLoading ? "读取中" : flights.storageError != nil ? "暂不可用" : flights.title,
                readout: !plugins.installed.contains("flight") || flights.isLoading || flights.storageError != nil ? "—" : flights.scheduled ? flights.countdown : flights.elapsedText,
                active: plugins.installed.contains("flight") && flights.flying && !flights.waiting,
                route: !plugins.installed.contains("flight") ? "点击安装" : flights.isLoading ? "正在加载" : flights.storageError != nil ? "点击查看" : flights.departure.id + " → " + flights.destination.id,
                chrome: false)
        }.buttonStyle(.plain).clockPointerAction(openFlight, enabled: visible)
            .accessibilityLabel("专注航程")
            .accessibilityValue(plugins.installed.contains("flight") ? flights.title + " " + (flights.scheduled ? flights.countdown : flights.elapsedText) : "未安装，点击打开插件设置")
            .help("查看专注航程")
    }
    private func snakeScreen(active visible: Bool) -> some View {
        Button(action: openSnake) {
            ClockSnakeDisplay(tracker: hissory, scale: scale, animating: visible)
        }.buttonStyle(.plain).clockPointerAction(openSnake, enabled: visible)
            .accessibilityLabel("时间小蛇")
            .accessibilityValue(snakeValue)
            .help("查看时间小蛇")
    }
    private var snakeValue: String {
        guard plugins.installed.contains("hissory") else { return "未安装，点击打开插件设置" }
        guard let hissory else { return "正在加载" }
        if hissory.isLoading { return "正在加载" }
        if hissory.storageError != nil { return "记录暂不可用" }
        return ClockSnakeReadout.text(total: hissory.total) + "，" + (hissory.idle ? "打盹" : hissory.current)
    }
    private func toggleSound() { AppleMusicStore.shared.toggleClockSound(model) }
    private func openFlight() {
        if plugins.installed.contains("flight") { FlightWindowController.shared.toggle(model: model) }
        else { (NSApp.delegate as? AppDelegate)?.showFlightFromMenu() }
    }
    private func openSnake() { (NSApp.delegate as? AppDelegate)?.toggleHissoryRecords() }
    private func showCompanion() { NotchPreferences.shared.enabled = true }

}

struct ClockToolButtonStyle: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.white.opacity(filled ? (configuration.isPressed ? 0.16 : 0.055) : 0), in: RoundedRectangle(cornerRadius: 7))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
