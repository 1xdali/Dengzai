import SwiftUI

/// A non-layout overlay in the existing lower clock padding; no empty reserved row.
struct ClockActivityStrip: View {
    @ObservedObject var model: ClockModel
    private var accent: Color { Color(hex: model.theme.glow) }
    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 10) {
                if model.focusActive {
                    Label { Text(model.focusRemaining) } icon: {
                        AnimatedHourglass(startedAt: model.focusStartedAt, size: 12)
                    }
                        .accessibilityLabel("专注剩余 " + model.focusRemaining)
                }
                if model.stopwatchActive {
                    Label { StopwatchReadout(model: model, size: 10) } icon: { Image(systemName: model.stopwatchRunning ? "stopwatch" : "pause.fill") }
                        .accessibilityLabel("秒表 " + model.stopwatchText)
                }
                if !model.focusActive && !model.stopwatchActive && model.showsTimeProgress {
                    Text(model.progressTitle + " · " + model.progressText)
                }
                if !model.focusActive && !model.stopwatchActive && !model.showsTimeProgress {
                    Text("00:00").hidden()
                }
            }.font(.system(size: 10, weight: .medium, design: .rounded)).monospacedDigit().lineLimit(1)

        }.foregroundStyle(accent).frame(height: 14)
    }
}
