import SwiftUI

extension ThemePalette {
    static func blueprint(dark: Bool) -> ThemePalette {
        let paper = rgb(dark ? 0x082450 : 0x06418B)
        let ink = rgb(0xE8F5FF)
        let accent = rgb(0xA5E8FF)
        return ThemePalette(
            paper: Color(nsColor: paper), paperGlow: Color(hex: dark ? 0x123D70 : 0x105BA9),
            gradientEnd: Color(hex: dark ? 0x061A3A : 0x063271),
            stops: [Color(hex: dark ? 0x103765 : 0x1055A4), Color(nsColor: paper), Color(hex: dark ? 0x061A3A : 0x063271)],
            ink: Color(nsColor: ink), muted: Color(hex: 0xA9CBE8),
            accent: Color(nsColor: accent), onAccent: Color(hex: 0x082C58),
            nsPaper: paper, nsInk: ink, nsAccent: accent,
            isDark: true, isFlat: true, isBlueprint: true)
    }
}

private struct BlueprintPaletteKey: EnvironmentKey {
    static let defaultValue: ThemePalette? = nil
}
extension EnvironmentValues {
    var blueprintPalette: ThemePalette? {
        get { self[BlueprintPaletteKey.self] }
        set { self[BlueprintPaletteKey.self] = newValue }
    }
}

/// Static drafting grid. Fine lines stay below the contrast of writing rules.
struct BlueprintBackdrop: View {
    let palette: ThemePalette
    var body: some View {
        LinearGradient(colors: palette.stops, startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Canvas { context, size in
                    for major in [false, true] {
                        var grid = Path()
                        let step: CGFloat = major ? 80 : 16
                        for x in stride(from: CGFloat(0), through: size.width, by: step) {
                            grid.move(to: CGPoint(x: x, y: 0))
                            grid.addLine(to: CGPoint(x: x, y: size.height))
                        }
                        for y in stride(from: CGFloat(0), through: size.height, by: step) {
                            grid.move(to: CGPoint(x: 0, y: y))
                            grid.addLine(to: CGPoint(x: size.width, y: y))
                        }
                        context.stroke(grid, with: .color(palette.accent.opacity(major ? 0.09 : 0.035)), lineWidth: 0.5)
                    }
                    var marks = Path()
                    for x in [CGFloat(9), size.width - 9] {
                        for y in [CGFloat(9), size.height - 9] {
                            marks.move(to: CGPoint(x: x - 3, y: y))
                            marks.addLine(to: CGPoint(x: x + 3, y: y))
                            marks.move(to: CGPoint(x: x, y: y - 3))
                            marks.addLine(to: CGPoint(x: x, y: y + 3))
                        }
                    }
                    context.stroke(marks, with: .color(palette.accent.opacity(0.55)), lineWidth: 0.6)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(palette.accent.opacity(0.36), lineWidth: 0.7)
                    .padding(0.5)
            }
            .allowsHitTesting(false)
    }
}

/// A shared etched enclosure, rather than a separate tile behind each icon.
struct BlueprintControlSurface: View {
    let palette: ThemePalette
    var radius: CGFloat = 13
    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(palette.paper.opacity(0.7))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(palette.accent.opacity(0.42), lineWidth: 0.65)
            }
            .allowsHitTesting(false)
    }
}

struct BlueprintSaveSurface: View {
    let palette: ThemePalette
    let pressed: Bool
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        shape.fill(palette.accent.opacity(pressed ? 0.78 : 1))
            .overlay(shape.inset(by: 2).strokeBorder(palette.onAccent.opacity(0.35), lineWidth: 0.5))
            .allowsHitTesting(false)
    }
}
