import SwiftUI
final class ClockFlashState: ObservableObject {
    @Published var opacity: Double = 0
    @Published var gradient = LinearGradient(colors: [Color(hex: 0x2EC4B6), Color(hex: 0x00F5D4)], startPoint: .topLeading, endPoint: .bottomTrailing)
    private var nudgeWork: DispatchWorkItem?
    func cancelNudge() { nudgeWork?.cancel(); nudgeWork = nil }
    func scheduleNudgeReset(after delay: TimeInterval) {
        cancelNudge()
        let work = DispatchWorkItem { [weak self] in self?.opacity = 0; self?.nudgeWork = nil }
        nudgeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
    deinit { nudgeWork?.cancel() }
}
struct ClockView: View { private var instrumentStyle: ClockInstrumentStyle { model.theme.instrument }
    var showsBorder = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var model: ClockModel
    private var reminder: String? { model.postureDue ? model.postureReminderText : nil }
    private var flightTime: String { hourMinute }
    private func clickTime() { if model.postureDue { model.togglePosture() } else { model.use24Hour.toggle() } }
    @StateObject private var flashState = ClockFlashState()
    @State private var hoveringTime = false
    private func wash(_ colors: [UInt]) -> LinearGradient { LinearGradient(colors: instrumentStyle.colors(colors), startPoint: .topLeading, endPoint: .bottomTrailing) }
    private var themeGlow: Color { Color(hex: instrumentStyle.screenHighlight) }
    private static let hourMinute12 = makeFormatter("h:mm")
    private static let hourMinute24 = makeFormatter("H:mm")
    private static let periodFormatter = makeFormatter("a")
    private static func makeFormatter(_ format: String) -> DateFormatter { let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f }
    private let scale: CGFloat = 1
    @State private var anticipation = 0.0
    private var glowColor: Color { anticipation > 0 ? Color(hex: instrumentStyle.countdownInk) : themeGlow }
    private var hourMinute: String { (model.use24Hour ? Self.hourMinute24 : Self.hourMinute12).string(from: model.date) }
    private var period: String { Self.periodFormatter.string(from: model.date) }
    private var formatSwitchHelp: String { model.use24Hour ? L("点击切换为 12 小时制") : L("点击切换为 24 小时制") }
    var body: some View { normalCard.onReceive(model.clockAnticipation) { anticipation = $0 } }
    private var periodFont: Font { instrumentStyle.font(size: 9 * scale) }
    @ViewBuilder private var secondaryTimeReadout: some View { if instrumentStyle.isPixel { PixelClockText(text: period, pixel: 1.5).foregroundStyle(themeGlow) } else { Text(period).font(periodFont).foregroundStyle(themeGlow) } }
    private var timeReadout: some View { Button(action: clickTime) { ZStack { HStack(alignment:.center,spacing:4*scale) { ClockTimeText(text: flightTime, style: instrumentStyle, size: instrumentStyle.timeSize * scale)
                        .foregroundStyle(Color(hex: anticipation > 0 ? instrumentStyle.countdownInk : instrumentStyle.screenInk)).shadow(color:glowColor.opacity(instrumentStyle.glowOpacity),radius:instrumentStyle.glowRadius*scale)
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.86), value: flightTime)
                    if !model.use24Hour { secondaryTimeReadout.transition(.opacity) }
                }.opacity(reminder == nil ? 1 : 0)
                if let reminder { Text(reminder).font(instrumentStyle.timeFont(size: 22 * scale)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(themeGlow) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottomTrailing) {
                if reminder == nil && hoveringTime {
                    Text(model.use24Hour ? "24H" : "12H")
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(hex: instrumentStyle.screenInk).opacity(0.68))
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1.5)
                        .background(Color(hex: instrumentStyle.screenInk).opacity(0.10), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                        .padding(.trailing, 5)
                        .padding(.bottom, 4)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovering in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { hoveringTime = hovering }
        }.accessibilityLabel(reminder ?? LF("当前时间 %@", hourMinute)).accessibilityHint(clockReadoutHelp) }
    private var clockReadoutHelp: String { reminder != nil ? L("点击切换工作／活动状态") : formatSwitchHelp }
    private var normalCard: some View { let screenRadius = model.theme.mainScreenRadius
        let shape = RoundedRectangle(cornerRadius: screenRadius, style: .continuous)
        return timeReadout.frame(width: ClockInstrumentLayout.mainWidth - 4, height: ClockInstrumentLayout.screenSide - 4).clockPointerAction(clickTime).background {
            shape.fill(wash(instrumentStyle.countdownWash)).opacity(anticipation * model.intensity.scale).animation(.easeInOut(duration: 0.3), value: anticipation)
        }.background(model.theme.mainScreenFill, in: shape).overlay(shape.fill(flashState.gradient).opacity(flashState.opacity).allowsHitTesting(false))
        .modifier(ClockRecessedScreen(radius: screenRadius, showsBorder: showsBorder)).onChange(of: model.theme.id) { _ in
            flashState.cancelNudge()
            flashState.opacity = 0
            flashState.gradient = wash(instrumentStyle.minuteFlash)
        }.onChange(of: model.minuteTick) { _ in
            if !model.calmMode && !reduceMotion { flash(wash(instrumentStyle.minuteFlash), peak: 0.9 * model.intensity.scale, duration: 0.8) }
        }.onChange(of: model.hourTick) { _ in
            if !model.calmMode && !reduceMotion { flash(wash(instrumentStyle.hourFlash), peak: 0.95 * model.intensity.scale, duration: 1.4) }
        }.onChange(of: model.nudgeTick) { _ in
            if !model.calmMode && !reduceMotion { nudge(peak: 0.95 * model.intensity.scale) } } }
    private func nudge(peak: Double) { guard !reduceMotion else { return }
        flashState.cancelNudge()
        flashState.gradient = wash(instrumentStyle.nudgeFlash)
        flashState.opacity = 0
        withAnimation(.easeInOut(duration: 0.22).repeatCount(6, autoreverses: true)) { flashState.opacity = peak }
        flashState.scheduleNudgeReset(after: 1.4) }
    private func flash(_ gradient: LinearGradient, peak: Double, duration: Double) { flashState.cancelNudge()
        flashState.gradient = gradient
        flashState.opacity = peak
        withAnimation(.easeOut(duration: duration)) { flashState.opacity = 0 } } }
extension ClockTheme { var mainScreenRadius: CGFloat { isPhosphor ? 8 : instrument.isSilicone ? 9 : 7 }
    var mainScreenFill: LinearGradient { let colors = instrument.isPaper ? instrument.flightGlass : [baseTop, baseBottom]
        return LinearGradient(colors: instrument.colors(colors), startPoint: .topLeading, endPoint: .bottomTrailing) } }
enum ClockAnticipation { static let glowRed = Color(hex: 0xFF1744)
    static let gradient = LinearGradient(colors: [Color(hex: 0xFF9F1C), Color(hex: 0xE71D36)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static func fraction(at date: Date) -> Double { let second = Calendar.current.component(.second, from: date)
        return second >= 50 ? Double(second - 49) / 10 : 0 } }
