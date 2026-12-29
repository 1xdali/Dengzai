import SwiftUI
struct NotchModeIcon: View {
    var size: CGFloat = 22
    var hovered: Bool = false
    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 3).strokeBorder(lineWidth: 1.5)
            UnevenNotchShape()
                .fill()
                .frame(
                    width: size * (hovered ? 0.52 : 0.42),
                    height: size * (hovered ? 0.19 : 0.15)
                )
                .padding(.top, 0.7)
        }
        .frame(width: size * 0.82, height: size * 0.68)
        .accessibilityHidden(true)
    }
}

struct FloatingClockIcon: View {
    var size: CGFloat = 18
    var hovered: Bool = false
    var body: some View {
        let digitW = size * 0.18
        let digitH = size * 0.24
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 3).strokeBorder(lineWidth: 1.4)
                HStack(spacing: 2) {
                    digitSlot(width: digitW, height: digitH)
                    VStack(spacing: 2) {
                        Circle().frame(width: 1.3, height: 1.3)
                        Circle().frame(width: 1.3, height: 1.3)
                    }
                    digitSlot(width: digitW, height: digitH)
                }
            }
            .frame(width: size, height: size * 0.65)
            HStack {
                Rectangle().frame(width: 2, height: 2)
                Spacer()
                Rectangle().frame(width: 2, height: 2)
            }
            .frame(width: size * 0.62)
        }
        .accessibilityHidden(true)
    }

    private func digitSlot(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 0.5).strokeBorder(lineWidth: 1.1)
                .frame(width: width, height: height)
                .offset(y: hovered ? -height - 1 : 0)
                .opacity(hovered ? 0 : 1)
            Capsule()
                .frame(width: 1.25, height: height)
                .offset(y: hovered ? 0 : height + 1)
                .opacity(hovered ? 1 : 0)
        }
        .frame(width: width, height: height + 1)
        .clipped()
    }
}

struct ModeJumpControl: View {
    @Environment(\.siliconePalette) private var silicone
    @Environment(\.blueprintPalette) private var blueprint
    @Environment(\.pixelPalette) private var pixel
    @Environment(\.shinchanPalette) private var shinchan
    @Environment(\.tigaPalette) private var tiga
    @Environment(\.heroPalette) private var hero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var ink: Color = .white
    let clock: () -> Void
    let notch: () -> Void
    @State private var hoveringClock = false
    @State private var hoveringNotch = false
    var body: some View {
        HStack(spacing: 3) {
            Button { ClockClick.perform(clock) } label: {
                FloatingClockIcon(size: 18, hovered: hoveringClock && !reduceMotion)
                    .foregroundStyle(ink.opacity(hoveringClock ? 0.98 : 0.78))
                    .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.64), value: hoveringClock)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .onHover { hoveringClock = $0 }
            .accessibilityLabel(L("切换到时钟"))

            modeDivider

            Button { ClockClick.perform(notch) } label: {
                NotchModeIcon(size: 20, hovered: hoveringNotch && !reduceMotion)
                    .foregroundStyle(ink.opacity(hoveringNotch ? 0.98 : 0.78))
                    .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.66), value: hoveringNotch)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .onHover { hoveringNotch = $0 }
            .accessibilityLabel(L("切换到陪伴"))
        }
        .buttonStyle(SiliconeIconButtonStyle(verticalInset: 2))
        .padding(.horizontal, 5)
        .foregroundStyle(ink)
        .background {
            if let silicone { SiliconeKeySurface(palette: silicone, radius: 13)
            } else if let pixel { PixelControlSurface(palette: pixel)
            } else if let blueprint { BlueprintControlSurface(palette: blueprint)
            } else if let shinchan { ShinchanControlSurface(palette: shinchan, radius: 13)
            } else if let tiga { TigaControlSurface(palette: tiga, radius: 13)
            } else if let hero, let skin = hero.heroSkin { HeroControlSurface(skin: skin, palette: hero, radius: 13)
            } else { Capsule().fill(ink.opacity(0.055)).overlay(Capsule().strokeBorder(ink.opacity(0.06), lineWidth: 0.5)) }
        }
    }
    @ViewBuilder
    private var modeDivider: some View { if let tiga { ZStack { Rectangle().fill(TigaColors.gold.opacity(0.45)).frame(width: 0.75, height: 12)
                TigaDiamondGlyph(size: 5, color: tiga.isDark ? TigaColors.cyan : TigaColors.gold, glow: TigaColors.cyan) }
        } else if hero?.heroSkin == .ironMan { ZStack { Rectangle().fill(HeroSkin.ironMan.display.opacity(0.45)).frame(width: 1, height: 12)
                Circle().fill(HeroSkin.ironMan.display).frame(width: 2.5, height: 2.5) }
        } else if hero?.heroSkin == .wukong { VStack(spacing: 0) { HeroSkin.wukong.foil.frame(height: 3)
                Color(hex: 0xB8251C).frame(height: 6)
                HeroSkin.wukong.foil.frame(height: 3)
            }.frame(width: 1.5, height: 12).clipShape(Capsule())
        } else if hero?.heroSkin == .batman { ZStack { Rectangle().fill(HeroSkin.batman.foil.opacity(0.45)).frame(width: 1, height: 12)
                Rectangle().fill(HeroSkin.batman.foil).frame(width: 3, height: 3).rotationEffect(.degrees(45)) }
        } else { Rectangle().fill(ink.opacity(0.16)).frame(width: 1, height: 12) } } }

struct CreationSubmodeButton: View {
    @Environment(\.siliconePalette) private var silicone
    @Environment(\.blueprintPalette) private var blueprint
    @Environment(\.pixelPalette) private var pixel
    @Environment(\.shinchanPalette) private var shinchan
    @Environment(\.tigaPalette) private var tiga
    @Environment(\.heroPalette) private var hero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let submode: CreationSubmode
    var ink: Color = .white
    let toggle: () -> Void
    @State private var hovering = false

    var body: some View {
        Button { ClockClick.perform(toggle) } label: {
            ZStack {
                CompanionPencilGlyph(extent: 15.5, hovered: hovering && !reduceMotion)
                    .scaleEffect(submode == .note ? 1 : 0.45)
                    .rotationEffect(.degrees(submode == .note ? 0 : -90))
                    .opacity(submode == .note ? 1 : 0)
                CompanionNotionFormGlyph(size: 15, hovered: hovering && !reduceMotion)
                    .scaleEffect(submode == .table ? 1 : 0.45)
                    .rotationEffect(.degrees(submode == .table ? 0 : 90))
                    .opacity(submode == .table ? 1 : 0)
            }
            .foregroundStyle(ink.opacity(hovering ? 0.98 : 0.78))
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72), value: submode)
            .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.66), value: hovering)
            .frame(width: 26, height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(SiliconeIconButtonStyle(verticalInset: 2))
        .onHover { hovering = $0 }
        .padding(.horizontal, 4)
        .foregroundStyle(ink)
        .background {
            if let silicone { SiliconeKeySurface(palette: silicone, radius: 13)
            } else if let pixel { PixelControlSurface(palette: pixel)
            } else if let blueprint { BlueprintControlSurface(palette: blueprint)
            } else if let shinchan { ShinchanControlSurface(palette: shinchan, radius: 13)
            } else if let tiga { TigaControlSurface(palette: tiga, radius: 13)
            } else if let hero, let skin = hero.heroSkin { HeroControlSurface(skin: skin, palette: hero, radius: 13)
            } else { Capsule().fill(ink.opacity(0.055)).overlay(Capsule().strokeBorder(ink.opacity(0.06), lineWidth: 0.5)) }
        }
        .accessibilityLabel(submode == .note ? L("当前为创作模式，点击切换表格速记") : L("当前为表格速记，点击切换创作模式"))
        .help(submode == .note ? L("切换到表格速记") : L("切换到创作模式"))
    }
}

/// 创作模式顶栏右侧、主题球左侧的精致吐卡机入口图标（迷你吐卡机身 + 顶部探出的印刷小卡 + 橙色微拉杆）
struct CardToasterTitlebarButton: View {
    var ink: Color
    var accent: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button {
            ClockClick.perform(action)
        } label: {
            Canvas { context, size in
                let cx = size.width * 0.5
                let cy = size.height * 0.5
                let strokeColor = ink.opacity(hovering ? 0.96 : 0.78)
                let fillTint = ink.opacity(hovering ? 0.12 : 0.06)

                // 顶部微探出的小卡（悬停时向上轻弹 1pt）
                let cardLift: CGFloat = hovering ? -1.1 : 0
                let cardRect = CGRect(x: cx - 4.2, y: cy - 6.8 + cardLift, width: 7.4, height: 6.2)
                let cardPath = Path(roundedRect: cardRect, cornerRadius: 1.4, style: .continuous)
                context.fill(cardPath, with: .color(fillTint))
                context.stroke(cardPath, with: .color(strokeColor), style: StrokeStyle(lineWidth: 1.15, lineJoin: .round))

                // 小卡内部极微图文暗示横线
                var miniLine = Path()
                miniLine.move(to: CGPoint(x: cardRect.minX + 1.8, y: cardRect.minY + 2.4))
                miniLine.addLine(to: CGPoint(x: cardRect.maxX - 1.8, y: cardRect.minY + 2.4))
                context.stroke(miniLine, with: .color(strokeColor.opacity(0.65)), style: StrokeStyle(lineWidth: 0.85, lineCap: .round))

                // 下方圆润吐卡机机身
                let bodyRect = CGRect(x: cx - 6.6, y: cy - 1.2, width: 12.2, height: 7.6)
                let bodyPath = Path(roundedRect: bodyRect, cornerRadius: 2.6, style: .continuous)
                context.fill(bodyPath, with: .color(fillTint))
                context.stroke(bodyPath, with: .color(strokeColor), style: StrokeStyle(lineWidth: 1.25, lineJoin: .round))

                // 机身右下角极微计数点阵暗示
                let dotRect = CGRect(x: bodyRect.maxX - 4.3, y: bodyRect.maxY - 3.1, width: 2.2, height: 1.2)
                context.fill(Path(roundedRect: dotRect, cornerRadius: 0.6), with: .color(strokeColor.opacity(0.75)))

                // 右侧精致朱砂橙小拉杆（吐卡机灵魂细节）
                let leverY = cy + 1.1 + (hovering ? 1.0 : 0)
                let leverRect = CGRect(x: bodyRect.maxX + 0.6, y: leverY, width: 2.3, height: 1.8)
                let leverColor = Color(hex: 0xF04A1A).opacity(hovering ? 1.0 : 0.88)
                context.fill(Path(roundedRect: leverRect, cornerRadius: 0.8), with: .color(leverColor))
            }
            .frame(width: 18, height: 18)
            .frame(width: titlebarHit, height: titlebarHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(SiliconeIconButtonStyle())
        .onHover { over in
            withAnimation(.spring(response: 0.24, dampingFraction: 0.72)) {
                hovering = over
            }
        }
        .accessibilityLabel(L("吐卡机"))
        .help(L("打开卡片笔记吐卡机"))
    }
}
