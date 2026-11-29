import SwiftUI

private struct HeroPaletteKey: EnvironmentKey {
    static let defaultValue: ThemePalette? = nil
}

extension EnvironmentValues {
    var heroPalette: ThemePalette? {
        get { self[HeroPaletteKey.self] }
        set { self[HeroPaletteKey.self] = newValue }
    }
}

/// Shared unified card shell for all collaboration themes in the theme picker.
/// Same corner geometry, height, typography, pill badge, swatch row, and selection indicator.
struct CollaborationCardShell<Background: View, Artwork: View>: View {
    let name: String
    let badge: String
    let subtitle: String
    let spineColors: [Color]
    let dotColors: [Color]
    let badgeFill: Color
    let badgeInk: Color
    let palette: ThemePalette
    let selected: Bool
    var nameFont: Font? = nil
    @ViewBuilder let background: () -> Background
    @ViewBuilder let artwork: () -> Artwork

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        ZStack(alignment: .trailing) {
            background()
                .allowsHitTesting(false)

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(name)
                            .font(nameFont ?? .system(size: 15.5, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Text(badge)
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(badgeInk)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(badgeFill))
                    }
                    HStack(spacing: 5) {
                        ForEach(Array(dotColors.enumerated()), id: \.offset) { _, dot in
                            Circle()
                                .fill(dot)
                                .frame(width: 6.5, height: 6.5)
                                .overlay(Circle().stroke(palette.ink.opacity(0.20), lineWidth: 0.6))
                        }
                        Text(subtitle)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.muted)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.leading, 2)
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                artwork()
                    .frame(width: 78, height: 60, alignment: .center)
                    .allowsHitTesting(false)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(selected ? palette.accent : palette.muted.opacity(0.65))
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .frame(maxHeight: .infinity)
        }
        .frame(height: 74)
        .overlay(alignment: .leading) {
            VStack(spacing: 0) {
                ForEach(Array(spineColors.enumerated()), id: \.offset) { _, color in
                    color
                }
            }
            .frame(width: 4.5)
        }
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                selected ? palette.accent : palette.ink.opacity(palette.isDark ? 0.22 : 0.16),
                lineWidth: selected ? 1.8 : 1.0
            )
        )
        .shadow(
            color: selected ? palette.accent.opacity(palette.isDark ? 0.28 : 0.18) : .clear,
            radius: selected ? 4 : 0, y: selected ? 1 : 0
        )
        .contentShape(shape)
    }
}

enum HeroSkin: String, CaseIterable {
    case ironMan = "iron-man"
    case wukong
    case batman

    var preset: ThemePreset {
        switch self {
        case .ironMan:
            return ThemePreset(id: rawValue, name: "钢铁侠", colors: [ThemePalette.rgb(0xB01D24)], intensity: 0.3, material: .grain, grain: 0)
        case .wukong:
            return ThemePreset(id: rawValue, name: "孙悟空", colors: [ThemePalette.rgb(0xA8261E)], intensity: 0.3, material: .grain, grain: 0.25)
        case .batman:
            return ThemePreset(id: rawValue, name: "蝙蝠侠", colors: [ThemePalette.rgb(0x1E2534)], intensity: 0.3, material: .grain, grain: 0)
        }
    }

    var subtitle: String {
        switch self {
        case .ironMan: return L("战甲座舱")
        case .wukong: return L("大圣战甲")
        case .batman: return L("暗夜骑士")
        }
    }

    var collabLabel: String {
        switch self {
        case .ironMan: return L("斯塔克联名")
        case .wukong: return L("齐天大圣联名")
        case .batman: return L("哥谭暗夜联名")
        }
    }

    var foil: Color {
        switch self {
        case .ironMan: return Color(hex: 0xEBC35E)
        case .wukong: return Color(hex: 0xDBA843)
        case .batman: return Color(hex: 0xF2C94C)
        }
    }

    var display: Color { Color(hex: 0x4BE2FF) }

    func palette(dark: Bool) -> ThemePalette {
        let paper: UInt, ink: UInt, accent: UInt, muted: UInt, glow: UInt, onAccent: UInt
        let stops: [Color]
        switch (self, dark) {
        case (.ironMan, false):
            (paper, ink, accent, muted, glow, onAccent) = (0xE7EDF4, 0x141D29, 0xAF1B22, 0x455669, 0xD3DFEC, 0xFFF8EE)
            stops = [Color(hex: 0xC9232B), foil, Color(hex: 0x38D4FF)]
        case (.ironMan, true):
            (paper, ink, accent, muted, glow, onAccent) = (0x0D1520, 0xEDF6FF, 0x4BE2FF, 0x9CB6D0, 0x1A293D, 0x071622)
            stops = [Color(hex: 0xC9232B), foil, Color(hex: 0x38D4FF)]
        case (.wukong, false):
            (paper, ink, accent, muted, glow, onAccent) = (0xFAF0D5, 0x26180E, 0xA6231B, 0x664E37, 0xEDD8A6, 0xFFF9EC)
            stops = [Color(hex: 0xB52B22), foil, Color(hex: 0x2E7D6F)]
        case (.wukong, true):
            (paper, ink, accent, muted, glow, onAccent) = (0x19130E, 0xF8ECD2, 0xEEB943, 0xC6B08E, 0x2E241A, 0x20140A)
            stops = [Color(hex: 0xB52B22), foil, Color(hex: 0x2E7D6F)]
        case (.batman, false):
            (paper, ink, accent, muted, glow, onAccent) = (0xE8ECF2, 0x12161F, 0x1E2534, 0x4A5468, 0xD4DCE6, 0xF7D154)
            stops = [Color(hex: 0x1A202C), foil, Color(hex: 0x526076)]
        case (.batman, true):
            (paper, ink, accent, muted, glow, onAccent) = (0x0C0F14, 0xEEF2F7, 0xF2C94C, 0x94A0B4, 0x19202B, 0x11141B)
            stops = [Color(hex: 0x1A202C), foil, Color(hex: 0x526076)]
        }
        return ThemePalette(
            paper: Color(hex: paper),
            paperGlow: Color(hex: glow),
            gradientEnd: Color(hex: paper),
            stops: stops,
            ink: Color(hex: ink),
            muted: Color(hex: muted),
            accent: Color(hex: accent),
            onAccent: Color(hex: onAccent),
            nsPaper: ThemePalette.rgb(paper),
            nsInk: ThemePalette.rgb(ink),
            nsAccent: ThemePalette.rgb(accent),
            isDark: dark,
            isFlat: true,
            heroSkin: self
        )
    }
}

struct HeroCover: View {
    let skin: HeroSkin
    let name: String
    let selected: Bool
    let dark: Bool

    var body: some View {
        let palette = skin.palette(dark: dark)
        switch skin {
        case .ironMan:
            let crimson = Color(hex: 0xB81D24)
            let gold = skin.foil
            let cyan = skin.display
            CollaborationCardShell(
                name: name,
                badge: "MARK 85",
                subtitle: skin.collabLabel,
                spineColors: [crimson, gold, cyan],
                dotColors: [crimson, gold, cyan, Color(hex: 0x3B4A5E)],
                badgeFill: dark ? cyan : crimson,
                badgeInk: dark ? Color(hex: 0x081724) : Color(hex: 0xFFF8EE),
                palette: palette,
                selected: selected
            ) {
                ZStack {
                    LinearGradient(
                        colors: dark
                            ? [Color(hex: 0x1A2438), Color(hex: 0x0E1521)]
                            : [Color(hex: 0xF9FBFF), Color(hex: 0xEAEFF7)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Canvas { context, size in
                        let c = CGPoint(x: size.width * 0.72, y: size.height * 0.5)
                        context.stroke(Path(ellipseIn: CGRect(x: c.x - 42, y: c.y - 42, width: 84, height: 84)),
                                       with: .color(cyan.opacity(dark ? 0.20 : 0.16)),
                                       style: StrokeStyle(lineWidth: 1, dash: [14, 5]))
                        context.stroke(Path(ellipseIn: CGRect(x: c.x - 28, y: c.y - 28, width: 56, height: 56)),
                                       with: .color(gold.opacity(dark ? 0.25 : 0.28)), lineWidth: 0.9)
                    }
                }
            } artwork: {
                if let hero = HeroThemeArtwork.ironMan {
                    Image(nsImage: hero)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(height: 60)
                        .shadow(color: dark ? cyan.opacity(0.28) : crimson.opacity(0.16), radius: 2, y: 1)
                } else {
                    HeroEmblem()
                        .frame(width: 54, height: 54)
                }
            }
        case .wukong:
            let cinnabar = Color(hex: 0xA8261E)
            let gold = skin.foil
            let jade = Color(hex: 0x2E7D6F)
            CollaborationCardShell(
                name: name,
                badge: skin.subtitle,
                subtitle: skin.collabLabel,
                spineColors: [cinnabar, gold, jade, cinnabar],
                dotColors: [cinnabar, gold, jade, Color(hex: 0x4A382B)],
                badgeFill: dark ? gold : cinnabar,
                badgeInk: dark ? Color(hex: 0x21150B) : Color(hex: 0xFFF8EB),
                palette: palette,
                selected: selected
            ) {
                LinearGradient(
                    colors: dark
                        ? [Color(hex: 0x241B16), Color(hex: 0x16110E)]
                        : [Color(hex: 0xFDF6E7), Color(hex: 0xF3E2BE)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } artwork: {
                if let hero = WukongArtwork.hero {
                    Image(nsImage: hero)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(height: 60)
                        .shadow(color: dark ? Color(hex: 0xFFE680).opacity(0.28) : Color(hex: 0x8F5A0E).opacity(0.18), radius: 2, y: 1)
                } else {
                    WukongEmblem(dark: dark)
                        .frame(width: 68, height: 54)
                }
            }
        case .batman:
            let obsidian = Color(hex: 0x181D27)
            let slate = Color(hex: 0x3D485C)
            let gold = skin.foil
            let steel = Color(hex: 0x6E7C94)
            CollaborationCardShell(
                name: name,
                badge: skin.subtitle,
                subtitle: skin.collabLabel,
                spineColors: [obsidian, slate, gold, obsidian],
                dotColors: [obsidian, slate, gold, steel],
                badgeFill: dark ? gold : obsidian,
                badgeInk: dark ? Color(hex: 0x11141B) : gold,
                palette: palette,
                selected: selected
            ) {
                ZStack {
                    LinearGradient(
                        colors: dark
                            ? [Color(hex: 0x1A202B), Color(hex: 0x0C0F15)]
                            : [Color(hex: 0xF4F6FA), Color(hex: 0xDFE5EE)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    // Gotham Bat-Signal diagonal amber searchlight beam across the right side of the card
                    Canvas { context, size in
                        var beam = Path()
                        beam.move(to: CGPoint(x: size.width * 0.48, y: size.height))
                        beam.addLine(to: CGPoint(x: size.width * 0.66, y: 0))
                        beam.addLine(to: CGPoint(x: size.width * 0.90, y: 0))
                        beam.addLine(to: CGPoint(x: size.width * 0.72, y: size.height))
                        beam.closeSubpath()
                        context.fill(
                            beam,
                            with: .linearGradient(
                                Gradient(colors: [gold.opacity(dark ? 0.16 : 0.24), gold.opacity(0)]),
                                startPoint: CGPoint(x: size.width * 0.72, y: size.height * 0.2),
                                endPoint: CGPoint(x: size.width * 0.56, y: size.height)
                            )
                        )
                    }
                }
            } artwork: {
                if let hero = HeroThemeArtwork.batman {
                    Image(nsImage: hero)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(height: 60)
                        .shadow(color: dark ? gold.opacity(0.26) : Color.black.opacity(0.18), radius: 2, y: 1)
                } else {
                    BatmanEmblem(dark: dark)
                        .frame(width: 58, height: 58)
                }
            }
        }
    }
}

/// Sculpted tactical Batman Cowl bust with pointed bat-ears, glowing Detective-Mode white eyes,
/// cold-steel rim highlights, and Bat-Signal amber spotlight halo.
struct BatmanEmblem: View {
    let dark: Bool

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 72
            var drawing = context
            drawing.translateBy(x: (size.width - 72 * scale) / 2, y: (size.height - 72 * scale) / 2)
            drawing.scaleBy(x: scale, y: scale)

            let gold = Color(hex: 0xF2C94C)
            // Bat-Signal spotlight disc behind the cowl
            drawing.fill(
                Path(ellipseIn: CGRect(x: 7, y: 9, width: 58, height: 58)),
                with: .radialGradient(
                    Gradient(colors: [gold.opacity(dark ? 0.34 : 0.42), gold.opacity(dark ? 0.10 : 0.14), gold.opacity(0)]),
                    center: CGPoint(x: 36, y: 38), startRadius: 4, endRadius: 30
                )
            )
            drawing.stroke(
                Path(ellipseIn: CGRect(x: 8, y: 10, width: 56, height: 56)),
                with: .color(gold.opacity(dark ? 0.55 : 0.70)),
                lineWidth: 1.0
            )

            // Armored shoulders & scalloped cape collar
            let cape = contour([(12, 65), (18, 52), (26, 48), (46, 48), (54, 52), (60, 65), (48, 63), (36, 66), (24, 63)])
            drawing.fill(
                cape,
                with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x2A3242), Color(hex: 0x11151E)]),
                    startPoint: CGPoint(x: 36, y: 48), endPoint: CGPoint(x: 36, y: 66)
                )
            )

            // Sculpted obsidian cowl with razor-sharp pointed bat ears
            let cowl = contour([
                (21, 5), (26, 20), (36, 18), (46, 20), (51, 5),
                (52, 27), (54, 41), (49, 54), (42, 61), (30, 61),
                (23, 54), (18, 41), (20, 27)
            ])
            drawing.fill(
                cowl,
                with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x394356), Color(hex: 0x1A202C), Color(hex: 0x0C0F16)]),
                    startPoint: CGPoint(x: 20, y: 8), endPoint: CGPoint(x: 52, y: 58)
                )
            )
            // Cold-steel rim light tracing ears & temples
            drawing.stroke(cowl, with: .color(Color(hex: 0x8EA0BC).opacity(dark ? 0.65 : 0.45)), lineWidth: 0.95)

            // Sculpted jaw cutout (chiseled lower face & chin)
            let jaw = contour([(25, 45), (30, 44), (36, 46), (42, 44), (47, 45), (44, 56), (39, 60), (33, 60), (28, 56)])
            drawing.fill(
                jaw,
                with: .linearGradient(
                    Gradient(colors: [Color(hex: 0xD8B49B), Color(hex: 0x9C7864), Color(hex: 0x62493D)]),
                    startPoint: CGPoint(x: 30, y: 45), endPoint: CGPoint(x: 44, y: 60)
                )
            )
            // Stern determined mouth shadow
            drawing.stroke(
                contour([(31, 53.5), (36, 52.8), (41, 53.5)], closed: false),
                with: .color(Color(hex: 0x2A1C16).opacity(0.85)),
                style: StrokeStyle(lineWidth: 1.25, lineCap: .round)
            )

            // Brooding angled brow ridge + piercing glowing white Detective-Mode triangular lens eyes
            for side: CGFloat in [-1, 1] {
                func mirrored(_ points: [(CGFloat, CGFloat)]) -> [(CGFloat, CGFloat)] {
                    points.map { (36 + $0.0 * side, $0.1) }
                }
                let eye = contour(mirrored([(3.5, 39.5), (13.5, 34.5), (12.0, 40.0)]))
                drawing.fill(eye, with: .color(Color(hex: 0xF5FAFF)))
                drawing.stroke(
                    contour(mirrored([(2.5, 35.5), (14.5, 31.5)]), closed: false),
                    with: .color(Color(hex: 0x7A8BA8).opacity(0.55)),
                    style: StrokeStyle(lineWidth: 0.9, lineCap: .round)
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func contour(_ points: [(CGFloat, CGFloat)], closed: Bool = true) -> Path {
        Path { path in
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            if closed { path.closeSubpath() }
        }
    }
}

enum HeroThemeArtwork {
    static let ironMan: NSImage? = load(folder: "IronMan", name: "iron-man-hero")
    static let batman: NSImage? = load(folder: "Batman", name: "batman-hero")

    private static func load(folder: String, name: String) -> NSImage? {
        if let bundleURL = Bundle.main.resourceURL?
            .appendingPathComponent("Themes/\(folder)/\(name).png"),
           FileManager.default.fileExists(atPath: bundleURL.path),
           let image = NSImage(contentsOf: bundleURL) {
            return image
        }
        let cwdURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/Themes/\(folder)/\(name).png")
        if FileManager.default.fileExists(atPath: cwdURL.path),
           let image = NSImage(contentsOf: cwdURL) {
            return image
        }
        return nil
    }
}

enum WukongArtwork {
    static let hero: NSImage? = load("wukong-hero")

    private static func load(_ name: String) -> NSImage? {
        if let bundleURL = Bundle.main.resourceURL?
            .appendingPathComponent("Themes/Wukong/\(name).png"),
           FileManager.default.fileExists(atPath: bundleURL.path),
           let image = NSImage(contentsOf: bundleURL) {
            return image
        }
        let cwdURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/Themes/Wukong/\(name).png")
        if FileManager.default.fileExists(atPath: cwdURL.path),
           let image = NSImage(contentsOf: cwdURL) {
            return image
        }
        return nil
    }
}

/// Crisp metallic Mark 85 helmet emblem with glowing cyan eyes and Stark HUD ring.
struct HeroEmblem: View {
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 72
            var drawing = context
            drawing.translateBy(x: (size.width - 72 * scale) / 2, y: (size.height - 72 * scale) / 2)
            drawing.scaleBy(x: scale, y: scale)
            armor(in: drawing)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func armor(in drawing: GraphicsContext) {
        let shell = contour([(36, 4), (49, 7), (58, 15), (61, 29), (58, 48), (50, 61), (43, 66), (29, 66),
                             (22, 61), (14, 48), (11, 29), (14, 15), (23, 7)])
        let mask = contour([(16, 20), (23, 12), (30, 13), (32, 20), (40, 20), (42, 13), (49, 12), (56, 20),
                             (57, 32), (52, 44), (53, 51), (46, 59), (41, 63), (31, 63), (26, 59), (19, 51), (20, 44), (15, 32)])
        drawing.stroke(Path(ellipseIn: CGRect(x: 3, y: 3, width: 66, height: 66)),
                       with: .color(Color(hex: 0x4BE2FF).opacity(0.45)), style: StrokeStyle(lineWidth: 1.1, dash: [28, 7, 4, 8]))
        drawing.fill(shell, with: .linearGradient(Gradient(colors: [Color(hex: 0xE63638), Color(hex: 0xA31820), Color(hex: 0x5A0F16)]),
                                                  startPoint: CGPoint(x: 16, y: 5), endPoint: CGPoint(x: 60, y: 61)))
        drawing.stroke(shell, with: .color(Color(hex: 0xF5A888).opacity(0.7)), lineWidth: 0.9)
        drawing.fill(mask, with: .linearGradient(Gradient(stops: [
            .init(color: Color(hex: 0xFFF0B2), location: 0), .init(color: Color(hex: 0xE3AC44), location: 0.55),
            .init(color: Color(hex: 0xF7D57E), location: 0.58), .init(color: Color(hex: 0xA66722), location: 1)
        ]), startPoint: CGPoint(x: 19, y: 12), endPoint: CGPoint(x: 53, y: 62)))
        drawing.stroke(mask, with: .color(Color(hex: 0x45201C)), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))
        for side: CGFloat in [-1, 1] {
            func mirrored(_ points: [(CGFloat, CGFloat)]) -> [(CGFloat, CGFloat)] {
                points.map { (36 + $0.0 * side, $0.1) }
            }
            drawing.fill(contour(mirrored([(4, 35), (19, 31), (17, 39), (5, 41)])), with: .color(Color(hex: 0x1A222E)))
            drawing.fill(contour(mirrored([(6, 36), (17, 33), (15.5, 37), (6.5, 38.8)])), with: .color(Color(hex: 0xAEFAFF)))
            drawing.stroke(contour(mirrored([(17, 43), (13, 47), (9, 55), (4, 57)]), closed: false),
                           with: .color(Color(hex: 0x78441E)), lineWidth: 1.1)
        }
        drawing.stroke(contour([(28, 55), (31, 52), (41, 52), (44, 55)], closed: false),
                       with: .color(Color(hex: 0x4D261D)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
    }

    private func contour(_ points: [(CGFloat, CGFloat)], closed: Bool = true) -> Path {
        Path { path in
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            if closed { path.closeSubpath() }
        }
    }
}

/// Dignified Chinese gilded crest for Sun Wukong: golden sun disc, phoenix feathers, golden headband, Ruyi Jingu Bang, and auspicious clouds.
struct WukongEmblem: View {
    let dark: Bool

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 88, size.height / 64)
            var drawing = context
            drawing.translateBy(x: (size.width - 88 * scale) / 2, y: (size.height - 64 * scale) / 2)
            drawing.scaleBy(x: scale, y: scale)

            let gold = Color(hex: 0xE8B442)
            let brightGold = Color(hex: 0xFFF0A8)
            let cinnabar = Color(hex: 0xB82920)
            let ink = dark ? Color(hex: 0xFAF0DC) : Color(hex: 0x2E1F16)

            drawing.fill(
                Path(ellipseIn: CGRect(x: 22, y: 7, width: 44, height: 44)),
                with: .radialGradient(
                    Gradient(colors: [brightGold.opacity(dark ? 0.34 : 0.55), gold.opacity(dark ? 0.16 : 0.25), .clear]),
                    center: CGPoint(x: 44, y: 29), startRadius: 2, endRadius: 24
                )
            )
            drawing.stroke(
                Path(ellipseIn: CGRect(x: 24, y: 9, width: 40, height: 40)),
                with: .color(gold.opacity(dark ? 0.55 : 0.72)),
                lineWidth: 1.1
            )

            let rod = Path { p in
                p.move(to: CGPoint(x: 11, y: 45))
                p.addLine(to: CGPoint(x: 77, y: 15))
            }
            drawing.stroke(rod, with: .color(cinnabar), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
            for seg in [(CGPoint(x: 11, y: 45), CGPoint(x: 21, y: 40.5)), (CGPoint(x: 67, y: 19.5), CGPoint(x: 77, y: 15))] {
                let cap = Path { p in p.move(to: seg.0); p.addLine(to: seg.1) }
                drawing.stroke(cap, with: .color(gold), style: StrokeStyle(lineWidth: 5.2, lineCap: .round))
            }

            for side: CGFloat in [-1, 1] {
                let feather = Path { p in
                    p.move(to: CGPoint(x: 44 + side * 3, y: 24))
                    p.addCurve(
                        to: CGPoint(x: 44 + side * 34, y: 10),
                        control1: CGPoint(x: 44 + side * 12, y: 5),
                        control2: CGPoint(x: 44 + side * 24, y: 4)
                    )
                }
                drawing.stroke(feather, with: .color(cinnabar), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                drawing.stroke(feather, with: .color(gold), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
            }

            let circlet = Path { p in
                p.move(to: CGPoint(x: 31, y: 31))
                p.addQuadCurve(to: CGPoint(x: 41, y: 27), control: CGPoint(x: 35, y: 27))
                p.addCurve(to: CGPoint(x: 42.5, y: 21), control1: CGPoint(x: 45, y: 27), control2: CGPoint(x: 43, y: 18))
                p.move(to: CGPoint(x: 57, y: 31))
                p.addQuadCurve(to: CGPoint(x: 47, y: 27), control: CGPoint(x: 53, y: 27))
                p.addCurve(to: CGPoint(x: 45.5, y: 21), control1: CGPoint(x: 43, y: 27), control2: CGPoint(x: 45, y: 18))
            }
            drawing.stroke(circlet, with: .color(ink.opacity(0.65)), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
            drawing.stroke(circlet, with: .color(brightGold), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

            let cloud = Path { p in
                p.move(to: CGPoint(x: 16, y: 54))
                p.addQuadCurve(to: CGPoint(x: 29, y: 48), control: CGPoint(x: 18, y: 45))
                p.addCurve(to: CGPoint(x: 54, y: 46), control1: CGPoint(x: 34, y: 39), control2: CGPoint(x: 49, y: 39))
                p.addQuadCurve(to: CGPoint(x: 72, y: 54), control: CGPoint(x: 68, y: 46))
                p.closeSubpath()
            }
            drawing.fill(cloud, with: .color((dark ? Color(hex: 0x352B23) : Color(hex: 0xFFFDF6)).opacity(0.92)))
            drawing.stroke(cloud, with: .color(gold.opacity(0.85)), style: StrokeStyle(lineWidth: 1.3, lineJoin: .round))
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
