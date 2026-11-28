import SwiftUI

/// Sidebar tiles follow the macOS settings idiom: a vertical gradient tile with a crisp hairline edge.
/// Feature pages keep small illustrations that match their plugin artwork, drawn on a 28pt canvas and scaled down.
struct SettingsSidebarArtwork: View {
    let page: PreferencesPage
    private let tile = RoundedRectangle(cornerRadius: 4.8, style: .continuous)

    var body: some View {
        let surface = self.surface
        tile.fill(gradient(surface.top, surface.bottom))
            .overlay {
                if surface.light {
                    tile.strokeBorder(Color.black.opacity(0.09), lineWidth: 0.5)
                } else {
                    tile.strokeBorder(LinearGradient(colors: [.white.opacity(0.34), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 0.5)
                }
            }
            .overlay { glyph }
            .clipShape(tile)
            .frame(width: SettingsMetrics.sidebarIcon, height: SettingsMetrics.sidebarIcon)
            .shadow(color: .black.opacity(0.1), radius: 0.4, y: 0.35)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var glyph: some View {
        switch page {
        case .general, .about:
            symbol("gearshape.fill", size: 13.5, fill: gradient(0x9A9AA1, 0x6B6B72))
        case .networkPrivacy:
            symbol("hand.raised.fill", size: 12).flatShadow()
        case .companion:
            VStack(spacing: 2.2) {
                Capsule().fill(Color(hex: 0x1C1C1E)).frame(width: 13, height: 5)
                    .overlay(alignment: .leading) {
                        Circle().fill(Color(hex: 0x34C759)).frame(width: 2.2, height: 2.2).padding(.leading, 1.6)
                    }
                    .overlay(alignment: .trailing) {
                        HStack(spacing: 0.55) {
                            ForEach([1.6, 2.8, 2.0], id: \.self) { height in
                                Capsule().fill(Color.white).frame(width: 0.75, height: height)
                            }
                        }.padding(.trailing, 2)
                    }
                VStack(alignment: .leading, spacing: 1.3) {
                    Capsule().fill(Color(hex: 0xC7C7CC)).frame(width: 10, height: 1.3)
                    Capsule().fill(Color(hex: 0xD8D8DC)).frame(width: 6.5, height: 1.3)
                }.frame(width: 10, alignment: .leading)
            }.offset(y: -0.6)
        case .plugins:
            symbol("puzzlepiece.extension.fill", size: 12.5,
                   fill: LinearGradient(colors: [Color(hex: 0xFF9F45), Color(hex: 0xFF4F9A), Color(hex: 0x8A5CFF)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing))
        default:
            illustration.frame(width: 28, height: 28).scaleEffect(SettingsMetrics.sidebarIcon / 28)
        }
    }

    @ViewBuilder private var illustration: some View {
        switch page {
        case .creation:
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 2.6, style: .continuous).fill(gradient(0xFFFFFF, 0xFFEFDC)).frame(width: 15, height: 19)
                    .shadow(color: Color(hex: 0x9C4714).opacity(0.35), radius: 1, y: 1)
                VStack(alignment: .leading, spacing: 2.4) {
                    line(7.5, 0xE0894A); line(9, 0xF1C49B); line(5.5, 0xF1C49B)
                }.padding(.leading, 3).padding(.top, 4.6)
                Image(systemName: "pencil").font(.system(size: 13, weight: .bold))
                    .foregroundStyle(gradient(0x8A4A2A, 0x5E2D16))
                    .shadow(color: .white.opacity(0.6), radius: 0.4)
                    .offset(x: 8.4, y: 7.2)
            }.offset(x: -1.4, y: -0.8)
        case .clock:
            RoundedRectangle(cornerRadius: 3.6, style: .continuous).fill(gradient(0xFFFFFF, 0xD3E3EC)).frame(width: 21, height: 15)
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 1.9, style: .continuous).fill(gradient(0x2D4552, 0x13232B)).frame(width: 17, height: 8.6)
                        .overlay {
                            Text("12:30").font(.system(size: 5, weight: .bold, design: .monospaced)).fixedSize()
                                .foregroundStyle(Color(hex: 0xA6F4FF)).shadow(color: Color(hex: 0x4FD8FF).opacity(0.7), radius: 0.6)
                        }
                        .padding(.top, 2)
                }
                .overlay(alignment: .bottom) {
                    HStack(spacing: 2.2) { line(3, 0x7C9CAE); line(3, 0x7C9CAE); Circle().fill(Color(hex: 0xFF9F45)).frame(width: 1.8, height: 1.8) }
                        .padding(.bottom, 1.7)
                }
                .shadow(color: Color(hex: 0x173B55).opacity(0.45), radius: 1, y: 1)
        case .exchange:
            ZStack {
                coin("¥", diameter: 12.5, face: (0xFFE9C2, 0xE8A65A), ink: 0xA0581F).offset(x: 4, y: 3.6)
                coin("$", diameter: 14.5, face: (0xFFF6D2, 0xF0C062), ink: 0xAF6C28).offset(x: -2.6, y: -2)
            }
        case .flight:
            ZStack {
                Capsule().fill(.white.opacity(0.22)).frame(width: 21, height: 4.6).rotationEffect(.degrees(-25)).offset(x: -3.4, y: 4.4)
                Image(systemName: "airplane").font(.system(size: 15.5, weight: .semibold)).rotationEffect(.degrees(-28))
                    .foregroundStyle(Color(hex: 0x1F3F80).opacity(0.28)).offset(y: 1.3)
                Image(systemName: "airplane").font(.system(size: 15.5, weight: .semibold)).rotationEffect(.degrees(-28))
                    .foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xDDF2FF)], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        case .hissory:
            ZStack {
                SnakeEmblem().stroke(Color(hex: 0x1D5A3A).opacity(0.3), style: StrokeStyle(lineWidth: 4.2, lineCap: .round, lineJoin: .round))
                    .offset(y: 0.9)
                SnakeEmblem().stroke(gradient(0xF4FFDD, 0xC6EC8A), style: StrokeStyle(lineWidth: 4.2, lineCap: .round, lineJoin: .round))
                HStack(spacing: 1.1) { Circle().fill(Color(hex: 0x1F4C3C)); Circle().fill(Color(hex: 0x1F4C3C)) }
                    .frame(width: 3.5, height: 1.3).offset(x: 5.4, y: -5.9)
            }.frame(width: 16.5, height: 16.5)
        case .dispatch:
            HStack(spacing: 1.3) {
                Capsule().fill(gradient(0xFFFFFF, 0xEDE3FF)).frame(width: 12.5, height: 7)
                    .overlay(alignment: .leading) { Capsule().fill(Color(hex: 0x7B4FE0).opacity(0.6)).frame(width: 5.5, height: 1.4).padding(.leading, 2.3) }
                Circle().fill(gradient(0xFFFFFF, 0xEDE3FF)).frame(width: 7.5, height: 7.5)
                    .overlay { Image(systemName: "arrow.up").font(.system(size: 4.6, weight: .black)).foregroundStyle(Color(hex: 0x6A3FD6)) }
            }.shadow(color: Color(hex: 0x3A1690).opacity(0.35), radius: 0.9, y: 0.7)
        case .answerBook:
            ZStack {
                RoundedRectangle(cornerRadius: 1.4).fill(Color(hex: 0xF3E4C4)).frame(width: 14, height: 17.5).offset(x: 1, y: 1.1)
                RoundedRectangle(cornerRadius: 1.7).fill(gradient(0x8A3328, 0x4E1713)).frame(width: 14, height: 17.5)
                    .overlay(RoundedRectangle(cornerRadius: 0.9).stroke(Color(hex: 0xE6C27F).opacity(0.9), lineWidth: 0.55).padding(1.5))
                    .overlay(alignment: .leading) { Rectangle().fill(.black.opacity(0.28)).frame(width: 1.7) }
                Image(systemName: "sparkle").font(.system(size: 6, weight: .bold)).foregroundStyle(Color(hex: 0xF6D891)).offset(x: 0.5)
            }.shadow(color: .black.opacity(0.35), radius: 0.9, y: 0.8)
        case .waterDrop:
            WaterDropEmblem(size: 17.5)
        case .calcPad:
            Image(systemName: "equal.square.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
        case .fitnessCollection:
            FitnessEmblem(size: 16.5)
        case .ambientLight:
            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [Color(hex: 0xFFE8B6), Color(hex: 0xF29B47).opacity(0.55), Color.clear],
                        center: .center, startRadius: 1, endRadius: 11
                    ))
                    .frame(width: 22, height: 22)
                Circle()
                    .fill(Color(hex: 0xFFF9EA))
                    .frame(width: 7.5, height: 7.5)
                    .shadow(color: Color(hex: 0xFFB85C).opacity(0.85), radius: 2.5)
            }
        default:
            EmptyView()
        }
    }

    private func gradient(_ top: UInt, _ bottom: UInt) -> LinearGradient {
        LinearGradient(colors: [Color(hex: top), Color(hex: bottom)], startPoint: .top, endPoint: .bottom)
    }

    private func line(_ width: CGFloat, _ color: UInt) -> some View {
        Capsule().fill(Color(hex: color)).frame(width: width, height: 1.2)
    }

    private func symbol(_ name: String, size: CGFloat, weight: Font.Weight = .semibold,
                        fill: LinearGradient = LinearGradient(colors: [.white], startPoint: .top, endPoint: .bottom)) -> some View {
        Image(systemName: name).font(.system(size: size, weight: weight))
            .symbolRenderingMode(.monochrome).foregroundStyle(fill)
    }

    private func coin(_ mark: String, diameter: CGFloat, face: (UInt, UInt), ink: UInt) -> some View {
        ZStack {
            Circle().fill(Color(hex: 0x9C4316).opacity(0.3)).offset(y: 0.9)
            Circle().fill(LinearGradient(colors: [Color(hex: face.0), Color(hex: face.1)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Circle().strokeBorder(.white.opacity(0.85), lineWidth: 0.6))
            Text(mark).font(.system(size: diameter * 0.62, weight: .bold, design: .rounded)).foregroundStyle(Color(hex: ink))
        }.frame(width: diameter, height: diameter)
    }

    private var surface: (top: UInt, bottom: UInt, light: Bool) {
        switch page {
        case .general, .about: return (0xFFFFFF, 0xE9E9EE, true)
        case .networkPrivacy: return (0x5E95FF, 0x2F5BEA, false)
        case .creation: return (0xFFBC63, 0xF47A2C, false)
        case .companion: return (0xFFFFFF, 0xECECF0, true)
        case .clock: return (0x86C9E2, 0x3E7FA6, false)
        case .plugins: return (0xFFFFFF, 0xF1EEF6, true)
        case .exchange: return (0xFFD77E, 0xF08F30, false)
        case .flight: return (0x86D9FB, 0x3B83DA, false)
        case .hissory: return (0x8EDC8C, 0x3C9B67, false)
        case .dispatch: return (0xCBA2FF, 0x8350EA, false)
        case .answerBook: return (0xB45A4C, 0x6A221D, false)
        case .waterDrop: return (0x70E3FF, 0x2385C8, false)
        case .calcPad: return (0x5EEAD4, 0x0F766E, false)
        case .fitnessCollection: return (0x2C2E29, 0x10110E, false)
        case .ambientLight: return (0x342720, 0x18110E, false)
        }
    }
}

private extension View {
    func flatShadow() -> some View { shadow(color: .black.opacity(0.16), radius: 0.3, y: 0.3) }
}
