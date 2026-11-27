import SwiftUI
import CoreText

/// Canonical identity for every built-in desktop clock instrument theme.
/// Exhaustive switches on `ClockThemeID` ensure new themes are handled everywhere.
enum ClockThemeID: String, CaseIterable, Hashable, Sendable {
    case metal
    case terminal
    case lamp
    case silicone
    case pixel
    case blueprint
    case white
    case black
    case trading
}

/// Complete instrument appearance; runtime data, gestures and geometry stay independent.
/// New materials supply these tokens; gestures, actions and layout stay shared.
struct ClockInstrumentStyle {
    var themeID: ClockThemeID = .metal
    var id: String { themeID.rawValue }
    var name = "金属"
    var isCRT: Bool { themeID == .terminal }
    var isPaper: Bool { themeID == .lamp }
    var isSilicone: Bool { themeID == .silicone }
    var isPixel: Bool { themeID == .pixel }
    var isBlueprint: Bool { themeID == .blueprint }
    var isPureWhite: Bool { themeID == .white }
    var isPureBlack: Bool { themeID == .black }
    var isMonochrome: Bool { themeID == .white || themeID == .black }
    var isTrading: Bool { themeID == .trading }
    /// Only brushed metal engraves its marks; every other material prints them flat.
    var isMetal: Bool { themeID == .metal }
    var fontName = "DINAlternate-Bold"
    var dotMatrix = false
    var timeSize: CGFloat = 48
    func font(size: CGFloat) -> Font {
        switch themeID {
        case .blueprint, .trading:
            return .system(size: size, weight: .medium, design: .monospaced)
        case .silicone:
            return .system(size: size, weight: .semibold, design: .rounded)
        case .white, .black:
            return .system(size: size, weight: .medium, design: .default)
        case .terminal, .pixel:
            _ = ClockTypeface.register
            return .custom(ClockTypeface.crtPostScriptName, fixedSize: size)
        case .lamp:
            _ = ClockTypeface.registerLamp
            return .custom(ClockTypeface.lampPostScriptName, fixedSize: size)
        case .metal:
            return .custom(fontName, fixedSize: size)
        }
    }
    /// The large readout uses the same family as the rest of the instrument; only
    /// size and weight differ, so a theme never mixes unrelated scripts.
    func timeFont(size: CGFloat) -> Font {
        switch themeID {
        case .blueprint:
            // Light monospaced strokes read as plotter lettering on the drafting sheet.
            return .system(size: size, weight: .light, design: .monospaced)
        case .trading:
            return .system(size: size, weight: .semibold, design: .monospaced)
        case .silicone:
            return .system(size: size, weight: .bold, design: .rounded)
        case .white, .black:
            return .system(size: size, weight: .medium, design: .default)
        case .terminal, .pixel:
            _ = ClockTypeface.register
            // The readout is large enough to sit on whole font-grid steps, so its
            // strokes stay square rather than being resampled into soft edges.
            return .custom(ClockTypeface.crtPostScriptName, fixedSize: ClockTypeface.crtSize(size))
        case .lamp:
            _ = ClockTypeface.registerLamp
            return .custom(ClockTypeface.lampPostScriptName, fixedSize: size)
        case .metal:
            return .custom(fontName, fixedSize: size)
        }
    }
    var shell: [UInt] = [0xEFEFEA, 0xDADCD5, 0xE6E7E1, 0xC5C8BF]
    var grainOpacity: Double = 0.32
    var ink: UInt = 0x50534F
    var engraving: UInt = 0x384B53
    var keySide: UInt = 0x969B91
    var keyFace: [UInt] = [0xF5F5EF, 0xCFD2C9]
    var primaryKeyFace: [UInt] = [0xEEE5B7, 0xCDBD7D]
    var settingsFace: [UInt] = [0xA5C5D5, 0xD5E6EB, 0x92B8CD, 0x739FB8]
    var settingsRim: UInt = 0x678796
    var bevel: [UInt] = [0x72786E, 0xBBC0B5, 0xF6F7EF]
    var screenInk: UInt = 0xF1F0E7
    var screenHighlight: UInt = 0xB8D5DC
    var countdownInk: UInt = 0xF1C47A
    var countdownWash: [UInt] = [0x66492C, 0x3C2B21]
    var minuteFlash: [UInt] = [0x3C5961, 0x71959C]
    var hourFlash: [UInt] = [0x8B693C, 0xB49660]
    var nudgeFlash: [UInt] = [0x626E70, 0x9AAEAC]
    var glowOpacity: Double = 0.22
    var glowRadius: CGFloat = 2
    var marketGlass: UInt = 0x121B1F
    var marketInk: UInt = 0xE1E8E6
    var gainInk: UInt = 0x9ACBB0
    var lossInk: UInt = 0xE5A28E
    var rimLight: Double = 0.5
    var engravedLight: Double = 0.8
    var muteMarker: UInt = 0xE97941
    var flightInk: UInt = 0xD5E2DE
    var flightGlass: [UInt] = [0x202B2D, 0x10191B]
    var soundSlot: [UInt] = [0x3D3D3D, 0x7A7A7A]
    var soundMetal: [CGFloat] = [0.48, 0.69, 0.52]
    /// Printed icon colour on non-metal materials.
    var iconInk: UInt = 0x384B53
    static let metal = Self()
    static let paper: Self = {
        var s = Self()
        s.themeID = .lamp; s.name = "灯仔"; s.fontName = "ZCOOLKuaiLe-Regular"; s.timeSize = 44
        s.shell = [0xF4ECD9,0xE5D5B7,0xF1E6CF,0xD8C6A6]
        s.ink = 0x64543F; s.engraving = 0x6D5A43; s.grainOpacity = 0
        s.screenInk = 0x4D4439; s.screenHighlight = 0x9B693D
        s.flightGlass = [0xF7F0DF,0xEEE2CA]; s.flightInk = 0x69543C
        s.marketGlass = 0xEBDFC7; s.marketInk = 0x65533F
        s.gainInk = 0x456F56; s.lossInk = 0xA05E47
        s.glowOpacity = 0; s.glowRadius = 0
        s.countdownInk = 0xAC5438; s.countdownWash = [0xEBD2AC,0xE5C89F]
        s.minuteFlash = [0xE9DCBB,0xF3E5C9]; s.hourFlash = s.minuteFlash; s.nudgeFlash = s.minuteFlash
        s.soundSlot = [0xAD9B7E,0xDBC9A8]; s.soundMetal = [0.64,0.79,0.7]
        s.keyFace = [0xF7EEDB,0xDDC9A5]; s.primaryKeyFace = [0xEED398,0xD3B879]
        s.settingsFace = s.keyFace; s.settingsRim = 0xAA9473
        let p = ClockPaperMaterial.palette
        let paper = p.paper.srgbHex, ink = p.ink.srgbHex
        s.shell = [paper,paper,paper,paper]
        s.screenInk = ink; s.ink = ink; s.engraving = ink; s.iconInk = ink
        s.flightGlass = [paper,paper]; s.flightInk = ink; s.marketGlass = paper; s.marketInk = ink
        return s
    }()
    static let terminal: Self = {
        var s = Self()
        s.themeID = .terminal; s.name = "终端"; s.fontName = "SF Mono"; s.timeSize = 44
        s.shell = [0x101612, 0x101612, 0x101612, 0x101612]
        s.grainOpacity = 0; s.ink = 0xB0C7B4; s.engraving = 0xB0C7B4
        s.keySide = 0x07110B; s.keyFace = [0x394D3F, 0x22392B]
        s.primaryKeyFace = [0x5E8E66, 0x365F40]
        s.settingsFace = [0x42664C, 0x577C5C, 0x2B5137, 0x1A3827]
        s.settingsRim = 0x709678; s.bevel = [0x050D08, 0x384B3D, 0x59705C]
        s.screenInk = 0xA6FFBC; s.screenHighlight = 0x74DC8F
        s.countdownInk = 0xD2F6A0; s.countdownWash = [0x304326, 0x182C1A]
        s.minuteFlash = [0x164A2B, 0x327745]; s.hourFlash = [0x3A5828, 0x668649]
        s.nudgeFlash = [0x244D2C, 0x5F864A]; s.glowOpacity = 0.32; s.glowRadius = 2.5
        s.marketGlass = 0x040D08; s.marketInk = 0xA6FFBC
        s.gainInk = 0x74DC8F; s.lossInk = 0xE2BC80
        s.flightInk = 0xA6FFBC; s.flightGlass = [0x0A1B10, 0x030A06]
        s.soundSlot = [0x060F09, 0x3D5243]; s.soundMetal = [0.18, 0.37, 0.23]; s.muteMarker = 0xDCA25D
        s.rimLight = 0.14; s.engravedLight = 0.12
        s.iconInk = s.screenHighlight
        return s
    }()
    /// Creation-mode silicone: matte moulded rubber, a pale sunken screen and
    /// rounded system lettering. Colours come from the same palette.
    static let silicone: Self = {
        var s = Self()
        s.themeID = .silicone; s.name = "软胶"; s.fontName = "SF Pro Rounded"; s.timeSize = 44
        s.shell = [0xF5EDE1, 0xEDE3D7, 0xE7DCCF, 0xDAD0C1]
        s.grainOpacity = 0; s.ink = 0x5C4F45; s.engraving = 0x443A33; s.iconInk = 0x5C4F45
        s.keySide = 0xC9BBA9; s.keyFace = [0xF6EFE6, 0xE4D8CA]; s.primaryKeyFace = [0xEDB49C, 0xD9907A]
        s.screenInk = 0x443A33; s.screenHighlight = 0xA44730
        s.flightGlass = [0xF2EAE0, 0xE9DED1]; s.flightInk = 0x5C4F45
        s.marketGlass = 0xEDE4D8; s.marketInk = 0x443A33
        s.gainInk = 0x4C7558; s.lossInk = 0xA44730
        s.countdownInk = 0xA44730; s.countdownWash = [0xF0CDBB, 0xE8BCA6]
        s.minuteFlash = [0xF4DCCB, 0xFBEDE2]; s.hourFlash = [0xEFC7B2, 0xF8E3D4]; s.nudgeFlash = s.minuteFlash
        s.glowOpacity = 0; s.glowRadius = 0
        s.muteMarker = 0xA44730; s.rimLight = 0.6
        return s
    }()
    /// Creation-mode pixel: night-blue body, lamplight yellow, square steps and
    /// the original 5×7 dot glyphs and dot-matrix aircraft.
    static let pixel: Self = {
        var s = Self()
        s.themeID = .pixel; s.name = "像素"; s.fontName = "Ark-Pixel-12px-Mono-zh-Hans-Regular"; s.timeSize = 44
        s.dotMatrix = true
        s.shell = [0x273356, 0x1F2A4D, 0x192344, 0x141C38]
        s.grainOpacity = 0; s.ink = 0xB9C3CC; s.engraving = 0xFFF2C9; s.iconInk = 0xFFF2C9
        s.keySide = 0x0C1128; s.keyFace = [0x3A4670, 0x3A4670]; s.primaryKeyFace = [0xFFD565, 0xFFD565]
        s.screenInk = 0xFFF2C9; s.screenHighlight = 0xFFD565
        s.flightGlass = [0x0E1430, 0x0E1430]; s.flightInk = 0xFFF2C9
        s.marketGlass = 0x0E1430; s.marketInk = 0xFFF2C9
        s.gainInk = 0x7FE0A0; s.lossInk = 0xFF8F7A
        s.countdownInk = 0xFFB25C; s.countdownWash = [0x3A2A22, 0x2A1E1C]
        s.minuteFlash = [0x2A3768, 0x3E4C86]; s.hourFlash = [0x5A4A2A, 0x7A6534]; s.nudgeFlash = s.minuteFlash
        s.glowOpacity = 0; s.glowRadius = 0
        s.muteMarker = 0xFF8F7A; s.rimLight = 0
        return s
    }()
    /// Creation-mode blueprint: a drafting sheet. Surfaces are line work on blue
    /// paper; only the primary key and lit states are filled.
    static let blueprint: Self = {
        var s = Self()
        s.themeID = .blueprint; s.name = "蓝图"; s.fontName = "SF Mono"; s.timeSize = 44
        s.shell = [0x1055A4, 0x0B4A97, 0x06418B, 0x063271]
        s.grainOpacity = 0; s.ink = 0xA9CBE8; s.engraving = 0xE8F5FF; s.iconInk = 0xE8F5FF
        s.keySide = 0x063271; s.keyFace = [0x06418B, 0x06418B]; s.primaryKeyFace = [0xA5E8FF, 0xA5E8FF]
        s.screenInk = 0xE8F5FF; s.screenHighlight = 0xA5E8FF
        s.flightGlass = [0x053878, 0x053170]; s.flightInk = 0xE8F5FF
        s.marketGlass = 0x053570; s.marketInk = 0xE8F5FF
        s.gainInk = 0x9FF0C4; s.lossInk = 0xFFC2A8
        s.countdownInk = 0xFFE08A; s.countdownWash = [0x2C4C7A, 0x1E3D6E]
        s.minuteFlash = [0x1A66B8, 0x2A7ACB]; s.hourFlash = [0x3A78B8, 0x5A90C8]; s.nudgeFlash = s.minuteFlash
        s.glowOpacity = 0; s.glowRadius = 0
        s.muteMarker = 0xFFC2A8; s.rimLight = 0
        return s
    }()
    /// Minimalist pure-white enclosure with crisp dark typography and black primary key.
    static let pureWhite: Self = {
        var s = Self()
        s.themeID = .white; s.name = "纯白"; s.fontName = "SF Pro"; s.timeSize = 44
        s.shell = [0xFFFFFF, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF]
        s.grainOpacity = 0; s.ink = 0x1A1A1A; s.engraving = 0x1A1A1A; s.iconInk = 0x1A1A1A
        s.keySide = 0xD8D8D8; s.keyFace = [0xFFFFFF, 0xF4F4F4]; s.primaryKeyFace = [0x141414, 0x141414]
        s.bevel = [0xD4D4D4, 0xE8E8E8, 0xFFFFFF]
        s.screenInk = 0x111111; s.screenHighlight = 0x555555
        s.flightGlass = [0xFAFAFA, 0xF5F5F5]; s.flightInk = 0x141414
        s.marketGlass = 0xF7F7F7; s.marketInk = 0x141414
        s.gainInk = 0x1E7A46; s.lossInk = 0xC23B2B
        s.countdownInk = 0x000000; s.countdownWash = [0xE6E6E6, 0xDCDCDC]
        s.minuteFlash = [0xE8E8E8, 0xF4F4F4]; s.hourFlash = [0xDCDCDC, 0xEEEEEE]; s.nudgeFlash = s.minuteFlash
        s.glowOpacity = 0; s.glowRadius = 0
        s.muteMarker = 0x555555; s.rimLight = 0
        return s
    }()
    /// Minimalist pure-black enclosure with crisp light typography and white primary key.
    static let pureBlack: Self = {
        var s = Self()
        s.themeID = .black; s.name = "纯黑"; s.fontName = "SF Pro"; s.timeSize = 44
        s.shell = [0x000000, 0x000000, 0x000000, 0x000000]
        s.grainOpacity = 0; s.ink = 0xE6E6E6; s.engraving = 0xE6E6E6; s.iconInk = 0xE6E6E6
        s.keySide = 0x2A2A2A; s.keyFace = [0x141414, 0x141414]; s.primaryKeyFace = [0xF2F2F2, 0xF2F2F2]
        s.bevel = [0x383838, 0x222222, 0x121212]
        s.screenInk = 0xF5F5F5; s.screenHighlight = 0xA8A8A8
        s.flightGlass = [0x0A0A0A, 0x060606]; s.flightInk = 0xF2F2F2
        s.marketGlass = 0x0A0A0A; s.marketInk = 0xF2F2F2
        s.gainInk = 0x6EE09B; s.lossInk = 0xFF7B6B
        s.countdownInk = 0xFFFFFF; s.countdownWash = [0x262626, 0x1A1A1A]
        s.minuteFlash = [0x222222, 0x323232]; s.hourFlash = [0x2E2E2E, 0x424242]; s.nudgeFlash = s.minuteFlash
        s.glowOpacity = 0; s.glowRadius = 0
        s.muteMarker = 0xA8A8A8; s.rimLight = 0
        return s
    }()
    /// Trading-desk console: dark anodized turret, K-line chart glass, bull/bear keys and amber alerts.
    static let trading: Self = {
        var s = Self()
        s.themeID = .trading; s.name = "交易"; s.fontName = "SF Mono"; s.timeSize = 44
        s.shell = [0x151A22, 0x11151C, 0x0E1218, 0x0B0E14]
        s.grainOpacity = 0.14; s.ink = 0x9AA8BA; s.engraving = 0xD8E2EE; s.iconInk = 0xD8E2EE
        s.keySide = 0x05070B; s.keyFace = [0x2B3646, 0x171E28]; s.primaryKeyFace = [0x22B573, 0x117A4B]
        s.bevel = [0x05070B, 0x1E2734, 0x354357]
        s.screenInk = 0xEEF3F8; s.screenHighlight = 0xF5B041
        s.flightGlass = [0x0A0F16, 0x06090E]; s.flightInk = 0xD5E2F0
        s.marketGlass = 0x070B10; s.marketInk = 0xEDF2F7
        s.gainInk = 0x26D98B; s.lossInk = 0xF2545B
        s.countdownInk = 0xF5B041; s.countdownWash = [0x3D2A10, 0x1A1208]
        s.minuteFlash = [0x0D3B2A, 0x186144]; s.hourFlash = [0x4A3310, 0x7A541A]; s.nudgeFlash = [0x3D181C, 0x6E262E]
        s.glowOpacity = 0.18; s.glowRadius = 1.8
        s.muteMarker = 0xF2545B; s.rimLight = 0.12
        return s
    }()
    func colors(_ values: [UInt]) -> [Color] { values.map { Color(hex: $0) } }
}
/// The large time readout. Pixel draws the original 5×7 dot glyphs on whole
/// points; every other material sets the text in its own typeface.
struct ClockTimeText: View {
    let text: String
    let style: ClockInstrumentStyle
    let size: CGFloat
    var body: some View {
        if style.isPixel {
            PixelClockText(text: text, pixel: max(1, (size * 0.75 / 7).rounded()))
        } else if style.isPaper {
            ClockSegmentDigits(text: text, size: size)
        } else {
            Text(text).font(style.timeFont(size: size)).monospacedDigit()
        }
    }
}
/// The electronic face: vector seven-segment digits over faint unlit "8"s,
/// like a printed LCD. Vector paths stay crisp at every size.
struct ClockSegmentDigits: View {
    let text: String
    let size: CGFloat
    var body: some View {
        HStack(spacing: size * 0.09) {
            ForEach(Array(text.enumerated()), id: \.offset) { _, character in
                if character == ":" {
                    VStack(spacing: size * 0.28) { dot; dot }.frame(width: size * 0.14)
                } else {
                    ZStack {
                        SevenSegmentGlyph(character: "8").fill(.foreground.opacity(0.07))
                        SevenSegmentGlyph(character: character).fill(.foreground)
                    }.frame(width: size * 0.5, height: size * 0.9)
                }
            }
        }
        .frame(height: size * 1.2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
    private var dot: some View {
        RoundedRectangle(cornerRadius: size * 0.015).frame(width: size * 0.075, height: size * 0.075)
    }
}

struct SevenSegmentGlyph: Shape {
    let character: Character
    func path(in rect: CGRect) -> Path {
        let mask = SevenSegmentEncoding.mask(for: character)
        var path = Path()
        func polygon(_ points: [(CGFloat, CGFloat)]) {
            path.addLines(points.map { CGPoint(x: rect.minX + $0.0 / 100 * rect.width, y: rect.minY + $0.1 / 180 * rect.height) })
            path.closeSubpath()
        }
        func horizontal(_ y: CGFloat) { polygon([(12,y),(88,y),(98,y+8),(88,y+16),(12,y+16),(2,y+8)]) }
        func vertical(_ x: CGFloat, _ y: CGFloat) { polygon([(x+8,y),(x+16,y+8),(x+16,y+54),(x+8,y+62),(x,y+54),(x,y+8)]) }
        if mask & 1 != 0 { horizontal(0) }
        if mask & 2 != 0 { vertical(84,18) }
        if mask & 4 != 0 { vertical(84,100) }
        if mask & 8 != 0 { horizontal(164) }
        if mask & 16 != 0 { vertical(0,100) }
        if mask & 32 != 0 { vertical(0,18) }
        if mask & 64 != 0 { horizontal(82) }
        return path
    }
}

private struct ClockInstrumentStyleKey: EnvironmentKey {
    static let defaultValue = ClockInstrumentStyle.metal
}
extension EnvironmentValues {
    var clockInstrumentStyle: ClockInstrumentStyle {
        get { self[ClockInstrumentStyleKey.self] }
        set { self[ClockInstrumentStyleKey.self] = newValue }
    }
}

enum ClockInstrumentLayout {
    static let screenSide: CGFloat = 74
    static let mainWidth: CGFloat = 166
    static let screenGap: CGFloat = 8
    static let contentWidth = screenSide + screenGap + mainWidth
    static let rowGap: CGFloat = 7
    static let horizontalInset: CGFloat = 14
    static let topInset: CGFloat = 14
    static let bottomInset: CGFloat = 11
    static let shellRadius: CGFloat = 12
    static let keyGap: CGFloat = 9
    static let controlGap: CGFloat = 4
}

private enum ClockTypeface {
    /// Ark Pixel ships as a CFF outline font; a bitmap-strike build registers but
    /// draws nothing through AppKit at 12pt, so the outline release is required.
    static let crtPostScriptName = "Ark-Pixel-12px-Mono-zh-Hans-Regular"
    /// Glyphs sit on a 12-unit grid. Sizes that land on whole grid steps keep the
    /// strokes square instead of resampling them into grey fringes.
    static let crtGrid: CGFloat = 12
    static func crtSize(_ requested: CGFloat) -> CGFloat {
        max(crtGrid, (requested / crtGrid).rounded() * crtGrid)
    }
    /// Rounded, toy-like lettering that matches the app icon's collectible figure,
    /// rather than a personal handwriting script.
    static let lampPostScriptName = "ZCOOLKuaiLe-Regular"
    static let register: Void = {
        registerFont(named: "ArkPixel12-Mono-zhHans", extension: "otf")
    }()
    static let registerLamp: Void = {
        registerFont(named: "ZCOOLKuaiLe-Regular", extension: "ttf")
    }()
    /// Bundled fonts ship inside the app; the repository copy keeps the preview
    /// harness and probes working when they run from the working directory.
    fileprivate static func registerFont(named name: String, extension ext: String) {
        let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Fonts")
            ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Fonts/\(name).\(ext)")
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}
