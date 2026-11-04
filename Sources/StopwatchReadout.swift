import SwiftUI

enum StopwatchPrecision {
    static func parts(_ elapsed: TimeInterval) -> (main: String, fraction: String) {
        let safe = elapsed.isFinite ? min(3_599_999, max(0, elapsed)) : 0
        let total = Int((safe * 100).rounded(.down))
        let seconds = total / 100, hours = seconds / 3600
        let main = hours > 0 ? String(format: "%d:%02d:%02d", hours, seconds / 60 % 60, seconds % 60)
            : String(format: "%02d:%02d", seconds / 60, seconds % 60)
        return (main, String(format: ".%02d", total % 100))
    }
}

/// Only this readout samples at display cadence; the clock model still ticks once a second.
struct StopwatchReadout: View {
    @ObservedObject var model: ClockModel
    var size: CGFloat = 11
    @StateObject private var visibility = WindowVisibilityState()
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !model.stopwatchRunning || !visibility.visible)) { context in
            let parts = StopwatchPrecision.parts(model.stopwatchElapsed(at: context.date))
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(parts.main)
                Text(parts.fraction).foregroundStyle(.secondary)
            }
            .font(.system(size: size, weight: .medium, design: .monospaced))
            .monospacedDigit().contentTransition(.identity)
        }
        .background(WindowVisibilityReader(state: visibility).allowsHitTesting(false))
        .onDisappear { visibility.setVisible(false) }
        .accessibilityElement(children: .ignore).accessibilityLabel("秒表 " + model.stopwatchText)
    }
}
