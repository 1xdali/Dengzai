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

/// Fixed-size digital time display. Both desktop and companion show hours/minutes.
///
/// Readout, final-ten-second anticipation and event flashes use the same instrument palette.
final class ClockFlashState: ObservableObject {
    @Published var opacity: Double = 0
    @Published var gradient = LinearGradient(colors: [Color(hex: 0x2EC4B6), Color(hex: 0x00F5D4)], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct ClockView: View {
    private var instrumentStyle: ClockInstrumentStyle { model.theme.instrument }
    var showsBorder = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var model: ClockModel
    @ObservedObject private var flights = FlightStore.shared
    private var reminder: String? { flights.scheduled ? flights.actionText : (model.postureDue ? model.postureReminderText : nil) }
    private var flightTime: String { hourMinute }
    private func clickTime() {
        if let action = flights.actionText {
            flights.advance()
            model.celebrate(action == "起来活动" || action == L("起来活动") ? L("动一动，松一松") : L("本轮完成，继续加油 ✓"), at: Date())
        }
        else if !flights.scheduled && model.postureDue { model.togglePosture() }
        else { model.use24Hour.toggle() }
    }

    @StateObject private var flashState = ClockFlashState()

    private func wash(_ colors: [UInt]) -> LinearGradient {
        LinearGradient(colors: instrumentStyle.colors(colors), startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    private var themeGlow: Color { Color(hex: instrumentStyle.screenHighlight) }

    private static let hourMinute12 = makeFormatter("h:mm")
    private static let hourMinute24 = makeFormatter("H:mm")
    private static let periodFormatter = makeFormatter("a")

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }

    private let scale: CGFloat = 1

    /// 0 until :50, then ramps 0.1 → 1.0 across the final ten seconds.
    private var anticipation: Double {
        ClockAnticipation.fraction(at: model.date)
    }

    private var glowColor: Color {
        anticipation > 0 ? Color(hex: instrumentStyle.countdownInk) : themeGlow
    }

    private var minute: Int { Calendar.current.component(.minute, from: model.date) }
    private var hourMinute: String { (model.use24Hour ? Self.hourMinute24 : Self.hourMinute12).string(from: model.date) }
    private var period: String { Self.periodFormatter.string(from: model.date) }
    private var formatSwitchHelp: String { model.use24Hour ? L("点击切换为 12 小时制") : L("点击切换为 24 小时制") }

    var body: some View { normalCard }

    private var periodFont: Font {
        instrumentStyle.font(size: 9 * scale)
    }
    @ViewBuilder private var secondaryTimeReadout: some View {
        if instrumentStyle.isPixel { PixelClockText(text: period, pixel: 1.5).foregroundStyle(themeGlow) }
        else { Text(period).font(periodFont).foregroundStyle(themeGlow) }
    }
    private var timeReadout: some View {
        Button(action: clickTime) {
            ZStack {
                HStack(alignment:.center,spacing:4*scale) {
                    ClockTimeText(text: flightTime, style: instrumentStyle, size: instrumentStyle.timeSize * scale)
                        .foregroundStyle(Color(hex: anticipation > 0 ? instrumentStyle.countdownInk : instrumentStyle.screenInk))
                        .shadow(color:glowColor.opacity(instrumentStyle.glowOpacity),radius:instrumentStyle.glowRadius*scale)
                    if !model.use24Hour { secondaryTimeReadout }
                }.opacity(reminder == nil ? 1 : 0)
                if let reminder {
                    Text(reminder)
                        .font(instrumentStyle.timeFont(size: 22 * scale))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(themeGlow)
                }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(reminder ?? LF("当前时间 %@", hourMinute))
            .accessibilityHint(clockReadoutHelp)
    }
    private var clockReadoutHelp: String {
        if flights.scheduled { return LF("%@；当前时间 %@；剩余 %@", flights.actionText != nil ? flights.clockHelp : formatSwitchHelp, hourMinute, flights.countdown) }
        return reminder != nil ? L("点击切换工作／活动状态") : formatSwitchHelp
    }
    private var normalCard: some View {
        let screenRadius = model.theme.mainScreenRadius
        let shape = RoundedRectangle(cornerRadius: screenRadius, style: .continuous)

        return timeReadout
        .frame(width: ClockInstrumentLayout.mainWidth - 4, height: ClockInstrumentLayout.screenSide - 4)
        .clockPointerAction(clickTime)
        // Order matters: warm wash sits in front of the base, behind the text.
        .background {
            shape.fill(wash(instrumentStyle.countdownWash)).opacity(anticipation * model.intensity.scale)
                .animation(.easeInOut(duration: 0.3), value: anticipation)
        }
        .background(model.theme.mainScreenFill, in: shape)              // themed base
        .overlay(shape.fill(flashState.gradient).opacity(flashState.opacity).allowsHitTesting(false))       // burst flash
        .modifier(ClockRecessedScreen(radius: screenRadius, showsBorder: showsBorder))
        .onChange(of: model.theme.id) { _ in
            flashState.opacity = 0
            flashState.gradient = wash(instrumentStyle.minuteFlash)
        }
        // Calm Mode suppresses alarm bursts while retaining the warm wash.
        .onChange(of: model.minuteTick) { _ in
            if !model.calmMode && !reduceMotion { flash(wash(instrumentStyle.minuteFlash), peak: 0.9 * model.intensity.scale, duration: 0.8) }
        }
        .onChange(of: model.hourTick) { _ in
            if !model.calmMode && !reduceMotion { flash(wash(instrumentStyle.hourFlash), peak: 0.95 * model.intensity.scale, duration: 1.4) }
        }
        .onChange(of: model.nudgeTick) { _ in
            if !model.calmMode && !reduceMotion { nudge(peak: 0.95 * model.intensity.scale) }
        }

    }

    /// Interval-nudge blink: pulse the whole card several times so a scheduled
    /// time-check is impossible to miss. Even repeat count settles back at 0.
    private func nudge(peak: Double) {
        guard !reduceMotion else { return }
        flashState.gradient = wash(instrumentStyle.nudgeFlash)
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

extension ClockTheme {
    var mainScreenRadius: CGFloat { isPhosphor ? 8 : instrument.isSilicone ? 9 : 7 }
    var mainScreenFill: LinearGradient {
        let colors = instrument.isPaper ? instrument.flightGlass : [baseTop, baseBottom]
        return LinearGradient(colors: instrument.colors(colors), startPoint: .topLeading, endPoint: .bottomTrailing)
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
