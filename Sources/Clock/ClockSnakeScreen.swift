import SwiftUI

/// Today's usage as the clock screen shows it, in the same shape as the flight
/// readout ("1h 5m" / "47m") so rotation never changes the line's rhythm.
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
    var scale: CGFloat = 1
    /// False while the rotation holds this face off-screen; the snake stops drawing.
    var animating: Bool = true
    /// Inside the rotating screen the host owns the recessed bezel.
    var chrome = false
    var body: some View {
        Group {
            if let tracker { ClockSnakeLive(tracker: tracker, scale: scale, animating: animating, chrome: chrome) }
            else { ClockSnakeFace(scale: scale, status: "未安装", readout: "—", detail: "点击安装", live: false, animating: false, chrome: chrome) }
        }
    }
}

private struct ClockSnakeLive: View {
    @ObservedObject var tracker: HissoryTracker
    @ObservedObject private var plugins = PluginManager.shared
    var scale: CGFloat
    var animating: Bool
    var chrome: Bool
    var body: some View {
        let installed = plugins.installed.contains("hissory")
        let ready = installed && !tracker.isLoading && tracker.storageError == nil
        ClockSnakeFace(scale: scale,
            status: !installed ? "未安装" : tracker.isLoading ? "读取中" : tracker.storageError != nil ? "暂不可用" : tracker.idle ? "打盹" : "使用中",
            readout: ready ? ClockSnakeReadout.text(total: ClockSnakeReadout.total(tracker)) : "—",
            detail: !installed ? "点击安装" : tracker.isLoading ? "正在加载" : tracker.storageError != nil ? "点击查看" : tracker.current,
            live: installed, animating: animating, chrome: chrome)
    }
}

/// Pure drawing; the data above decides each line, this shape matches the flight screen.
private struct ClockSnakeFace: View {
    @Environment(\.clockInstrumentStyle) private var style
    var scale: CGFloat
    var status: String
    var readout: String
    var detail: String
    var live: Bool
    var animating: Bool
    var chrome: Bool
    private var phosphor: Color { Color(hex: style.flightInk) }
    var body: some View {
        VStack(spacing: 1 * scale) {
            Text(status).font(style.font(size: 8 * scale)).lineLimit(1)
                .frame(maxWidth: .infinity)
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
            }.frame(width: 60 * scale, height: 28 * scale)
            Text(readout).font(style.font(size: 11 * scale))
                .lineLimit(1).minimumScaleFactor(0.65).monospacedDigit()
            Text(detail).font(style.font(size: 7 * scale))
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }.padding(3 * scale)
            .frame(width: ClockInstrumentLayout.screenSide - 4, height: ClockInstrumentLayout.screenSide - 4)
            .foregroundStyle(phosphor)
            .background { if chrome { LinearGradient(colors: style.colors(style.flightGlass), startPoint: .topLeading, endPoint: .bottomTrailing) } }
            .modifier(ClockScreenChrome(enabled: chrome, radius: 5 * scale))
    }
}
