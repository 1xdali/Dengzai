import SwiftUI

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
            .drawingGroup()
            .shadow(color: .black.opacity(0.1), radius: 0.4, y: 0.35)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var glyph: some View {
        switch page {
        case .general, .about:
            symbol("gearshape.fill", size: 13.5, fill: gradient(0x9A9AA1, 0x6B6B72))
        case .shortcuts:
            symbol("command", size: 11.8, weight: .bold).flatShadow()
        case .networkPrivacy:
            symbol("hand.raised.fill", size: 12).flatShadow()
        case .companion:
            VStack(spacing: 2.2) {
                Capsule().fill(Color(hex: 0x1C1C1E)).frame(width: 13, height: 5)
                    .overlay(alignment: .leading) { Circle().fill(Color(hex: 0x34C759)).frame(width: 2.2, height: 2.2).padding(.leading, 1.6) }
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
        case .aiUsage:
            symbol("gauge.with.dots.needle.67percent", size: 12.5).flatShadow()
        case .health:
            Image(systemName: "heart.fill")
                .font(.system(size: 11.2, weight: .semibold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(hex: 0xFF6B8B), Color(hex: 0xFF2D55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: Color(hex: 0xFF2D55).opacity(0.28), radius: 1.4, y: 0.7)
                .offset(x: 2.2, y: -1.8)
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
                VStack(alignment: .leading, spacing: 2.4) { line(7.5, 0xE0894A); line(9, 0xF1C49B); line(5.5, 0xF1C49B) }.padding(.leading, 3).padding(.top, 4.6)
                Image(systemName: "pencil").font(.system(size: 13, weight: .bold)).foregroundStyle(gradient(0x8A4A2A, 0x5E2D16)).shadow(color: .white.opacity(0.6), radius: 0.4).offset(x: 8.4, y: 7.2)
            }.offset(x: -1.4, y: -0.8)
        case .card:
            RoundedRectangle(cornerRadius: 2.8, style: .continuous).fill(gradient(0xFFFDF8, 0xF1EDE2)).frame(width: 16.5, height: 19.5)
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 2.1) {
                        RoundedRectangle(cornerRadius: 1.3, style: .continuous).fill(Color(hex: 0x262930)).frame(width: 11.5, height: 6.2)
                        Capsule().fill(Color(hex: 0xF04A1A)).frame(width: 6.5, height: 1.8)
                        HStack(spacing: 1.5) {
                            line(4.5, 0x15803D)
                            line(5.0, 0xCE2828)
                        }
                        line(8.5, 0x1E1E22)
                    }
                    .padding(.leading, 2.5)
                    .padding(.top, 2.4)
                }
                .shadow(color: Color(hex: 0x8F2306).opacity(0.38), radius: 1, y: 1)
        case .clock:
            RoundedRectangle(cornerRadius: 3.6, style: .continuous).fill(gradient(0xFFFFFF, 0xD3E3EC)).frame(width: 21, height: 15)
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 1.9, style: .continuous).fill(gradient(0x2D4552, 0x13232B)).frame(width: 17, height: 8.6).overlay {
                        Text("12:30").font(.system(size: 5, weight: .bold, design: .monospaced)).fixedSize()
                            .foregroundStyle(Color(hex: 0xA6F4FF)).shadow(color: Color(hex: 0x4FD8FF).opacity(0.7), radius: 0.6)
                    }.padding(.top, 2)
                }
                .overlay(alignment: .bottom) {
                    HStack(spacing: 2.2) { line(3, 0x7C9CAE); line(3, 0x7C9CAE); Circle().fill(Color(hex: 0xFF9F45)).frame(width: 1.8, height: 1.8) }.padding(.bottom, 1.7)
                }
                .shadow(color: Color(hex: 0x173B55).opacity(0.45), radius: 1, y: 1)
        default: EmptyView()
        }
    }

    private func gradient(_ top: UInt, _ bottom: UInt) -> LinearGradient { LinearGradient(colors: [Color(hex: top), Color(hex: bottom)], startPoint: .top, endPoint: .bottom) }
    private func line(_ width: CGFloat, _ color: UInt) -> some View { Capsule().fill(Color(hex: color)).frame(width: width, height: 1.2) }
    private func symbol(_ name: String, size: CGFloat, weight: Font.Weight = .semibold, fill: LinearGradient = LinearGradient(colors: [.white], startPoint: .top, endPoint: .bottom)) -> some View {
        Image(systemName: name).font(.system(size: size, weight: weight)).symbolRenderingMode(.monochrome).foregroundStyle(fill)
    }

    private var surface: (top: UInt, bottom: UInt, light: Bool) {
        switch page {
        case .general, .about: return (0xFFFFFF, 0xE9E9EE, true)
        case .shortcuts: return (0x7C6BFF, 0x5B46E8, false)
        case .networkPrivacy: return (0x5E95FF, 0x2F5BEA, false)
        case .creation: return (0xFFBC63, 0xF47A2C, false)
        case .card: return (0xFF7B4A, 0xE64518, false)
        case .companion: return (0xFFFFFF, 0xECECF0, true)
        case .clock: return (0x86C9E2, 0x3E7FA6, false)
        case .aiUsage: return (0x34D399, 0x059669, false)
        case .health: return (0xFFFFFF, 0xF2F2F6, true)
        }
    }
}

struct NotionFormTileArtwork: View {
    private let tile = RoundedRectangle(cornerRadius: 4.8, style: .continuous)
    private func gradient(_ top: UInt, _ bottom: UInt) -> LinearGradient { LinearGradient(colors: [Color(hex: top), Color(hex: bottom)], startPoint: .top, endPoint: .bottom) }
    private func line(_ width: CGFloat, _ color: UInt) -> some View { Capsule().fill(Color(hex: color)).frame(width: width, height: 1.2) }

    var body: some View {
        tile.fill(gradient(0x6E8BFF, 0x1E2F8A))
            .overlay {
                tile.strokeBorder(LinearGradient(colors: [.white.opacity(0.34), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 0.5)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 3.0, style: .continuous).fill(gradient(0xFFFFFF, 0xEEF2FF)).frame(width: 16.5, height: 18.5)
                    .overlay(
                        VStack(alignment: .leading, spacing: 2.0) {
                            HStack(spacing: 1.5) { line(6.5, 0x2563EB); Spacer(minLength: 0); Circle().fill(Color(hex: 0xF97316)).frame(width: 2.0, height: 2.0) }
                            Rectangle().fill(Color(hex: 0x1E293B).opacity(0.14)).frame(height: 0.6)
                            HStack(spacing: 1.6) { Circle().fill(Color(hex: 0x6366F1)).frame(width: 2.2, height: 2.2); line(8.0, 0x334155) }
                            HStack(spacing: 1.6) { Circle().fill(Color(hex: 0x10B981)).frame(width: 2.2, height: 2.2); line(6.4, 0x64748B) }
                            HStack(spacing: 1.6) { Circle().fill(Color(hex: 0x0EA5E9)).frame(width: 2.2, height: 2.2); line(7.4, 0x64748B) }
                        }.padding(2.4)
                    )
                    .shadow(color: Color(hex: 0x101C54).opacity(0.36), radius: 1.0, y: 0.75)
                    .frame(width: 28, height: 28)
                    .scaleEffect(SettingsMetrics.sidebarIcon / 28)
            }
            .clipShape(tile)
            .frame(width: SettingsMetrics.sidebarIcon, height: SettingsMetrics.sidebarIcon)
            .drawingGroup()
            .shadow(color: .black.opacity(0.1), radius: 0.4, y: 0.35)
            .accessibilityHidden(true)
    }
}

private extension View { func flatShadow() -> some View { shadow(color: .black.opacity(0.16), radius: 0.3, y: 0.3) } }
