import SwiftUI
struct ClockPaperCabinet: View { var body: some View { let palette = ClockPaperMaterial.palette
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        ZStack { palette.paper
            LinearGradient(colors: palette.stops.map { $0.opacity(0.38) } + [.clear], startPoint: .topLeading, endPoint: .bottomTrailing)
            PaperGrainView(key: .init(material: .grain, amount: 0.78, hue: ClockPaperMaterial.hue, dark: false)).equatable()
            LinearGradient(colors: [.white.opacity(0.32), .clear, Color(hex: 0x6B5636).opacity(0.12)], startPoint: .top, endPoint: .bottom)
        }.clipShape(shape)
            .overlay(shape.inset(by: 0.5).strokeBorder(LinearGradient(colors: [.white.opacity(0.75), palette.ink.opacity(0.22)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
            .overlay(shape.inset(by: 2.0).strokeBorder(palette.ink.opacity(0.08), lineWidth: 0.5))
            .allowsHitTesting(false) } }
struct ClockPaperKey: View { var pressed: Bool
    var primary = false
    var body: some View { let shape = RoundedRectangle(cornerRadius: 3.5, style: .continuous)
        let face: [Color] = primary
            ? [Color(hex: 0xF2D79B), Color(hex: 0xDFC084)]
            : [Color(hex: 0xFBF3E2), Color(hex: 0xEADCC0)]
        ZStack { shape.fill(Color(hex: 0x8A7350).opacity(pressed ? 0.12 : 0.26)).offset(y: pressed ? 0.3 : 1.1).blur(radius: pressed ? 0.2 : 0.5)
            shape.fill(LinearGradient(colors: face, startPoint: .top, endPoint: .bottom)).overlay { shape.fill(LinearGradient(colors: [.white.opacity(0.5), .clear], startPoint: .top, endPoint: .center))
                }.overlay(shape.strokeBorder(Color(hex: 0x8A7350).opacity(0.34), lineWidth: 0.6)).offset(y: pressed ? ClockKeyTravel.paper : 0)
        }.padding(.horizontal, 0.5) } }
enum ClockPaperMaterial { static var palette: ThemePalette { .clockLamp(dark: false) }
    static var hue: Int { var h: CGFloat=0, s: CGFloat=0, b: CGFloat=0, a: CGFloat=0
        (ThemePalette.lampSeed.usingColorSpace(.sRGB) ?? ThemePalette.lampSeed).getHue(&h,saturation:&s,brightness:&b,alpha:&a)
        return Int((Double(h) * 24).rounded()) % 24 } }
