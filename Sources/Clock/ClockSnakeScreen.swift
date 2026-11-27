import SwiftUI

/// The time snake shows cumulative app use for the current day.
enum ClockSnakeReadout {
    @MainActor static func total(_ tracker: HissoryTracker, at date: Date = Date()) -> TimeInterval {
        tracker.sessions(on: date).reduce(0) { $0 + $1.duration }
    }

    static func text(total: TimeInterval) -> String {
        let minutes = Int(max(0, total) / 60)
        return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }
}

/// Snake face of the clock's left screen. It reads the companion's tracker, so
/// the two never disagree and no second sampler is created.
struct ClockSnakeDisplay: View {
    var tracker: HissoryTracker?
    let installed: Bool
    var scale: CGFloat = 1
    /// False while the rotation holds this face off-screen; the snake stops drawing.
    var animating: Bool = true
    /// Inside the rotating screen the host owns the recessed bezel.
    var chrome = false
    var body: some View {
        Group {
            if installed, let tracker {
                ClockSnakeLive(tracker: tracker, scale: scale, animating: animating, chrome: chrome)
            } else {
                ClockSnakeFace(scale: scale, readout: nil, caption: installed ? L("正在加载") : L("点击安装"),
                    live: false, animating: false, chrome: chrome)
            }
        }
    }
}

private struct ClockSnakeLive: View {
    @ObservedObject var tracker: HissoryTracker
    var scale: CGFloat
    var animating: Bool
    var chrome: Bool
    var body: some View {
        let ready = !tracker.isLoading && tracker.storageError == nil
        ClockSnakeFace(scale: scale,
            readout: ready ? ClockSnakeReadout.text(total: ClockSnakeReadout.total(tracker)) : nil,
            caption: tracker.isLoading ? L("正在加载") : tracker.storageError != nil ? L("暂不可用") : L("今日"),
            live: true, animating: animating, chrome: chrome)
            .help(ready ? (tracker.idle ? L("小蛇在打盹") : tracker.current) : L("点击查看时间小蛇"))
    }
}

/// The snake gets its own stage, with one line for today’s total below it.
private struct ClockSnakeFace: View {
    @Environment(\.clockInstrumentStyle) private var style
    var scale: CGFloat
    var readout: String?
    var caption: String
    var live: Bool
    var animating: Bool
    var chrome: Bool
    private var phosphor: Color { Color(hex: style.flightInk) }
    var body: some View {
        VStack(spacing: 3 * scale) {
            Group {
                if live {
                    if animating {
                        HissoryEfficientSnake(color: phosphor, accent: phosphor.opacity(0.7), scale: 1, wideLoop: true)
                    } else {
                        // Parked face: same slot, no layer loop until it is on screen.
                        Color.clear
                    }
                } else {
                    Image(systemName: "clock.arrow.circlepath").font(.system(size: 15 * scale)).opacity(0.45)
                }
            }.frame(width: 60 * scale, height: 34 * scale)
                .accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: 3 * scale) {
                Text(caption).font(style.font(size: (readout == nil ? 9 : 8) * scale)).opacity(0.75)
                    .fixedSize()
                if let readout {
                    Text(readout).font(style.font(size: 13 * scale)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
            }.frame(maxWidth: .infinity)
        }.padding(3 * scale)
            .frame(width: ClockInstrumentLayout.screenSide - 4, height: ClockInstrumentLayout.screenSide - 4)
            .foregroundStyle(phosphor)
            .background { if chrome { LinearGradient(colors: style.colors(style.flightGlass), startPoint: .topLeading, endPoint: .bottomTrailing) } }
            .modifier(ClockScreenChrome(enabled: chrome, radius: 5 * scale))
    }
}
