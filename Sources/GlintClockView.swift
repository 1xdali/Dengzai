import SwiftUI

extension Color {
    /// Build a color from a 0xRRGGBB literal.
    init(hex: UInt) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

/// The floating clock face: big `H:MM` on top, smaller `SS` + `AM`/`PM` below.
///
/// High-contrast, high-saturation states so a time change grabs the eye:
///  - Normal: deep indigo card, white digits with a cyan glow.
///  - Seconds 50–59: a warm amber→red wash fades in and the glow reddens.
///  - Minute change: a teal/cyan burst flash.
///  - Hour change: a bigger, longer orange→magenta burst.
final class ClockFlashState: ObservableObject {
    @Published var opacity: Double = 0
    @Published var gradient = LinearGradient(colors: [Color(hex: 0x2EC4B6), Color(hex: 0x00F5D4)], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct ClockView: View {
    var header = AnyView(EmptyView())
    var footer = AnyView(EmptyView())
    var showsBorder = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var model: ClockModel
    @ObservedObject private var flights = FlightStore.shared
    @State private var flightShowsWallClock = false
    private var reminder: String? { flights.scheduled ? flights.actionText : (model.postureDue ? model.postureReminderText : nil) }
    private var flightTime: String { flights.scheduled && !flightShowsWallClock ? flights.countdown : hourMinute }
    private func clickTime() {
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

    @StateObject private var flashState = ClockFlashState()

    // Palette
    private static let minuteFlash = LinearGradient(
        colors: [Color(hex: 0x2EC4B6), Color(hex: 0x00F5D4)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    private static let hourFlash = LinearGradient(
        colors: [Color(hex: 0xFB5607), Color(hex: 0xFF006E)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    private static let nudgeFlash = LinearGradient(
        colors: [Color(hex: 0x7B2FF7), Color(hex: 0x00F5D4)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    // Theme-driven palette.
    private var themeBase: LinearGradient {
        LinearGradient(colors: [Color(hex: model.theme.baseTop), Color(hex: model.theme.baseBottom)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    private var phosphorFlash: LinearGradient { LinearGradient(colors: [Color(hex: 0x46F08A), Color(hex: 0xA6FFBC)], startPoint: .topLeading, endPoint: .bottomTrailing) }
    private var themeGlow: Color { Color(hex: model.theme.glow) }

    private static let hourMinute12 = makeFormatter("h:mm")
    private static let hourMinute24 = makeFormatter("H:mm")
    private static let secondsFormatter = makeFormatter("ss")
    private static let periodFormatter = makeFormatter("a")

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }

    private var second: Int { Calendar.current.component(.second, from: model.date) }
    private var scale: CGFloat { CGFloat(model.size.scale) }
    private var sectionGap: CGFloat { 12 * scale }

    /// 0 until :50, then ramps 0.1 → 1.0 across the final ten seconds.
    private var anticipation: Double {
        ClockAnticipation.fraction(at: model.date)
    }

    private var glowColor: Color {
        anticipation > 0 ? (model.theme.isPhosphor ? Color(hex: 0x5DFF8A) : ClockAnticipation.glowRed) : themeGlow
    }

    private var minute: Int { Calendar.current.component(.minute, from: model.date) }
    private var hourMinute: String { (model.use24Hour ? Self.hourMinute24 : Self.hourMinute12).string(from: model.date) }
    private var period: String { Self.periodFormatter.string(from: model.date) }
    private var formatSwitchHelp: String { model.use24Hour ? "点击切换为 12 小时制" : "点击切换为 24 小时制" }

    private var depletionActive: Bool { model.showsTimeProgress }
    private var depletionColor: Color { themeGlow }

    var body: some View { normalCard }

    private var showsSeconds: Bool { model.numberVisibility == .full }
    private var periodFont: Font {
        .system(size: 12 * scale, weight: .bold, design: model.fontStyle == .digital ? .monospaced : .rounded)
    }
    private var secondaryTimeReadout: some View {
        VStack(alignment: .leading, spacing: 1 * scale) {
            if showsSeconds {
                ClockDigits(text: Self.secondsFormatter.string(from: model.date), size: 20 * scale, style: model.fontStyle, alignsVisibleLeading: true, terminal: model.theme.isPhosphor)
            }
            if !model.use24Hour { Text(period).font(periodFont) }
        }
        .foregroundStyle(anticipation > 0 ? (model.theme.isPhosphor ? Color(hex: 0xA6FFBC) : .white) : themeGlow)
    }
    private var timeReadout: some View {
        Button { ClockClick.perform { clickTime() } } label: {
            ZStack {
                HStack(alignment:.center,spacing:8*scale) {
                    ClockDigits(text:flightTime,size:48*scale,style:model.fontStyle,terminal:model.theme.isPhosphor)
                        .foregroundStyle(model.theme.isPhosphor ? themeGlow : .white)
                        .shadow(color:glowColor.opacity(0.9),radius:6*scale)
                    if (!flights.scheduled || flightShowsWallClock) && (showsSeconds || !model.use24Hour) { secondaryTimeReadout }
                }.opacity(reminder == nil ? 1 : 0)
                if let reminder {
                    Text(reminder).font(.system(size:26*scale,weight:.bold,design:.rounded))
                        .foregroundStyle(themeGlow).lineLimit(1).minimumScaleFactor(0.6)
                }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
            .help(clockReadoutHelp)
            .accessibilityLabel(reminder ?? (flights.scheduled ? "航班剩余 " + flights.countdown : "当前时间 " + hourMinute + "，" + formatSwitchHelp))
    }
    private var clockReadoutHelp: String {
        if flights.scheduled { return flights.clockHelp + "；当前时间 " + hourMinute + "；剩余 " + flights.countdown }
        return reminder != nil ? "点击切换工作／活动状态" : formatSwitchHelp
    }
    @ViewBuilder private var postureReminderOverlay: some View {
        if let reminder {
            Button(reminder) { clickTime() }.buttonStyle(.plain)
                .font(.system(size: 26 * scale, weight: .bold, design: .rounded))
                .foregroundStyle(themeGlow).lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
    private var dialCurrentTime: some View {
        Button { ClockClick.perform { clickTime() } } label: {
            Text(flights.scheduled ? flightTime : model.use24Hour ? hourMinute : hourMinute + " " + period)
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                .padding(.vertical, 3).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("当前时间，" + formatSwitchHelp)
    }

    private var flightDialFraction: Double {
        guard flights.scheduled, let cycle = flights.ledger.cycle else { return model.dialFraction }
        let goal = flights.resting ? cycle.restGoal : cycle.workGoal
        let elapsed = flights.resting ? cycle.restSeconds : cycle.workSeconds
        return max(0,min(1,1-elapsed/max(1,goal)))
    }
    private var normalCard: some View {
        let shape = RoundedRectangle(cornerRadius: model.theme.isPhosphor ? 0 : 20, style: .continuous)

        return VStack(spacing: 0) {
            header
            if model.timeTimerMode {
                VStack(spacing: 6) {
                    TimeTimerFace(fraction: flightDialFraction, size: 190 * scale, accent: themeGlow, appearance: model.dialAppearance)
                        .opacity(reminder != nil ? 0 : 1)
                        .overlay { postureReminderOverlay }
                    HStack(spacing: 5) {
                        Text(flights.scheduled ? flights.title : model.progressTitle)
                        Text(flights.scheduled ? flights.countdown : model.progressText).monospacedDigit()
                    }.font(.system(size: 12, weight: .medium)).foregroundStyle(themeGlow)
                    HStack(spacing: 8) {
                        dialCurrentTime.opacity(reminder != nil ? 0 : 1)
                        if model.stopwatchActive {
                            Label { StopwatchReadout(model: model) } icon: { Image(systemName: model.stopwatchRunning ? "stopwatch" : "pause.fill") }
                                .font(.system(size: 11)).monospacedDigit().foregroundStyle(themeGlow)
                        }
                    }.frame(height: 20)
                }.padding(.horizontal, 12).padding(.vertical, sectionGap)
            } else {
                HStack(alignment: .top, spacing: 12 * scale) {
                    timeReadout
                    if depletionActive && model.depletionStyle == .disk {
                        TimerDisk(fraction: model.progressFraction, color: depletionColor, diameter: max(40, 44 * scale))
                            .overlay {
                                Text(model.progressText)
                                    .font(.system(size: max(8.5, 9 * scale), weight: .semibold, design: .monospaced))
                                    .foregroundStyle(model.theme.isPhosphor ? (anticipation > 0 ? Color(hex: 0xA6FFBC) : themeGlow) : .white)
                                    .padding(.horizontal, 4).padding(.vertical, 2)
                                    .background(Color(hex: model.theme.baseBottom).opacity(0.95), in: Capsule())
                                    .accessibilityHidden(true)
                            }
                            .padding(.top, max(0, (48 * scale * 1.2 - max(40, 44 * scale)) / 2))
                            .accessibilityLabel(model.progressTitle + " " + model.progressText)

                    }
                }
                .padding(.horizontal, 20 * scale)
                .padding(.vertical, sectionGap)
                .overlay(alignment: .bottom) {
                    if model.focusActive || model.stopwatchActive || model.showsTimeProgress {
                        ClockActivityStrip(model: model)
                            .padding(.horizontal, 20 * scale).offset(y: -1)
                    }
                }
            }
            footer
                .foregroundStyle(anticipation > 0 ? (model.theme.isPhosphor ? Color(hex: 0xA6FFBC) : .white) : themeGlow)
        }
        .fixedSize()
        // Order matters: warm wash sits in front of the base, behind the text.
        .background {
            shape.fill(model.theme.isPhosphor ? phosphorFlash : ClockAnticipation.gradient).opacity(anticipation * model.intensity.scale)
                .animation(.easeInOut(duration: 0.3), value: anticipation)
        }
        .overlay { if model.theme.isPhosphor { PhosphorScreenTexture().allowsHitTesting(false) } }
        .background(themeBase, in: shape)                               // themed base
        .overlay(shape.fill(flashState.gradient).opacity(flashState.opacity).allowsHitTesting(false))       // burst flash
        .overlay(
            shape.strokeBorder(glowColor.opacity(0.4 + anticipation * 0.6),
                               lineWidth: 1.5).opacity(showsBorder ? 1 : 0).allowsHitTesting(false)
        )
        .overlay {
            if showsBorder && depletionActive && model.depletionStyle == .ring {
                TimerRing(fraction: model.progressFraction, color: depletionColor,
                          lineWidth: 3 * scale, cornerRadius: 20)
                    .allowsHitTesting(false)
            }
        }
        // Calm Mode suppresses the alarm bursts — depletion + wash carry the cue.
        .onChange(of: model.minuteTick) { _ in
            if !model.calmMode && !reduceMotion { flash(model.theme.isPhosphor ? phosphorFlash : Self.minuteFlash, peak: 0.9 * model.intensity.scale, duration: 0.8) }
        }
        .onChange(of: model.hourTick) { _ in
            if !model.calmMode && !reduceMotion { flash(model.theme.isPhosphor ? phosphorFlash : Self.hourFlash, peak: 0.95 * model.intensity.scale, duration: 1.4) }
        }
        .onChange(of: model.nudgeTick) { _ in
            if !model.calmMode && !reduceMotion { nudge(peak: 0.95 * model.intensity.scale) }
        }
        .onChange(of: model.focusEndedTick) { _ in
            nudge(peak: model.calmMode ? 0.4 : max(0.85, model.intensity.scale))
        }

    }

    /// Interval-nudge blink: pulse the whole card several times so a scheduled
    /// time-check is impossible to miss. Even repeat count settles back at 0.
    private func nudge(peak: Double) {
        guard !reduceMotion else { return }
        flashState.gradient = model.theme.isPhosphor ? phosphorFlash : Self.nudgeFlash
        flashState.opacity = 0
        withAnimation(.easeInOut(duration: 0.22).repeatCount(6, autoreverses: true)) {
            flashState.opacity = peak
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { flashState.opacity = 0 }
    }

    /// Snap the flash overlay to full color, then fade it back to transparent.
    private func flash(_ gradient: LinearGradient, peak: Double, duration: Double) {
        flashState.gradient = gradient
        flashState.opacity = peak
        withAnimation(.easeOut(duration: duration)) {
            flashState.opacity = 0
        }
    }
}


/// The card and highlighted editing control share the exact warm-wash policy.
enum ClockAnticipation {
    static let glowRed = Color(hex: 0xFF1744)
    static let gradient = LinearGradient(colors: [Color(hex: 0xFF9F1C), Color(hex: 0xE71D36)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static func fraction(at date: Date) -> Double {
        let second = Calendar.current.component(.second, from: date)
        return second >= 50 ? Double(second - 49) / 10 : 0
    }
}
