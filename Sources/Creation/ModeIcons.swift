import SwiftUI

/// A small display with a camera cutout, matching the other outline mode controls.
struct NotchModeIcon: View {
    var size: CGFloat = 22
    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 3).strokeBorder(lineWidth: 1.5)
            UnevenNotchShape().fill().frame(width: size * 0.42, height: size * 0.15)
                .padding(.top, 0.7)
        }.frame(width: size * 0.82, height: size * 0.68).accessibilityHidden(true)
    }
}
/// A digital desk clock on two feet, rather than another circular timer face.
struct FloatingClockIcon: View {
    var size: CGFloat = 18
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 3).strokeBorder(lineWidth: 1.4)
                HStack(spacing: 2) {
                    RoundedRectangle(cornerRadius: 0.5).strokeBorder(lineWidth: 1.1).frame(width: size * 0.18, height: size * 0.24)
                    VStack(spacing: 2) { Circle().frame(width: 1.3, height: 1.3); Circle().frame(width: 1.3, height: 1.3) }
                    RoundedRectangle(cornerRadius: 0.5).strokeBorder(lineWidth: 1.1).frame(width: size * 0.18, height: size * 0.24)
                }
            }.frame(width: size, height: size * 0.65)
            HStack { Rectangle().frame(width: 2, height: 2); Spacer(); Rectangle().frame(width: 2, height: 2) }.frame(width: size * 0.62)
        }.accessibilityHidden(true)
    }
}

struct ModeJumpControl: View {
    @Environment(\.siliconePalette) private var silicone
    @Environment(\.blueprintPalette) private var blueprint
    @Environment(\.pixelPalette) private var pixel
    var ink: Color = .white
    let clock: () -> Void
    let notch: () -> Void
    var body: some View {
        HStack(spacing: 3) {
            Button { ClockClick.perform(clock) } label: {
                FloatingClockIcon(size: 18).frame(width: 26, height: 26).contentShape(Rectangle())
            }.accessibilityLabel("切换到时钟")
            Rectangle().fill(ink.opacity(0.16)).frame(width: 1, height: 12)
            Button { ClockClick.perform(notch) } label: {
                NotchModeIcon(size: 20).frame(width: 26, height: 26).contentShape(Rectangle())
            }.accessibilityLabel("切换到陪伴")
        }.buttonStyle(SiliconeIconButtonStyle(verticalInset: 2)).padding(.horizontal, 5).foregroundStyle(ink)
            .background {
                if let silicone {
                    SiliconeKeySurface(palette: silicone, radius: 13)
                } else if let pixel {
                    PixelControlSurface(palette: pixel)
                } else if let blueprint {
                    BlueprintControlSurface(palette: blueprint)
                } else { Capsule().fill(ink.opacity(0.055)) }
            }
    }
}
