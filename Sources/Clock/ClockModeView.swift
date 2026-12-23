import SwiftUI

struct ClockModeView: View {
    @ObservedObject var model: ClockModel
    var showsBorder = true
    var market: MarketStore? = nil
    var flightDisplayOverride: Bool? = nil
    var marketDisplayOverride: Bool? = nil
    var weather: WeatherStore = .shared
    @ObservedObject private var hydrationScheduler = HydrationReminderScheduler.shared
    @ObservedObject private var languageStore = AppLanguageStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveringCabinet = false
    let write: () -> Void
    let settings: () -> Void
    private let scale: CGFloat = 1
    private var instrumentStyle: ClockInstrumentStyle { model.theme.instrument }

    var body: some View {
        let _ = languageStore.effective
        VStack(spacing: ClockInstrumentLayout.rowGap * scale) {
            if model.topTickerMode == .aiUsage && (marketDisplayOverride ?? true) {
                ClockAIUsageMarquee(width: displayWidth - 4, openSettings: settings)
            } else if let market {
                ClockMarketMarquee(store: market, width: displayWidth - 4, enabledOverride: marketDisplayOverride)
            }
            HStack(alignment: .center, spacing: ClockInstrumentLayout.screenGap * scale) {
                if showsLeftScreen {
                    let showingHydration = hydrationScheduler.reminderActive
                    ZStack {
                        if showingHydration {
                            ClockHydrationScreen()
                                .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
                        } else {
                            ClockWeatherScreen(store: weather)
                                .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
                        }
                    }
                    .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86), value: showingHydration)
                    .frame(width: ClockInstrumentLayout.screenSide - 4, height: ClockInstrumentLayout.screenSide - 4)
                    .background(LinearGradient(colors: instrumentStyle.colors(instrumentStyle.flightGlass), startPoint: .topLeading, endPoint: .bottomTrailing))
                    .modifier(ClockScreenChrome(enabled: true, radius: 5 * scale))
                }
                ClockView(showsBorder: showsBorder).environmentObject(model)
            }
            ClockControlDeck(
                muted: model.muted,
                callActive: model.callActive,
                resting: !hoveringCabinet,
                actions: .init(
                    write: write,
                    companion: showCompanion,
                    toggleSound: toggleSound,
                    settings: settings,
                    setSound: { enabled in if enabled != !model.muted { toggleSound() } }
                )
            )
        }
        .frame(width: displayWidth)
        .fixedSize()
        .modifier(ClockCabinet(scale: scale, showsBorder: showsBorder))
        .onHover { hovering in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { hoveringCabinet = hovering }
        }
        .environment(\.clockInstrumentStyle, instrumentStyle)
    }

    private var displayWidth: CGFloat { showsLeftScreen ? ClockInstrumentLayout.contentWidth : ClockInstrumentLayout.mainWidth }
    private var showsLeftScreen: Bool { flightDisplayOverride ?? model.showsFlightDisplay }
    private func toggleSound() { AppleMusicStore.shared.toggleClockSound(model) }
    private func showCompanion() { NotchPreferences.shared.enabled = true }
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
    @ObservedObject private var languageStore = AppLanguageStore.shared
    var muted = false
    var callActive = false
    var resting = false
    var actions: Actions? = nil

    var body: some View {
        let english = languageStore.effective == .english
        HStack(spacing: ClockInstrumentLayout.keyGap) {
            modeKey(L("创作"), label: L("开始创作"), primary: true, action: actions?.write)
            modeKey(english ? "Notch" : L("陪伴"),
                    label: english ? "Switch to Notch" : L("切换到陪伴"),
                    primary: false, action: actions?.companion)
            Spacer(minLength: 4)
            HStack(spacing: ClockInstrumentLayout.controlGap) {
                if let actions {
                    HStack(spacing: 0) {
                        Button(action: actions.toggleSound) { speaker }
                            .buttonStyle(.plain)
                            .clockPointerAction(actions.toggleSound)
                            .accessibilityLabel(muted ? L("开启声音") : L("关闭声音"))
                        ClockSoundSwitch(isOn: !muted, changed: actions.setSound)
                            .frame(width: Self.controlSize, height: Self.controlSize)
                            .clockNativeControl()
                    }.accessibilityHint(callActive ? L("通话中暂时静音") : L("向右开启声音，向左关闭"))
                    Button(action: actions.settings) { gear }
                        .buttonStyle(ClockRecessedKeyStyle())
                        .clockPointerAction(actions.settings)
                        .accessibilityLabel(L("时钟设置"))
                } else {
                    HStack(spacing: 0) {
                        speaker
                        ClockSoundSwitchArtwork(isOn: !muted).frame(width: Self.controlSize, height: Self.controlSize)
                    }
                    gear.modifier(ClockRecessedKeyFace())
                }
            }
        }
        .foregroundStyle(Color(hex: style.ink))
        .opacity(actions != nil && resting ? 0.72 : 1)
    }

    private func modeKey(_ caption: String, label: String, primary: Bool, action: (() -> Void)?) -> some View {
        let face = Color.clear.frame(width: (ClockInstrumentLayout.screenSide - ClockInstrumentLayout.keyGap) / 2, height: Self.keyHeight)
        return VStack(spacing: Self.captionGap) {
            if let action {
                Button(action: action) { face }
                    .buttonStyle(ClockCapsuleKeyStyle(primary: primary))
                    .clockPointerAction(action)
                    .accessibilityLabel(label)
            } else {
                face.modifier(ClockCapsuleKeyFace(primary: primary))
            }
            ClockEngravedText(text: caption).accessibilityHidden(true)
        }
    }

    private var speaker: some View { ClockEngravedIcon(name: muted ? "speaker-slash" : "speaker-high", size: 12).frame(width: 12, height: Self.controlSize).contentShape(Rectangle()) }
    private var gear: some View { ClockEngravedIcon(name: "gear", size: 13).frame(width: Self.controlSize, height: Self.controlSize) }
}
