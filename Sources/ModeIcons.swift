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
                    VStack(spacing: 2) { Circle().frame(width: 1.3,height: 1.3); Circle().frame(width: 1.3,height: 1.3) }
                    RoundedRectangle(cornerRadius: 0.5).strokeBorder(lineWidth: 1.1).frame(width: size * 0.18, height: size * 0.24)
                }
            }.frame(width: size, height: size * 0.65)
            HStack { Rectangle().frame(width: 2,height: 2); Spacer(); Rectangle().frame(width: 2,height: 2) }.frame(width: size * 0.62)
        }.accessibilityHidden(true)
    }
}
struct ModeJumpControl: View {
    var ink: Color = .white
    var compact = false
    let clock: () -> Void
    let notch: () -> Void
    var body: some View {
        HStack(spacing: 3) {
            Button { ClockClick.perform(clock) } label: {
                FloatingClockIcon(size: compact ? 15 : 18).frame(width: 26, height: 26).contentShape(Rectangle())
            }.accessibilityLabel("切换到经典时钟")
            Rectangle().fill(ink.opacity(0.16)).frame(width: 1, height: 12)
            Button { ClockClick.perform(notch) } label: {
                NotchModeIcon(size: compact ? 17 : 20).frame(width: 26, height: 26).contentShape(Rectangle())
            }.accessibilityLabel("切换到 Notch 模式")
        }.buttonStyle(.plain).padding(.horizontal, 5).foregroundStyle(ink)
            .background(ink.opacity(0.055), in: Capsule())
    }
}
