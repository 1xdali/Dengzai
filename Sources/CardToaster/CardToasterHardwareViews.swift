import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 220# 细腻喷砂阳极氧化铝微粒纹理（各向同性细腻颗粒，接近实拍微距观感）

enum BeadBlastedAluminumGrain {
    static let image: NSImage = makeImage()

    private static func makeImage() -> NSImage {
        let size = 256
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: size,
            pixelsHigh: size,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: size * 4,
            bitsPerPixel: 32
        )!
        let data = rep.bitmapData!
        for y in 0..<size {
            for x in 0..<size {
                var h = UInt32(truncatingIfNeeded: x) &* 374761393 &+ UInt32(truncatingIfNeeded: y) &* 668265263
                h = (h ^ (h >> 13)) &* 1274126177
                h = h ^ (h >> 16)
                let delta = Int(h & 0x1D) - 15
                let v = UInt8(clamping: 128 + delta)
                let offset = y * rep.bytesPerRow + x * 4
                data[offset] = v
                data[offset + 1] = v
                data[offset + 2] = v
                data[offset + 3] = 255
            }
        }
        let img = NSImage(size: NSSize(width: size, height: size))
        img.addRepresentation(rep)
        return img
    }
}

// MARK: - 阳极氧化铝合金 + 国际橙工业色板（右上 → 左下柔和棚拍主光）

enum ToasterMetalPalette {
    static let topSurfaceLit = Color(hex: 0xECEEF2)
    static let topSurfaceMid = Color(hex: 0xD8DCE2)
    static let topSurfaceDeep = Color(hex: 0xC6CBD3)

    static let frontLit = Color(hex: 0xD5D9DF)
    static let frontMid = Color(hex: 0xC6CAD1)
    static let frontDeep = Color(hex: 0xB4B9C2)

    static let rightWallTop = Color(hex: 0xB9BEC7)
    static let rightWallMid = Color(hex: 0x9096A1)
    static let rightWallDeep = Color(hex: 0x626873)

    static let orangeFaceTop = Color(hex: 0xF7622A)
    static let orangeFaceBottom = Color(hex: 0xE64B15)
    static let orangeSideWall = Color(hex: 0x9E2C07)

    static let keyFaceTop = Color(hex: 0xE4E6EA)
    static let keyFaceBottom = Color(hex: 0xD1D4DA)
    static let keySideWall = Color(hex: 0x848993)

    static let inkDark = Color(hex: 0x1F2126)
    static let inkMuted = Color(hex: 0x7A808A)
    static let wellBlack = Color(hex: 0x101216)
}

// MARK: - 超薄 3D 右上延展圆角盒外轮廓（平滑切线过渡）

struct ExtrudedBoxHull: Shape {
    let dx: CGFloat
    let dy: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let fw = rect.width - dx
        let fh = rect.height - dy
        let r = min(cornerRadius, min(fw, fh) * 0.5)

        let theta = atan2(-dy, dx)
        let topLeftDeg = (theta - .pi * 0.5) * 180 / .pi
        let bottomRightDeg = (theta + .pi * 0.5) * 180 / .pi

        var p = Path()
        let bTL = CGPoint(x: dx + r, y: r)
        p.addArc(center: bTL, radius: r, startAngle: .degrees(topLeftDeg), endAngle: .degrees(-90), clockwise: false)
        let bTR = CGPoint(x: dx + fw - r, y: r)
        p.addArc(center: bTR, radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        let bBR = CGPoint(x: dx + fw - r, y: fh - r)
        p.addArc(center: bBR, radius: r, startAngle: .degrees(0), endAngle: .degrees(bottomRightDeg), clockwise: false)
        let fBR = CGPoint(x: fw - r, y: dy + fh - r)
        p.addArc(center: fBR, radius: r, startAngle: .degrees(bottomRightDeg), endAngle: .degrees(90), clockwise: false)
        let fBL = CGPoint(x: r, y: dy + fh - r)
        p.addArc(center: fBL, radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        let fTL = CGPoint(x: r, y: dy + r)
        p.addArc(center: fTL, radius: r, startAngle: .degrees(180), endAngle: .degrees(topLeftDeg), clockwise: false)
        p.closeSubpath()
        return p
    }
}

// MARK: - 右侧面立体机械拨杆（轨道精确居中于薄侧壁正中 + 金属杆真实“插入”暗槽的物理遮挡）

private struct LeverTicks: View, Animatable {
    var travel: CGFloat
    var animatableData: CGFloat {
        get { travel }
        set { travel = newValue }
    }

    static func count(at travel: CGFloat) -> Int {
        min(5, max(0, Int((travel + 2.5) / 9.5)))
    }

    var body: some View {
        let litCount = Self.count(at: travel)
        return VStack(spacing: 10.8) {
            ForEach(0..<5, id: \.self) { i in
                let lit = i < litCount
                Circle()
                    .fill(lit ? ToasterMetalPalette.orangeFaceTop : Color(hex: 0x2B303A).opacity(i == 4 ? 0.55 : 0.35))
                    .frame(width: lit ? 1.8 : 1.1, height: lit ? 1.8 : 1.1)
                    .frame(width: 1.8, height: 1.8)
                    .shadow(color: lit ? ToasterMetalPalette.orangeFaceTop.opacity(0.8) : .clear, radius: 1.5)
            }
        }
    }
}

struct CardToasterLever: View {
    let offset: CGFloat
    let onBegin: () -> Void
    let onClick: () -> Void
    let onPull: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var leverOffset: CGFloat = 0
    @State private var tracking = false
    @State private var dragging = false
    @State private var lastNotch = -1
    @State private var triggered = false

    private var displayedOffset: CGFloat { tracking ? leverOffset : offset + leverOffset }
    private let triggerThreshold: CGFloat = 32

    private func dampedTravel(_ rawY: CGFloat) -> CGFloat {
        guard rawY > 0 else { return 0 }
        if rawY <= 56 { return (1.0 - pow(1.0 - rawY / 56.0, 1.55)) * 48.0 }
        return 48.0 + 6.0 * (1.0 - exp(-(rawY - 56.0) / 38.0))
    }

    var body: some View {
        // 轨道中心在局部 x = 5.5（调用方据此把轨道精确对齐到右侧壁正中）
        let trackCenterX: CGFloat = 5.5
        let trackHeight: CGFloat = 68
        let trackTopY: CGFloat = 9

        ZStack(alignment: .topLeading) {
            // 1. 轨道深槽底层：柔和铝坡口 + 深黑内部槽腔（居中在右侧壁中轴）
            ZStack {
                // 轨道外圈极细 CNC 铣削坡口（上右微暗、下左微亮）
                Capsule(style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x3D424B).opacity(0.85), Color(hex: 0xCED3DC).opacity(0.65)], startPoint: .topTrailing, endPoint: .bottomLeading))
                    .frame(width: 3.8, height: trackHeight + 1.8)
                // 轨道内部深邃黑腔
                Capsule(style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x030406), Color(hex: 0x111318), Color(hex: 0x1A1D24)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 2.3, height: trackHeight)
            }
            .position(x: trackCenterX, y: trackTopY + trackHeight * 0.5)

            // 2. 轨道内部极微细棘轮刻度点（贴合在滑槽正下方深处，随下拉点亮）
            LeverTicks(travel: displayedOffset)
            .position(x: trackCenterX - 4.8, y: trackTopY + trackHeight * 0.5)

            // 3. 真实“插进轨道深处”的不锈钢圆轴 + 3D 圆柱阳极氧化橙色拨柄
            HStack(spacing: -1.6) {
                // 不锈钢圆轴：左端直接伸入黑槽内部并随深度渐暗入黑，模拟真正插进机身内部！
                ZStack(alignment: .leading) {
                    // 轴体圆柱金属反光
                    Rectangle()
                        .fill(LinearGradient(stops: [
                            .init(color: Color(hex: 0x8F96A2), location: 0.0),
                            .init(color: Color(hex: 0xFAFBFD), location: 0.28),
                            .init(color: Color(hex: 0xB4BAC4), location: 0.58),
                            .init(color: Color(hex: 0x454A54), location: 0.88),
                            .init(color: Color(hex: 0x6F7582), location: 1.0)
                        ], startPoint: .top, endPoint: .bottom))
                        // 横向插槽遮蔽阴影：最左端在黑槽深处渐暗为纯黑，出槽口处带一丝紧贴槽壁的暗影！
                        .overlay(
                            LinearGradient(stops: [
                                .init(color: Color(hex: 0x040507).opacity(0.95), location: 0.0),
                                .init(color: Color(hex: 0x0A0C10).opacity(0.55), location: 0.22),
                                .init(color: .clear, location: 0.45),
                                .init(color: .black.opacity(0.18), location: 1.0)
                            ], startPoint: .leading, endPoint: .trailing)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 1.2, style: .continuous))
                        .frame(width: 10.5, height: 3.8)
                        .shadow(color: .black.opacity(0.36), radius: 1.5, x: -0.6, y: 1.8)
                }

                // 3D 圆柱阳极氧化橙色拨柄（真实圆柱曲率 + 喷砂微粒 + 立体右端盖）
                ZStack(alignment: .trailing) {
                    let barrel = RoundedRectangle(cornerRadius: 6, style: .continuous)
                    barrel
                        .fill(LinearGradient(stops: [
                            .init(color: Color(hex: 0xFF8C52), location: 0.0),
                            .init(color: Color(hex: 0xF9652B), location: 0.22),
                            .init(color: Color(hex: 0xEA4D15), location: 0.55),
                            .init(color: Color(hex: 0xB83407), location: 0.84),
                            .init(color: Color(hex: 0x7E2003), location: 1.0)
                        ], startPoint: .top, endPoint: .bottom))
                        .overlay(
                            Image(nsImage: BeadBlastedAluminumGrain.image)
                                .resizable(resizingMode: .tile)
                                .blendMode(.overlay)
                                .opacity(0.14)
                                .clipShape(barrel)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .fill(LinearGradient(colors: [.white.opacity(0.46), .white.opacity(0.06)], startPoint: .trailing, endPoint: .leading))
                                .frame(width: 17, height: 2.0)
                                .blur(radius: 0.5)
                                .offset(x: -2, y: -3.7)
                        )
                        .overlay(
                            HStack(spacing: 3.1) {
                                ForEach(0..<3, id: \.self) { _ in
                                    Capsule(style: .continuous)
                                        .fill(LinearGradient(colors: [.black.opacity(0.16), .black.opacity(0.38), .black.opacity(0.24)], startPoint: .top, endPoint: .bottom))
                                        .frame(width: 1.0, height: 9.2)
                                        .overlay(
                                            Capsule(style: .continuous)
                                                .fill(.white.opacity(0.24))
                                                .frame(width: 0.5, height: 9.2)
                                                .offset(x: -0.65)
                                        )
                                }
                            }
                            .offset(x: -2.0)
                        )
                        .overlay(
                            barrel.strokeBorder(LinearGradient(colors: [.white.opacity(0.38), .clear, .black.opacity(0.30)], startPoint: .topTrailing, endPoint: .bottomLeading), lineWidth: 0.65)
                        )

                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: 0xFF7B3E), Color(hex: 0xD23D0B), Color(hex: 0x862305)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 5.5, height: 11.2)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .strokeBorder(LinearGradient(colors: [.white.opacity(0.42), .black.opacity(0.28)], startPoint: .top, endPoint: .bottom), lineWidth: 0.55)
                        )
                        .padding(.trailing, 1.0)
                }
                .frame(width: 24, height: 13.0)
                .shadow(color: .black.opacity(dragging ? 0.26 : 0.38), radius: dragging ? 1.8 : 3.2, x: -2.0, y: dragging ? 1.8 : 2.8)
                .scaleEffect(dragging ? 0.97 : 1)
            }
            .offset(x: trackCenterX - 0.6, y: trackTopY + 5 + displayedOffset)

            // 4. 关键物理遮挡层：轨道前缘（左侧）的金属槽唇叠在圆轴左端之上！
            //    从我们视角看，圆轴是从前槽唇后面插进暗槽的，这一条 1.6pt 金属唇边瞬间拉出“真插进去”的立体深度！
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xA8AEB8), Color(hex: 0x818792), Color(hex: 0x626873)], startPoint: .top, endPoint: .bottom))
                .frame(width: 1.7, height: trackHeight + 2)
                .overlay(
                    Rectangle()
                        .fill(.white.opacity(0.26))
                        .frame(width: 0.55)
                        .offset(x: 0.45)
                )
                .position(x: trackCenterX - 1.9, y: trackTopY + trackHeight * 0.5)
                .allowsHitTesting(false)
        }
        .frame(width: 44, height: 86, alignment: .topLeading)
        .background(HardwareDragBlocker()).contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("下拉或点按拉杆，随机吐出一张小卡"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onClick() }
        .help(L("下拉或点按拉杆，随机吐出一张小卡"))
        .highPriorityGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if !tracking { tracking = true; onBegin() }
                    if !dragging && abs(v.translation.height) >= 2 { dragging = true }
                    let travel = dampedTravel(v.translation.height)
                    leverOffset = travel
                    let notch = LeverTicks.count(at: travel) - 1
                    if notch > lastNotch && !(travel >= triggerThreshold && !triggered) {
                        lastNotch = notch
                        CardToasterSound.shared.playRatchetNotch(step: notch)
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    } else if notch < lastNotch { lastNotch = notch }
                    if travel >= triggerThreshold && !triggered {
                        lastNotch = notch
                        triggered = true
                        CardToasterSound.shared.playLatchClick()
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    }
                }
                .onEnded { v in
                    let fire = leverOffset >= triggerThreshold || triggered
                    dragging = false; lastNotch = -1; triggered = false
                    withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.76)) { leverOffset = 0 }
                    tracking = false
                    if !fire && hypot(v.translation.width, v.translation.height) < 4 { onClick(); return }
                    if fire { CardToasterSound.shared.playSpringPop(); onPull() }
                }
        )
        .padding(.bottom, 20)
    }
}

// MARK: - 精密实拍质感键井 + 立体哑光键帽（收紧键缝，柔化倒角，消除卡通黑边）

struct TactileKeyStyle: ButtonStyle {
    enum Variant { case silver, orange }

    let compact: Bool
    var cornerRadius: CGFloat? = nil
    var variant: Variant = .silver
    var soundsOnPress = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        let isOrange = (variant == .orange)
        let wellPad: CGFloat = compact ? -1.15 : -1.45
        // 键井固定在面板上，键帽沿机身厚度方向压入。
        let lift: CGFloat = pressed ? 0.18 : (compact ? 0.95 : 1.3)
        let faceX = -lift
        let faceY = lift * 7.5 / 6.5
        let shape = RoundedRectangle(cornerRadius: cornerRadius ?? 999, style: .continuous)
        let wellShape = RoundedRectangle(cornerRadius: cornerRadius.map { $0 + 1.1 } ?? 999, style: .continuous)
        let chamferShape = RoundedRectangle(cornerRadius: cornerRadius.map { $0 + 1.7 } ?? 999, style: .continuous)

        configuration.label
            .opacity(isEnabled ? 1 : 0.44)
            .offset(x: faceX, y: faceY)
            .background {
                ZStack {
                    chamferShape
                        .fill(LinearGradient(colors: [Color(hex: 0x7A808B).opacity(0.55), Color(hex: 0xF1F4F8).opacity(0.85)], startPoint: .topTrailing, endPoint: .bottomLeading))
                        .padding(wellPad - 0.7)

                    wellShape
                        .fill(ToasterMetalPalette.wellBlack.opacity(0.72))
                        .padding(wellPad)

                    shape
                        .fill(LinearGradient(
                            colors: isOrange
                                ? [ToasterMetalPalette.orangeSideWall, Color(hex: 0x701C04)]
                                : [ToasterMetalPalette.keySideWall, Color(hex: 0x5B606A)],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        ))
                        .shadow(color: .black.opacity(pressed ? 0.12 : 0.30), radius: pressed ? 0.4 : 1.6, x: pressed ? -0.3 : -1.2, y: pressed ? 0.3 : 1.4)

                    shape
                        .fill(LinearGradient(
                            colors: isOrange
                                ? [ToasterMetalPalette.orangeFaceTop, ToasterMetalPalette.orangeFaceBottom]
                                : [ToasterMetalPalette.keyFaceTop, ToasterMetalPalette.keyFaceBottom],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        ))
                        .overlay(
                            shape.inset(by: 0.35).strokeBorder(
                                LinearGradient(
                                    colors: isOrange
                                        ? [.white.opacity(0.42), .white.opacity(0.06), Color(hex: 0x6E1B03).opacity(0.35)]
                                        : [.white.opacity(0.92), .white.opacity(0.16), Color(hex: 0x7D828D).opacity(0.42)],
                                    startPoint: .topTrailing,
                                    endPoint: .bottomLeading
                                ),
                                lineWidth: 0.75
                            )
                        )
                        .shadow(color: .black.opacity(pressed ? 0.09 : 0.24), radius: 0.85, x: faceX * 0.55, y: faceY * 0.55)
                        .offset(x: faceX, y: faceY)
                }
            }
            .animation(reduceMotion ? nil : (pressed ? .easeOut(duration: 0.045) : .spring(response: 0.15, dampingFraction: 0.82)), value: pressed)
            .background(HardwareDragBlocker())
            .contentShape(shape)
            .onChange(of: pressed) { down in
                if down && soundsOnPress { CardToasterSound.shared.playKeyDown() }
            }
    }
}

struct BraunVentGrid: View {
    var body: some View {
        Canvas { ctx, _ in
            for r in 0..<3 {
                for c in 0..<9 {
                    let x = CGFloat(c) * 4.9 + 1, y = CGFloat(r) * 4.9 + 1
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 0.4, y: y + 0.5, width: 1.9, height: 1.9)), with: .color(.white.opacity(0.60)))
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.9, height: 1.9)), with: .color(Color(hex: 0x1A1D23).opacity(0.84)))
                }
            }
        }
    }
}

struct HardwareDockShareKey: View {
    let icon: String
    let help: String
    let share: (NSView) -> Void
    @State private var anchorView: NSView?

    var body: some View {
        Button { if let anchorView { share(anchorView) } } label: {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(ToasterMetalPalette.inkDark).frame(width: 28, height: 28)
        }
        .buttonStyle(TactileKeyStyle(compact: false, cornerRadius: 8))
        .background(AnchorViewResolver(anchor: $anchorView))
        .accessibilityLabel(help)
        .help(help)
    }
}

struct AnchorViewResolver: NSViewRepresentable {
    @Binding var anchor: NSView?
    func makeNSView(context: Context) -> NSView { let v = NSView(); DispatchQueue.main.async { anchor = v }; return v }
    func updateNSView(_ nsView: NSView, context: Context) { if anchor !== nsView { DispatchQueue.main.async { anchor = nsView } } }
}

struct HardwareDragBlocker: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NonDraggableView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
    private final class NonDraggableView: NSView { override var mouseDownCanMoveWindow: Bool { false } }
}

// MARK: - 极薄实拍级 CNC 喷砂铝合金小盒子（物理法线连续圆角侧壁过渡，无垂直色阶断层）

struct ToasterChassisBackdrop: View, Equatable {
    let frontWidth: CGFloat
    let frontHeight: CGFloat
    let depthX: CGFloat
    let depthY: CGFloat
    let slotWidth: CGFloat

    private var totalWidth: CGFloat { frontWidth + depthX }
    private var totalHeight: CGFloat { frontHeight + depthY }

    var body: some View {
        let hull = ExtrudedBoxHull(dx: depthX, dy: depthY, cornerRadius: 19)

        ZStack(alignment: .topLeading) {
            // 1. 柔和左下偏移桌面接触投影
            RoundedRectangle(cornerRadius: 19, style: .continuous)
                .fill(.black.opacity(0.24))
                .frame(width: frontWidth, height: 14)
                .blur(radius: 11)
                .offset(x: -7, y: totalHeight - 7)
                .allowsHitTesting(false)

            HStack { rubberFoot; Spacer(); rubberFoot }
                .frame(width: frontWidth - 56)
                .offset(x: 28, y: totalHeight - 2.2)

            // 2. 连续物理受光的 3D 喷砂铝合金盒体
            //    从明亮顶面平滑绕过右上圆角滚落进沉稳的右侧金属壁，底部自然压暗并带一丝桌面回光
            hull
                .fill(LinearGradient(stops: [
                    .init(color: Color(hex: 0xEEEFF3), location: 0.0),
                    .init(color: Color(hex: 0xDBDDE3), location: 0.16),
                    .init(color: Color(hex: 0xB8BDC6), location: 0.42),
                    .init(color: Color(hex: 0x9096A1), location: 0.70),
                    .init(color: Color(hex: 0x6C727D), location: 0.90),
                    .init(color: Color(hex: 0x7A808B), location: 1.0) // 极底缘微弱桌面反射回光
                ], startPoint: .top, endPoint: .bottom))
                // 顶部横向微光扫过（右上略亮于左上，符合右上主光）
                .overlay(
                    LinearGradient(stops: [
                        .init(color: .black.opacity(0.05), location: 0.0),
                        .init(color: .clear, location: 0.35),
                        .init(color: .white.opacity(0.14), location: 0.85),
                        .init(color: .black.opacity(0.08), location: 1.0)
                    ], startPoint: .leading, endPoint: .trailing)
                    .clipShape(hull)
                )
                // 右上圆角丝滑弧面高光（模拟 CNC 抛光倒角在圆弧转角处的连续反射）
                .overlay(
                    RadialGradient(
                        stops: [
                            .init(color: .white.opacity(0.42), location: 0.0),
                            .init(color: .white.opacity(0.14), location: 0.42),
                            .init(color: .clear, location: 1.0)
                        ],
                        center: UnitPoint(x: 0.97, y: 0.10),
                        startRadius: 1,
                        endRadius: 36
                    )
                    .clipShape(hull)
                )
                // 右下圆弧处柔和的圆柱底影过渡
                .overlay(
                    RadialGradient(
                        stops: [
                            .init(color: Color(hex: 0x1A1D24).opacity(0.32), location: 0.0),
                            .init(color: .clear, location: 1.0)
                        ],
                        center: UnitPoint(x: 0.97, y: 0.92),
                        startRadius: 1,
                        endRadius: 34
                    )
                    .clipShape(hull)
                )
                // 细腻 220# 喷砂阳极氧化铝微粒
                .overlay(
                    Image(nsImage: BeadBlastedAluminumGrain.image)
                        .resizable(resizingMode: .tile)
                        .blendMode(.overlay)
                        .opacity(0.18)
                        .clipShape(hull)
                )
                // 极细外轮廓柔和倒角反光（右侧外缘保留柔和微亮金属反光边，贴近实拍铝壳边缘）
                .overlay(
                    hull.stroke(
                        LinearGradient(colors: [.white.opacity(0.76), .white.opacity(0.28), Color(hex: 0x4C525C).opacity(0.62)], startPoint: .topTrailing, endPoint: .bottomLeading),
                        lineWidth: 0.8
                    )
                )
                .shadow(color: .black.opacity(0.20), radius: 3.5, x: -2.5, y: 3)
                .shadow(color: .black.opacity(0.16), radius: 18, x: -7, y: 10)

            // 3. 贴合在极薄顶面正中的精密狭缝出卡口
            ZStack {
                Capsule(style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x676D78).opacity(0.75), Color(hex: 0xF5F7FA).opacity(0.95)], startPoint: .topTrailing, endPoint: .bottomLeading))
                    .frame(width: slotWidth + 2.4, height: 4.3)
                Capsule(style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x060709), Color(hex: 0x1A1D24)], startPoint: .top, endPoint: .bottom))
                    .frame(width: slotWidth, height: 2.8)
            }
            .frame(width: frontWidth, height: depthY, alignment: .center)
            .offset(x: depthX * 0.52, y: 0.3)
        }
        .frame(width: totalWidth, height: totalHeight, alignment: .topLeading)
        .padding(.horizontal, 52).padding(.top, 34).padding(.bottom, 56)
        .drawingGroup()
        .padding(.horizontal, -52).padding(.top, -34).padding(.bottom, -56)
    }

    private var rubberFoot: some View {
        Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0x1E2024), Color(hex: 0x0A0B0D)], startPoint: .top, endPoint: .bottom))
            .frame(width: 22, height: 3.8).shadow(color: .black.opacity(0.35), radius: 1.8, x: -0.8, y: 1)
    }
}

// MARK: - 正面喷砂铝面板（丝滑连续圆角倒角，消除硬白边断层）

struct ToasterFrontFaceBackdrop: View, Equatable {
    let frontWidth: CGFloat
    let frontHeight: CGFloat

    var body: some View {
        let outer = RoundedRectangle(cornerRadius: 19, style: .continuous)
        let inner = RoundedRectangle(cornerRadius: 17.6, style: .continuous)

        ZStack(alignment: .bottomLeading) {
            // 1. 柔和 1.4pt 连续 CNC 倒角环（与右侧壁自然衔接，不再出现生硬白条）
            outer
                .fill(LinearGradient(stops: [
                    .init(color: Color(hex: 0xEBEEF2), location: 0.0),
                    .init(color: Color(hex: 0xD4D8DF), location: 0.36),
                    .init(color: Color(hex: 0xAEB3BC), location: 0.72),
                    .init(color: Color(hex: 0x858A94), location: 1.0)
                ], startPoint: .topTrailing, endPoint: .bottomLeading))

            // 2. 正面喷砂阳极氧化铝主平面
            inner
                .fill(LinearGradient(stops: [
                    .init(color: ToasterMetalPalette.frontLit, location: 0),
                    .init(color: ToasterMetalPalette.frontMid, location: 0.50),
                    .init(color: ToasterMetalPalette.frontDeep, location: 1)
                ], startPoint: .topTrailing, endPoint: .bottomLeading))
                .overlay(
                    Image(nsImage: BeadBlastedAluminumGrain.image)
                        .resizable(resizingMode: .tile)
                        .blendMode(.overlay)
                        .opacity(0.18)
                        .clipShape(inner)
                )
                .overlay(
                    inner.fill(LinearGradient(stops: [
                        .init(color: .white.opacity(0.14), location: 0),
                        .init(color: .clear, location: 0.48),
                        .init(color: .black.opacity(0.08), location: 1)
                    ], startPoint: .topTrailing, endPoint: .bottomLeading))
                )
                .overlay(
                    inner.strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.38), .clear, .black.opacity(0.10)], startPoint: .topTrailing, endPoint: .bottomLeading),
                        lineWidth: 0.55
                    )
                )
                .padding(1.4)

            VStack(alignment: .leading, spacing: 6) {
                BraunVentGrid().frame(width: 46, height: 14)
                Text("DELIGHT · 01")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(ToasterMetalPalette.inkDark.opacity(0.72))
            }.padding(.leading, 16).padding(.bottom, 13)
        }
        .frame(width: frontWidth, height: frontHeight)
        .drawingGroup()
    }
}

struct SoundToggleMicroKey: View {
    @ObservedObject private var sound = CardToasterSound.shared
    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            sound.toggleMuted()
        } label: {
            Image(systemName: sound.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(sound.muted ? ToasterMetalPalette.inkMuted : ToasterMetalPalette.inkDark)
                .frame(width: 22, height: 22)
        }
        .buttonStyle(TactileKeyStyle(compact: true, cornerRadius: 5.5, soundsOnPress: false))
        .accessibilityLabel(sound.muted ? L("开启机械音效") : L("关闭机械音效"))
        .help(sound.muted ? L("开启机械音效") : L("关闭机械音效"))
    }
}

struct AspectRatioMicroKey: View {
    @ObservedObject private var languageStore = AppLanguageStore.shared
    @ObservedObject private var exportPrefs = CardExportPreferences.shared

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            exportPrefs.aspectRatio = exportPrefs.aspectRatio.next
            if exportPrefs.aspectRatio != .auto {
                exportPrefs.splitLongCard = true
            }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "aspectratio")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(exportPrefs.aspectRatio == .auto ? Color(hex: 0x525862) : ToasterMetalPalette.orangeFaceBottom)
                Text(exportPrefs.aspectRatio.shortHardwareLabel(for: languageStore.effective))
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(ToasterMetalPalette.inkDark)
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
        }
        .buttonStyle(TactileKeyStyle(compact: true, cornerRadius: 5.5))
        .help(LF("导出画幅：%@（点击切换）", exportPrefs.aspectRatio.label))
        .accessibilityLabel(LF("导出画幅：%@", exportPrefs.aspectRatio.label))
    }
}

// MARK: - 深凹 CNC 切口纯黑 OLED 计数窗（柔和金属坡口 + 纯黑玻璃）

struct RecessedLEDCounterView: View, Equatable {
    let count: Int
    let ledPulse: Bool

    var body: some View {
        let lens = RoundedRectangle(cornerRadius: 6.5, style: .continuous)
        let innerWall = RoundedRectangle(cornerRadius: 7.5, style: .continuous)
        let outerChamfer = RoundedRectangle(cornerRadius: 8.6, style: .continuous)

        ZStack {
            Text("888")
                .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .tracking(1.8)
                .foregroundStyle(Color(hex: 0xFF7B29).opacity(0.11))
            Text(String(format: "%03d", count))
                .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .tracking(1.8)
                .foregroundStyle(ledPulse ? Color(hex: 0xFFD492) : Color(hex: 0xFF9342))
                .shadow(color: Color(hex: 0xFF6B1A).opacity(ledPulse ? 1 : 0.78), radius: ledPulse ? 5.5 : 2.8)
                .scaleEffect(ledPulse ? 1.06 : 1)
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(lens.fill(Color(hex: 0x07080A)))
        .overlay(
            lens.fill(LinearGradient(stops: [
                .init(color: .white.opacity(0.08), location: 0),
                .init(color: .clear, location: 0.40)
            ], startPoint: .topTrailing, endPoint: .bottomLeading))
        )
        .overlay(
            lens.strokeBorder(LinearGradient(colors: [.black.opacity(0.92), .black.opacity(0.40), .white.opacity(0.08)], startPoint: .topTrailing, endPoint: .bottomLeading), lineWidth: 1.3)
        )
        .padding(1.1)
        .background(innerWall.fill(Color(hex: 0x23262E)))
        .padding(1.1)
        .background(
            outerChamfer.fill(LinearGradient(colors: [Color(hex: 0x6A707A), Color(hex: 0xEEF1F6)], startPoint: .topTrailing, endPoint: .bottomLeading))
        )
    }
}
