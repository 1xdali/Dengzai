import SwiftUI
import AppKit
import CoreText

// MARK: - Pixel Typography

enum PlanetFont {
    private static let pixelName = "Ark-Pixel-12px-Mono-zh-Hans-Regular"
    private static let registered: Bool = {
        let url = Bundle.main.url(forResource: "ArkPixel12-Mono-zhHans", withExtension: "otf", subdirectory: "Fonts")
            ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Fonts/ArkPixel12-Mono-zhHans.otf")
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return NSFont(name: pixelName, size: 12) != nil
    }()

    /// Crisp Ark Pixel font for game headings, level tags, HUD numbers, rarity ribbons, and badges.
    static func pixel(_ size: CGFloat) -> Font {
        _ = registered
        return registered ? .custom(pixelName, size: size) : .system(size: size, weight: .bold, design: .monospaced)
    }

    /// Readable UI font for explanatory copy and dense lists (per spec 3.2).
    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

// MARK: - 16-Bit Pixel Geometry & Chrome

/// Stepped pixel-cut rectangle (2px or 4px corner notch) for authentic 16-bit RPG/sim UI frames.
struct PixelNotchShape: InsettableShape {
    var notch: CGFloat = 4
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> PixelNotchShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let n = max(0, min(notch, min(r.width, r.height) / 4))
        var p = Path()
        p.move(to: CGPoint(x: r.minX + n, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - n, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - n, y: r.minY + n))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + n))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - n))
        p.addLine(to: CGPoint(x: r.maxX - n, y: r.maxY - n))
        p.addLine(to: CGPoint(x: r.maxX - n, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + n, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + n, y: r.maxY - n))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - n))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + n))
        p.addLine(to: CGPoint(x: r.minX + n, y: r.minY + n))
        p.closeSubpath()
        return p
    }
}

/// 16-bit beveled pixel frame: outer dark ink border, inner bright top/left bevel, dark bottom/right lip.
struct PixelPanelBackground: View {
    var fill: Color = PlanetPalette.panel
    var accent: Color? = nil
    var notch: CGFloat = 4
    var rivets: Bool = false

    var body: some View {
        let shape = PixelNotchShape(notch: notch)
        ZStack {
            shape.fill(fill)
            // Subtle top inner light rim
            VStack(spacing: 0) {
                Rectangle().fill((accent ?? Color.white).opacity(accent != nil ? 0.22 : 0.09)).frame(height: 2)
                Spacer(minLength: 0)
                Rectangle().fill(Color.black.opacity(0.32)).frame(height: 2)
            }.clipShape(shape)
            shape.strokeBorder(accent?.opacity(0.55) ?? PlanetPalette.bevelLight, lineWidth: 1)
                .padding(1)
            shape.strokeBorder(PlanetPalette.inkBorder, lineWidth: 1.5)
            if rivets {
                VStack {
                    HStack { rivet; Spacer(); rivet }
                    Spacer()
                    HStack { rivet; Spacer(); rivet }
                }.padding(notch + 3)
            }
        }
    }

    private var rivet: some View {
        Rectangle().fill((accent ?? PlanetPalette.bevelLight).opacity(0.45)).frame(width: 2, height: 2)
    }
}

extension View {
    func pixelPanel(fill: Color = PlanetPalette.panel, accent: Color? = nil, notch: CGFloat = 4, rivets: Bool = false) -> some View {
        background(PixelPanelBackground(fill: fill, accent: accent, notch: notch, rivets: rivets))
    }

    /// Light, airy translucent frosted-glass capsule for floating aquarium HUD over bright underwater art.
    func aquariumHudGlass(accent: Color? = nil, cornerRadius: CGFloat = 12) -> some View {
        background(
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color(hex: 0x06101E).opacity(0.42))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder((accent ?? Color.white).opacity(accent != nil ? 0.34 : 0.16), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.28), radius: 10, y: 4)
    }
}

/// Deep underwater room backdrop with soft caustic glow and subtle pixel scan/dither depth.
struct OceanBackdrop: View {
    var sandbox: Bool = false
    var body: some View {
        ZStack {
            LinearGradient(
                colors: sandbox
                    ? [Color(hex: 0x121024), Color(hex: 0x0C1528), Color(hex: 0x070D19)]
                    : [Color(hex: 0x0B192E), Color(hex: 0x081324), Color(hex: 0x050C17)],
                startPoint: .top, endPoint: .bottom
            )
            RadialGradient(
                colors: [(sandbox ? PlanetPalette.gold : PlanetPalette.water).opacity(0.11), .clear],
                center: UnitPoint(x: 0.52, y: 0.02), startRadius: 10, endRadius: 460
            )
        }.ignoresSafeArea()
    }
}

/// Small pixel-styled status badge used in HUD headers and cards.
struct PixelTag: View {
    let text: String
    var tint: Color = PlanetPalette.water
    var filled: Bool = false

    var body: some View {
        Text(text)
            .font(PlanetFont.pixel(11))
            .foregroundStyle(filled ? Color(hex: 0x07101C) : tint)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(
                PixelNotchShape(notch: 2).fill(filled ? tint : tint.opacity(0.16))
            )
            .overlay(
                PixelNotchShape(notch: 2).strokeBorder(tint.opacity(filled ? 0.9 : 0.45), lineWidth: 1)
            )
    }
}

/// Tactile 16-bit arcade/RPG pixel button with a 3D bottom lip that depresses on press.
struct PixelArcadeButtonStyle: ButtonStyle {
    var tint: Color = PlanetPalette.water
    var prominent: Bool = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = PixelNotchShape(notch: 3)
        let face = prominent ? tint : PlanetPalette.panelHigh
        let lip = prominent ? tint.opacity(0.45) : Color.black.opacity(0.7)
        return configuration.label
            .font(PlanetFont.pixel(12))
            .foregroundStyle(prominent ? Color(hex: 0x08111E) : tint)
            .padding(.horizontal, 10).frame(minHeight: 26)
            .background(
                ZStack {
                    shape.fill(lip).offset(y: pressed ? 0 : 2)
                    shape.fill(face)
                    VStack(spacing: 0) {
                        Rectangle().fill(Color.white.opacity(prominent ? 0.35 : 0.12)).frame(height: 2)
                        Spacer(minLength: 0)
                    }.clipShape(shape)
                    shape.strokeBorder(prominent ? tint : tint.opacity(0.48), lineWidth: 1).padding(1)
                    shape.strokeBorder(PlanetPalette.inkBorder, lineWidth: 1)
                }
            )
            .offset(y: pressed ? 2 : 0)
            .padding(.bottom, 2)
            .opacity(enabled ? 1 : 0.38)
            .contentShape(Rectangle())
    }
}

// MARK: - Procedural 12×12 Pixel Art Icons

/// Crisp, cached procedural pixel icons for navigation, drinks, HUD counters, and achievement medals.
enum PlanetIcons {
    private static var cache: [String: PixelCanvas] = [:]

    private static func cached(_ key: String, build: () -> PixelCanvas) -> PixelCanvas {
        if let hit = cache[key] { return hit }
        let made = build()
        cache[key] = made
        return made
    }

    static func page(_ page: PlanetPage, active: Bool) -> PixelCanvas {
        cached("page-\(page.rawValue)-\(active)") {
            let fg: UInt32 = active ? 0x6FD3F5 : 0x7E96B5
            let hi: UInt32 = active ? 0xDDF7FF : 0xAFC4DE
            let gold: UInt32 = active ? 0xFFC94D : 0x8F8A72
            var c = PixelCanvas(width: 12, height: 12)
            switch page {
            case .world:
                // Mini pixel aquarium
                c.rect(1, 2, 10, 8, 0x164C72)
                c.hline(2, 9, 3, hi)
                c.rect(2, 8, 8, 1, 0xC7A86C)
                c.hline(4, 6, 5, 0xFF9D47); c.set(3, 5, 0xFF9D47); c.set(6, 5, 0x0C1322)
                c.hline(1, 10, 2, fg); c.hline(1, 10, 9, fg); c.vline(1, 2, 9, fg); c.vline(10, 2, 9, fg)
            case .aquascape:
                // Coral & driftwood aquascaping brush/plant
                c.rect(1, 9, 10, 2, 0xC7A86C)
                c.vline(3, 4, 8, active ? 0x6CF5A8 : 0x52806A); c.set(2, 5, active ? 0x9EFFC8 : 0x6A9B82)
                c.rect(5, 6, 3, 3, active ? 0xFF7C8E : 0x8A6374); c.set(6, 5, active ? 0xFFB8C2 : 0xA2778A)
                c.vline(9, 3, 8, active ? 0x6FD3F5 : 0x5C7A99); c.set(8, 4, active ? 0xC9F6FF : 0x7E96B5)
            case .dex:
                // Fish compendium book
                c.rect(2, 1, 8, 10, active ? 0x2F6FB4 : 0x324663)
                c.vline(2, 1, 10, hi)
                c.rect(4, 3, 5, 3, 0x11223B)
                c.hline(5, 7, 4, gold); c.set(4, 4, gold)
                c.hline(4, 8, 8, hi)
                c.outline(darken: 0.55)
            case .ecology:
                // Aquatic plant & coral
                c.rect(1, 9, 10, 2, 0xB89B63)
                c.vline(4, 3, 8, active ? 0x5CE08E : 0x52806A)
                c.set(3, 4, active ? 0x8CF0B4 : 0x6A9B82); c.set(5, 6, active ? 0x8CF0B4 : 0x6A9B82)
                c.vline(8, 4, 8, active ? 0xFF7B9C : 0x8A6374)
                c.set(7, 5, active ? 0xFFA6BC : 0xA2778A); c.set(9, 4, active ? 0xFFA6BC : 0xA2778A)
            case .history:
                // Glass of water with level marks
                c.rect(3, 2, 6, 9, 0x1B3554)
                c.rect(4, 5, 4, 5, fg)
                c.hline(4, 7, 5, hi)
                c.vline(3, 2, 10, hi); c.vline(8, 2, 10, hi); c.hline(3, 8, 10, hi)
                c.set(5, 3, hi)
            case .collection:
                // Golden pixel trophy
                c.rect(3, 2, 6, 4, gold)
                c.rect(4, 6, 4, 1, gold)
                c.rect(5, 7, 2, 2, gold)
                c.rect(3, 9, 6, 2, active ? 0xD99A2B : 0x6C6A5B)
                c.set(2, 3, gold); c.set(2, 4, gold); c.set(9, 3, gold); c.set(9, 4, gold)
                c.set(4, 3, 0xFFF2B2)
            }
            return c
        }
    }

    static func drink(_ type: DrinkType) -> PixelCanvas {
        cached("drink-\(type.rawValue)") {
            var c = PixelCanvas(width: 10, height: 10)
            let t = type.tint
            switch type {
            case .water:
                let rows = [(4, 5), (4, 5), (3, 6), (2, 7), (2, 7), (2, 7), (3, 6), (4, 5)]
                for (i, span) in rows.enumerated() { c.hline(span.0, span.1, i + 1, t) }
                c.outline(darken: 0.65)
                c.set(3, 5, 0xFFFFFF); c.set(3, 6, 0xDDF7FF)
            case .tea:
                c.rect(2, 4, 6, 5, t)
                c.hline(2, 7, 4, 0xD2EEAE)
                c.set(8, 5, 0xD2EEAE); c.set(8, 6, 0xD2EEAE)
                c.set(4, 2, 0xDDF7FF, alpha: 0.7); c.set(6, 1, 0xDDF7FF, alpha: 0.7)
                c.outline(darken: 0.6)
            case .coffee:
                c.rect(2, 3, 5, 6, t)
                c.hline(2, 6, 3, 0xE2C19E)
                c.vline(7, 4, 7, 0xD1A882); c.set(8, 5, 0xD1A882); c.set(8, 6, 0xD1A882)
                c.set(4, 1, 0xFFFFFF, alpha: 0.6)
                c.outline(darken: 0.55)
            case .milkTea:
                c.rect(3, 3, 4, 6, t)
                c.hline(2, 7, 3, 0xFFF3DE)
                c.vline(5, 1, 2, 0xFF7A8A)
                c.set(4, 7, 0x3D2518); c.set(5, 8, 0x3D2518); c.set(6, 7, 0x3D2518)
                c.outline(darken: 0.6)
            case .milk:
                c.rect(3, 2, 4, 7, t)
                c.hline(3, 6, 4, 0x6FD3F5)
                c.outline(darken: 0.65)
            case .juice:
                c.rect(3, 3, 4, 6, t)
                c.hline(3, 6, 3, 0xFFE08A)
                c.set(6, 2, 0x6CF5A8)
                c.outline(darken: 0.6)
            case .other:
                c.rect(3, 3, 4, 6, t)
                c.set(5, 1, 0xFFE680); c.set(4, 2, 0xFFE680)
                c.outline(darken: 0.6)
            }
            return c
        }
    }

    static func scaleIcon() -> PixelCanvas {
        cached("hud-scale") {
            var c = PixelCanvas(width: 10, height: 10)
            let rows = [(3, 6), (2, 7), (2, 7), (2, 7), (3, 6), (4, 5)]
            for (i, span) in rows.enumerated() { c.hline(span.0, span.1, i + 2, 0x7CE8FF) }
            c.hline(3, 6, 3, 0xD6FBFF)
            c.hline(3, 6, 6, 0x3E9DC4)
            c.outline(darken: 0.6)
            return c
        }
    }

    static func fishIcon() -> PixelCanvas {
        cached("hud-fish") {
            var c = PixelCanvas(width: 12, height: 8)
            c.rect(4, 2, 6, 4, 0x6FD3F5)
            c.hline(5, 8, 2, 0xCFF6FF)
            c.set(2, 2, 0x4BA8D4); c.set(2, 5, 0x4BA8D4); c.set(3, 3, 0x4BA8D4); c.set(3, 4, 0x4BA8D4)
            c.set(8, 3, 0x08111F)
            c.outline(darken: 0.6)
            return c
        }
    }

    static func lockIcon() -> PixelCanvas {
        cached("hud-lock") {
            var c = PixelCanvas(width: 10, height: 10)
            c.hline(3, 6, 1, 0x8FA3BC); c.set(3, 2, 0x8FA3BC); c.set(6, 2, 0x8FA3BC); c.set(3, 3, 0x8FA3BC); c.set(6, 3, 0x8FA3BC)
            c.rect(2, 4, 6, 5, 0x5B6E87)
            c.set(4, 6, 0x0C1322); c.set(5, 6, 0x0C1322)
            c.outline(darken: 0.55)
            return c
        }
    }

    static func medal(index: Int, unlocked: Bool) -> PixelCanvas {
        cached("medal-\(index)-\(unlocked)") {
            var c = PixelCanvas(width: 12, height: 12)
            let gold: UInt32 = unlocked ? 0xFFD056 : 0x47556B
            let water: UInt32 = unlocked ? 0x6FD3F5 : 0x4B5C75
            let emerald: UInt32 = unlocked ? 0x6CF5A8 : 0x495B6E
            let violet: UInt32 = unlocked ? 0xC27CFF : 0x515870
            let hi: UInt32 = unlocked ? 0xFFF7D1 : 0x6C7B91
            switch index {
            case 0: // 第一滴水
                let rows = [(5, 6), (4, 7), (4, 7), (3, 8), (3, 8), (3, 8), (4, 7), (5, 6)]
                for (i, span) in rows.enumerated() { c.hline(span.0, span.1, i + 2, water) }
                c.set(4, 5, hi); c.set(4, 6, hi)
            case 1: // 初次孵化
                let rows = [(5, 6), (4, 7), (3, 8), (3, 8), (3, 8), (3, 8), (4, 7), (5, 6)]
                for (i, span) in rows.enumerated() { c.hline(span.0, span.1, i + 2, hi) }
                c.set(5, 5, gold); c.set(6, 6, gold); c.set(4, 7, water); c.set(7, 4, water)
            case 2: // 鱼缸诞生
                c.rect(2, 3, 8, 6, unlocked ? 0x1D6E99 : 0x354357)
                c.hline(2, 9, 3, water); c.hline(2, 9, 8, water); c.vline(2, 3, 8, water); c.vline(9, 3, 8, water)
                c.hline(4, 7, 7, emerald)
                c.hline(5, 6, 5, gold)
            case 3: // 稀有来客
                for (x, y) in [(5, 1), (6, 1), (5, 2), (6, 2), (2, 4), (3, 4), (4, 4), (5, 4), (6, 4), (7, 4), (8, 4), (9, 4),
                               (3, 5), (4, 5), (5, 5), (6, 5), (7, 5), (8, 5), (4, 6), (5, 6), (6, 6), (7, 6),
                               (3, 7), (4, 7), (7, 7), (8, 7), (2, 8), (3, 8), (8, 8), (9, 8)] {
                    c.set(x, y, violet)
                }
                c.set(5, 4, hi); c.set(6, 4, hi)
            case 4: // 七日目标
                c.rect(2, 4, 8, 5, gold)
                c.set(2, 3, gold); c.set(5, 2, gold); c.set(6, 2, gold); c.set(9, 3, gold)
                c.set(3, 5, hi); c.set(6, 5, water); c.set(8, 5, hi)
            case 5: // 淡水图鉴
                c.rect(2, 2, 8, 8, unlocked ? 0x2F6FB4 : 0x39485E)
                c.vline(3, 2, 9, hi)
                c.rect(5, 4, 4, 2, gold)
                c.hline(5, 8, 8, emerald)
            case 6: // 传说之影 (极光鳐鱼)
                c.hline(4, 7, 3, unlocked ? 0x6CF0C2 : 0x526575)
                c.hline(2, 9, 4, violet); c.hline(1, 10, 5, water)
                c.hline(3, 8, 6, violet); c.hline(5, 6, 7, water)
                c.vline(5, 8, 10, hi)
            default: // 全景水族墙
                c.rect(1, 2, 10, 8, unlocked ? 0x165A85 : 0x324054)
                c.hline(1, 10, 2, gold); c.hline(1, 10, 9, gold); c.vline(1, 2, 9, gold); c.vline(10, 2, 9, gold)
                c.vline(4, 3, 8, water); c.vline(7, 3, 8, water)
                c.set(2, 5, gold); c.set(5, 6, emerald); c.set(8, 4, violet)
            }
            c.outline(darken: 0.55)
            return c
        }
    }
}
