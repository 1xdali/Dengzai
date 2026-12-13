import AppKit
import SwiftUI

/// Live macOS behind-window frosted glass backdrop for Creation mode's Raycast-style translucent theme.
struct FrostedGlassBackdrop: View {
    let dark: Bool

    var body: some View {
        ZStack {
            FrostedVisualEffectRepresentable(dark: dark)
            LinearGradient(
                stops: dark
                    ? [
                        .init(color: Color.white.opacity(0.06), location: 0),
                        .init(color: Color.black.opacity(0.22), location: 0.55),
                        .init(color: Color.black.opacity(0.34), location: 1.0)
                    ]
                    : [
                        .init(color: Color.white.opacity(0.46), location: 0),
                        .init(color: Color.white.opacity(0.28), location: 0.55),
                        .init(color: Color.white.opacity(0.18), location: 1.0)
                    ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: dark
                            ? [Color.white.opacity(0.18), Color.white.opacity(0.06)]
                            : [Color.white.opacity(0.72), Color.white.opacity(0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.8
                )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

private struct FrostedVisualEffectRepresentable: NSViewRepresentable {
    let dark: Bool

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.state = .active
        apply(to: view)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        apply(to: nsView)
    }

    private func apply(to view: NSVisualEffectView) {
        view.material = dark ? .hudWindow : .popover
        view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    }
}

/// Unified skin-dispatched backdrop for Creation mode, keeping NotebookView focused on composition.
struct CreationBackdropView: View {
    let palette: ThemePalette
    let material: ThemeMaterial
    let grain: Double
    let textureHueBucket: Int

    var body: some View {
        ZStack {
            if palette.isGlass {
                FrostedGlassBackdrop(dark: palette.isDark)
            } else {
                palette.paper
            }
            if palette.isPixel {
                PixelBackdrop(palette: palette)
            } else if palette.isBlueprint {
                BlueprintBackdrop(palette: palette)
            } else if palette.isSilicone {
                SiliconeBackdrop(palette: palette)
            } else if palette.isShinchan {
                ShinchanBackdrop(palette: palette, hue: textureHueBucket)
            } else if palette.isTiga {
                TigaBackdrop(palette: palette)
            } else if let skin = palette.heroSkin {
                HeroBackdrop(skin: skin, palette: palette, texture: .init(material: material, amount: grain, hue: textureHueBucket, dark: palette.isDark))
            } else if !palette.isFlat {
                LinearGradient(colors: palette.stops.map { $0.opacity(0.38) } + [.clear], startPoint: .topLeading, endPoint: .bottomTrailing)
                PaperGrainView(key: .init(material: material, amount: grain, hue: textureHueBucket, dark: palette.isDark)).equatable()
                FilmGrain().opacity((palette.isDark ? 0.035 : 0.055) * grain)
                LinearGradient(colors: [.white.opacity(palette.isDark ? 0.025 : 0.18), .clear, .black.opacity(0.045)],
                               startPoint: .topLeading, endPoint: .bottomTrailing).allowsHitTesting(false)
            }
        }
    }
}

/// Unified skin-dispatched titlebar emblem for collaboration skins in Creation mode.
struct CreationTitlebarEmblemView: View {
    let palette: ThemePalette

    var body: some View {
        if let skin = palette.heroSkin {
            ViewThatFits(in: .horizontal) {
                switch skin {
                case .ironMan: IronManTitleEmblem(dark: palette.isDark)
                case .wukong: WukongTitleEmblem(dark: palette.isDark)
                case .batman: BatmanTitleEmblem(dark: palette.isDark)
                }
                Color.clear.frame(width: 0, height: 0)
            }
            .allowsHitTesting(false)
        } else if palette.isShinchan || palette.isTiga {
            GeometryReader { geo in
                if geo.size.width >= 56 {
                    Group {
                        if palette.isShinchan { ShinchanTitlePeek(dark: palette.isDark) }
                        else { TigaTitlePeek(dark: palette.isDark) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 1.5)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

private enum CreationButtonSkin {
    case silicone(ThemePalette)
    case pixel(ThemePalette)
    case blueprint(ThemePalette)
    case shinchan(ThemePalette)
    case tiga(ThemePalette)
    case hero(HeroSkin)
    case standard

    static func resolve(
        silicone: ThemePalette?,
        pixel: ThemePalette?,
        blueprint: ThemePalette?,
        shinchan: ThemePalette?,
        tiga: ThemePalette?,
        heroSkin: HeroSkin?
    ) -> Self {
        if let silicone { return .silicone(silicone) }
        if let pixel { return .pixel(pixel) }
        if let blueprint { return .blueprint(blueprint) }
        if let shinchan { return .shinchan(shinchan) }
        if let tiga { return .tiga(tiga) }
        if let heroSkin { return .hero(heroSkin) }
        return .standard
    }

    var isCustom: Bool {
        if case .standard = self { return false }
        return true
    }

    func font(compact: Bool = false) -> Font {
        switch self {
        case .shinchan:
            return ShinchanArtwork.font(compact ? 13 : 14)
        case .hero(.wukong):
            return .system(size: compact ? 11.5 : 12, weight: .semibold, design: .serif)
        case .hero(.ironMan), .hero(.batman):
            return .system(size: compact ? 11.5 : 12, weight: .semibold, design: .monospaced)
        case .tiga:
            return .system(size: compact ? 11.5 : 12, weight: .semibold, design: .rounded)
        default:
            return .system(size: compact ? 11.5 : 12, weight: .semibold)
        }
    }

    @ViewBuilder
    func primarySurface(accent: Color, ink: Color?, isDark: Bool, enabled: Bool, hovered: Bool, pressed: Bool) -> some View {
        switch self {
        case .silicone(let palette):
            SiliconeSaveSurface(palette: palette, pressed: pressed)
        case .pixel(let palette):
            PixelSaveSurface(palette: palette, pressed: pressed)
        case .blueprint(let palette):
            BlueprintSaveSurface(palette: palette, pressed: pressed)
        case .shinchan(let palette):
            ShinchanSaveSurface(palette: palette, pressed: pressed)
        case .tiga(let palette):
            TigaSaveSurface(palette: palette, pressed: pressed)
        case .hero(let skin):
            HeroSaveSurface(skin: skin, palette: skin.palette(dark: accent == skin.palette(dark: true).accent), pressed: pressed)
        case .standard:
            if enabled {
                ZStack {
                    Capsule(style: .continuous)
                        .fill(accent.opacity(pressed ? 0.88 : (hovered ? 0.96 : 1)))
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(pressed ? 0.04 : (hovered ? 0.22 : 0.16)), location: 0),
                                    .init(color: Color.clear, location: 0.48),
                                    .init(color: Color.black.opacity(pressed ? 0.12 : 0.08), location: 1)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(pressed ? 0.14 : (hovered ? 0.42 : 0.30)),
                                    Color.white.opacity(0.05),
                                    Color.black.opacity(0.14)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.85
                        )
                }
            } else {
                let quietBase = ink ?? accent
                Capsule(style: .continuous)
                    .fill(quietBase.opacity(isDark ? 0.08 : 0.055))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(quietBase.opacity(isDark ? 0.14 : 0.12), lineWidth: 0.8)
                    )
            }
        }
    }

    @ViewBuilder
    func ghostSurface(ink: Color, accent: Color, isDark: Bool, pressed: Bool) -> some View {
        let fillOpacity = pressed ? 0.14 : 0.07
        switch self {
        case .hero(.batman):
            BatmanWingShape(bevel: 6.5)
                .fill(ink.opacity(fillOpacity))
                .overlay(BatmanWingShape(bevel: 6.5).strokeBorder(HeroSkin.batman.foil.opacity(isDark ? 0.48 : 0.65), lineWidth: 0.9))
        case .hero(.ironMan):
            StarkArmorShape(chamfer: 6)
                .fill(ink.opacity(fillOpacity))
                .overlay(StarkArmorShape(chamfer: 6).strokeBorder((isDark ? HeroSkin.ironMan.display : HeroSkin.ironMan.foil).opacity(0.55), lineWidth: 0.9))
        case .hero(.wukong):
            WukongPlaqueShape(notch: 4)
                .fill(ink.opacity(fillOpacity))
                .overlay(WukongPlaqueShape(notch: 4).strokeBorder(HeroSkin.wukong.foil.opacity(isDark ? 0.48 : 0.68), lineWidth: 0.9))
        case .tiga:
            TigaPodShape(corner: 8)
                .fill(ink.opacity(fillOpacity))
                .overlay(TigaPodShape(corner: 8).strokeBorder(TigaColors.gold.opacity(isDark ? 0.48 : 0.65), lineWidth: 0.9))
        case .shinchan:
            SketchRect(radius: 8, roughness: 0.7, seed: 19, passes: 1)
                .fill(ink.opacity(pressed ? 0.12 : 0.06))
                .overlay(SketchRect(radius: 8, roughness: 0.7, seed: 19).stroke(ink.opacity(0.45), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round)))
        case .pixel:
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(ink.opacity(fillOpacity))
                .overlay(PixelOutline().strokeBorder(accent.opacity(0.45), lineWidth: 1))
        case .blueprint:
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(ink.opacity(fillOpacity))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(accent.opacity(0.45), style: StrokeStyle(lineWidth: 0.9, dash: [3, 2])))
        case .silicone, .standard:
            Capsule(style: .continuous)
                .fill(ink.opacity(pressed ? 0.12 : 0.06))
                .overlay(Capsule(style: .continuous).strokeBorder(ink.opacity(0.14), lineWidth: 0.75))
        }
    }
}

struct PressedButton: ButtonStyle {
    @Environment(\.pixelPalette) private var pixel
    @Environment(\.blueprintPalette) private var blueprint
    @Environment(\.siliconePalette) private var silicone
    @Environment(\.shinchanPalette) private var shinchan
    @Environment(\.tigaPalette) private var tiga
    var heroSkin: HeroSkin? = nil
    var accent: Color
    var onAccent: Color
    var ink: Color? = nil
    var isDark = false
    var enabled = true

    func makeBody(configuration: Configuration) -> some View {
        let skin = CreationButtonSkin.resolve(silicone: silicone, pixel: pixel, blueprint: blueprint, shinchan: shinchan, tiga: tiga, heroSkin: heroSkin)
        PressedButtonBody(configuration: configuration, skin: skin, accent: accent, onAccent: onAccent, ink: ink, isDark: isDark, enabled: enabled)
    }
}

private struct PressedButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let skin: CreationButtonSkin
    let accent: Color
    let onAccent: Color
    let ink: Color?
    let isDark: Bool
    let enabled: Bool
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var standardDisabled: Bool { !skin.isCustom && !enabled }

    var body: some View {
        let pressed = configuration.isPressed && enabled
        let labelColor: Color = standardDisabled ? (ink ?? accent).opacity(0.38) : onAccent
        configuration.label
            .font(skin.font())
            .foregroundStyle(labelColor)
            .tint(labelColor)
            .lineLimit(1)
            .padding(.horizontal, skin.isCustom ? 14 : 15)
            .frame(minHeight: 30)
            .background { skin.primarySurface(accent: accent, ink: ink, isDark: isDark, enabled: enabled, hovered: hovering && enabled, pressed: pressed) }
            .shadow(
                color: accent.opacity(skin.isCustom || !enabled ? 0 : (pressed ? 0.10 : (hovering ? 0.30 : 0.22))),
                radius: pressed ? 1.5 : (hovering ? 6 : 4),
                y: pressed ? 0.5 : (hovering ? 2 : 1.2)
            )
            .scaleEffect(pressed && !reduceMotion ? 0.965 : 1)
            .offset(y: pressed ? 0.8 : 0)
            .opacity(skin.isCustom ? (enabled ? 1 : 0.4) : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.74), value: pressed)
            .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.78), value: enabled)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Rectangle())
    }
}

/// 底部 10 段刻度微仪表，随输入字数逐格点亮，临近上限平滑转暖琥珀/警示色
struct CreationCapacityMeter: View {
    let palette: ThemePalette
    let count: Int
    let limit: Int
    let counterColor: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let segmentCount = 10

    var body: some View {
        let ratio = min(1, max(0, CGFloat(count) / CGFloat(max(1, limit))))
        let step = 1.0 / CGFloat(segmentCount)
        HStack(spacing: 2) {
            ForEach(0..<segmentCount, id: \.self) { index in
                let segStart = CGFloat(index) * step
                let localFill = min(1, max(0, (ratio - segStart) / step))
                let isWarningZone = index >= 8 && ratio >= 0.80
                let fillColor: Color = count >= limit
                    ? palette.danger
                    : (isWarningZone ? Color(hex: 0xD97724) : counterColor)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 1, style: .continuous)
                            .fill(palette.ink.opacity(palette.isDark ? 0.13 : 0.09))
                        if localFill > 0 {
                            RoundedRectangle(cornerRadius: 1, style: .continuous)
                                .fill(fillColor.opacity(localFill >= 0.99 ? 0.86 : 0.72))
                                .frame(width: max(1.5, geo.size.width * localFill))
                        }
                    }
                }
                .frame(width: 4.5, height: 3)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: count)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct GhostButton: ButtonStyle {
    @Environment(\.pixelPalette) private var pixel
    @Environment(\.blueprintPalette) private var blueprint
    @Environment(\.siliconePalette) private var silicone
    @Environment(\.shinchanPalette) private var shinchan
    @Environment(\.tigaPalette) private var tiga
    var heroSkin: HeroSkin? = nil
    var isDark = false
    var ink: Color
    var accent: Color
    var enabled = true
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let skin = CreationButtonSkin.resolve(silicone: silicone, pixel: pixel, blueprint: blueprint, shinchan: shinchan, tiga: tiga, heroSkin: heroSkin)
        configuration.label
            .font(skin.font(compact: compact))
            .foregroundStyle(ink.opacity(pressed ? 1 : 0.88))
            .tint(ink)
            .lineLimit(1)
            .padding(.horizontal, compact ? 10 : 12)
            .frame(minHeight: 30)
            .background { skin.ghostSurface(ink: ink, accent: accent, isDark: isDark, pressed: pressed) }
            .modifier(SiliconeRelief(palette: silicone, pressed: pressed))
            .offset(y: pressed ? 1 : 0)
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}
