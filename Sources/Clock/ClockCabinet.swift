import SwiftUI
struct ClockCabinet: ViewModifier { static let outerWidth: CGFloat = 8
    static let outerHeight: CGFloat = 7
    @Environment(\.clockInstrumentStyle) private var style
    let scale: CGFloat
    let showsBorder: Bool
    func body(content: Content) -> some View { content.padding(.horizontal, ClockInstrumentLayout.horizontalInset * scale)
            .padding(.top, ClockInstrumentLayout.topInset * scale).padding(.bottom, ClockInstrumentLayout.bottomInset * scale).background { switch style.themeID {
                case .lamp: ClockPaperCabinet()
                case .terminal: ClockCRTCabinet()
                case .silicone: ClockSiliconeCabinet()
                case .pixel: ClockPixelCabinet()
                case .blueprint: ClockBlueprintCabinet()
                case .white: ClockMonochromeCabinet(dark: false)
                case .black: ClockMonochromeCabinet(dark: true)
                case .trading: ClockTradingCabinet()
                case .metal: let shell = RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius * scale, style: .continuous)
                    shell.fill(LinearGradient(stops: zip(style.colors(style.shell), [0.0, 0.16, 0.52, 1.0]).map { .init(color: $0.0, location: $0.1) }, startPoint: .top, endPoint: .bottom))
                        .overlay(Image(nsImage: ClockMetalGrain.image).resizable().blendMode(.softLight).opacity(style.grainOpacity).clipShape(shell))
                        .overlay(shell.fill(LinearGradient(colors: [.white.opacity(0.22), .clear, .black.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                        .overlay(shell.inset(by: 0.5 * scale).strokeBorder(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.18), Color(hex: style.keySide).opacity(0.75)], startPoint: .top, endPoint: .bottom), lineWidth: 1.0 * scale))
                        .overlay(shell.inset(by: 2.0 * scale).strokeBorder(LinearGradient(colors: [.white.opacity(style.rimLight * 0.9), .clear, .black.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 0.6 * scale))
                        .overlay { VStack { HStack { screw; Spacer(); screw }
                                Spacer()
                                HStack { screw; Spacer(); screw }
                            }.padding(5.5 * scale)
                        }.allowsHitTesting(false) }
            }.contentShape(RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius * scale)).padding(.horizontal, Self.outerWidth / 2 * scale).padding(.top, (Self.outerHeight - 4) * scale).padding(.bottom, 4 * scale) }
    private var screw: some View { ZStack { Circle().fill(Color.black.opacity(0.28)).frame(width: 6.4 * scale, height: 6.4 * scale).offset(y: 0.3 * scale)
            Circle().fill(LinearGradient(colors: [Color(hex: 0xF7F8F2), Color(hex: style.shell[1]), Color(hex: style.keySide)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Circle().strokeBorder(Color(hex: style.keySide).opacity(0.75), lineWidth: 0.5 * scale))
                .overlay(Capsule().fill(Color(hex: style.engraving).opacity(0.78)).frame(width: 3.6 * scale, height: 0.75 * scale).rotationEffect(.degrees(-40)))
                .overlay(Capsule().fill(.white.opacity(0.45)).frame(width: 3.4 * scale, height: 0.4 * scale).offset(x: 0.25 * scale, y: 0.35 * scale).rotationEffect(.degrees(-40)))
                .frame(width: 5.4 * scale, height: 5.4 * scale) } } }
struct ClockScreenChrome: ViewModifier { let enabled: Bool
    let radius: CGFloat
    @ViewBuilder func body(content: Content) -> some View { if enabled { content.modifier(ClockRecessedScreen(radius: radius)) } else { content } } }
enum ClockMetalGrain { static let image: NSImage = makeImage()
    private static func makeImage() -> NSImage { let width = 512, height = 256
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32)!
        let data = rep.bitmapData!
        for y in 0..<height { let band = (y * 73 + 19) % 113 + 72
            for x in 0..<width { let noise = (x * 17 + y * 31) % 11 - 5
                let value = UInt8(clamping: band + noise)
                let offset = y * rep.bytesPerRow + x * 4
                data[offset] = value; data[offset + 1] = value; data[offset + 2] = value; data[offset + 3] = 255 } }
        let result = NSImage(size: NSSize(width: width, height: height)); result.addRepresentation(rep)
        return result } }
struct ClockCapsuleKeyStyle: ButtonStyle {
    @Environment(\.clockPointerPressed) private var pointerPressed
    var primary = false
    func makeBody(configuration: Configuration) -> some View { configuration.label.modifier(ClockCapsuleKeyFace(primary: primary, pressed: configuration.isPressed || pointerPressed)) } }
struct ClockCapsuleKeyFace: ViewModifier {
    @Environment(\.clockInstrumentStyle) private var style
    var primary = false
    var pressed = false
    func body(content: Content) -> some View { content.foregroundStyle(Color(hex: style.ink)).background { switch style.themeID {
                case .lamp: ClockPaperKey(pressed: pressed, primary: primary)
                case .terminal: ClockCRTModeKey(pressed: pressed, primary: primary)
                case .silicone: ClockSiliconeKey(shape: Capsule(), pressed: pressed, primary: primary)
                case .pixel: ClockPixelKey(pressed: pressed, primary: primary)
                case .blueprint: ClockBlueprintKey(shape: Capsule(), pressed: pressed, primary: primary)
                case .white: ClockMonochromeKey(shape: Capsule(), pressed: pressed, primary: primary, dark: false)
                case .black: ClockMonochromeKey(shape: Capsule(), pressed: pressed, primary: primary, dark: true)
                case .trading: ClockTradingModeKey(pressed: pressed, primary: primary)
                case .metal: ZStack {
                    Capsule().fill(Color(hex: 0x676D64).opacity(0.65)).padding(-1.1)
                        .overlay(Capsule().strokeBorder(LinearGradient(colors: [.black.opacity(0.28), .white.opacity(0.75)], startPoint: .top, endPoint: .bottom), lineWidth: 0.6).padding(-1.1))
                    Capsule().fill(Color(hex: style.keySide)).offset(y: pressed ? 0.2 : 1.15)
                        .shadow(color: .black.opacity(pressed ? 0.08 : 0.22), radius: pressed ? 0.4 : 1.2, y: pressed ? 0.2 : 1.0)
                    Capsule().fill(LinearGradient(colors: style.colors(primary ? style.primaryKeyFace : style.keyFace), startPoint: .top, endPoint: .bottom))
                        .overlay(Capsule().fill(LinearGradient(colors: [.white.opacity(pressed ? 0.14 : 0.42), .clear], startPoint: .top, endPoint: .center)))
                        .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.82), Color(hex: style.keySide).opacity(0.55)], startPoint: .top, endPoint: .bottom), lineWidth: 0.65))
                } }
            }.contentShape(Capsule()).offset(y: (style.isMetal || style.isPaper) && pressed ? 1 : 0) } }
struct ClockRecessedScreen: ViewModifier {
    @Environment(\.clockInstrumentStyle) private var style
    var radius: CGFloat = 6
    var showsBorder = true
    private var glass: RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }
    private var crt: ClockCRTScreen { .init(radius: radius, showsBorder: showsBorder) }
    private var silicone: ClockSiliconeScreen { .init(radius: radius, showsBorder: showsBorder) }
    private var pixel: ClockPixelScreen { .init(showsBorder: showsBorder) }
    private var blueprint: ClockBlueprintScreen { .init(radius: min(radius, 3), showsBorder: showsBorder) }
    private var monochrome: ClockMonochromeScreen { .init(radius: radius, showsBorder: showsBorder, dark: style.isPureBlack) }
    private var trading: ClockTradingScreen { .init(radius: radius, showsBorder: showsBorder) }
    func body(content: Content) -> some View { content.overlay { glassEffect.allowsHitTesting(false) }.clipShape(ClockGlassShape(radius: style.isBlueprint ? blueprint.radius : radius, stepped: style.isPixel))
            .overlay { edge.allowsHitTesting(false) }.padding(2).background { bezel.allowsHitTesting(false) }.overlay { if style.isBlueprint { blueprint.extensions.allowsHitTesting(false) } } }
    @ViewBuilder private var glassEffect: some View { switch style.themeID {
        case .terminal: crt.glassEffect
        case .silicone: silicone.glassEffect
        case .blueprint: blueprint.glassEffect
        case .trading: trading.glassEffect
        case .lamp: ZStack {
            glass.stroke(Color(hex: 0x6B5636).opacity(0.32), lineWidth: 2.8).blur(radius: 2).offset(x: 0.3, y: 1.5)
            glass.fill(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .topLeading, endPoint: .center))
        }
        case .metal: ZStack {
            glass.fill(LinearGradient(stops: [.init(color: .white.opacity(0.11), location: 0), .init(color: .white.opacity(0.03), location: 0.36), .init(color: .clear, location: 0.42)], startPoint: .topLeading, endPoint: .bottomTrailing))
            glass.stroke(.black.opacity(0.85), lineWidth: 3.2).blur(radius: 2.2).offset(x: 0.4, y: 1.6)
            glass.inset(by: 0.5).strokeBorder(LinearGradient(colors: [.black.opacity(0.35), .clear, .white.opacity(0.10)], startPoint: .top, endPoint: .bottom), lineWidth: 0.6)
        }
        case .white: monochrome.glassEffect
        case .black: monochrome.glassEffect
        case .pixel: EmptyView() } }
    @ViewBuilder private var edge: some View { switch style.themeID {
        case .pixel: pixel.edge
        case .blueprint: blueprint.edge
        case .white, .black: monochrome.edge
        case .lamp: glass.strokeBorder(ClockPaperMaterial.palette.ink.opacity(0.28), lineWidth: 0.7)
        case .metal: glass.strokeBorder(LinearGradient(colors: [.black.opacity(0.75), .black.opacity(0.45)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
        case .terminal, .silicone, .trading: EmptyView() } }
    @ViewBuilder private var bezel: some View { switch style.themeID {
        case .terminal: crt.bezel
        case .silicone: silicone.bezel
        case .pixel: pixel.bezel
        case .blueprint: blueprint.bezel
        case .white, .black: monochrome.bezel
        case .trading: trading.bezel
        case .lamp: let well = RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
            well.fill(LinearGradient(colors: [Color(hex: 0xDFCFAF), Color(hex: 0xEFE1C6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(well.strokeBorder(.white.opacity(0.60), lineWidth: 0.7).padding(0.6))
                .overlay(well.strokeBorder(ClockPaperMaterial.palette.ink.opacity(0.18), lineWidth: 0.6))
        case .metal: let well = RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
            well.fill(LinearGradient(colors: [Color(hex: 0x62685F), Color(hex: 0xB8BDB2), Color(hex: 0xFAFBF5)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(well.strokeBorder(LinearGradient(colors: [.black.opacity(0.22), .white.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.6))
                .opacity(showsBorder ? 1 : 0) } } }
private struct ClockGlassShape: Shape { let radius: CGFloat
    let stepped: Bool
    func path(in rect: CGRect) -> Path { if stepped { return PixelOutline().path(in: rect) }
        return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect) } }
