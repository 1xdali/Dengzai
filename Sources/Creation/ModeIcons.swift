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
    @Environment(\.shinchanPalette) private var shinchan
    @Environment(\.tigaPalette) private var tiga
    @Environment(\.heroPalette) private var hero
    var ink: Color = .white
    let clock: () -> Void
    let notch: () -> Void
    var body: some View {
        HStack(spacing: 3) {
            Button { ClockClick.perform(clock) } label: {
                FloatingClockIcon(size: 18).frame(width: 26, height: 26).contentShape(Rectangle())
            }.accessibilityLabel(L("切换到时钟"))
            modeDivider
            Button { ClockClick.perform(notch) } label: {
                NotchModeIcon(size: 20).frame(width: 26, height: 26).contentShape(Rectangle())
            }.accessibilityLabel(L("切换到陪伴"))
        }.buttonStyle(SiliconeIconButtonStyle(verticalInset: 2)).padding(.horizontal, 5).foregroundStyle(ink)
            .background {
                if let silicone {
                    SiliconeKeySurface(palette: silicone, radius: 13)
                } else if let pixel {
                    PixelControlSurface(palette: pixel)
                } else if let blueprint {
                    BlueprintControlSurface(palette: blueprint)
                } else if let shinchan {
                    ShinchanControlSurface(palette: shinchan, radius: 13)
                } else if let tiga {
                    TigaControlSurface(palette: tiga, radius: 13)
                } else if let hero, let skin = hero.heroSkin {
                    HeroControlSurface(skin: skin, palette: hero, radius: 13)
                } else { Capsule().fill(ink.opacity(0.055)) }
            }
    }

    @ViewBuilder
    private var modeDivider: some View {
        if let tiga {
            ZStack {
                Rectangle()
                    .fill(TigaColors.gold.opacity(0.45))
                    .frame(width: 0.75, height: 12)
                TigaDiamondGlyph(size: 5, color: tiga.isDark ? TigaColors.cyan : TigaColors.gold, glow: TigaColors.cyan)
            }
        } else if hero?.heroSkin == .ironMan {
            ZStack {
                Rectangle()
                    .fill(HeroSkin.ironMan.display.opacity(0.45))
                    .frame(width: 1, height: 12)
                Circle()
                    .fill(HeroSkin.ironMan.display)
                    .frame(width: 2.5, height: 2.5)
            }
        } else if hero?.heroSkin == .wukong {
            VStack(spacing: 0) {
                HeroSkin.wukong.foil.frame(height: 3)
                Color(hex: 0xB8251C).frame(height: 6)
                HeroSkin.wukong.foil.frame(height: 3)
            }
            .frame(width: 1.5, height: 12)
            .clipShape(Capsule())
        } else if hero?.heroSkin == .batman {
            ZStack {
                Rectangle()
                    .fill(HeroSkin.batman.foil.opacity(0.45))
                    .frame(width: 1, height: 12)
                Rectangle()
                    .fill(HeroSkin.batman.foil)
                    .frame(width: 3, height: 3)
                    .rotationEffect(.degrees(45))
            }
        } else {
            Rectangle().fill(ink.opacity(0.16)).frame(width: 1, height: 12)
        }
    }
}
