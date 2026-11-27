import SwiftUI

struct ClockWeatherScreen: View {
    @ObservedObject var store: WeatherStore
    let settings: () -> Void
    @StateObject private var visibility = WindowVisibilityState()
    @Environment(\.clockInstrumentStyle) private var style

    private var cityToRefresh: WeatherCity? { visibility.visible && store.networkAllowed ? store.city : nil }
    private var reading: WeatherReading? { store.networkAllowed ? store.reading : nil }
    private var temperature: String { reading.map { "\(Int($0.temperature.rounded()))°" } ?? "—" }
    private var symbol: String { reading?.condition.symbol ?? "cloud.sun" }
    private var usesPixels: Bool { style.isPixel || style.isCRT }
    private var detail: String {
        if !store.networkAllowed { return L("联网已关闭") }
        if store.city == nil { return L("选择城市") }
        if store.failed { return reading == nil ? L("暂不可用") : L("更新延迟") }
        return reading?.condition.title ?? L("正在更新")
    }

    private var description: String {
        [store.city?.name, reading.map { LF("%d 摄氏度", Int($0.temperature.rounded())) }, detail]
            .compactMap { $0 }.joined(separator: "，")
    }

    var body: some View {
        Button(action: settings) {
            VStack(spacing: 6) {
                HStack(spacing: usesPixels ? 3 : 4) {
                    if usesPixels {
                        PixelWeatherIcon(symbol: symbol).frame(width: 21, height: 19)
                        PixelClockText(text: temperature, pixel: temperature.count > 3 ? 1.5 : 2)
                    } else {
                        Image(systemName: style.isBlueprint ? symbol.replacingOccurrences(of: ".fill", with: "") : symbol)
                            .font(.system(size: 16, weight: style.isBlueprint ? .light : .medium))
                        Text(temperature).font(style.timeFont(size: 20)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }.opacity(reading == nil ? 0.65 : 1)
                HStack(spacing: 3) {
                    if store.failed, reading != nil {
                        Image(systemName: "clock.arrow.circlepath").font(.system(size: 8))
                    }
                    caption(reading == nil ? detail : store.city?.name ?? L("天气"), size: 9)
                }.opacity(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 4).contentShape(Rectangle())
            .foregroundStyle(Color(hex: style.flightInk))
        }
        .buttonStyle(.plain).clockPointerAction(settings)
        .accessibilityLabel(L("天气"))
        .accessibilityValue(description)
        .help(description)
        .accessibilityHint(L("打开时钟设置"))
        .background(WindowVisibilityReader(state: visibility))
        .task(id: cityToRefresh) {
            if let city = cityToRefresh { await store.refreshWhileVisible(city) }
        }
    }

    private func caption(_ text: String, size: CGFloat) -> some View {
        Text(text).font(style.font(size: usesPixels ? 12 : size))
            .lineLimit(1).truncationMode(.tail)
    }
}

private struct PixelWeatherIcon: View {
    let symbol: String
    private static let sun = ["00000100000", "01000100010", "00100000100", "00001110000", "00011111000", "11011111011", "00011111000", "00001110000", "00100000100", "01000100010", "00000100000"]
    private static let moon = ["00001100000", "00011000000", "00110001000", "01100011100", "01100001000", "01100000000", "01110000010", "00111111100", "00011111000", "00001110000"]
    private static let cloud = ["000001110000", "000011111000", "011111111100", "111111111110", "111111111111", "011111111110"]

    var body: some View {
        Canvas { context, size in
            let unit = min(size.width / 16, size.height / 13)
            let origin = CGPoint(x: (size.width - 16 * unit) / 2, y: (size.height - 13 * unit) / 2)
            func draw(_ rows: [String], _ x: Int, _ y: Int, opacity: Double = 1) {
                var path = Path()
                for (row, pixels) in rows.enumerated() {
                    for (column, pixel) in pixels.enumerated() where pixel == "1" {
                        path.addRect(CGRect(x: origin.x + CGFloat(x + column) * unit,
                                            y: origin.y + CGFloat(y + row) * unit, width: unit, height: unit))
                    }
                }
                var layer = context
                layer.opacity = opacity
                layer.fill(path, with: .foreground)
            }
            let cloudy = symbol.hasPrefix("cloud")
            if !cloudy || symbol.contains("sun") || symbol.contains("moon") {
                draw(symbol.contains("moon") ? Self.moon : Self.sun, cloudy ? 0 : 2, 0, opacity: cloudy ? 0.6 : 1)
            }
            if cloudy {
                let partly = symbol.contains("sun") || symbol.contains("moon")
                draw(Self.cloud, partly ? 4 : 2, partly ? 6 : 2)
                if symbol.contains("bolt") { draw(["00110", "01100", "11110", "00100", "01000"], 6, 8) }
                else if symbol.contains("snow") { draw(["01000100", "11101110", "01000100"], 4, 9) }
                else if symbol.contains("fog") { draw(["11111111", "00000000", "01111110"], 4, 9) }
                else if symbol.contains("rain") || symbol.contains("drizzle") { draw(["01001001", "01001001", "10010010"], 4, 9) }
            }
        }.accessibilityHidden(true)
    }
}
