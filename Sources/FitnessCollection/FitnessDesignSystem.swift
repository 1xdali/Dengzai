import AppKit
import SwiftUI

/// The panel is always graphite: video posters and the volt accent are tuned for one dark surface,
/// so the palette deliberately ignores the system appearance.
enum FitnessColors {
    static let canvas = Color(hex: 0x0D0E0C)
    static let surface = Color(hex: 0x161714)
    static let surfaceMuted = Color(hex: 0x1D1E1A)
    static let surfaceHover = Color(hex: 0x252621)
    static let ink = Color(hex: 0xF3F3EC)
    static let inkInverted = Color(hex: 0x0D0E0C)
    static let inkSecondary = Color(hex: 0x9C9D94)
    static let inkTertiary = Color(hex: 0x62635B)
    static let accent = Color(hex: 0xD6FF3C)
    static let onAccent = Color(hex: 0x0D0E0C)
    static let onVideoAccent = accent
    static let danger = Color(hex: 0xFF7A66)
    static let stageBackdrop = Color(hex: 0x070806)

    static let hairline = Color.white.opacity(0.075)
    static let hairlineStrong = Color.white.opacity(0.16)
    static let cardShadow = Color.black.opacity(0.45)
    static let accentSoft = accent.opacity(0.12)
    static let dangerSoft = danger.opacity(0.12)
    static let nsCanvas = NSColor(hex: 0x0D0E0C)
}

enum FitnessType {
    /// Small uppercase monospaced labels used as editorial captions.
    static func caption(_ size: CGFloat = 10) -> Font { .system(size: size, weight: .medium, design: .monospaced) }
    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold).monospacedDigit() }
}

/// Uppercase mono caption with wide tracking, e.g. `THIS WEEK · 48`.
struct FitnessCaption: View {
    let text: String
    var color: Color = FitnessColors.inkTertiary

    init(_ text: String, color: Color = FitnessColors.inkTertiary) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(FitnessType.caption())
            .tracking(1.4)
            .foregroundStyle(color)
    }
}

enum FitnessGlyphKind {
    case play, plus, grid, check, upvote, downvote, collapse, more

    fileprivate var closed: Bool {
        switch self {
        case .play, .grid, .upvote, .downvote: return true
        default: return false
        }
    }
}

/// One stroke-based icon family so every control shares the same line weight, caps and proportions.
struct FitnessGlyph: View {
    let kind: FitnessGlyphKind
    var size: CGFloat = 16
    var lineWidth: CGFloat = 1.5
    var filled = false

    var body: some View {
        let shape = FitnessGlyphShape(kind: kind)
        ZStack {
            if filled && kind.closed { shape.fill() }
            if kind == .more {
                shape.fill()
            } else {
                shape.stroke(style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct FitnessGlyphShape: Shape {
    let kind: FitnessGlyphKind

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height)
        let o = CGPoint(x: rect.midX - s / 2, y: rect.midY - s / 2)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x * s, y: o.y + y * s) }
        var path = Path()
        switch kind {
        case .play:
            path.move(to: p(0.30, 0.20))
            path.addLine(to: p(0.80, 0.50))
            path.addLine(to: p(0.30, 0.80))
            path.closeSubpath()
        case .plus:
            path.move(to: p(0.5, 0.17)); path.addLine(to: p(0.5, 0.83))
            path.move(to: p(0.17, 0.5)); path.addLine(to: p(0.83, 0.5))
        case .grid:
            for (x, y) in [(0.16, 0.16), (0.56, 0.16), (0.16, 0.56), (0.56, 0.56)] {
                path.addRoundedRect(in: CGRect(origin: p(x, y), size: CGSize(width: s * 0.28, height: s * 0.28)),
                                    cornerSize: CGSize(width: s * 0.07, height: s * 0.07))
            }
        case .check:
            path.move(to: p(0.20, 0.53))
            path.addLine(to: p(0.41, 0.73))
            path.addLine(to: p(0.81, 0.29))
        case .upvote:
            path.move(to: p(0.5, 0.25))
            path.addLine(to: p(0.81, 0.69))
            path.addLine(to: p(0.19, 0.69))
            path.closeSubpath()
        case .downvote:
            path.move(to: p(0.5, 0.75))
            path.addLine(to: p(0.81, 0.31))
            path.addLine(to: p(0.19, 0.31))
            path.closeSubpath()
        case .collapse:
            path.move(to: p(0.25, 0.39))
            path.addLine(to: p(0.5, 0.63))
            path.addLine(to: p(0.75, 0.39))
        case .more:
            for x in [0.22, 0.5, 0.78] {
                path.addEllipse(in: CGRect(origin: p(x - 0.075, 0.425), size: CGSize(width: s * 0.15, height: s * 0.15)))
            }
        }
        return path
    }
}

/// Brand mark: a volt training ring three-quarters closed around a play triangle — a session in progress.
struct FitnessEmblem: View {
    var size: CGFloat = 24
    var monochrome: Color? = nil

    var body: some View {
        let ring = monochrome ?? FitnessColors.accent
        let line = max(1.6, size * 0.13)
        ZStack {
            Circle()
                .stroke((monochrome ?? .white).opacity(0.16), lineWidth: line)
            Circle()
                .trim(from: 0, to: 0.76)
                .stroke(ring, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            FitnessGlyph(kind: .play, size: size * 0.5, lineWidth: max(1, size * 0.06), filled: true)
                .foregroundStyle(monochrome ?? Color.white)
                .offset(x: size * 0.02)
        }
        .padding(line / 2)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Springy press feedback shared by every tappable surface in the panel.
struct FitnessPressStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.94

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .animation(.spring(response: 0.26, dampingFraction: 0.62), value: configuration.isPressed)
    }
}

struct FitnessActionStyle: ButtonStyle {
    var emphasized = true
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .tracking(-0.1)
            .padding(.horizontal, 20)
            .frame(height: 40)
            .foregroundStyle(foregroundColor)
            .background(Capsule().fill(backgroundColor(pressed: configuration.isPressed)))
            .overlay(
                Capsule()
                    .strokeBorder(emphasized && enabled ? Color.clear : (hovered && enabled ? FitnessColors.hairlineStrong : FitnessColors.hairline), lineWidth: 1)
                    .allowsHitTesting(false)
            )
            .shadow(color: emphasized && enabled ? FitnessColors.accent.opacity(hovered ? 0.30 : 0.16) : .clear, radius: hovered ? 14 : 8, y: 2)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(enabled || emphasized ? 1 : 0.4)
            .contentShape(Capsule())
            .onHover { hovered = $0 }
            .animation(.easeOut(duration: 0.16), value: hovered)
            .animation(.spring(response: 0.26, dampingFraction: 0.65), value: configuration.isPressed)
    }

    private var foregroundColor: Color {
        if emphasized { return enabled ? FitnessColors.onAccent : FitnessColors.inkTertiary }
        return FitnessColors.ink
    }

    private func backgroundColor(pressed: Bool) -> Color {
        if emphasized && !enabled { return FitnessColors.surface }
        if emphasized {
            return pressed ? FitnessColors.accent.opacity(0.82) : FitnessColors.accent
        }
        return pressed ? FitnessColors.surfaceHover : (hovered ? FitnessColors.surfaceMuted : FitnessColors.surface)
    }
}

/// Text input chrome: matte well with a volt hairline while focused.
struct FitnessFieldChrome: ViewModifier {
    let focused: Bool
    var radius: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(FitnessColors.surface))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(focused ? FitnessColors.accent.opacity(0.75) : FitnessColors.hairline, lineWidth: 1)
                    .allowsHitTesting(false)
            )
            .shadow(color: focused ? FitnessColors.accent.opacity(0.10) : .clear, radius: 10)
            .animation(.easeOut(duration: 0.16), value: focused)
    }
}
