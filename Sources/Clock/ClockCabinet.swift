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
                if style.isPaper { ClockPaperCabinet() } else if style.isCRT { ClockCRTCabinet() }
                else if style.isSilicone { ClockSiliconeCabinet() } else if style.isPixel { ClockPixelCabinet() }
                else if style.isBlueprint { ClockBlueprintCabinet() }
                else if style.isMonochrome { ClockMonochromeCabinet(dark: style.isPureBlack) }
                else if style.isTrading { ClockTradingCabinet() } else {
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
                if style.isPaper { ClockPaperKey(pressed: pressed, primary: primary) } else if style.isCRT { ClockCRTModeKey(pressed: pressed, primary: primary) }
                else if style.isSilicone { ClockSiliconeKey(shape: Capsule(), pressed: pressed, primary: primary) }
                else if style.isPixel { ClockPixelKey(pressed: pressed, primary: primary) }
                else if style.isBlueprint { ClockBlueprintKey(shape: Capsule(), pressed: pressed, primary: primary) }
                else if style.isMonochrome { ClockMonochromeKey(shape: Capsule(), pressed: pressed, primary: primary, dark: style.isPureBlack) }
                else if style.isTrading { ClockTradingModeKey(pressed: pressed, primary: primary) } else {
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
        if style.isCRT { crt.glassEffect }
        else if style.isSilicone { silicone.glassEffect }
        else if style.isBlueprint { blueprint.glassEffect }
        else if style.isTrading { trading.glassEffect }
        else if style.isPaper {
            glass.stroke(Color(hex: 0x6B5636).opacity(0.30), lineWidth: 2.6)
                .blur(radius: 2).offset(x: 0.3, y: 1.4)
        } else if style.isMetal {
            glass.stroke(.black.opacity(0.8), lineWidth: 3)
                .blur(radius: 2).offset(x: 0.5, y: 1.5)
        }
    }

    @ViewBuilder private var edge: some View {
        if style.isPixel { pixel.edge }
        else if style.isBlueprint { blueprint.edge }
        else if style.isMonochrome { monochrome.edge }
        else if style.isPaper { glass.strokeBorder(ClockPaperMaterial.palette.ink.opacity(0.26), lineWidth: 0.7) }
        else if style.isMetal { glass.strokeBorder(.black.opacity(0.65), lineWidth: 0.7) }
    }

    @ViewBuilder private var bezel: some View {
        if style.isCRT { crt.bezel }
        else if style.isSilicone { silicone.bezel }
        else if style.isPixel { pixel.bezel }
        else if style.isBlueprint { blueprint.bezel }
        else if style.isMonochrome { monochrome.bezel }
        else if style.isTrading { trading.bezel }
        else {
            let well = RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
            if style.isPaper {
                well.fill(Color(hex: 0xE7D7B8))
                    .overlay(well.strokeBorder(.white.opacity(0.55), lineWidth: 0.7).padding(0.6))
                    .overlay(well.strokeBorder(ClockPaperMaterial.palette.ink.opacity(0.14), lineWidth: 0.6))
            } else {
                well.fill(LinearGradient(colors: style.colors(style.bevel), startPoint: .topLeading, endPoint: .bottomTrailing))
                    .opacity(showsBorder ? 1 : 0)
            }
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

