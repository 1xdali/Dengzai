import AppKit
import SwiftUI

private struct ObsidianGlassBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != .popover { nsView.material = .popover }
        if nsView.blendingMode != .behindWindow { nsView.blendingMode = .behindWindow }
        if nsView.state != .active { nsView.state = .active }
        if nsView.appearance?.name != .darkAqua {
            nsView.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

private struct ObsidianGlassShell: View {
    var barHeight: CGFloat = 32
    var liveBackdrop: Bool = true

    var body: some View {
        ZStack {
            if liveBackdrop {
                ObsidianGlassBackdrop()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            } else {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            // 极薄黑曜烟熏色膜：保留顶部贴合刘海的深邃感，同时让中下部高度透出背景光影
            LinearGradient(
                stops: [
                    .init(color: Color(hex: 0x05070B).opacity(liveBackdrop ? 0.42 : 0.62), location: 0),
                    .init(color: Color(hex: 0x0B0F18).opacity(liveBackdrop ? 0.20 : 0.42), location: 0.36),
                    .init(color: Color(hex: 0x101624).opacity(liveBackdrop ? 0.14 : 0.34), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // 玻璃表层斜向镜面高光
            LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.18), location: 0),
                    .init(color: Color.white.opacity(0.05), location: 0.32),
                    .init(color: Color.white.opacity(0.0), location: 0.62)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .blendMode(.plusLighter)

            // 底部厚玻璃折射光晕
            LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.0), location: 0.58),
                    .init(color: Color.white.opacity(0.08), location: 0.88),
                    .init(color: Color.white.opacity(0.16), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .blendMode(.plusLighter)
        }
        .overlay {
            // 锐利外折射亮边
            UnevenNotchShape(includesTopEdge: false)
                .stroke(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.26), location: 0),
                            .init(color: Color.white.opacity(0.20), location: 0.45),
                            .init(color: Color.white.opacity(0.50), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    style: StrokeStyle(lineWidth: 1.0, lineCap: .round, lineJoin: .round)
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private struct BraunMicroGrill: View {
    var body: some View {
        VStack(spacing: 2.3) {
            ForEach(0..<4, id: \.self) { _ in
                HStack(spacing: CompanionLayout.braunGrilleColumnSpacing) {
                    ForEach(0..<CompanionLayout.braunGrilleColumns, id: \.self) { _ in
                        Circle()
                            .fill(Color.black.opacity(0.88))
                            .frame(width: CompanionLayout.braunGrilleDotSize, height: CompanionLayout.braunGrilleDotSize)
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
                .padding(.leading, CompanionLayout.braunGrilleInset)
                .padding(.top, grillTop)
        }
        .overlay(alignment: .topTrailing) {
            BraunMicroGrill()
                .padding(.trailing, CompanionLayout.braunGrilleInset)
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

extension CompanionAppearanceStyle {
    func barForegroundColor(expandable: Bool = false) -> Color {
        switch self {
        case .classic:
            return .white.opacity(expandable ? 0.9 : 0.85)
        case .braunCharcoal:
            return Color(hex: 0xF2F0E8).opacity(0.92)
        case .obsidianGlass:
            return .white.opacity(0.94)
        }
    }

    var trayForegroundColor: Color {
        switch self {
        case .classic:
            return .white.opacity(0.72)
        case .braunCharcoal:
            return Color(hex: 0xF2F0E8).opacity(0.84)
        case .obsidianGlass:
            return .white.opacity(0.88)
        }
    }
}

private struct CompanionSilhouetteSurface: View {
    let style: CompanionAppearanceStyle
    let barHeight: CGFloat
    let liveBackdrop: Bool

    var body: some View {
        switch style {
        case .classic:
            Color.black
        case .braunCharcoal:
            BraunCharcoalShell(barHeight: barHeight)
        case .obsidianGlass:
            ObsidianGlassShell(barHeight: barHeight, liveBackdrop: liveBackdrop)
        }
    }
}

extension View {
    func companionSilhouette(
        style: CompanionAppearanceStyle = .classic,
        barHeight: CGFloat = 32,
        liveBackdrop: Bool = true
    ) -> some View {
        background(CompanionSilhouetteSurface(style: style, barHeight: barHeight, liveBackdrop: liveBackdrop))
            .clipShape(UnevenNotchShape())
    }
}

struct ObsidianMusicKeycap: View {
    let symbol: String
    let systemSymbol: String?
    let inBar: Bool
    let accent: Bool

    var body: some View {
        let foreground = accent ? Color(hex: 0x0F1117) : Color.white.opacity(0.92)
        Group {
            if let systemSymbol {
                Image(systemName: systemSymbol).font(.system(size: 11, weight: .semibold))
            } else {
                PhosphorIcon(symbol, size: 12.5).background(PhosphorInk(symbol, size: 12.5))
            }
        }
        .foregroundStyle(foreground)
        .frame(width: inBar ? 20 : 22, height: inBar ? 18 : 19)
        .background {
            if accent {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.90))
                    .shadow(color: .black.opacity(0.28), radius: 1.5, y: 0.6)
            }
        }
        .contentShape(Capsule())
    }
}

struct ObsidianMusicKeyGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 1, content: content)
            .padding(2)
            .background(Color.white.opacity(0.13), in: Capsule(style: .continuous))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.34), Color.white.opacity(0.14)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.7
                    )
            )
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
