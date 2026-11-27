import SwiftUI

/// A compact desk-clock enclosure. All decoration is static and noninteractive;
/// display data, action regions and pointer ownership live outside the material.
struct ClockCabinet: ViewModifier {
    static let outerWidth: CGFloat = 8
    static let outerHeight: CGFloat = 7
    @Environment(\.clockInstrumentStyle) private var style
    let scale: CGFloat
    let showsBorder: Bool
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, ClockInstrumentLayout.horizontalInset * scale)
            .padding(.top, ClockInstrumentLayout.topInset * scale).padding(.bottom, ClockInstrumentLayout.bottomInset * scale)
            .background {
                switch style.themeID {
                case .lamp: ClockPaperCabinet()
                case .terminal: ClockCRTCabinet()
                case .silicone: ClockSiliconeCabinet()
                case .pixel: ClockPixelCabinet()
                case .blueprint: ClockBlueprintCabinet()
                case .white: ClockMonochromeCabinet(dark: false)
                case .black: ClockMonochromeCabinet(dark: true)
                case .trading: ClockTradingCabinet()
                case .metal:
                    let shell = RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius * scale, style: .continuous)
                    shell.fill(LinearGradient(stops: zip(style.colors(style.shell), [0.0, 0.18, 0.48, 1.0]).map { .init(color: $0.0, location: $0.1) }, startPoint: .top, endPoint: .bottom))
                        .overlay(Image(nsImage: ClockMetalGrain.image).resizable().blendMode(.softLight).opacity(style.grainOpacity).clipShape(shell))
                        .overlay(shell.inset(by: 2 * scale).stroke(.white.opacity(style.rimLight), lineWidth: 0.6))
                        .overlay {
                            VStack {
                                HStack { screw; Spacer(); screw }
                                Spacer()
                                HStack { screw; Spacer(); screw }
                            }.padding(6 * scale)
                        }
                        .allowsHitTesting(false)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius * scale))
            .padding(.horizontal, Self.outerWidth / 2 * scale)
            .padding(.top, (Self.outerHeight - 4) * scale).padding(.bottom, 4 * scale)
    }
    private var screw: some View {
        Circle().fill(LinearGradient(colors: style.colors([style.shell[0], style.keySide]), startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Circle().strokeBorder(Color(hex: style.keySide).opacity(0.65), lineWidth: 0.5))
            .overlay(Capsule().fill(Color(hex: style.engraving).opacity(0.8)).frame(width: 3.5 * scale, height: 0.7 * scale).rotationEffect(.degrees(-40)))
            .frame(width: 5.5 * scale, height: 5.5 * scale)
    }

}

/// Flight telemetry is read from the existing plugin proxy; no second timer or engine.
struct ClockFlightDisplay: View {
    @Environment(\.clockInstrumentStyle) private var style
    let scale: CGFloat
    let status: String
    let readout: String
    var active: Bool = false
    let route: String
    /// False inside the rotating screen: the bezel belongs to the host so the
    /// face can travel inside it without its own frame sliding too.
    var chrome = true
    var staticArtwork = false
    private var phosphor: Color { Color(hex: style.flightInk) }
    var body: some View {
        VStack(spacing: 1 * scale) {
            Text(status).font(style.font(size: 8 * scale)).lineLimit(1)
                .frame(maxWidth: .infinity)
            Group {
                if staticArtwork {
                    if style.isSilicone, let molded = EfficientFlightIconView.siliconeArtwork {
                        Image(decorative: molded, scale: 1).resizable().frame(width: 32, height: 32)
                    } else if let mask = EfficientFlightIconView.artwork(dotMatrix: style.dotMatrix, handDrawn: style.isPaper, drafted: style.isBlueprint) {
                        Image(decorative: mask, scale: 1).renderingMode(.template).resizable()
                            .frame(width: 32, height: 32).foregroundStyle(phosphor)
                    }
                } else {
                    ClockFlightPlane(active: active, tint: phosphor, dotMatrix: style.dotMatrix)
                }
            }.frame(height: 28 * scale)
            Text(readout).font(style.font(size: 11 * scale))
                .lineLimit(1).minimumScaleFactor(0.65).monospacedDigit()
            Text(route).font(style.font(size: 7 * scale))
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }.padding(3 * scale)
            .frame(width: ClockInstrumentLayout.screenSide - 4, height: ClockInstrumentLayout.screenSide - 4)
            .foregroundStyle(phosphor)
            .background { if chrome { LinearGradient(colors: style.colors(style.flightGlass), startPoint: .topLeading, endPoint: .bottomTrailing) } }
            .modifier(ClockScreenChrome(enabled: chrome, radius: 5 * scale))
    }
}

/// Applies the recessed glass only when the face owns its own bezel.
struct ClockScreenChrome: ViewModifier {
    let enabled: Bool
    let radius: CGFloat
    @ViewBuilder func body(content: Content) -> some View {
        if enabled { content.modifier(ClockRecessedScreen(radius: radius)) } else { content }
    }
}

/// One small cached raster gives the enclosure fine horizontal brushing without per-tick noise generation.
enum ClockMetalGrain {
    static let image: NSImage = makeImage()

    private static func makeImage() -> NSImage {
        let width = 512, height = 256
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32)!
        let data = rep.bitmapData!
        for y in 0..<height {
            let band = (y * 73 + 19) % 113 + 72
            for x in 0..<width {
                let noise = (x * 17 + y * 31) % 11 - 5
                let value = UInt8(clamping: band + noise)
                let offset = y * rep.bytesPerRow + x * 4
                data[offset] = value; data[offset + 1] = value; data[offset + 2] = value; data[offset + 3] = 255
            }
        }
        let result = NSImage(size: NSSize(width: width, height: height)); result.addRepresentation(rep)
        return result
    }
}

/// Material themes choose the artwork; the original compositor motion stays shared.
private struct ClockFlightPlane: View {
    let active: Bool
    let tint: Color
    let dotMatrix: Bool
    @Environment(\.clockInstrumentStyle) private var style
    @StateObject private var visibility = WindowVisibilityState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        EfficientFlightIcon(active: active && visibility.visible && !reduceMotion, tint: tint, dotMatrix: dotMatrix, handDrawn: style.isPaper, drafted: style.isBlueprint, silicone: style.isSilicone)
            .frame(width: 22, height: 22).scaleEffect(2)
            .frame(width: 60, height: 28)
            .background(WindowVisibilityReader(state: visibility))
            .accessibilityHidden(true)
    }
}

/// A shallow physical key; its caption belongs to the enclosure below it.
struct ClockCapsuleKeyStyle: ButtonStyle {
    @Environment(\.clockPointerPressed) private var pointerPressed
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(ClockCapsuleKeyFace(primary: primary, pressed: configuration.isPressed || pointerPressed))
    }
}

struct ClockCapsuleKeyFace: ViewModifier {
    @Environment(\.clockInstrumentStyle) private var style
    var primary = false
    var pressed = false
    func body(content: Content) -> some View {
        content
            .foregroundStyle(Color(hex: style.ink))
            .background {
                switch style.themeID {
                case .lamp: ClockPaperKey(pressed: pressed, primary: primary)
                case .terminal: ClockCRTModeKey(pressed: pressed, primary: primary)
                case .silicone: ClockSiliconeKey(shape: Capsule(), pressed: pressed, primary: primary)
                case .pixel: ClockPixelKey(pressed: pressed, primary: primary)
                case .blueprint: ClockBlueprintKey(shape: Capsule(), pressed: pressed, primary: primary)
                case .white: ClockMonochromeKey(shape: Capsule(), pressed: pressed, primary: primary, dark: false)
                case .black: ClockMonochromeKey(shape: Capsule(), pressed: pressed, primary: primary, dark: true)
                case .trading: ClockTradingModeKey(pressed: pressed, primary: primary)
                case .metal:
                    Capsule().fill(Color(hex: style.keySide)).offset(y: pressed ? 0 : 1)
                    Capsule().fill(LinearGradient(colors: style.colors(primary ? style.primaryKeyFace : style.keyFace), startPoint: .top, endPoint: .bottom))
                        .overlay(Capsule().strokeBorder(.white.opacity(style.rimLight), lineWidth: 0.6))
                }
            }
            .contentShape(Capsule())
            // Moulded and block keys move their own face; the others travel whole.
            .offset(y: (style.isMetal || style.isPaper) && pressed ? 1 : 0)
    }
}

/// Shared recessed lip: dark inner top/side walls, reflected light on the lower edge.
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

    func body(content: Content) -> some View {
        content
            .overlay { glassEffect.allowsHitTesting(false) }
            .clipShape(ClockGlassShape(radius: style.isBlueprint ? blueprint.radius : radius, stepped: style.isPixel))
            .overlay { edge.allowsHitTesting(false) }
            .padding(2)
            .background { bezel.allowsHitTesting(false) }
            .overlay { if style.isBlueprint { blueprint.extensions.allowsHitTesting(false) } }
    }

    @ViewBuilder private var glassEffect: some View {
        switch style.themeID {
        case .terminal: crt.glassEffect
        case .silicone: silicone.glassEffect
        case .blueprint: blueprint.glassEffect
        case .trading: trading.glassEffect
        case .lamp:
            glass.stroke(Color(hex: 0x6B5636).opacity(0.30), lineWidth: 2.6)
                .blur(radius: 2).offset(x: 0.3, y: 1.4)
        case .metal:
            glass.stroke(.black.opacity(0.8), lineWidth: 3)
                .blur(radius: 2).offset(x: 0.5, y: 1.5)
        case .pixel, .white, .black:
            EmptyView()
        }
    }

    @ViewBuilder private var edge: some View {
        switch style.themeID {
        case .pixel: pixel.edge
        case .blueprint: blueprint.edge
        case .white, .black: monochrome.edge
        case .lamp: glass.strokeBorder(ClockPaperMaterial.palette.ink.opacity(0.26), lineWidth: 0.7)
        case .metal: glass.strokeBorder(.black.opacity(0.65), lineWidth: 0.7)
        case .terminal, .silicone, .trading: EmptyView()
        }
    }

    @ViewBuilder private var bezel: some View {
        switch style.themeID {
        case .terminal: crt.bezel
        case .silicone: silicone.bezel
        case .pixel: pixel.bezel
        case .blueprint: blueprint.bezel
        case .white, .black: monochrome.bezel
        case .trading: trading.bezel
        case .lamp:
            let well = RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
            well.fill(Color(hex: 0xE7D7B8))
                .overlay(well.strokeBorder(.white.opacity(0.55), lineWidth: 0.7).padding(0.6))
                .overlay(well.strokeBorder(ClockPaperMaterial.palette.ink.opacity(0.14), lineWidth: 0.6))
        case .metal:
            let well = RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
            well.fill(LinearGradient(colors: style.colors(style.bevel), startPoint: .topLeading, endPoint: .bottomTrailing))
                .opacity(showsBorder ? 1 : 0)
        }
    }
}

private struct ClockGlassShape: Shape {
    let radius: CGFloat
    let stepped: Bool

    func path(in rect: CGRect) -> Path {
        if stepped { return PixelOutline().path(in: rect) }
        return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect)
    }
}

