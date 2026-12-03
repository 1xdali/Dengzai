import SwiftUI
struct ClockCRTCabinet: View { var body: some View { let shape = RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius, style: .continuous)
        shape.fill(LinearGradient(colors: [Color(hex: 0x18211B), Color(hex: 0x101612), Color(hex: 0x0B100D)], startPoint: .top, endPoint: .bottom)).overlay {
                RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius - 0.5, style: .continuous).inset(by: 0.5).strokeBorder(LinearGradient(colors: [Color(hex: 0x455B4B), Color(hex: 0x26352B), Color(hex: 0x070C08)], startPoint: .top, endPoint: .bottom), lineWidth: 0.85)
            }.overlay { PhosphorScreenTexture().allowsHitTesting(false).clipShape(shape) }.overlay(alignment: .top) { HStack(spacing: 3) { ForEach(0..<9, id: \.self) { _ in
                        VStack(spacing: 0) {
                            Rectangle().fill(Color(hex: 0x040805)).frame(width: 9, height: 1.1)
                            Rectangle().fill(Color(hex: 0x3A4F40).opacity(0.55)).frame(width: 9, height: 0.5)
                        } }
                }.padding(.top, 5.5)
            }.allowsHitTesting(false) } }
struct ClockCRTScreen { var radius: CGFloat
    var showsBorder: Bool
    var glassEffect: some View { let glass = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack { PhosphorScreenTexture()
            glass.fill(RadialGradient(colors: [.clear, Color.black.opacity(0.48)], center: .center, startRadius: 14, endRadius: 96))
            glass.fill(LinearGradient(stops: [.init(color: Color(hex: 0xA8F5BE).opacity(0.13), location: 0), .init(color: Color(hex: 0x9BE8B4).opacity(0.03), location: 0.34), .init(color: .clear, location: 0.42)], startPoint: .topLeading, endPoint: .bottomTrailing))
            glass.stroke(.black.opacity(0.8), lineWidth: 2.5).blur(radius: 1.8).offset(y: 1.2)
            glass.strokeBorder(Color(hex: 0x74DC8F).opacity(0.14), lineWidth: 0.65) } }
    var bezel: some View { let bezel = RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
        return bezel.fill(LinearGradient(colors: [Color(hex: 0x010402), Color(hex: 0x0C1611)], startPoint: .top, endPoint: .bottom)).overlay { bezel.strokeBorder(.black.opacity(0.9), lineWidth: 1.4).blur(radius: 0.6) }.overlay {
                if showsBorder { RoundedRectangle(cornerRadius: radius + 0.8, style: .continuous).inset(by: 2.2).strokeBorder(
                            LinearGradient(colors: [Color(hex: 0x1B2A21), Color(hex: 0x4C6A55)], startPoint: .top, endPoint: .bottom), lineWidth: 0.9) }
            }.overlay { bezel.strokeBorder(Color(hex: 0x33463A).opacity(0.85), lineWidth: 0.6) } } }
struct ClockCRTModeKey: View { let pressed: Bool
    var primary = false
    private var face: [Color] { (primary ? [0xE2E0C8, 0xC3C6AC] : [0x7F9382, 0x516754]).map { Color(hex: $0) } }
    private var wall: Color { Color(hex: primary ? 0x6E7A62 : 0x1F3426) }
    var body: some View { let key = RoundedRectangle(cornerRadius: 2, style: .continuous)
        let well = RoundedRectangle(cornerRadius: 2.6, style: .continuous)
        ZStack { well.fill(Color(hex: 0x010402)).overlay { well.strokeBorder(LinearGradient(colors: [Color(hex: 0x24342A), Color(hex: 0x415645)], startPoint: .top, endPoint: .bottom), lineWidth: 0.6)
                }.padding(-1.1)
            key.fill(wall).offset(y: 1.4)
            key.fill(LinearGradient(colors: face, startPoint: .top, endPoint: .bottom)).overlay { key.fill(LinearGradient(colors: [.white.opacity(primary ? 0.30 : 0.18), .clear], startPoint: .top, endPoint: .center))
                }.overlay(key.strokeBorder(Color.white.opacity(primary ? 0.20 : 0.12), lineWidth: 0.45)).padding(.horizontal, 1).padding(.vertical, 0.6).offset(y: pressed ? 1 : -0.8).overlay(alignment: .bottom) {
                    Rectangle().fill(Color.black.opacity(pressed ? 0.30 : 0.16)).frame(height: 0.5).padding(.horizontal, 3).offset(y: pressed ? 0.9 : -0.4) }
        }.allowsHitTesting(false) } }
