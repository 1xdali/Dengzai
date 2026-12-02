import SwiftUI
struct CompanionDaylight: Equatable { let red: Double
    let green: Double
    let blue: Double
    let brightness: Double
    private static let night = Self(red: 0.52, green: 0.64, blue: 0.78, brightness: 0.25)
    private static let dawn = Self(red: 0.95, green: 0.80, blue: 0.64, brightness: 0.60)
    private static let day = Self(red: 0.84, green: 0.90, blue: 0.96, brightness: 0.72)
    private static let dusk = Self(red: 0.98, green: 0.72, blue: 0.51, brightness: 0.56)
    private static let keyframes: [(hour: Double, light: Self)] = [(0, night), (5, night), (7, dawn), (10, day), (16, day), (18, dusk), (21, night), (24, night)]
    static func sample(at date: Date, calendar: Calendar = .autoupdatingCurrent) -> Self { let time = calendar.dateComponents([.hour, .minute], from: date)
        let hour = Double(time.hour ?? 0) + Double(time.minute ?? 0) / 60
        for (start, end) in zip(keyframes, keyframes.dropFirst()) where hour <= end.hour { let progress = (hour - start.hour) / (end.hour - start.hour)
            let eased = progress * progress * (3 - 2 * progress)
            func blend(_ first: Double, _ last: Double) -> Double { first + (last - first) * eased }
            return Self(red: blend(start.light.red, end.light.red), green: blend(start.light.green, end.light.green), blue: blend(start.light.blue, end.light.blue), brightness: blend(start.light.brightness, end.light.brightness)) }
        return night }
    fileprivate func color(_ intensity: Double) -> Color { Color(red: red, green: green, blue: blue, opacity: brightness * intensity) } }
private struct CompanionDaylightBorder: View, Equatable { let light: CompanionDaylight
    var body: some View { UnevenNotchShape(includesTopEdge: false).stroke(LinearGradient(stops: [.init(color: light.color(1), location: 0), .init(color: light.color(0.87), location: 0.33),
                .init(color: light.color(0.46), location: 0.76), .init(color: light.color(0.58), location: 1)
            ], startPoint: .topLeading, endPoint: .bottomTrailing), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round)).allowsHitTesting(false).accessibilityHidden(true) } }
private struct BraunMicroGrill: View {
    var body: some View {
        VStack(spacing: 2.3) {
            ForEach(0..<4, id: \.self) { _ in
                HStack(spacing: 2.3) {
                    ForEach(0..<3, id: \.self) { _ in
                        Circle()
                            .fill(Color.black.opacity(0.6))
                            .frame(width: 1.2, height: 1.2)
                            .overlay(
                                Circle()
                                    .fill(Color.white.opacity(0.08))
                                    .offset(y: 0.4)
                            )
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct BraunCharcoalShell: View {
    let daylight: Bool
    let date: Date
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Color(hex: 0x1F1F23), location: 0),
                .init(color: Color(hex: 0x151518), location: 0.48),
                .init(color: Color(hex: 0x0E0E10), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .overlay(alignment: .topLeading) {
            BraunMicroGrill()
                .padding(.leading, 13)
                .padding(.top, 10)
        }
        .overlay(alignment: .topTrailing) {
            BraunMicroGrill()
                .padding(.trailing, 13)
                .padding(.top, 10)
        }
        .overlay {
            if daylight {
                CompanionDaylightBorder(light: .sample(at: date)).equatable()
            } else {
                UnevenNotchShape(includesTopEdge: false)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.11), Color.white.opacity(0.05), Color.white.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 0.8, lineCap: .round, lineJoin: .round)
                    )
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

extension View {
    @ViewBuilder
    func companionSilhouette(daylight: Bool, style: CompanionAppearanceStyle = .classic, at date: Date) -> some View {
        switch style {
        case .classic:
            background(.black)
                .overlay { if daylight { CompanionDaylightBorder(light: .sample(at: date)).equatable() } }
                .clipShape(UnevenNotchShape())
        case .braunCharcoal:
            background(BraunCharcoalShell(daylight: daylight, date: date))
                .clipShape(UnevenNotchShape())
        }
    }
}

struct BraunKeycapPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .brightness(configuration.isPressed ? -0.05 : 0)
            .animation(.spring(response: 0.18, dampingFraction: 0.78), value: configuration.isPressed)
    }
}
