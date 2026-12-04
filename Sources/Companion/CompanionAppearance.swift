import SwiftUI

private struct BraunMicroGrill: View {
    var body: some View {
        VStack(spacing: 2.3) {
            ForEach(0..<4, id: \.self) { _ in
                HStack(spacing: 2.0) {
                    ForEach(0..<3, id: \.self) { _ in
                        Circle()
                            .fill(Color.black.opacity(0.88))
                            .frame(width: 1.2, height: 1.2)
                            .overlay(
                                Circle()
                                    .fill(Color(hex: 0xF2F0E8).opacity(0.32))
                                    .offset(y: 0.45)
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
    var barHeight: CGFloat = 32
    private var grillTop: CGFloat { max(8, ((barHeight - 11.7) / 2).rounded()) }
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Color(hex: 0x222226), location: 0),
                .init(color: Color(hex: 0x17171A), location: 0.48),
                .init(color: Color(hex: 0x101013), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .overlay(alignment: .topLeading) {
            BraunMicroGrill()
                .padding(.leading, 14)
                .padding(.top, grillTop)
        }
        .overlay(alignment: .topTrailing) {
            BraunMicroGrill()
                .padding(.trailing, 14)
                .padding(.top, grillTop)
        }
        .overlay {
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

extension View {
    @ViewBuilder
    func companionSilhouette(style: CompanionAppearanceStyle = .classic, barHeight: CGFloat = 32) -> some View {
        switch style {
        case .classic:
            background(.black)
                .clipShape(UnevenNotchShape())
        case .braunCharcoal:
            background(BraunCharcoalShell(barHeight: barHeight))
                .clipShape(UnevenNotchShape())
        }
    }
}

struct BraunMusicKeycap: View {
    let symbol: String
    let systemSymbol: String?
    let inBar: Bool
    let accent: Bool

    var body: some View {
        let top = Color(hex: accent ? 0xF56B24 : 0x2B2B30)
        let bottom = Color(hex: accent ? 0xD44B0D : 0x1D1D21)
        let foreground = accent ? Color(hex: 0x141416) : Color(hex: 0xF2F0E8).opacity(0.92)
        let shape = RoundedRectangle(cornerRadius: 4.2, style: .continuous)
        Group {
            if let systemSymbol {
                Image(systemName: systemSymbol).font(.system(size: 11, weight: .semibold))
            } else {
                PhosphorIcon(symbol, size: 12.5).background(PhosphorInk(symbol, size: 12.5))
            }
        }
        .foregroundStyle(foreground)
        .frame(width: inBar ? 20 : 22, height: inBar ? 18 : 19)
        .background(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom), in: shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(accent ? 0.34 : 0.16), .clear],
                                                   startPoint: .top, endPoint: .bottom), lineWidth: 0.6))
        .shadow(color: .black.opacity(0.5), radius: 1, y: 0.8)
        .contentShape(Rectangle())
    }
}

struct BraunMusicKeyGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        HStack(spacing: 2, content: content)
            .padding(2)
            .background(Color.black.opacity(0.45), in: shape)
            .overlay(shape.stroke(Color.white.opacity(0.08), lineWidth: 0.5))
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
