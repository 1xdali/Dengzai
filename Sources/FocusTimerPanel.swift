import SwiftUI

/// The timer has one primary action; selecting a duration only previews it.
struct FocusTimerPanel: View {
    @ObservedObject var model: ClockModel
    let close: () -> Void
    @State private var stopwatch = false
    @State private var minutes = 25
    init(model: ClockModel, close: @escaping () -> Void) {
        _model = ObservedObject(wrappedValue: model)
        self.close = close
        _stopwatch = State(initialValue: !model.focusActive && model.stopwatchActive)
    }
    private let durations = [15, 25, 50, 90]
    private var accent: Color { Color(hex: model.theme.glow) }
    private var ink: Color { Color(hex: model.theme.baseBottom) }
    private var running: Bool { stopwatch ? model.stopwatchRunning : model.focusActive }
    private var time: String {
        if stopwatch { return model.stopwatchActive ? model.stopwatchText : "0:00" }
        return model.focusActive ? model.focusRemaining : "\(minutes):00"
    }
    private var fraction: Double { stopwatch ? 0 : model.focusActive ? model.progressFraction : 1 }
    private var caption: String {
        if stopwatch { return model.stopwatchRunning ? "正在累计" : model.stopwatchActive ? "已暂停" : "从这一刻开始" }
        if let end = model.focusEnd { return "结束于 " + end.formatted(date: .omitted, time: .shortened) }
        return "预计 " + model.date.addingTimeInterval(Double(minutes * 60)).formatted(date: .omitted, time: .shortened) + " 结束"
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                modePicker
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 10)).foregroundStyle(.secondary)
                        .frame(width: 20, height: 24)
                }.buttonStyle(.plain).accessibilityLabel("关闭计时面板").keyboardShortcut(.cancelAction)
            }
            dial
            if !stopwatch && !model.focusActive { durationPicker }
            actions
        }
        .padding(10)
        .frame(width: 228)
        .foregroundStyle(.white.opacity(0.92))
        .background {
            ZStack(alignment: .top) {
                LinearGradient(colors: [Color(hex: model.theme.baseTop), ink], startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [accent.opacity(0.07), .clear], center: .center, startRadius: 30, endRadius: 180)
            }.clipped()
        }
        .preferredColorScheme(.dark)
    }

    private var modePicker: some View {
        HStack(spacing: 3) {
            modeButton("专注", icon: "scope", selected: !stopwatch) { stopwatch = false }
            modeButton("秒表", icon: "stopwatch", selected: stopwatch) { stopwatch = true }
        }
        .padding(3)
        .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
    }
    private func modeButton(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11))
                Text(title).font(.system(size: 12, weight: .medium))
                if title == "专注" && model.focusActive || title == "秒表" && model.stopwatchRunning {
                    Circle().fill(accent).frame(width: 4, height: 4)
                }
            }
            .foregroundStyle(selected ? .white.opacity(0.95) : .white.opacity(0.45))
            .frame(maxWidth: .infinity).frame(height: 25)
            .background(selected ? Color.white.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var dial: some View {
        HStack(spacing: 7) {
            if !stopwatch && model.focusActive {
                AnimatedHourglass(startedAt: model.focusStartedAt, size: 14).foregroundStyle(accent)
            } else { Image(systemName: stopwatch ? "stopwatch" : "scope").foregroundStyle(accent) }
            Text(stopwatch ? "正向计时" : model.focusActive ? "专注剩余" : "专注时长")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if stopwatch { StopwatchReadout(model: model, size: 18) }
            else { Text(time).font(.system(size: 19, weight: .medium, design: .rounded)).monospacedDigit() }
        }.padding(.vertical, 4)
    }

    private var durationPicker: some View {
        HStack(spacing: 6) {
            ForEach(durations, id: \.self) { duration in
                Button { minutes = duration } label: {
                    VStack(spacing: 3) {
                        Text("\(duration)").font(.system(size: 13, weight: .medium, design: .rounded)).monospacedDigit()
                        Text("分钟").font(.system(size: 9))
                    }
                    .foregroundStyle(minutes == duration ? accent : .white.opacity(0.45))
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(minutes == duration ? accent.opacity(0.10) : Color.white.opacity(0.025), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(minutes == duration ? accent.opacity(0.45) : .white.opacity(0.07), lineWidth: 1))
                }.buttonStyle(.plain).accessibilityLabel("专注 \(duration) 分钟")
                    .accessibilityAddTraits(minutes == duration ? .isSelected : [])
            }
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            if !stopwatch && model.focusActive {
                HoldToEndFocus(accent: accent) { model.stopFocus(); close() }
            } else {
            Button {
                if stopwatch { model.toggleStopwatch() }
                else { model.startFocus(minutes: minutes); close() }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: stopwatch && model.stopwatchRunning ? "pause.fill" : "play.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text(stopwatch ? model.stopwatchRunning ? "暂停计时" : model.stopwatchActive ? "继续计时" : "开始计时" : "开始专注")
                        .font(.system(size: 12, weight: .semibold))
                }.foregroundStyle(ink).frame(maxWidth: .infinity).frame(height: 30)
                    .background(accent, in: RoundedRectangle(cornerRadius: 11))
            }.buttonStyle(FocusActionStyle())
            }
            if stopwatch && model.stopwatchActive {
                Button("重置秒表") {
                    model.resetStopwatch()
                }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(.white.opacity(0.4))
            }
        }
    }
}

private struct FocusActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.78 : 1)
    }
}
