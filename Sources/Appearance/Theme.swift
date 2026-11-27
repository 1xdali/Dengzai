import AppKit
import SwiftUI
import Combine

/// 纸纹材质：颗粒 / 细沙 / 牛仔斜纹 / 花呢交错（渲染见 PaperGrain）。
enum ThemeMaterial: String, CaseIterable, Codable {
    case grain, sand, denim, tweed
    var title: String {
        switch self {
        case .grain: return L("颗粒")
        case .sand: return L("细沙")
        case .denim: return L("牛仔")
        case .tweed: return L("花呢")
        }
    }
}

/// 两个独立的无彩色主题：纯白、纯黑。它们本身就是亮/暗，不随日夜切换变化。
enum MonoTheme: String, Codable {
    case white, black, terminal
}

/// 外观：自动跟随系统，或固定日间 / 夜间。每个彩色配色都有日、夜两套。
enum AppearanceMode: String, CaseIterable, Codable {
    case system, light, dark
    var title: String {
        switch self {
        case .system: return L("自动")
        case .light: return L("日间")
        case .dark: return L("夜间")
        }
    }
}

/// Arc 风格：最多 3 色渐变 + 强度 + 材质与材质强度。
struct ThemePalette: Equatable {
    var paper: Color
    var paperGlow: Color
    var gradientEnd: Color
    var stops: [Color]
    var ink: Color
    var muted: Color
    var accent: Color
    var onAccent: Color
    var nsPaper: NSColor
    var nsInk: NSColor
    var nsAccent: NSColor
    /// 深色界面（纯黑）：系统控件、窗口外观跟着切到深色
    var isDark = false
    /// 纯色纸面：不叠渐变与纸纹
    var isFlat = false
    var isSilicone = false
    var isBlueprint = false
    var isPixel = false
    var isShinchan = false
    var isTiga = false
    var heroSkin: HeroSkin? = nil

    /// 面板里的卡片底（色场、拨盘按钮）；深色时用半透明白，避免一块刺眼白板
    var card: Color { isDark ? Color.white.opacity(0.08) : Color.white.opacity(0.82) }
    var cardStrong: Color { isDark ? Color.white.opacity(0.14) : Color.white.opacity(0.92) }
    /// 设置页分区底色：浅色压一点灰，深色提一点亮
    var panel: Color { isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.035) }
    var success: Color { isDark ? Color(red: 0.45, green: 0.85, blue: 0.55) : Color(red: 0.16, green: 0.55, blue: 0.30) }
    /// 错误提示色：按明暗分别取，深色底上也读得清
    var danger: Color { isDark ? Color(red: 1.0, green: 0.55, blue: 0.45) : Color(red: 0.70, green: 0.27, blue: 0.20) }

    static func mono(_ theme: MonoTheme) -> ThemePalette {
        if theme == .terminal {
            let paper = rgb(0x050b07), ink = rgb(0xa6ffbc), accent = rgb(0x46f08a)
            return ThemePalette(paper: Color(nsColor: paper), paperGlow: Color(hex: 0x08120b),
                gradientEnd: Color(nsColor: paper), stops: [Color(hex: 0x050b07), Color(hex: 0x0b170e)],
                ink: Color(nsColor: ink), muted: Color(hex: 0x74dc8f), accent: Color(nsColor: accent),
                onAccent: Color(nsColor: paper), nsPaper: paper, nsInk: ink, nsAccent: accent,
                isDark: true, isFlat: true)
        }
        let dark = theme == .black
        let paper = NSColor(white: dark ? 0 : 1, alpha: 1)
        let ink = NSColor(white: dark ? 0.93 : 0.11, alpha: 1)
        let muted = NSColor(white: dark ? 0.58 : 0.48, alpha: 1)
        // 主按钮反色：白纸黑钮白字，黑纸白钮黑字
        let accent = NSColor(white: dark ? 0.93 : 0.11, alpha: 1)
        let onAccent = NSColor(white: dark ? 0.05 : 0.99, alpha: 1)
        return ThemePalette(
            paper: Color(nsColor: paper),
            paperGlow: Color(nsColor: paper),
            gradientEnd: Color(nsColor: paper),
            stops: dark ? [Color(white: 0.32), Color(white: 0.04)] : [Color(white: 0.98), Color(white: 0.80)],
            ink: Color(nsColor: ink),
            muted: Color(nsColor: muted),
            accent: Color(nsColor: accent),
            onAccent: Color(nsColor: onAccent),
            nsPaper: paper,
            nsInk: ink,
            nsAccent: accent,
            isDark: dark,
            isFlat: true
        )
    }

    /// Shared panel palette for the two complete clock instruments.
    static func glint(_ theme: ClockTheme) -> ThemePalette {
        if theme.isPhosphor { return .mono(.terminal) }
        if theme.id == "lamp" { return ClockPaperMaterial.palette }
        if theme.id == "silicone" { return .silicone(dark: false) }
        if theme.id == "pixel" { return .pixel(dark: false) }
        if theme.id == "blueprint" { return .blueprint(dark: false) }
        if theme.id == "white" { return .mono(.white) }
        if theme.id == "black" { return .mono(.black) }
        if theme.id == "trading" { return .trading }
        return .metal
    }
    static var trading: ThemePalette {
        let paper = rgb(0x11151C), ink = rgb(0xEEF3F8), accent = rgb(0x26D98B)
        return ThemePalette(paper: Color(nsColor: paper), paperGlow: Color(hex: 0x181E27),
            gradientEnd: Color(hex: 0x0B0E14), stops: ClockInstrumentStyle.trading.colors(ClockInstrumentStyle.trading.shell),
            ink: Color(nsColor: ink), muted: Color(hex: 0x9AA8BA), accent: Color(nsColor: accent),
            onAccent: Color(hex: 0x07140E), nsPaper: paper, nsInk: ink, nsAccent: accent,
            isDark: true, isFlat: true)
    }
    /// Warm neutral paper for the clock instrument.
    static func clockLamp(dark: Bool) -> ThemePalette {
        let paper = rgb(dark ? 0x27231F : 0xF6F0E5)
        let ink = rgb(dark ? 0xF0E6D6 : 0x4C4237)
        let accent = rgb(dark ? 0xD7B985 : 0x826039)
        return ThemePalette(paper: Color(nsColor: paper), paperGlow: Color(hex: dark ? 0x302920 : 0xFCF8F0),
            gradientEnd: Color(hex: dark ? 0x211E1A : 0xEDE3D2),
            stops: [Color(hex: dark ? 0x302920 : 0xFAF5EB), Color(hex: dark ? 0x27231F : 0xEEE4D4)],
            ink: Color(nsColor: ink), muted: Color(hex: dark ? 0xBAAB98 : 0x7D705F), accent: Color(nsColor: accent),
            onAccent: dark ? Color(hex: 0x27231F) : .white,
            nsPaper: paper, nsInk: ink, nsAccent: accent, isDark: dark)
    }
    static var metal: ThemePalette {
        let paper = rgb(0xDADCD5), ink = rgb(0x303C40), accent = rgb(0x3D6478)
        return ThemePalette(paper: Color(nsColor: paper), paperGlow: Color(hex: 0xEFEFEA),
            gradientEnd: Color(hex: 0xC5C8BF), stops: ClockInstrumentStyle.metal.colors(ClockInstrumentStyle.metal.shell),
            ink: Color(nsColor: ink), muted: Color(hex: 0x53615F), accent: Color(nsColor: accent),
            onAccent: .white, nsPaper: paper, nsInk: ink, nsAccent: accent,
            isFlat: true)
    }
    static func rgb(_ value: UInt) -> NSColor {
        NSColor(srgbRed: Double((value >> 16) & 255) / 255,
                green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255, alpha: 1)
    }

    static let lampSeed = NSColor(calibratedRed: 0.58, green: 0.55, blue: 0.38, alpha: 1)

    /// `dark`：同一套配色的夜间版——色相不变，纸面压暗、字色提亮、按钮改为亮底深字。
    static func derive(colors: [NSColor], intensity: Double, dark: Bool = false) -> ThemePalette {
        let seeds = colors.isEmpty ? [lampSeed] : Array(colors.prefix(3))
        // 三色时中间是主色（与 21st/Arc 色点一致）
        let primary = seeds.count == 3 ? seeds[1] : seeds[0]
        let rgb = primary.usingColorSpace(.sRGB) ?? primary
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        rgb.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let wash = max(0, min(1, intensity))

        // intensity 越高，纸面染色越深（Arc 的 luminosity / intensity）
        let paperSat = dark
            ? min(0.32, (s * 0.26 + 0.05) * (0.4 + wash * 0.8))
            : min(0.28, (s * 0.18 + 0.03) * (0.35 + wash * 0.9))
        let paperBright = dark ? 0.12 + wash * 0.05 : 0.98 - wash * 0.08
        let paperNS = NSColor(calibratedHue: h, saturation: paperSat, brightness: paperBright, alpha: 1)

        // 夜间渐变压到低亮度，只留一层色光，不抢正文
        let stopScale: CGFloat = dark ? 0.42 : 1
        let glowNS = blendStop(primary, wash: wash, satBoost: 0.55, bright: 0.88 * stopScale)
        let endSource: NSColor = {
            if seeds.count == 3 { return seeds[2] }
            if seeds.count == 2 { return seeds[1] }
            return NSColor(calibratedHue: (h + 0.08).truncatingRemainder(dividingBy: 1), saturation: s, brightness: b, alpha: 1)
        }()
        let gradNS = blendStop(endSource, wash: wash, satBoost: 0.45, bright: 0.82 * stopScale)
        let third: Color? = seeds.count == 3 ? Color(nsColor: blendStop(seeds[0], wash: wash, satBoost: 0.4, bright: 0.8 * stopScale)) : nil

        let inkNS = dark
            ? NSColor(calibratedHue: h, saturation: min(0.14, s * 0.16 + 0.03), brightness: 0.92, alpha: 1)
            : NSColor(calibratedHue: h, saturation: min(0.35, s * 0.45 + 0.12), brightness: 0.21 + (1 - wash) * 0.03, alpha: 1)
        let mutedNS = dark
            ? NSColor(calibratedHue: h, saturation: min(0.16, s * 0.2 + 0.05), brightness: 0.64, alpha: 1)
            : NSColor(calibratedHue: h, saturation: min(0.28, s * 0.35 + 0.08), brightness: 0.50, alpha: 1)
        // 主按钮色尽量贴近色点：饱和跟种子走
        let accentSat = min(0.78, max(0.32, s * 0.95 + 0.05))
        let onAccentNS: NSColor
        var accentNS: NSColor
        if dark {
            // 夜间：亮色按钮 + 深色字；不够清楚就继续提亮、降饱和，直到对比度 ≥ 4.5:1
            onAccentNS = NSColor(calibratedHue: h, saturation: 0.3, brightness: 0.12, alpha: 1)
            var sat = accentSat * 0.75, bright: CGFloat = 0.78
            accentNS = NSColor(calibratedHue: h, saturation: sat, brightness: bright, alpha: 1)
            while contrast(accentNS, onAccentNS) < 4.6, bright < 1 || sat > 0.1 {
                bright = min(1, bright + 0.02); sat = max(0.1, sat - 0.03)
                accentNS = NSColor(calibratedHue: h, saturation: sat, brightness: bright, alpha: 1)
            }
        } else {
            // 日间：按钮字统一白色；底色逐步压暗，直到对比度 ≥ 4.5:1（WCAG AA），中间调也不发糊
            onAccentNS = NSColor(calibratedWhite: 0.99, alpha: 1)
            var bright = min(0.56, max(0.34, b < 0.42 ? b + 0.14 : b * 0.72 + 0.04))
            accentNS = NSColor(calibratedHue: h, saturation: accentSat, brightness: bright, alpha: 1)
            while contrast(accentNS, onAccentNS) < 4.6, bright > 0.12 {
                bright -= 0.02
                accentNS = NSColor(calibratedHue: h, saturation: accentSat, brightness: bright, alpha: 1)
            }
        }

        var stops: [Color] = [Color(nsColor: glowNS), Color(nsColor: gradNS)]
        if let third { stops.append(third) }

        return ThemePalette(
            paper: Color(nsColor: paperNS),
            paperGlow: Color(nsColor: glowNS),
            gradientEnd: Color(nsColor: gradNS),
            stops: stops,
            ink: Color(nsColor: inkNS),
            muted: Color(nsColor: mutedNS),
            accent: Color(nsColor: accentNS),
            onAccent: Color(nsColor: onAccentNS),
            nsPaper: paperNS,
            nsInk: inkNS,
            nsAccent: accentNS,
            isDark: dark
        )
    }

    private static func blendStop(_ color: NSColor, wash: Double, satBoost: CGFloat, bright: CGFloat) -> NSColor {
        let rgb = color.usingColorSpace(.sRGB) ?? color
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        rgb.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        let sat = min(0.75, (s * 0.55 + 0.12) * (0.4 + CGFloat(wash) * 0.85) * satBoost / 0.5)
        let bri = bright * (0.92 + CGFloat(1 - wash) * 0.06)
        return NSColor(calibratedHue: h, saturation: sat, brightness: bri, alpha: 1)
    }

    static func luminance(_ color: NSColor) -> CGFloat {
        let rgb = color.usingColorSpace(.sRGB) ?? color
        func channel(_ c: CGFloat) -> CGFloat { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(rgb.redComponent) + 0.7152 * channel(rgb.greenComponent) + 0.0722 * channel(rgb.blueComponent)
    }

    /// WCAG 对比度
    static func contrast(_ a: NSColor, _ b: NSColor) -> CGFloat {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}

struct ThemePreset: Identifiable, Equatable {
    let id: String
    let name: String
    let colors: [NSColor]
    let intensity: Double
    let material: ThemeMaterial
    let grain: Double
    var mono: MonoTheme? = nil

    var localizedName: String { L(name) }

    var colorField: (hue: Double, radius: Double, count: Int) {
        let primary = colors.count == 3 ? colors[1] : colors[0]
        let source = id == "lamp" ? primary : (primary.usingColorSpace(.sRGB) ?? primary)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        source.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return (Double(h), ThemeStore.presetRadius(brightness: Double(b)), min(3, max(1, colors.count)))
    }

    private var colorFieldSeeds: [NSColor] {
        let field = colorField
        return ThemeStore.buildColors(hue: field.hue, radius: field.radius, count: field.count)
    }
    func palette(dark: Bool) -> ThemePalette {
        Self.specialPalette(for: id, dark: dark) ?? mono.map(ThemePalette.mono)
            ?? .derive(colors: colorFieldSeeds, intensity: intensity, dark: dark)
    }

    static func specialPalette(for id: String?, dark: Bool) -> ThemePalette? {
        switch id {
        case "silicone": return .silicone(dark: dark)
        case "blueprint": return .blueprint(dark: dark)
        case "pixel": return .pixel(dark: dark)
        case "shinchan": return .shinchan(dark: dark)
        case "tiga": return .tiga(dark: dark)
        case HeroSkin.ironMan.rawValue: return HeroSkin.ironMan.palette(dark: dark)
        case HeroSkin.wukong.rawValue: return HeroSkin.wukong.palette(dark: dark)
        case HeroSkin.batman.rawValue: return HeroSkin.batman.palette(dark: dark)
        default: return nil
        }
    }

    func swatchColors(dark: Bool) -> [Color] {
        let palette = palette(dark: dark)
        if mono == .white || mono == .black { return [palette.paper] }
        if mono == .terminal { return [palette.paper, palette.ink] }
        if id == "lamp" { return palette.stops }
        return [palette.paper, palette.paperGlow, palette.accent]
    }
}

enum ThemePresets {
    static let lamp = ThemePreset(id: "lamp", name: "灯仔", colors: [ThemePalette.lampSeed], intensity: 0.5, material: .grain, grain: 0.7)
    static let pixel = ThemePreset(id: "pixel", name: "像素", colors: [ThemePalette.rgb(0xFFD565)], intensity: 0.3, material: .sand, grain: 0)
    static let blueprint = ThemePreset(id: "blueprint", name: "蓝图", colors: [ThemePalette.rgb(0x06418B)], intensity: 0.3, material: .sand, grain: 0)
    static let silicone = ThemePreset(id: "silicone", name: "软胶", colors: [ThemePalette.rgb(0xCC765A)], intensity: 0.3, material: .sand, grain: 0)
    static let white = ThemePreset(id: "white", name: "纯白", colors: [NSColor(white: 1, alpha: 1)], intensity: 0, material: .grain, grain: 0, mono: .white)
    static let black = ThemePreset(id: "black", name: "纯黑", colors: [NSColor(white: 0, alpha: 1)], intensity: 0, material: .grain, grain: 0, mono: .black)
    static let terminal = ThemePreset(id: "terminal", name: "终端", colors: [ThemePalette.rgb(0x46f08a)], intensity: 0, material: .grain, grain: 0, mono: .terminal)
    static let shinchan = ThemePreset(id: "shinchan", name: "蜡笔小新", colors: [ThemePalette.rgb(0xC63A36)], intensity: 0.35, material: .grain, grain: 0.35)
    static let tiga = ThemePreset(id: "tiga", name: "迪迦奥特曼", colors: [ThemePalette.rgb(0x53389E)], intensity: 0.35, material: .grain, grain: 0.25)
    static let standard: [ThemePreset] = [
        lamp,
        .init(id: "sunset", name: "日落", colors: [
            NSColor(calibratedHue: 0.05, saturation: 0.58, brightness: 0.78, alpha: 1),
            NSColor(calibratedHue: 0.95, saturation: 0.42, brightness: 0.7, alpha: 1)
        ], intensity: 0.55, material: .sand, grain: 0.55),
        .init(id: "twilight", name: "暮光", colors: [
            NSColor(calibratedHue: 0.78, saturation: 0.5, brightness: 0.62, alpha: 1),
            NSColor(calibratedHue: 0.92, saturation: 0.45, brightness: 0.58, alpha: 1)
        ], intensity: 0.6, material: .grain, grain: 0.45),
        .init(id: "aurora", name: "极光", colors: [
            NSColor(calibratedHue: 0.48, saturation: 0.42, brightness: 0.58, alpha: 1),
            NSColor(calibratedHue: 0.58, saturation: 0.4, brightness: 0.55, alpha: 1)
        ], intensity: 0.5, material: .tweed, grain: 0.4),
        .init(id: "denim", name: "牛仔", colors: [
            NSColor(calibratedHue: 0.6, saturation: 0.35, brightness: 0.48, alpha: 1),
            NSColor(calibratedHue: 0.58, saturation: 0.28, brightness: 0.4, alpha: 1)
        ], intensity: 0.5, material: .denim, grain: 0.7),
        .init(id: "rose", name: "玫瑰", colors: [
            NSColor(calibratedHue: 0.95, saturation: 0.42, brightness: 0.68, alpha: 1)
        ], intensity: 0.48, material: .sand, grain: 0.5),
    ]
    static let custom = [white, black, terminal, silicone, blueprint, pixel]
    static let collaborations = [shinchan, tiga] + HeroSkin.allCases.map(\.preset)
    static let all = standard + [silicone, blueprint, pixel, white, black, terminal] + collaborations
}

@MainActor final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()

    /// 主色相 0...1（极坐标角度）
    @Published private(set) var hue: Double
    /// 归一化半径 0...1 → 明度
    @Published private(set) var radius: Double
    /// 1...3 个和谐色
    @Published private(set) var colorCount: Int
    @Published private(set) var colors: [NSColor] = [ThemePalette.lampSeed]
    /// 染色强度
    @Published private(set) var intensity: Double
    /// 纹理强度（20 档量化值，对应纸纹贴图缓存）
    @Published private(set) var grain: Double
    @Published private(set) var material: ThemeMaterial
    @Published private(set) var palette: ThemePalette
    /// 纸纹用的稳定色相桶（0...23），拖色时不跟着每帧变
    @Published private(set) var textureHueBucket: Int = 0
    /// 当前套用的预设；手动调过任一参数即清空
    @Published private(set) var presetID: String?
    /// 纯白 / 纯黑；nil 表示彩色主题
    @Published private(set) var mono: MonoTheme?
    /// 外观模式；`night` 是解析后的结果（自动时看系统）
    @Published private(set) var appearance: AppearanceMode
    @Published private(set) var night: Bool
    @Published private(set) var companionColorMode: CompanionColorMode


    var spreadTurns: Double { Self.harmonySpread(radius: radius) }

    nonisolated static func harmonySpread(radius: Double) -> Double {
        let ml = min(1, max(0, radius))
        let wide = 0.28
        let tight = 0.078
        let t = pow(1 - ml, 1.35)
        return tight + (wide - tight) * t
    }

    var seed: NSColor {
        colors.count == 3 ? colors[1] : (colors.first ?? ThemePalette.lampSeed)
    }

    private let defaults: UserDefaults
    private var liveEditing = false
    private var persistWork: DispatchWorkItem?
    private var windowWork: DispatchWorkItem?
    private var lastPolarHue = -1.0
    private var lastPolarRadius = -1.0
    private var rawGrain: Double = 0.7

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        companionColorMode = CompanionColorMode(rawValue: defaults.string(forKey: "Dengzai.Theme.companionColorMode") ?? "") ?? .contrast
        let ud = defaults
        let lamp = ThemePresets.lamp
        let oldPreset = ud.string(forKey: "Dengzai.Theme.preset")
        let migratedPreset = oldPreset?.hasPrefix("glint-") == true ? (oldPreset == "glint-phosphor" ? "terminal" : lamp.id) : oldPreset
        let hasCustomTheme = ["seed", "hue", "radius", "colorCount", "intensity", "grain", "material", "mono"].contains {
            ud.object(forKey: "Dengzai.Theme.\($0)") != nil
        }
        let savedPreset = migratedPreset ?? (hasCustomTheme ? nil : lamp.id)
        let usesLamp = savedPreset == lamp.id
        let factory = lamp.colorField
        var fallbackHue = factory.hue, fallbackRadius = factory.radius
        if !usesLamp, let data = ud.data(forKey: "Dengzai.Theme.seed"),
           let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) {
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
            (color.usingColorSpace(.sRGB) ?? color).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            fallbackHue = Double(h)
            fallbackRadius = min(1, max(0.2, (Double(b) - 0.15) / 0.75))
        }
        let savedHue = usesLamp ? factory.hue : (ud.object(forKey: "Dengzai.Theme.hue") as? Double ?? fallbackHue)
        let savedRadius = usesLamp ? factory.radius : (ud.object(forKey: "Dengzai.Theme.radius") as? Double ?? fallbackRadius)
        let savedCount = usesLamp ? factory.count : min(3, max(1, ud.object(forKey: "Dengzai.Theme.colorCount") as? Int ?? factory.count))
        let savedIntensity = usesLamp ? lamp.intensity : (ud.object(forKey: "Dengzai.Theme.intensity") as? Double ?? lamp.intensity)
        let savedGrain = usesLamp ? lamp.grain : (ud.object(forKey: "Dengzai.Theme.grain") as? Double ?? lamp.grain)
        let savedMaterial = usesLamp ? lamp.material : (ThemeMaterial(rawValue: ud.string(forKey: "Dengzai.Theme.material") ?? "") ?? lamp.material)
        if migratedPreset != oldPreset {
            ud.set(migratedPreset, forKey: "Dengzai.Theme.preset")
            ud.set(migratedPreset == "terminal" ? "terminal" : nil, forKey: "Dengzai.Theme.mono")
        }
        presetID = savedPreset
        let savedMono = usesLamp ? nil : MonoTheme(rawValue: ud.string(forKey: "Dengzai.Theme.mono") ?? "")
        let savedAppearance = AppearanceMode(rawValue: ud.string(forKey: "Dengzai.Theme.appearance") ?? "") ?? .system
        let savedNight = Self.resolveNight(savedAppearance)
        mono = savedMono
        appearance = savedAppearance
        night = savedNight
        hue = savedHue
        radius = savedRadius
        colorCount = savedCount
        intensity = savedIntensity
        rawGrain = savedGrain
        grain = Self.quantize(savedGrain, steps: 20)
        material = savedMaterial
        textureHueBucket = Self.hueBucket(savedHue)
        let built = Self.buildColors(hue: savedHue, radius: savedRadius, count: savedCount)
        colors = built
        palette = ThemePreset.specialPalette(for: savedPreset, dark: savedNight) ?? savedMono.map(ThemePalette.mono)
            ?? ThemePalette.derive(colors: built, intensity: savedIntensity, dark: savedNight)
        lastPolarHue = savedHue
        lastPolarRadius = savedRadius
        if migratedPreset != oldPreset, let preset = ThemePresets.all.first(where: { $0.id == migratedPreset }) {
            applyPreset(preset)
        }
    }

    func setCompanionColorMode(_ mode: CompanionColorMode) {
        guard companionColorMode != mode else { return }
        companionColorMode = mode
        defaults.set(mode.rawValue, forKey: "Dengzai.Theme.companionColorMode")
    }

    func beginLiveEdit() {
        if liveEditing { return }
        liveEditing = true
        persistWork?.cancel()
        windowWork?.cancel()
    }

    func endLiveEdit() {
        liveEditing = false
        textureHueBucket = Self.hueBucket(hue)
        grain = Self.quantize(rawGrain, steps: 20)
        rebuildPalette(notifyWindow: true)
        persistNow()
    }

    func applyPreset(_ preset: ThemePreset) {
        if let theme = preset.mono {
            mono = theme
            presetID = preset.id
            rebuildPalette(notifyWindow: true)
            persistNow()
            return
        }
        mono = nil
        let field = preset.colorField
        hue = field.hue
        radius = field.radius
        presetID = preset.id
        colorCount = field.count
        intensity = preset.intensity
        rawGrain = preset.grain
        grain = Self.quantize(preset.grain, steps: 20)
        material = preset.material
        textureHueBucket = Self.hueBucket(hue)
        colors = Self.buildColors(hue: hue, radius: radius, count: colorCount)
        lastPolarHue = hue
        lastPolarRadius = radius
        rebuildPalette(notifyWindow: true)
        persistNow()
    }

    nonisolated static func presetRadius(brightness: Double) -> Double {
        min(1, max(0.25, (brightness - 0.15) / 0.75))
    }

    private func leavePreset() {
        let wasSpecial = palette.isSilicone || palette.isBlueprint || palette.isPixel || palette.isShinchan || palette.isTiga || palette.heroSkin != nil
        if presetID != nil { presetID = nil }
        if wasSpecial { rebuildPalette(notifyWindow: true) }
        // 从纯白/纯黑上直接调色：回到彩色主题
        if mono != nil {
            mono = nil
            rebuildPalette(notifyWindow: true)
        }
    }

    static var systemIsDark: Bool {
        if let app = NSApp {
            return app.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
        return UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
    }

    static func resolveNight(_ mode: AppearanceMode) -> Bool {
        switch mode {
        case .light: return false
        case .dark: return true
        case .system: return systemIsDark
        }
    }

    func setAppearance(_ mode: AppearanceMode) {
        appearance = mode
        refreshNight()
        persistNow()
    }

    /// 系统外观变化时调用；只有「自动」模式会跟着切日/夜版。
    func applySystemAppearance() {
        refreshNight()
    }

    private func refreshNight() {
        let next = Self.resolveNight(appearance)
        guard next != night else { return }
        night = next
        rebuildPalette(notifyWindow: true)
    }

    func setMaterial(_ next: ThemeMaterial) {
        guard next != material || mono != nil else { return }
        material = next
        leavePreset()
        schedulePersist()
    }

    func addColor() {
        guard colorCount < 3 else { return }
        leavePreset()
        colorCount += 1
        colors = Self.buildColors(hue: hue, radius: radius, count: colorCount)
        rebuildPalette(notifyWindow: !liveEditing)
        schedulePersist()
    }

    func removeLastColor() {
        guard colorCount > 1 else { return }
        leavePreset()
        colorCount -= 1
        colors = Self.buildColors(hue: hue, radius: radius, count: colorCount)
        rebuildPalette(notifyWindow: !liveEditing)
        schedulePersist()
    }

    /// 极坐标点选：拖动中量化 + 不落盘；松手再持久化。
    func setFromPolar(angleRadians: Double, normalizedRadius: Double) {
        var a = angleRadians
        if a < 0 { a += 2 * .pi }
        let newHue = Self.quantize((a / (2 * .pi)).truncatingRemainder(dividingBy: 1), steps: 180)
        let newRadius = Self.quantize(min(1, max(0.05, normalizedRadius)), steps: 40)
        if abs(newHue - lastPolarHue) < 0.0001, abs(newRadius - lastPolarRadius) < 0.0001 { return }
        lastPolarHue = newHue
        lastPolarRadius = newRadius
        leavePreset()
        hue = newHue
        radius = newRadius
        colors = Self.buildColors(hue: newHue, radius: newRadius, count: colorCount)
        rebuildPalette(notifyWindow: false)
        if liveEditing {
            scheduleWindowNotify()
        } else {
            textureHueBucket = Self.hueBucket(newHue)
            schedulePersist()
            scheduleWindowNotify(immediate: true)
        }
    }

    func setIntensity(_ value: Double) {
        let next = Self.quantize(min(1, max(0, value)), steps: 40)
        guard abs(next - intensity) > 0.0001 else { return }
        leavePreset()
        intensity = next
        rebuildPalette(notifyWindow: false)
        if liveEditing {
            scheduleWindowNotify()
        } else {
            schedulePersist()
            scheduleWindowNotify(immediate: true)
        }
    }

    /// 纹理强度：20 档量化，与纸纹贴图缓存的档位一致；拖动中不落盘。
    func setGrain(_ value: Double) {
        rawGrain = min(1, max(0, value))
        let next = Self.quantize(rawGrain, steps: 20)
        guard abs(next - grain) > 0.0001 else { return }
        leavePreset()
        grain = next
        if !liveEditing { schedulePersist() }
    }

    private func rebuildPalette(notifyWindow: Bool) {
        palette = ThemePreset.specialPalette(for: presetID, dark: night) ?? mono.map(ThemePalette.mono)
            ?? .derive(colors: colors, intensity: intensity, dark: night)
        if notifyWindow {
            NotificationCenter.default.post(name: .themeDidChange, object: palette.nsPaper)
        }
    }

    private func scheduleWindowNotify(immediate: Bool = false) {
        windowWork?.cancel()
        if immediate {
            NotificationCenter.default.post(name: .themeDidChange, object: palette.nsPaper)
            return
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            NotificationCenter.default.post(name: .themeDidChange, object: self.palette.nsPaper)
        }
        windowWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    private func schedulePersist() {
        persistWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.persistNow() }
        persistWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func persistNow() {
        persistWork?.cancel()
        defaults.set(hue, forKey: "Dengzai.Theme.hue")
        defaults.set(radius, forKey: "Dengzai.Theme.radius")
        defaults.set(colorCount, forKey: "Dengzai.Theme.colorCount")
        defaults.set(intensity, forKey: "Dengzai.Theme.intensity")
        defaults.set(rawGrain, forKey: "Dengzai.Theme.grain")
        defaults.set(material.rawValue, forKey: "Dengzai.Theme.material")
        defaults.set(presetID, forKey: "Dengzai.Theme.preset")
        defaults.set(mono?.rawValue, forKey: "Dengzai.Theme.mono")
        defaults.set(appearance.rawValue, forKey: "Dengzai.Theme.appearance")
        // 只归档主色，避免每帧整组 colors 归档
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: seed, requiringSecureCoding: true) {
            defaults.set(data, forKey: "Dengzai.Theme.seed")
        }
    }

    nonisolated static func buildColors(hue h: Double, radius: Double, count: Int) -> [NSColor] {
        let sat = 0.92
        let bright = 0.18 + radius * 0.72
        let sp = harmonySpread(radius: radius)
        switch count {
        case 2:
            return [
                NSColor(calibratedHue: h, saturation: sat, brightness: bright, alpha: 1),
                NSColor(calibratedHue: wrap(h + sp), saturation: sat, brightness: bright, alpha: 1)
            ]
        case 3:
            return [
                NSColor(calibratedHue: wrap(h - sp), saturation: sat, brightness: bright, alpha: 1),
                NSColor(calibratedHue: h, saturation: sat, brightness: bright, alpha: 1),
                NSColor(calibratedHue: wrap(h + sp), saturation: sat, brightness: bright, alpha: 1)
            ]
        default:
            return [NSColor(calibratedHue: h, saturation: sat, brightness: bright, alpha: 1)]
        }
    }

    nonisolated static func wrap(_ value: Double) -> Double {
        var v = value.truncatingRemainder(dividingBy: 1)
        if v < 0 { v += 1 }
        return v
    }

    static func quantize(_ value: Double, steps: Int) -> Double {
        let s = Double(max(1, steps))
        return (value * s).rounded() / s
    }

    static func hueBucket(_ hue: Double) -> Int {
        Int((wrap(hue) * 24).rounded()) % 24
    }
}

extension Notification.Name {
    static let themeDidChange = Notification.Name("Dengzai.ThemeDidChange")
}
