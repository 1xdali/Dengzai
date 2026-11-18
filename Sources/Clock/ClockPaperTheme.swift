import SwiftUI

/// Paper and pencil use the same fixed instrument geometry, without metal hardware.
struct ClockPaperCabinet: View {
    var body: some View {
        let palette = ClockPaperMaterial.palette
        let shape = RoundedRectangle(cornerRadius:12)
        ZStack {
            palette.paper
            LinearGradient(colors:palette.stops.map { $0.opacity(0.38) } + [.clear],startPoint:.topLeading,endPoint:.bottomTrailing)
            PaperGrainView(key:.init(material:.grain,amount:0.75,hue:ClockPaperMaterial.hue,dark:false)).equatable()
        }.clipShape(shape)
            .overlay(shape.inset(by:0.5).stroke(palette.ink.opacity(0.14),lineWidth:0.6))
            .allowsHitTesting(false)
    }
}
struct ClockPaperKey: View {
    var pressed: Bool
    var primary = false
    var body: some View {
        // A moulded cap on the lamp's collectible body: warm cream face, soft
        // rounded shoulder, and a warm shadow band instead of a printed outline.
        let shape = RoundedRectangle(cornerRadius: 3.5, style: .continuous)
        let face: [Color] = primary
            ? [Color(hex: 0xF2D79B), Color(hex: 0xDFC084)]
            : [Color(hex: 0xFBF3E2), Color(hex: 0xEADCC0)]
        ZStack {
            // Contact shadow the cap sits on, withdrawn while pressed.
            shape.fill(Color(hex: 0x8A7350).opacity(pressed ? 0.12 : 0.26))
                .offset(y: pressed ? 0.3 : 1.1)
                .blur(radius: pressed ? 0.2 : 0.5)
            shape.fill(LinearGradient(colors: face, startPoint: .top, endPoint: .bottom))
                .overlay {
                    // Top-lit gloss on the crown of the cap.
                    shape.fill(LinearGradient(colors: [.white.opacity(0.5), .clear],
                        startPoint: .top, endPoint: .center))
                }
                .overlay(shape.strokeBorder(Color(hex: 0x8A7350).opacity(0.34), lineWidth: 0.6))
                .offset(y: pressed ? ClockKeyTravel.paper : 0)
        }
        .padding(.horizontal, 0.5)
    }
}

/// Independent expedition sheet. Marks describe the drawing, not invented measurements.
struct FlightDraftingSheet: View {
    var ink: Color = .black
    var body: some View {
        GeometryReader { proxy in
            let s=proxy.size
            Path { p in
                p.addRoundedRect(in:CGRect(x:6,y:6,width:max(0,s.width-12),height:max(0,s.height-12)),cornerSize:CGSize(width:3,height:3))
                for x in stride(from:CGFloat(22),to:s.width-10,by:24) {
                    p.move(to:CGPoint(x:x,y:6)); p.addLine(to:CGPoint(x:x,y:9))
                    p.move(to:CGPoint(x:x,y:s.height-6)); p.addLine(to:CGPoint(x:x,y:s.height-9))
                }
            }.stroke(ink.opacity(0.28),lineWidth:0.5)
        }.allowsHitTesting(false)
    }
}

extension ThemePalette {
    static var flightDrafting: ThemePalette {
        let paper = rgb(0xFCFCF9), ink = rgb(0x303530), accent = rgb(0x455E61)
        return ThemePalette(paper:Color(nsColor:paper),paperGlow:.white,gradientEnd:Color(hex:0xF1F1EB),stops:[.white],ink:Color(nsColor:ink),muted:Color(hex:0x70756F),accent:Color(nsColor:accent),onAccent:.white,nsPaper:paper,nsInk:ink,nsAccent:accent,isFlat:true)
    }
    /// The same drawing under a desk lamp: graphite board, chalk-light ink.
    static var flightDraftingNight: ThemePalette {
        let paper = rgb(0x1E2221), ink = rgb(0xDDE3DD), accent = rgb(0x9CC3C6)
        return ThemePalette(paper:Color(nsColor:paper),paperGlow:Color(hex:0x262B29),gradientEnd:Color(hex:0x181B1A),stops:[Color(nsColor:paper)],ink:Color(nsColor:ink),muted:Color(hex:0x98A29B),accent:Color(nsColor:accent),onAccent:Color(hex:0x13201F),nsPaper:paper,nsInk:ink,nsAccent:accent,isDark:true,isFlat:true)
    }
}

struct FlightDraftingRouteDiagram: View {
    let origin: String
    let destination: String
    var palette: ThemePalette = .flightDrafting
    var body: some View {
        GeometryReader { g in
            ZStack {
                palette.paperGlow.opacity(palette.isDark ? 1 : 0.6)
                Path { p in
                    for x in stride(from:CGFloat(0),to:g.size.width,by:20) {
                        p.move(to:CGPoint(x:x,y:0)); p.addLine(to:CGPoint(x:x,y:g.size.height))
                    }
                    for y in stride(from:CGFloat(0),to:g.size.height,by:20) {
                        p.move(to:CGPoint(x:0,y:y)); p.addLine(to:CGPoint(x:g.size.width,y:y))
                    }
                }.stroke(palette.ink.opacity(0.045),lineWidth:0.5)
                Path { p in
                    p.move(to:CGPoint(x:28,y:g.size.height*0.7))
                    p.addQuadCurve(to:CGPoint(x:g.size.width-28,y:g.size.height*0.3),control:CGPoint(x:g.size.width*0.5,y:g.size.height*0.2))
                }.stroke(palette.accent,style:StrokeStyle(lineWidth:1,dash:[4,3]))
                HStack { Text(origin); Spacer(); Text(destination) }.font(.system(size:10,design:.monospaced)).padding(20)
            }
        }.foregroundStyle(palette.ink).overlay(Rectangle().stroke(palette.ink.opacity(0.25),lineWidth:0.5))
    }
}

enum ClockPaperMaterial {
    static let preset = ThemePresets.all.first { $0.id == "lamp" }!
    static var palette: ThemePalette { preset.palette(dark:false) }
    static var hue: Int {
        var h: CGFloat=0, s: CGFloat=0, b: CGFloat=0, a: CGFloat=0
        (ThemePalette.lampSeed.usingColorSpace(.sRGB) ?? ThemePalette.lampSeed).getHue(&h,saturation:&s,brightness:&b,alpha:&a)
        return Int((Double(h) * 24).rounded()) % 24
    }
    static func hex(_ color: Color) -> UInt {
        let c = NSColor(color).usingColorSpace(.sRGB)!
        return UInt((c.redComponent*255).rounded()) << 16 | UInt((c.greenComponent*255).rounded()) << 8 | UInt((c.blueComponent*255).rounded())
    }
}
