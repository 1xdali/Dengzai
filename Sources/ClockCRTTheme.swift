import SwiftUI

/// CRT has its own surfaces, rather than recoloring the metal instrument.
/// These drawings never participate in layout or pointer handling.
struct ClockCRTCabinet: View {
    var body: some View {
        RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius, style: .continuous)
            .fill(Color(hex: 0x101612))
            .overlay {
                RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius - 1)
                    .inset(by: 1)
                    .strokeBorder(Color(hex: 0x344238), lineWidth: 0.6)
            }
            .overlay(alignment: .top) {
                HStack(spacing: 3) {
                    ForEach(0..<9, id: \.self) { _ in
                        Rectangle().fill(Color(hex: 0x050A07)).frame(width: 9, height: 1)
                    }
                }.padding(.top, 6)
            }
            .allowsHitTesting(false)
    }
}

struct ClockCRTScreen: ViewModifier {
    var radius: CGFloat
    var showsBorder: Bool
    func body(content: Content) -> some View {
        let glass = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let bezel = RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
        content
            .overlay {
                // Fixed scanlines and edge falloff suggest phosphor behind glass.
                // No animated noise, flicker, timer or per-frame rasterization.
                ZStack {
                PhosphorScreenTexture().opacity(0.65)
                // Curved-tube vignette: the phosphor dims toward the glass corners.
                glass.fill(RadialGradient(colors: [.clear, Color.black.opacity(0.45)],
                    center: .center, startRadius: 14, endRadius: 96))
                // Glass sheen across the upper left, the way a tube catches a room light.
                glass.fill(LinearGradient(colors: [Color(hex: 0x9BE8B4).opacity(0.10), .clear],
                    startPoint: .topLeading, endPoint: .center))
                glass.strokeBorder(Color(hex: 0x74DC8F).opacity(0.10), lineWidth: 0.6)
                }.allowsHitTesting(false)
            }
            .clipShape(glass)
            .padding(2)
            .background {
                // A deep socket, not a printed outline: the tube sits below the
                // moulded mask, so the wall reads dark at the top and lifts below.
                bezel.fill(LinearGradient(colors: [Color(hex: 0x010402), Color(hex: 0x0C1611)],
                    startPoint: .top, endPoint: .bottom))
                    .overlay {
                        bezel.strokeBorder(.black.opacity(0.9), lineWidth: 1.4)
                            .blur(radius: 0.6)
                    }
                    .overlay {
                        // Inner mask lip: shadowed above, catching phosphor below.
                        if showsBorder {
                            RoundedRectangle(cornerRadius: radius + 0.8, style: .continuous)
                                .inset(by: 2.2)
                                .strokeBorder(
                                    LinearGradient(colors: [Color(hex: 0x1B2A21), Color(hex: 0x4C6A55)],
                                                   startPoint: .top, endPoint: .bottom),
                                    lineWidth: 0.9)
                        }
                    }
                    .overlay {
                        // Outer moulding edge, warmer than the screen wall.
                        bezel.strokeBorder(Color(hex: 0x33463A).opacity(0.85), lineWidth: 0.6)
                    }
            }
    }
}

/// Small molded keycaps seated in the CRT's keyboard deck. The well stays
/// fixed while the cap travels, so pressing never moves the surrounding case.
struct ClockCRTModeKey: View {
    let pressed: Bool
    var primary = false
    private var face: [Color] {
        (primary ? [0xE2E0C8, 0xC3C6AC] : [0x7F9382, 0x516754]).map { Color(hex: $0) }
    }
    private var wall: Color { Color(hex: primary ? 0x6E7A62 : 0x1F3426) }
    var body: some View {
        let key = RoundedRectangle(cornerRadius: 2, style: .continuous)
        let well = RoundedRectangle(cornerRadius: 2.6, style: .continuous)
        ZStack {
            // Recessed socket with a shadowed top wall, so the cap sits in the deck.
            well.fill(Color(hex: 0x010402))
                .overlay {
                    well.strokeBorder(LinearGradient(colors: [Color(hex: 0x24342A), Color(hex: 0x415645)],
                                                     startPoint: .top, endPoint: .bottom), lineWidth: 0.6)
                }
                .padding(-1.1)
            // Plastic side wall: darker under the cap face, lifted by the cap height.
            key.fill(wall)
                .offset(y: 1.4)
            key.fill(LinearGradient(colors: face, startPoint: .top, endPoint: .bottom))
                .overlay {
                    // Crown highlight follows the moulded top bevel.
                    key.fill(LinearGradient(colors: [.white.opacity(primary ? 0.30 : 0.18), .clear],
                                            startPoint: .top, endPoint: .center))
                }
                .overlay(key.strokeBorder(Color.white.opacity(primary ? 0.20 : 0.12), lineWidth: 0.45))
                .padding(.horizontal, 1)
                .padding(.vertical, 0.6)
                .offset(y: pressed ? 1 : -0.8)
                .overlay(alignment: .bottom) {
                    // Compression line along the deck, not a metallic rim.
                    Rectangle().fill(Color.black.opacity(pressed ? 0.30 : 0.16))
                        .frame(height: 0.5).padding(.horizontal, 3)
                        .offset(y: pressed ? 0.9 : -0.4)
                }
        }
        .allowsHitTesting(false)
    }
}
