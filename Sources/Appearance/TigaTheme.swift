import AppKit
import SwiftUI

extension ThemePalette {
    static func tiga(dark: Bool) -> ThemePalette {
        let paper = rgb(dark ? 0x111626 : 0xECEFF7)
        let ink = rgb(dark ? 0xF0F4FF : 0x161C30)
        let accent = rgb(dark ? 0x4BE0FF : 0x4A3199)
        return ThemePalette(
            paper: Color(nsColor: paper),
            paperGlow: Color(hex: dark ? 0x1D2542 : 0xDDE5F6),
            gradientEnd: Color(hex: dark ? 0x0C101E : 0xDFE6F5),
            stops: dark
                ? [Color(hex: 0x4BE0FF), Color(hex: 0x7E5EFF), Color(hex: 0xF5C84B)]
                : [Color(hex: 0xD62E42), Color(hex: 0x4A3199), Color(hex: 0x35CFFF)],
            ink: Color(nsColor: ink),
            muted: Color(hex: dark ? 0x9BB0D4 : 0x505B7A),
            accent: Color(nsColor: accent),
            onAccent: Color(hex: dark ? 0x0B1522 : 0xFFFFFF),
            nsPaper: paper,
            nsInk: ink,
            nsAccent: accent,
            isDark: dark,
            isFlat: true,
            isTiga: true
        )
    }
}

private struct TigaPaletteKey: EnvironmentKey {
    static let defaultValue: ThemePalette? = nil
}

extension EnvironmentValues {
    var tigaPalette: ThemePalette? {
        get { self[TigaPaletteKey.self] }
        set { self[TigaPaletteKey.self] = newValue }
    }
}

enum TigaColors {
    static let crimson = Color(hex: 0xD62E42)
    static let violet = Color(hex: 0x4C3499)
    static let gold = Color(hex: 0xE8B43C)
    static let cyan = Color(hex: 0x35CFFF)
    static let silver = Color(hex: 0xD7DFEE)
    static let ink = Color(hex: 0x181E33)
}

enum TigaArtwork {
    static let peek: NSImage? = load("tiga-peek")
    static let full: NSImage? = load("tiga-full")

    private static func load(_ name: String) -> NSImage? {
        if let bundleURL = Bundle.main.resourceURL?
            .appendingPathComponent("Themes/Tiga/\(name).png"),
           FileManager.default.fileExists(atPath: bundleURL.path),
           let image = NSImage(contentsOf: bundleURL) {
            return image
        }
        let cwdURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/Themes/Tiga/\(name).png")
        if FileManager.default.fileExists(atPath: cwdURL.path),
           let image = NSImage(contentsOf: cwdURL) {
            return image
        }
        return nil
    }
}

/// Dimensional Ultraman Tiga Multi-Type Chest Armor & Sparklence Light-Field:
/// cylindrical molded suit torso lighting, real micro-pebble tokusatsu neoprene grain,
/// padded crimson/violet side armor planes framing the text zone, wide molded golden V-protector ribs,
/// and a deeply recessed faceted crystal Color Timer.
struct TigaBackdrop: View {
    let palette: ThemePalette

    var body: some View {
        ZStack {
            // 1. Cylindrical sculpted suit torso shading: luminous center sternum falling softly to shaded flanks
            LinearGradient(
                stops: palette.isDark
                    ? [
                        .init(color: Color(hex: 0x0B0F1B), location: 0.0),
                        .init(color: Color(hex: 0x19213A), location: 0.34),
                        .init(color: Color(hex: 0x222C4A), location: 0.50),
                        .init(color: Color(hex: 0x182038), location: 0.66),
                        .init(color: Color(hex: 0x090D18), location: 1.0)
                    ]
                    : [
                        .init(color: Color(hex: 0xDCE3F2), location: 0.0),
                        .init(color: Color(hex: 0xF1F4FB), location: 0.30),
                        .init(color: Color(hex: 0xFAFCFF), location: 0.50),
                        .init(color: Color(hex: 0xEFF3FA), location: 0.70),
                        .init(color: Color(hex: 0xD8E0F0), location: 1.0)
                    ],
                startPoint: .leading,
                endPoint: .trailing
            )

            // Vertical upper-chest satin roll-off toward lower waist
            LinearGradient(
                colors: palette.isDark
                    ? [Color.white.opacity(0.06), .clear, Color.black.opacity(0.28)]
                    : [Color.white.opacity(0.45), .clear, Color(hex: 0x4E5C82).opacity(0.11)],
                startPoint: .top,
                endPoint: .bottom
            )

            // 2. Real molded tokusatsu neoprene pebble texture across the entire suit
            CollabTextureView(kind: .neoprene(dark: palette.isDark))
                .equatable()
                .opacity(palette.isDark ? 0.58 : 0.62)

            Canvas { context, size in
                let w = size.width
                let h = size.height
                let dark = palette.isDark
                let cx = w * 0.5
                let timerY = h * 0.68

                // 3. Multi-Type Crimson upper-shoulder flanks framing the writing column + padded suit seam edge
                for side: CGFloat in [-1, 1] {
                    var crimson = Path()
                    crimson.move(to: CGPoint(x: side < 0 ? 0 : w, y: 0))
                    crimson.addLine(to: CGPoint(x: cx + side * w * 0.37, y: 0))
                    crimson.addQuadCurve(
                        to: CGPoint(x: cx + side * w * 0.08, y: timerY - 12),
                        control: CGPoint(x: cx + side * w * 0.31, y: h * 0.38)
                    )
                    crimson.addQuadCurve(
                        to: CGPoint(x: side < 0 ? 0 : w, y: h * 0.56),
                        control: CGPoint(x: cx + side * w * 0.36, y: h * 0.58)
                    )
                    crimson.closeSubpath()
                    context.fill(
                        crimson,
                        with: .linearGradient(
                            Gradient(colors: [
                                TigaColors.crimson.opacity(dark ? 0.36 : 0.21),
                                Color(hex: 0x8F1828).opacity(dark ? 0.22 : 0.11)
                            ]),
                            startPoint: CGPoint(x: side < 0 ? 0 : w, y: 0),
                            endPoint: CGPoint(x: cx, y: timerY)
                        )
                    )
                }

                // 4. Royal Purple lower waist/rib armor planes with molded suit volume
                for side: CGFloat in [-1, 1] {
                    var purple = Path()
                    purple.move(to: CGPoint(x: side < 0 ? 0 : w, y: h * 0.60))
                    purple.addQuadCurve(
                        to: CGPoint(x: cx + side * w * 0.26, y: h),
                        control: CGPoint(x: cx + side * w * 0.36, y: h * 0.78)
                    )
                    purple.addLine(to: CGPoint(x: side < 0 ? 0 : w, y: h))
                    purple.closeSubpath()
                    context.fill(
                        purple,
                        with: .linearGradient(
                            Gradient(colors: [
                                TigaColors.violet.opacity(dark ? 0.38 : 0.19),
                                Color(hex: 0x241654).opacity(dark ? 0.24 : 0.10)
                            ]),
                            startPoint: CGPoint(x: side < 0 ? 0 : w, y: h * 0.60),
                            endPoint: CGPoint(x: cx, y: h)
                        )
                    )
                }

                // 5. Recessed padded neoprene chest-seam crease between upper crimson/silver and lower violet ribs
                var chestSeam = Path()
                chestSeam.move(to: CGPoint(x: 0, y: h * 0.58))
                chestSeam.addQuadCurve(to: CGPoint(x: cx, y: timerY + 34), control: CGPoint(x: w * 0.26, y: h * 0.70))
                chestSeam.addQuadCurve(to: CGPoint(x: w, y: h * 0.58), control: CGPoint(x: w * 0.74, y: h * 0.70))
                context.stroke(chestSeam, with: .color(Color.black.opacity(dark ? 0.45 : 0.15)), lineWidth: 2.4)
                var seamLip = context
                seamLip.translateBy(x: 0, y: -1.3)
                seamLip.stroke(chestSeam, with: .color(Color.white.opacity(dark ? 0.18 : 0.65)), lineWidth: 1.0)

                // 6. Molded satin-gold V-Chest Protector ribs framing outside the text zone
                for side: CGFloat in [-1, 1] {
                    var goldBand = Path()
                    goldBand.move(to: CGPoint(x: cx + side * w * 0.44, y: 0))
                    goldBand.addQuadCurve(
                        to: CGPoint(x: cx + side * 7, y: timerY + 14),
                        control: CGPoint(x: cx + side * w * 0.35, y: h * 0.46)
                    )
                    goldBand.addLine(to: CGPoint(x: cx + side * 15, y: timerY - 4))
                    goldBand.addQuadCurve(
                        to: CGPoint(x: cx + side * w * 0.36, y: 0),
                        control: CGPoint(x: cx + side * w * 0.29, y: h * 0.40)
                    )
                    goldBand.closeSubpath()

                    // Soft neoprene depression shadow underneath raised protector rib
                    var ribShadow = context
                    ribShadow.translateBy(x: side * 1.6, y: 2.6)
                    ribShadow.fill(goldBand, with: .color(Color.black.opacity(dark ? 0.42 : 0.16)))

                    context.fill(
                        goldBand,
                        with: .linearGradient(
                            Gradient(colors: [
                                Color(hex: 0xFFF7CE).opacity(dark ? 0.54 : 0.55),
                                TigaColors.gold.opacity(dark ? 0.48 : 0.42),
                                Color(hex: 0x8C5E0F).opacity(dark ? 0.44 : 0.32)
                            ]),
                            startPoint: CGPoint(x: cx + side * w * 0.42, y: 0),
                            endPoint: CGPoint(x: cx, y: timerY + 12)
                        )
                    )
                    context.stroke(goldBand, with: .color(Color(hex: 0xFFF5BE).opacity(dark ? 0.55 : 0.62)), lineWidth: 1.0)
                }

                // 7. Deeply recessed faceted Crystal Color Timer
                let socketRect = CGRect(x: cx - 56, y: timerY - 56, width: 112, height: 112)
                context.fill(
                    Path(ellipseIn: socketRect),
                    with: .radialGradient(
                        Gradient(colors: [
                            TigaColors.cyan.opacity(dark ? 0.32 : 0.22),
                            Color(hex: 0x091022).opacity(dark ? 0.38 : 0.08),
                            .clear
                        ]),
                        center: CGPoint(x: cx, y: timerY),
                        startRadius: 4,
                        endRadius: 56
                    )
                )

                // Restrained horizontal energy sheen
                var flare = Path()
                flare.move(to: CGPoint(x: cx - 68, y: timerY))
                flare.addQuadCurve(to: CGPoint(x: cx + 68, y: timerY), control: CGPoint(x: cx, y: timerY - 2.2))
                flare.addQuadCurve(to: CGPoint(x: cx - 68, y: timerY), control: CGPoint(x: cx, y: timerY + 2.2))
                flare.closeSubpath()
                context.fill(flare, with: .color(Color(hex: 0xCEF9FF).opacity(dark ? 0.30 : 0.28)))

                // Molded dark socket ring around bezel
                let bw: CGFloat = 21, bh: CGFloat = 28
                var socketDiamond = Path()
                socketDiamond.move(to: CGPoint(x: cx, y: timerY - bh - 3))
                socketDiamond.addLine(to: CGPoint(x: cx + bw + 3, y: timerY))
                socketDiamond.addLine(to: CGPoint(x: cx, y: timerY + bh + 3))
                socketDiamond.addLine(to: CGPoint(x: cx - bw - 3, y: timerY))
                socketDiamond.closeSubpath()
                context.stroke(socketDiamond, with: .color(Color.black.opacity(dark ? 0.55 : 0.20)), lineWidth: 2.0)

                var bezel = Path()
                bezel.move(to: CGPoint(x: cx, y: timerY - bh))
                bezel.addLine(to: CGPoint(x: cx + bw, y: timerY))
                bezel.addLine(to: CGPoint(x: cx, y: timerY + bh))
                bezel.addLine(to: CGPoint(x: cx - bw, y: timerY))
                bezel.closeSubpath()
                context.fill(
                    bezel,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(hex: 0xFFF3BA).opacity(dark ? 0.62 : 0.58),
                            TigaColors.gold.opacity(dark ? 0.48 : 0.42),
                            Color(hex: 0x7A4F0A).opacity(dark ? 0.45 : 0.34)
                        ]),
                        startPoint: CGPoint(x: cx - bw, y: timerY - bh),
                        endPoint: CGPoint(x: cx + bw, y: timerY + bh)
                    )
                )
                context.stroke(bezel, with: .color(Color(hex: 0xFFF3B8).opacity(dark ? 0.72 : 0.68)), lineWidth: 1.2)

                let cw: CGFloat = 14, ch: CGFloat = 19.5
                var core = Path()
                core.move(to: CGPoint(x: cx, y: timerY - ch))
                core.addLine(to: CGPoint(x: cx + cw, y: timerY))
                core.addLine(to: CGPoint(x: cx, y: timerY + ch))
                core.addLine(to: CGPoint(x: cx - cw, y: timerY))
                core.closeSubpath()
                context.fill(
                    core,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(hex: 0xF2FEFF).opacity(dark ? 0.78 : 0.72),
                            TigaColors.cyan.opacity(dark ? 0.64 : 0.52),
                            Color(hex: 0x1680E0).opacity(dark ? 0.48 : 0.38)
                        ]),
                        startPoint: CGPoint(x: cx, y: timerY - ch),
                        endPoint: CGPoint(x: cx, y: timerY + ch)
                    )
                )
                // Upper-left facet crystal glint
                var glintFacet = Path()
                glintFacet.move(to: CGPoint(x: cx, y: timerY - ch + 1))
                glintFacet.addLine(to: CGPoint(x: cx, y: timerY))
                glintFacet.addLine(to: CGPoint(x: cx - cw + 1.5, y: timerY))
                glintFacet.closeSubpath()
                context.fill(glintFacet, with: .color(Color.white.opacity(dark ? 0.24 : 0.34)))
                context.stroke(core, with: .color(Color.white.opacity(dark ? 0.68 : 0.78)), lineWidth: 0.9)

                // 8. Ascending Sparklence energy motes
                let motes: [(CGFloat, CGFloat, CGFloat, Bool)] = [
                    (cx - 28, timerY - 46, 2.0, true),
                    (cx + 34, timerY - 64, 1.7, false),
                    (cx - 14, timerY - 92, 1.5, false),
                    (cx + 22, timerY - 34, 1.9, true)
                ]
                for (mx, my, mr, isCyan) in motes {
                    context.fill(
                        Path(ellipseIn: CGRect(x: mx - mr, y: my - mr, width: mr * 2, height: mr * 2)),
                        with: .color((isCyan ? TigaColors.cyan : Color(hex: 0xFFE88A)).opacity(dark ? 0.44 : 0.42))
                    )
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: palette.isDark
                            ? [TigaColors.cyan.opacity(0.32), TigaColors.gold.opacity(0.28), TigaColors.violet.opacity(0.30)]
                            : [TigaColors.crimson.opacity(0.22), TigaColors.gold.opacity(0.36), TigaColors.violet.opacity(0.24)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .padding(0.5)
        }
        .allowsHitTesting(false)
    }
}

/// Sculpted satin-neoprene Ultra-armor pod control enclosure (distinct organic curves + golden suit piping).
struct TigaControlSurface: View {
    let palette: ThemePalette
    var radius: CGFloat = 13

    var body: some View {
        let shape = TigaPodShape(corner: min(10, radius * 0.78))
        ZStack {
            // Subtle molded neoprene recess shadow
            shape
                .fill(Color.black.opacity(palette.isDark ? 0.45 : 0.10))
                .offset(y: 1.2)
            shape
                .fill(
                    LinearGradient(
                        colors: palette.isDark
                            ? [Color(hex: 0x263152), Color(hex: 0x161D36), Color(hex: 0x11172B)]
                            : [Color(hex: 0xFFFFFF), Color(hex: 0xEEF2FA), Color(hex: 0xDDE4F4)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: palette.isDark
                                ? [TigaColors.cyan.opacity(0.62), TigaColors.gold.opacity(0.45), TigaColors.violet.opacity(0.55)]
                                : [TigaColors.gold.opacity(0.75), TigaColors.violet.opacity(0.40), TigaColors.crimson.opacity(0.32)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.15
                    )
                )
                .overlay(
                    shape.inset(by: 1.4)
                        .strokeBorder(Color.white.opacity(palette.isDark ? 0.14 : 0.80), lineWidth: 0.65)
                )
        }
        .allowsHitTesting(false)
    }
}

/// Physical molded Ultra-chest armor trigger button with side-wall thickness and Color-Timer sheen.
struct TigaSaveSurface: View {
    let palette: ThemePalette
    let pressed: Bool

    var body: some View {
        let shape = TigaPodShape(corner: 9)
        ZStack {
            // Raised molded side wall that depresses on click
            shape
                .fill(palette.isDark ? Color(hex: 0x0B5A8C) : Color(hex: 0x2B1966))
                .offset(y: pressed ? 0.5 : 2.2)

            shape
                .fill(
                    LinearGradient(
                        colors: palette.isDark
                            ? [Color(hex: 0x82ECFF), palette.accent, Color(hex: 0x189CE0)]
                            : [Color(hex: 0x6A4BC9), palette.accent, Color(hex: 0x38207A)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .opacity(pressed ? 0.88 : 1)
                .overlay(
                    shape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity(pressed ? 0.05 : 0.24), .clear, Color.black.opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                )
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: palette.isDark
                                ? [Color.white.opacity(0.82), TigaColors.cyan, TigaColors.gold.opacity(0.65)]
                                : [Color(hex: 0xFFF0AE), TigaColors.gold, TigaColors.gold.opacity(0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.3
                    )
                )
                .overlay(
                    shape.inset(by: 2.0)
                        .strokeBorder(Color.white.opacity(pressed ? 0.12 : 0.30), lineWidth: 0.65)
                )
        }
        .shadow(
            color: (palette.isDark ? TigaColors.cyan : TigaColors.violet).opacity(pressed ? 0.12 : 0.34),
            radius: pressed ? 2 : 5,
            y: pressed ? 0 : 1.5
        )
        .allowsHitTesting(false)
    }
}

/// Heroic Ultraman Tiga bust with subtle Sparklence horizon aura integrating cleanly into the suit collar.
struct TigaTitlePeek: View {
    let dark: Bool

    var body: some View {
        if let image = TigaArtwork.peek {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(height: 31)
                .background {
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [
                                    TigaColors.cyan.opacity(dark ? 0.34 : 0.24),
                                    TigaColors.gold.opacity(dark ? 0.14 : 0.10),
                                    .clear
                                ],
                                center: .center,
                                startRadius: 1,
                                endRadius: 18
                            )
                        )
                        .frame(width: 34, height: 14)
                        .offset(y: 9)
                }
                .shadow(color: dark ? TigaColors.cyan.opacity(0.38) : .clear, radius: dark ? 2.5 : 0)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }
}

/// Unified collectible collaboration card in the theme picker.
struct TigaCover: View {
    let name: String
    let selected: Bool
    let dark: Bool

    var body: some View {
        let palette = ThemePalette.tiga(dark: dark)
        CollaborationCardShell(
            name: name,
            badge: dark ? L("闪耀夜") : L("复合型"),
            subtitle: L("光之巨人联名"),
            spineColors: [TigaColors.crimson, TigaColors.gold, TigaColors.violet, TigaColors.cyan],
            dotColors: [TigaColors.crimson, TigaColors.gold, TigaColors.violet, TigaColors.cyan],
            badgeFill: dark ? TigaColors.cyan : TigaColors.violet,
            badgeInk: dark ? Color(hex: 0x0B1522) : .white,
            palette: palette,
            selected: selected
        ) {
            ZStack {
                LinearGradient(
                    colors: dark
                        ? [Color(hex: 0x1A223D), Color(hex: 0x101526)]
                        : [Color(hex: 0xF8FAFF), Color(hex: 0xE8EEF9)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Canvas { context, size in
                    var beam = Path()
                    beam.move(to: CGPoint(x: size.width * 0.44, y: size.height))
                    beam.addLine(to: CGPoint(x: size.width * 0.72, y: 0))
                    beam.addLine(to: CGPoint(x: size.width * 0.90, y: 0))
                    beam.addLine(to: CGPoint(x: size.width * 0.62, y: size.height))
                    beam.closeSubpath()
                    context.fill(beam, with: .color(TigaColors.cyan.opacity(dark ? 0.14 : 0.16)))

                    var goldRay = Path()
                    goldRay.move(to: CGPoint(x: size.width * 0.38, y: size.height))
                    goldRay.addLine(to: CGPoint(x: size.width * 0.66, y: 0))
                    context.stroke(goldRay, with: .color(TigaColors.gold.opacity(dark ? 0.32 : 0.42)), lineWidth: 1.2)
                }
            }
        } artwork: {
            if let image = TigaArtwork.full {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(height: 60)
                    .shadow(color: dark ? TigaColors.cyan.opacity(0.32) : TigaColors.violet.opacity(0.16), radius: 2.5, y: 1)
            }
        }
    }
}
