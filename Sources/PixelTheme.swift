import SwiftUI

extension ThemePalette {
    static func pixel(dark: Bool) -> ThemePalette {
        let paper = rgb(dark ? 0x10152F : 0x192344)
        let ink = rgb(0xFFF2C9)
        let accent = rgb(0xFFD565)
        return ThemePalette(
            paper: Color(nsColor: paper), paperGlow: Color(hex: dark ? 0x222A4B : 0x303B60),
            gradientEnd: Color(hex: dark ? 0x0C1128 : 0x141C38),
            stops: [Color(hex: dark ? 0x1B2343 : 0x273356), Color(nsColor: paper), Color(hex: dark ? 0x0C1128 : 0x141C38)],
            ink: Color(nsColor: ink), muted: Color(hex: 0xB9C3CC),
            accent: Color(nsColor: accent), onAccent: Color(hex: 0x35270F),
            nsPaper: paper, nsInk: ink, nsAccent: accent,
            isDark: true, isFlat: true, isPixel: true)
    }
}

private struct PixelPaletteKey: EnvironmentKey {
    static let defaultValue: ThemePalette? = nil
}
extension EnvironmentValues {
    var pixelPalette: ThemePalette? {
        get { self[PixelPaletteKey.self] }
        set { self[PixelPaletteKey.self] = newValue }
    }
}

/// Two square steps at each corner; control geometry never changes its layout.
struct PixelOutline: InsettableShape {
    var insetAmount: CGFloat = 0
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > 0, r.height > 0 else { return Path() }
        let s = min(3, r.width / 6, r.height / 6)
        let x = r.minX, y = r.minY, w = r.width, h = r.height
        let points: [CGPoint] = [
            .init(x: x + 2*s, y: y), .init(x: x+w-2*s, y: y),
            .init(x: x+w-2*s, y: y+s), .init(x: x+w-s, y: y+s),
            .init(x: x+w-s, y: y+2*s), .init(x: x+w, y: y+2*s),
            .init(x: x+w, y: y+h-2*s), .init(x: x+w-s, y: y+h-2*s),
            .init(x: x+w-s, y: y+h-s), .init(x: x+w-2*s, y: y+h-s),
            .init(x: x+w-2*s, y: y+h), .init(x: x+2*s, y: y+h),
            .init(x: x+2*s, y: y+h-s), .init(x: x+s, y: y+h-s),
            .init(x: x+s, y: y+h-2*s), .init(x: x, y: y+h-2*s),
            .init(x: x, y: y+2*s), .init(x: x+s, y: y+2*s),
            .init(x: x+s, y: y+s), .init(x: x+2*s, y: y+s)
        ]
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }
    func inset(by amount: CGFloat) -> PixelOutline {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

struct PixelBackdrop: View {
    let palette: ThemePalette
    var body: some View {
        LinearGradient(colors: palette.stops, startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Canvas { context, size in
                    // Flat, stepped lamplight; the writing area remains quiet.
                    let center = CGPoint(x: size.width * 0.5, y: 16)
                    for (index, radius) in [CGFloat(102), 84, 66].enumerated() {
                        var light = Path()
                        let step: CGFloat = 8
                        for row in stride(from: -radius, to: radius, by: step) {
                            let middle = row + step / 2
                            let halfWidth = floor(sqrt(max(0, radius*radius-middle*middle)) / step) * step
                            guard halfWidth > 0 else { continue }
                            light.addRect(CGRect(x: center.x-halfWidth, y: center.y+row, width: halfWidth*2, height: step))
                        }
                        context.fill(light, with: .color(palette.accent.opacity(Double(index+1) * 0.005)))
                    }
                    // Stars live in the existing side margins, outside the text.
                    for (x, y, bright) in [
                        (CGFloat(9), CGFloat(76), true),
                        (size.width-9, size.height*0.38, false),
                        (CGFloat(9), size.height*0.68, false),
                        (size.width-9, size.height-45, true)
                    ] {
                        let color = bright ? palette.accent : palette.ink
                        context.fill(Path(CGRect(x: x-1, y: y-1, width: 2, height: 2)), with: .color(color.opacity(0.65)))
                        if bright {
                            context.fill(Path(CGRect(x: x-3, y: y, width: 6, height: 1)), with: .color(color.opacity(0.5)))
                            context.fill(Path(CGRect(x: x, y: y-3, width: 1, height: 6)), with: .color(color.opacity(0.5)))
                        }
                    }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(palette.ink.opacity(0.15), lineWidth: 1)
                    .padding(0.5)
            }
            .allowsHitTesting(false)
    }
}

struct PixelControlSurface: View {
    let palette: ThemePalette
    var body: some View {
        PixelOutline().fill(palette.paperGlow.opacity(0.75))
            .overlay(PixelOutline().strokeBorder(palette.ink.opacity(0.28), lineWidth: 1))
            .overlay(PixelOutline().inset(by: 2).strokeBorder(palette.accent.opacity(0.09), lineWidth: 1))
            .allowsHitTesting(false)
    }
}

struct PixelSaveSurface: View {
    let palette: ThemePalette
    let pressed: Bool
    var body: some View {
        PixelOutline().fill(Color(hex: 0xA66C24))
            .offset(y: pressed ? 0 : 2)
            .overlay {
                PixelOutline().fill(palette.accent.opacity(pressed ? 0.85 : 1))
                    .overlay(PixelOutline().strokeBorder(Color(hex: 0xF4AE39), lineWidth: 1))
                    .overlay(PixelOutline().inset(by: 2).strokeBorder(Color(hex: 0xFFF2B1).opacity(pressed ? 0.3 : 0.8), lineWidth: 1))
            }
            .allowsHitTesting(false)
    }
}
