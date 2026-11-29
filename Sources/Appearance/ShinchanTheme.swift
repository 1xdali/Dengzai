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
                ? [Color(hex: 0xFF7B6B), Color(hex: 0xFFD257), Color(hex: 0xFFD3A8)]
                : [Color(hex: 0xE5463A), Color(hex: 0xF9C835), Color(hex: 0xF6C69A)],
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

/// Shin-chan's own outfit: red shirt, yellow shorts, skin tone and the thick black line of the manga.
enum ShinchanColors {
    static let red = Color(hex: 0xE24034)
    static let yellow = Color(hex: 0xF9C835)
    static let skin = Color(hex: 0xF6C69A)
    static let coral = Color(hex: 0xFF8575)
    static let sky = Color(hex: 0x6EB8E6)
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

    /// Hand-lettered chrome type; the body editor keeps the system face for long-form legibility.
    static func font(_ size: CGFloat) -> Font {
        _ = registerFont
        return .custom(titleFontName, size: size)
    }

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

/// Crayon drawing paper: a hand-traced page edge, a red-over-yellow crayon underline below the
/// titlebar and a few doodles kept in the margins so the writing column stays clear.
struct ShinchanBackdrop: View {
    let palette: ThemePalette
    let hue: Int

    var body: some View {
        let dark = palette.isDark
        ZStack {
            LinearGradient(
                colors: dark
                    ? [Color(hex: 0x23293E), palette.paper, palette.gradientEnd]
                    : [Color(hex: 0xFFFBF0), palette.paper, palette.gradientEnd],
                startPoint: .top,
                endPoint: .bottom
            )

            if !dark {
                PaperGrainView(key: .init(material: .grain, amount: 0.25, hue: hue, dark: false))
                    .equatable()
                    .opacity(0.65)
            }

            Canvas { context, size in
                let w = size.width
                let h = size.height
                let red = dark ? ShinchanColors.coral : ShinchanColors.red
                let yellow = ShinchanColors.yellow
                let strength = dark ? 0.95 : 1.0

                let rule = titlebarHeight - 2
                Sketch.crayon(context, Sketch.line(from: CGPoint(x: 16, y: rule + 1.6), to: CGPoint(x: w - 16, y: rule + 1.2), seed: 11, amount: 0.9, step: 16),
                              color: yellow, width: 3.4, strength: strength)
                Sketch.crayon(context, Sketch.line(from: CGPoint(x: 18, y: rule), to: CGPoint(x: w - 22, y: rule - 0.4), seed: 12, amount: 0.7, step: 18),
                              color: red, width: 1.5, strength: strength)

                Sketch.crayon(context, Sketch.star(center: CGPoint(x: w - 10.5, y: h * 0.34), radius: 6, seed: 21, amount: 0.55),
                              color: yellow, width: 1.3, strength: strength)
                Sketch.crayon(context, Sketch.star(center: CGPoint(x: 10.5, y: h * 0.56), radius: 5, seed: 22, amount: 0.5),
                              color: red, width: 1.1, strength: strength)

                var swirl = Path()
                for i in 0...26 {
                    let t = CGFloat(i) / 26
                    let a = t * .pi * 3.4
                    let r = 0.6 + t * 4.2
                    let p = CGPoint(x: w - 11 + cos(a) * r, y: h * 0.58 + sin(a) * r)
                    if i == 0 { swirl.move(to: p) } else { swirl.addLine(to: p) }
                }
                Sketch.crayon(context, swirl, color: dark ? ShinchanColors.skin : ShinchanColors.sky, width: 1.1, strength: strength * 0.9)

                context.stroke(SketchRect(radius: 10, roughness: 0.9, seed: 5).path(in: CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)),
                               with: .color(dark ? yellow.opacity(0.32) : ShinchanColors.ink.opacity(0.42)),
                               style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
            }

            if let image = ShinchanArtwork.shiroPeek {
                VStack {
                    Spacer(minLength: 0)
                    HStack {
                        Spacer(minLength: 0)
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 100)
                            .opacity(dark ? 0.16 : 0.2)
                            .padding(.trailing, 18)
                            .padding(.bottom, 96)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Comic-sticker enclosure: hand-traced black outline over a yellow crayon block shadow.
struct ShinchanControlSurface: View {
    let palette: ThemePalette
    var radius: CGFloat = 13

    var body: some View {
        ZStack {
            SketchRect(radius: radius, roughness: 0.7, seed: 7, passes: 1)
                .fill(ShinchanColors.yellow.opacity(palette.isDark ? 0.42 : 0.85))
                .offset(x: 1.2, y: 1.8)
            SketchRect(radius: radius, roughness: 0.7, seed: 7, passes: 1)
                .fill(palette.isDark ? Color(hex: 0x283047) : Color(hex: 0xFFFDF5))
            SketchRect(radius: radius, roughness: 0.7, seed: 7)
                .stroke(palette.isDark ? Color(hex: 0xFAF2E3).opacity(0.55) : ShinchanColors.ink.opacity(0.78),
                        style: StrokeStyle(lineWidth: 1.15, lineCap: .round, lineJoin: .round))
        }
        .allowsHitTesting(false)
    }
}

/// Red shirt over yellow shorts: the save sticker sits on a yellow block that it presses into.
struct ShinchanSaveSurface: View {
    let palette: ThemePalette
    let pressed: Bool

    var body: some View {
        let outline = palette.isDark ? Color(hex: 0x101420) : ShinchanColors.ink
        ZStack {
            SketchRect(radius: 9, roughness: 0.7, seed: 9, passes: 1)
                .fill(ShinchanColors.yellow)
                .overlay(SketchRect(radius: 9, roughness: 0.7, seed: 9).stroke(outline.opacity(0.8), lineWidth: 1.1))
                .offset(x: pressed ? 0 : 1.6, y: pressed ? 0 : 2.3)
            SketchRect(radius: 9, roughness: 0.7, seed: 10, passes: 1)
                .fill(palette.accent.opacity(pressed ? 0.9 : 1))
                .overlay(
                    SketchRect(radius: 9, roughness: 0.7, seed: 10)
                        .stroke(outline.opacity(0.88), style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round))
                )
        }
        .allowsHitTesting(false)
    }
}

/// Shinchan & Shiro peeking right over the crayon titlebar rule.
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
            spineColors: [ShinchanColors.red, ShinchanColors.yellow],
            dotColors: [ShinchanColors.red, ShinchanColors.yellow, ShinchanColors.skin, ShinchanColors.ink],
            badgeFill: dark ? ShinchanColors.yellow : ShinchanColors.red,
            badgeInk: dark ? ShinchanColors.ink : Color(hex: 0xFFFDF6),
            palette: palette,
            selected: selected,
            nameFont: ShinchanArtwork.font(17)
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
                    let strength = dark ? 0.8 : 1.0
                    Sketch.crayon(context, Sketch.line(from: CGPoint(x: size.width * 0.40, y: size.height - 12), to: CGPoint(x: size.width - 6, y: size.height - 14), seed: 41, amount: 0.8, step: 14),
                                  color: ShinchanColors.yellow, width: 3.2, strength: strength)
                    Sketch.crayon(context, Sketch.star(center: CGPoint(x: size.width * 0.52, y: 16), radius: 4.5, seed: 42, amount: 0.4),
                                  color: dark ? ShinchanColors.yellow : ShinchanColors.red, width: 1.1, strength: strength)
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
