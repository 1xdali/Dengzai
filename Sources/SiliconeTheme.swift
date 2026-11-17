import SwiftUI

extension ThemePalette {
    static func silicone(dark: Bool) -> ThemePalette {
        let paper = rgb(dark ? 0x302E32 : 0xE7DCCF)
        let inset = rgb(dark ? 0x28272B : 0xF2EAE0)
        let ink = rgb(dark ? 0xF1E7DB : 0x443A33)
        let accent = rgb(dark ? 0xF0B396 : 0xA44730)
        return ThemePalette(paper: Color(nsColor: paper), paperGlow: Color(nsColor: inset),
            gradientEnd: Color(hex: dark ? 0x25242A : 0xDAD0C1),
            stops: [Color(hex: dark ? 0x403B40 : 0xF5EDE1), Color(nsColor: paper), Color(hex: dark ? 0x25242A : 0xDAD0C1)],
            ink: Color(nsColor: ink), muted: Color(hex: dark ? 0xBCADA3 : 0x78675B),
            accent: Color(nsColor: accent), onAccent: Color(hex: dark ? 0x392720 : 0xFFF8EF),
            nsPaper: paper, nsInk: ink, nsAccent: accent, isDark: dark, isFlat: true, isSilicone: true)
    }
}
private struct SiliconePaletteKey: EnvironmentKey { static let defaultValue: ThemePalette? = nil }
extension EnvironmentValues {
    var siliconePalette: ThemePalette? {
        get { self[SiliconePaletteKey.self] }
        set { self[SiliconePaletteKey.self] = newValue }
    }
}

/// Fixed lighting and shallow molded edges; no idle animation or texture rendering.
struct SiliconeBackdrop: View {
    let palette: ThemePalette
    var body: some View {
        LinearGradient(colors: palette.stops, startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(palette.isDark ? 0.12 : 0.34), .clear, palette.ink.opacity(0.07)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                    .padding(0.5)
            }
            .allowsHitTesting(false)
    }
}
struct SiliconeRelief: ViewModifier {
    let palette: ThemePalette?
    let pressed: Bool
    func body(content: Content) -> some View {
        content
            .overlay {
                if let palette {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(pressed ? 0.10 : palette.isDark ? 0.24 : 0.65), .clear, palette.ink.opacity(0.16)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            .shadow(color: (palette?.ink ?? .clear).opacity(pressed ? 0.04 : 0.16), radius: pressed ? 1 : 3, x: 1, y: pressed ? 0 : 3)
            .shadow(color: .white.opacity(palette == nil || pressed ? 0 : palette!.isDark ? 0.04 : 0.65), radius: 2, x: -1, y: -2)
    }
}

/// A molded key face, drawn inside the control's existing hit rectangle.
struct SiliconeKeySurface: View {
    let palette: ThemePalette
    var pressed = false
    var radius: CGFloat = 9
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(LinearGradient(colors: pressed ? [palette.paper, palette.paperGlow] : [palette.paperGlow, palette.paper], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(palette.isDark ? 0.18 : 0.8), palette.ink.opacity(0.12)], startPoint: pressed ? .bottom : .top, endPoint: pressed ? .top : .bottom), lineWidth: 0.7))
            .shadow(color: palette.ink.opacity(pressed ? 0.05 : 0.20), radius: pressed ? 0.4 : 1.3, x: 0.5, y: pressed ? 0 : 1.6)
            .shadow(color: .white.opacity(palette.isDark ? 0.03 : pressed ? 0.1 : 0.6), radius: 0.8, x: -0.5, y: -0.6)
            .allowsHitTesting(false)
    }
}
struct SiliconeIconButtonStyle: ButtonStyle {
    @Environment(\.siliconePalette) private var palette
    var verticalInset: CGFloat = 7
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: palette != nil && configuration.isPressed ? 0.7 : 0)
    }
}

/// A soft colored face over a shallow side wall; all layers stay out of layout.
struct SiliconeSaveSurface: View {
    let palette: ThemePalette
    let pressed: Bool
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        ZStack {
            shape.fill(palette.accent).brightness(-0.16)
                .offset(y: pressed ? 0.5 : 2.5)
            shape.fill(palette.accent)
                .overlay(shape.fill(LinearGradient(colors: [.white.opacity(pressed ? 0.04 : 0.22), .clear, .black.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(pressed ? 0.15 : 0.55), .white.opacity(0.03), palette.ink.opacity(0.18)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .overlay(shape.inset(by: 1.5).stroke(.white.opacity(pressed ? 0.03 : 0.10), lineWidth: 1))
        }
        .shadow(color: palette.ink.opacity(pressed ? 0.06 : 0.22), radius: pressed ? 1 : 4, x: 1, y: pressed ? 0 : 3)
        .allowsHitTesting(false)
    }
}
