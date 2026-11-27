import AppKit
import SwiftUI

extension ThemePalette {
    static func shinchan(dark: Bool) -> ThemePalette {
        let paper = rgb(dark ? 0x1D2233 : 0xFFF8E8)
        let ink = rgb(dark ? 0xFAF2E3 : 0x2D1F1C)
        let accent = rgb(dark ? 0xFF8575 : 0xC92E26)
        return ThemePalette(
            paper: Color(nsColor: paper),
            paperGlow: Color(hex: dark ? 0x283047 : 0xFFE394),
            gradientEnd: Color(hex: dark ? 0x171B2A : 0xFFF1D6),
            stops: dark
                ? [Color(hex: 0xFF7B6B), Color(hex: 0xFFD257), Color(hex: 0x6CD4B0)]
                : [Color(hex: 0xE5463A), Color(hex: 0xF9C835), Color(hex: 0x5BC09A)],
            ink: Color(nsColor: ink),
            muted: Color(hex: dark ? 0xA4AFC6 : 0x7C5F54),
            accent: Color(nsColor: accent),
            onAccent: Color(hex: dark ? 0x231416 : 0xFFFDF6),
            nsPaper: paper,
            nsInk: ink,
            nsAccent: accent,
            isDark: dark,
            isFlat: true,
            isShinchan: true
        )
    }
}

private struct ShinchanPaletteKey: EnvironmentKey {
    static let defaultValue: ThemePalette? = nil
}

extension EnvironmentValues {
    var shinchanPalette: ThemePalette? {
        get { self[ShinchanPaletteKey.self] }
        set { self[ShinchanPaletteKey.self] = newValue }
    }
}

enum ShinchanColors {
    static let red = Color(hex: 0xE24034)
    static let yellow = Color(hex: 0xF9C835)
    static let mint = Color(hex: 0x5BC09A)
    static let sky = Color(hex: 0x6EB8E6)
    static let coral = Color(hex: 0xFF8575)
    static let ink = Color(hex: 0x2D1F1C)
}

enum ShinchanArtwork {
    static let shiroPeek: NSImage? = load("shinchan-shiro")
    static let titleFontName = "ZCOOLKuaiLe-Regular"
    static let registerFont: Void = {
        let url = Bundle.main.url(forResource: titleFontName, withExtension: "ttf", subdirectory: "Fonts")
            ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Fonts/\(titleFontName).ttf")
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    private static func load(_ name: String) -> NSImage? {
        if let bundleURL = Bundle.main.resourceURL?
            .appendingPathComponent("Themes/Shinchan/\(name).png"),
           FileManager.default.fileExists(atPath: bundleURL.path),
           let image = NSImage(contentsOf: bundleURL) {
            return image
        }
        let cwdURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/Themes/Shinchan/\(name).png")
        if FileManager.default.fileExists(atPath: cwdURL.path),
           let image = NSImage(contentsOf: cwdURL) {
            return image
        }
        return nil
    }
}

/// Top multi-color crayon tape strip: red / yellow / mint / sky.
struct ShinchanWashiTape: View {
    let dark: Bool
    var height: CGFloat = 3.5

    var body: some View {
        HStack(spacing: 0) {
            ShinchanColors.red
            ShinchanColors.yellow
            ShinchanColors.mint
            ShinchanColors.sky
        }
        .frame(height: height)
        .opacity(dark ? 0.8 : 0.92)
        .allowsHitTesting(false)
    }
}

/// Daytime Japanese sketchbook paper; nighttime iconic Shinchan geometric pajama sky.
struct ShinchanBackdrop: View {
    let palette: ThemePalette
    let hue: Int

    var body: some View {
        ZStack {
            LinearGradient(
                colors: palette.isDark
                    ? [Color(hex: 0x23293E), palette.paper, palette.gradientEnd]
                    : [Color(hex: 0xFFFBF0), palette.paper, palette.gradientEnd],
                startPoint: .top,
                endPoint: .bottom
            )

            if !palette.isDark {
                PaperGrainView(key: .init(material: .grain, amount: 0.25, hue: hue, dark: false))
                    .equatable()
                    .opacity(0.65)
            }

            // Subtle Japanese notebook left margin line (replaces heavy top bar)
            Canvas { context, size in
                let w = size.width
                let h = size.height
                var marginLine = Path()
                marginLine.move(to: CGPoint(x: 7.5, y: 14))
                marginLine.addLine(to: CGPoint(x: 7.5, y: h - 14))
                context.stroke(
                    marginLine,
                    with: .color((palette.isDark ? ShinchanColors.coral : ShinchanColors.red).opacity(palette.isDark ? 0.20 : 0.22)),
                    lineWidth: 1
                )

                if palette.isDark {
                    // Shinchan's signature pajama pattern tucked into outer margins
                    drawTriangle(in: &context, center: CGPoint(x: 11, y: 74), radius: 4.2, angle: -0.25, color: ShinchanColors.mint.opacity(0.28))
                    drawCircle(in: &context, center: CGPoint(x: w - 11, y: 98), radius: 3.2, color: ShinchanColors.yellow.opacity(0.26))
                    drawSquare(in: &context, center: CGPoint(x: 11, y: h * 0.44), size: 6.0, angle: 0.3, color: ShinchanColors.coral.opacity(0.24))
                    drawTriangle(in: &context, center: CGPoint(x: w - 11, y: h * 0.56), radius: 4.2, angle: 0.4, color: ShinchanColors.sky.opacity(0.25))
                    drawCircle(in: &context, center: CGPoint(x: 11, y: h - 76), radius: 3.0, color: ShinchanColors.yellow.opacity(0.24))
                    drawSquare(in: &context, center: CGPoint(x: w - 11, y: h - 92), size: 5.6, angle: -0.2, color: ShinchanColors.mint.opacity(0.24))
                } else {
                    // Subtle Chocobi stars & crayon dots in the outer margins
                    drawStar(in: &context, center: CGPoint(x: 10.5, y: 82), radius: 4.0, color: ShinchanColors.yellow.opacity(0.55))
                    drawStar(in: &context, center: CGPoint(x: w - 10, y: h * 0.38), radius: 3.4, color: ShinchanColors.mint.opacity(0.45))
                    drawCircle(in: &context, center: CGPoint(x: 10.5, y: h * 0.62), radius: 2.2, color: ShinchanColors.red.opacity(0.32))
                    drawStar(in: &context, center: CGPoint(x: w - 10, y: h - 88), radius: 3.8, color: ShinchanColors.sky.opacity(0.45))
                }
            }

            // Subtle stationery watermark in the lower-right above the action bar
            if let image = ShinchanArtwork.shiroPeek {
                VStack {
                    Spacer(minLength: 0)
                    HStack {
                        Spacer(minLength: 0)
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 112)
                            .opacity(palette.isDark ? 0.14 : 0.17)
                            .padding(.trailing, 14)
                            .padding(.bottom, 52)
                    }
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    palette.isDark ? ShinchanColors.mint.opacity(0.22) : ShinchanColors.ink.opacity(0.14),
                    lineWidth: 1
                )
                .padding(0.5)
        }
        .allowsHitTesting(false)
    }

    private func drawStar(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        var path = Path()
        let inner = radius * 0.45
        for i in 0..<10 {
            let angle = CGFloat(i) * .pi / 5 - .pi / 2
            let r = i.isMultiple(of: 2) ? radius : inner
            let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }

    private func drawTriangle(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, angle: CGFloat, color: Color) {
        var path = Path()
        for i in 0..<3 {
            let a = angle + CGFloat(i) * (2 * .pi / 3)
            let pt = CGPoint(x: center.x + cos(a) * radius, y: center.y + sin(a) * radius)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }

    private func drawCircle(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .color(color))
    }

    private func drawSquare(in context: inout GraphicsContext, center: CGPoint, size: CGFloat, angle: CGFloat, color: Color) {
        var copy = context
        copy.translateBy(x: center.x, y: center.y)
        copy.rotate(by: .radians(angle))
        copy.fill(Path(roundedRect: CGRect(x: -size / 2, y: -size / 2, width: size, height: size), cornerRadius: 1.2), with: .color(color))
    }
}

/// Comic-stationery pill enclosure with crisp ink border and playful yellow/dark offset shadow.
struct ShinchanControlSurface: View {
    let palette: ThemePalette
    var radius: CGFloat = 13

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape
                .fill(palette.isDark ? Color(hex: 0x0E121D) : ShinchanColors.yellow.opacity(0.65))
                .offset(x: 1, y: 1.6)
            shape
                .fill(palette.isDark ? Color(hex: 0x283047) : Color(hex: 0xFFFDF5))
                .overlay(
                    shape.strokeBorder(
                        palette.isDark ? ShinchanColors.mint.opacity(0.38) : ShinchanColors.ink.opacity(0.32),
                        lineWidth: 1.1
                    )
                )
        }
        .allowsHitTesting(false)
    }
}

/// Tactile comic-sticker save button with solid offset shadow that depresses on click.
struct ShinchanSaveSurface: View {
    let palette: ThemePalette
    let pressed: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack {
            shape
                .fill(palette.isDark ? ShinchanColors.mint.opacity(0.82) : ShinchanColors.yellow)
                .overlay(
                    shape.strokeBorder(
                        palette.isDark ? Color(hex: 0x101420) : ShinchanColors.ink.opacity(0.72),
                        lineWidth: 1.1
                    )
                )
                .offset(x: pressed ? 0 : 1.5, y: pressed ? 0 : 2.2)
            shape
                .fill(palette.accent.opacity(pressed ? 0.9 : 1))
                .overlay(
                    shape.strokeBorder(
                        palette.isDark ? Color(hex: 0x231416).opacity(0.75) : ShinchanColors.ink.opacity(0.78),
                        lineWidth: 1.2
                    )
                )
                .overlay(
                    shape.inset(by: 1.6)
                        .strokeBorder(Color.white.opacity(pressed ? 0.1 : 0.25), lineWidth: 0.7)
                )
        }
        .allowsHitTesting(false)
    }
}

/// Shinchan & Shiro peeking right over the titlebar notebook rule.
struct ShinchanTitlePeek: View {
    let dark: Bool

    var body: some View {
        if let image = ShinchanArtwork.shiroPeek {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(height: 31)
                .shadow(color: dark ? Color.white.opacity(0.28) : .clear, radius: dark ? 1.5 : 0)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }
}

/// Unified collectible collaboration card in the theme picker.
struct ShinchanCover: View {
    let name: String
    let selected: Bool
    let dark: Bool

    var body: some View {
        let palette = ThemePalette.shinchan(dark: dark)
        CollaborationCardShell(
            name: name,
            badge: dark ? L("睡衣夜") : L("涂鸦本"),
            subtitle: L("野原家联名"),
            spineColors: [ShinchanColors.red, ShinchanColors.yellow, ShinchanColors.mint, ShinchanColors.sky],
            dotColors: [ShinchanColors.red, ShinchanColors.yellow, ShinchanColors.mint, ShinchanColors.sky],
            badgeFill: dark ? ShinchanColors.mint : ShinchanColors.red,
            badgeInk: dark ? Color(hex: 0x1D2233) : Color(hex: 0xFFFDF6),
            palette: palette,
            selected: selected
        ) {
            ZStack {
                LinearGradient(
                    colors: dark
                        ? [Color(hex: 0x262E45), Color(hex: 0x1B2031)]
                        : [Color(hex: 0xFFFBF0), Color(hex: 0xFFF2D6)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Canvas { context, size in
                    let colors = [ShinchanColors.red, ShinchanColors.yellow, ShinchanColors.mint, ShinchanColors.sky]
                    let dots: [(CGFloat, CGFloat, CGFloat, Int)] = [
                        (size.width * 0.48, 14, 3.0, 1),
                        (size.width * 0.56, 56, 2.6, 2),
                        (size.width * 0.43, 44, 2.3, 3),
                        (size.width * 0.88, 14, 2.8, 0)
                    ]
                    for (x, y, r, idx) in dots {
                        context.fill(
                            Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                            with: .color(colors[idx].opacity(dark ? 0.30 : 0.40))
                        )
                    }
                }
            }
        } artwork: {
            if let image = ShinchanArtwork.shiroPeek {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 52)
                    .shadow(color: dark ? Color.white.opacity(0.22) : ShinchanColors.ink.opacity(0.10), radius: 1.5, y: 1)
                    .padding(.trailing, 2)
            }
        }
    }
}
