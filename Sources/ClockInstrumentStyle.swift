import SwiftUI
import CoreText

/// Complete instrument appearance; runtime data, gestures and geometry stay independent.
/// New materials supply these tokens; gestures, actions and layout stay shared.
struct ClockInstrumentStyle {
    var id = "metal"
    var name = "金属"
    var isCRT: Bool { id == "terminal" }
    var isPaper: Bool { id == "lamp" }
    var fontName = "DINAlternate-Bold"
    var dotMatrix = false
    var timeSize: CGFloat = 48
    func font(size: CGFloat) -> Font {
        if isCRT {
            _ = ClockTypeface.register
            return .custom(ClockTypeface.crtPostScriptName, fixedSize: size)
        }
        if isPaper {
            _ = ClockTypeface.registerLamp
            return .custom(ClockTypeface.lampPostScriptName, fixedSize: size)
        }
        return .custom(fontName, fixedSize: size)
    }
    /// The large readout uses the same family as the rest of the instrument; only
    /// size and weight differ, so a theme never mixes unrelated scripts.
    func timeFont(size: CGFloat) -> Font {
        if isCRT {
            _ = ClockTypeface.register
            // The readout is large enough to sit on whole font-grid steps, so its
            // strokes stay square rather than being resampled into soft edges.
            return .custom(ClockTypeface.crtPostScriptName, fixedSize: ClockTypeface.crtSize(size))
        }
        if isPaper {
            _ = ClockTypeface.registerLamp
            return .custom(ClockTypeface.lampPostScriptName, fixedSize: size)
        }
        return .custom(fontName, fixedSize: size)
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
    static let metal = Self()
    static let paper: Self = {
        var s = Self()
        s.id = "lamp"; s.name = "灯仔"; s.fontName = "ZCOOLKuaiLe-Regular"; s.timeSize = 44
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
        let paper = ClockPaperMaterial.hex(p.paper), ink = ClockPaperMaterial.hex(p.ink)
        s.shell = [paper,paper,paper,paper]
        s.screenInk = ink; s.ink = ink; s.engraving = ink
        s.flightGlass = [paper,paper]; s.flightInk = ink; s.marketGlass = paper; s.marketInk = ink
        return s
    }()
    static let terminal: Self = {
        var s = Self()
        s.id = "terminal"; s.name = "终端"; s.fontName = "SF Mono"; s.timeSize = 44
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
        return s
    }()
    func colors(_ values: [UInt]) -> [Color] { values.map { Color(hex: $0) } }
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
    private static func registerFont(named name: String, extension ext: String) {
        let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Fonts")
            ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Fonts/\(name).\(ext)")
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}
