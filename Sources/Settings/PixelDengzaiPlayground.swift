import SwiftUI

/// 陪伴栏布局预览底部的像素灯仔小舞台：无脚台灯本体由一根像素电源线拴在左侧插座上，
/// 像小台灯一样蹦跳来回移动、眨眼张望、开心跳起冒星星；仅在视图可见时运行，离开自动停止。
struct PixelDengzaiPlaygroundView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var visibility = WindowVisibilityState()

    @State private var xFraction: CGFloat = 0.28
    @State private var facingRight = true
    @State private var isBlinking = false
    @State private var jumpOffset: CGFloat = 0
    @State private var hopTilt: Double = 0
    @State private var squashX: CGFloat = 1
    @State private var squashY: CGFloat = 1
    @State private var sparkleOpacity: Double = 0
    @State private var sparkleRise: CGFloat = 0
    @State private var warmGlow = false

    private let spriteSize: CGFloat = 30
    private let outletX: CGFloat = 16
    private let minLampX: CGFloat = 38
    private let rightInset: CGFloat = 24

    var body: some View {
        GeometryReader { geo in
            let maxLampX = max(minLampX, geo.size.width - rightInset - spriteSize)
            let xPos = minLampX + (maxLampX - minLampX) * xFraction
            let floorY = geo.size.height - 6
            let cordStart = CGPoint(x: outletX + 6, y: floorY - 5)
            // 电源线接在台灯底座靠左一侧，随跳跃一起上下起伏
            let cordEnd = CGPoint(x: xPos + 6, y: floorY - 3 + jumpOffset)
            let maxSpan = max(1, maxLampX - minLampX)

            ZStack(alignment: .bottomLeading) {
                // 极淡像素地面点线（单次 Canvas 绘制替代 42 个 SwiftUI 视图）
                Canvas { ctx, size in
                    var dots = Path()
                    var x: CGFloat = 14
                    let y = size.height - 6
                    while x < size.width - 14 {
                        dots.addRect(CGRect(x: x, y: y, width: 2, height: 1))
                        x += 8
                    }
                    ctx.fill(dots, with: .color(Color.black.opacity(0.055)))
                }
                .allowsHitTesting(false)

                // 左侧像素插座 + 动态下垂/拉紧的像素电源线
                PixelPowerCordLayer(
                    outletOrigin: CGPoint(x: outletX, y: floorY - 9),
                    start: cordStart,
                    end: cordEnd,
                    floorY: floorY,
                    stretchRatio: min(1, max(0, (xPos - minLampX) / maxSpan))
                )

                // 像素灯仔本体 + 底座投影 + 开心小星星
                ZStack(alignment: .bottom) {
                    // 暖光晕
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [Color(hex: 0xFFD966).opacity(warmGlow ? 0.44 : 0.14), .clear],
                                center: .center,
                                startRadius: 1,
                                endRadius: 18
                            )
                        )
                        .frame(width: 34, height: 12)
                        .offset(y: -2)

                    // 底座像素投影（跳起时变小变淡）
                    Ellipse()
                        .fill(Color.black.opacity(jumpOffset < -2 ? 0.08 : 0.14))
                        .frame(width: jumpOffset < -2 ? 12 : 20, height: 4)
                        .offset(y: -3)

                    // 像素小星星（开心蹦跳时冒出）
                    if sparkleOpacity > 0.01 {
                        PixelSparklesView()
                            .frame(width: 38, height: 16)
                            .opacity(sparkleOpacity)
                            .offset(y: -spriteSize - 2 - sparkleRise)
                    }

                    PixelDengzaiSprite(
                        facingRight: facingRight,
                        blinking: isBlinking,
                        warmGlow: warmGlow
                    )
                    .frame(width: spriteSize, height: spriteSize)
                    .scaleEffect(x: squashX, y: squashY, anchor: .bottom)
                    .rotationEffect(.degrees(hopTilt), anchor: .bottom)
                    .offset(y: -4 + jumpOffset)
                }
                .offset(x: xPos)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .frame(height: 40)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .background(WindowVisibilityReader(state: visibility).allowsHitTesting(false))
        .onDisappear { visibility.setVisible(false) }
        .task(id: reduceMotion || !visibility.visible) {
            guard !reduceMotion, visibility.visible else {
                xFraction = 0.68
                facingRight = false
                jumpOffset = 0
                hopTilt = 0
                squashX = 1
                squashY = 1
                sparkleOpacity = 0
                return
            }
            await runBehaviorLoop()
        }
    }

    @MainActor
    private func runBehaviorLoop() async {
        try? await Task.sleep(nanoseconds: 700_000_000)

        while !Task.isCancelled {
            let roll = Int.random(in: 0..<100)
            if roll < 54 {
                let target = pickNextDestination(from: xFraction)
                await hop(to: target)
            } else if roll < 76 {
                await blinkOnce()
                try? await Task.sleep(nanoseconds: UInt64.random(in: 500_000_000...1_150_000_000))
                if Bool.random() {
                    facingRight.toggle()
                    try? await Task.sleep(nanoseconds: UInt64.random(in: 450_000_000...900_000_000))
                }
            } else if roll < 92 {
                await happyHop()
            } else {
                withAnimation(.easeInOut(duration: 0.45)) { warmGlow = true }
                try? await Task.sleep(nanoseconds: 1_150_000_000)
                await blinkOnce()
                try? await Task.sleep(nanoseconds: 700_000_000)
                withAnimation(.easeInOut(duration: 0.45)) { warmGlow = false }
            }

            guard !Task.isCancelled else { break }
            try? await Task.sleep(nanoseconds: UInt64.random(in: 450_000_000...1_350_000_000))
        }
    }

    private func pickNextDestination(from current: CGFloat) -> CGFloat {
        for _ in 0..<6 {
            let candidate = CGFloat.random(in: 0.04...0.92)
            if abs(candidate - current) >= 0.15 {
                return candidate
            }
        }
        return current > 0.5 ? 0.14 : 0.82
    }

    /// 像台灯一样一蹦一跳地移动，带轻微起跳压缩与前倾
    @MainActor
    private func hop(to target: CGFloat) async {
        let distance = target - xFraction
        guard abs(distance) > 0.02 else { return }
        let goingRight = distance > 0
        facingRight = goingRight

        let hops = max(2, min(9, Int((abs(distance) * 12).rounded())))
        let stepDelta = distance / CGFloat(hops)

        for _ in 0..<hops {
            guard !Task.isCancelled else { break }
            // 起跳前轻微蓄力压扁
            withAnimation(.easeOut(duration: 0.07)) {
                squashX = 1.08
                squashY = 0.90
            }
            try? await Task.sleep(nanoseconds: 70_000_000)
            guard !Task.isCancelled else { break }

            // 腾空前移
            withAnimation(.easeOut(duration: 0.13)) {
                xFraction = min(0.95, max(0.02, xFraction + stepDelta * 0.55))
                jumpOffset = -5.5
                hopTilt = goingRight ? 6 : -6
                squashX = 0.94
                squashY = 1.07
            }
            try? await Task.sleep(nanoseconds: 130_000_000)
            guard !Task.isCancelled else { break }

            // 落地回弹
            withAnimation(.easeIn(duration: 0.12)) {
                xFraction = min(0.95, max(0.02, xFraction + stepDelta * 0.45))
                jumpOffset = 0
                hopTilt = 0
                squashX = 1.06
                squashY = 0.94
            }
            try? await Task.sleep(nanoseconds: 110_000_000)
            guard !Task.isCancelled else { break }

            withAnimation(.easeOut(duration: 0.08)) {
                squashX = 1
                squashY = 1
            }
            try? await Task.sleep(nanoseconds: 75_000_000)
        }
        withAnimation(.easeOut(duration: 0.10)) {
            jumpOffset = 0
            hopTilt = 0
            squashX = 1
            squashY = 1
        }
    }

    @MainActor
    private func blinkOnce() async {
        isBlinking = true
        try? await Task.sleep(nanoseconds: 130_000_000)
        guard !Task.isCancelled else { return }
        isBlinking = false
    }

    @MainActor
    private func happyHop() async {
        withAnimation(.easeOut(duration: 0.08)) {
            squashX = 1.10
            squashY = 0.88
        }
        try? await Task.sleep(nanoseconds: 80_000_000)
        guard !Task.isCancelled else { return }

        withAnimation(.easeOut(duration: 0.16)) {
            jumpOffset = -8.5
            squashX = 0.93
            squashY = 1.08
            warmGlow = true
            sparkleOpacity = 1
            sparkleRise = 0
        }
        try? await Task.sleep(nanoseconds: 165_000_000)
        guard !Task.isCancelled else { return }

        withAnimation(.easeIn(duration: 0.15)) {
            jumpOffset = 0
            squashX = 1.05
            squashY = 0.95
        }
        withAnimation(.easeOut(duration: 0.55)) {
            sparkleRise = 6
            sparkleOpacity = 0
        }
        try? await Task.sleep(nanoseconds: 110_000_000)
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.12)) {
            squashX = 1
            squashY = 1
        }
        try? await Task.sleep(nanoseconds: 300_000_000)
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.3)) {
            warmGlow = false
        }
    }
}

/// 左侧像素插座 + 拴住灯仔底座的像素化电源线（离近时自然垂地，走远时逐渐拉直）
private struct PixelPowerCordLayer: View {
    let outletOrigin: CGPoint
    let start: CGPoint
    let end: CGPoint
    let floorY: CGFloat
    let stretchRatio: CGFloat

    var body: some View {
        Canvas(opaque: false, rendersAsynchronously: false) { ctx, _ in
            let px: CGFloat = 2

            // 1. 左侧迷你像素插座 + 插头
            let box = CGRect(x: outletOrigin.x - 4, y: outletOrigin.y - 1, width: 8, height: 10)
            ctx.fill(Path(box), with: .color(Color(hex: 0xC9CDD5)))
            ctx.fill(Path(CGRect(x: box.minX + 1, y: box.minY + 1, width: 6, height: 8)), with: .color(Color(hex: 0xEBEEF3)))
            // 插头主体
            ctx.fill(Path(CGRect(x: outletOrigin.x + 1, y: outletOrigin.y + 2, width: 5, height: 4)), with: .color(Color(hex: 0x3D4148)))
            ctx.fill(Path(CGRect(x: outletOrigin.x + 2, y: outletOrigin.y + 3, width: 2, height: 1.5)), with: .color(Color(hex: 0x676D78)))

            // 2. 像素悬链线（二次贝塞尔采样并量化到 2pt 像素格）
            let dx = max(1, end.x - start.x)
            // 离插座越近下垂越多，越远越绷直；最低贴在地面上不穿透
            let slack = (1 - stretchRatio * 0.72) * min(11, 3 + dx * 0.08)
            let control = CGPoint(
                x: (start.x + end.x) * 0.5,
                y: min(floorY + 1, max(start.y, end.y) + slack)
            )

            let samples = max(16, Int(dx / 1.5))
            var lastCell: (Int, Int)?
            let cordColor = Color(hex: 0x454A52)
            let cordHighlight = Color(hex: 0x676D78)

            for i in 0...samples {
                let t = CGFloat(i) / CGFloat(samples)
                let mt = 1 - t
                let x = mt * mt * start.x + 2 * mt * t * control.x + t * t * end.x
                let y = min(floorY - 1, mt * mt * start.y + 2 * mt * t * control.y + t * t * end.y)
                let gx = Int((x / px).rounded())
                let gy = Int((y / px).rounded())
                if let last = lastCell, last.0 == gx && last.1 == gy { continue }
                lastCell = (gx, gy)

                let rect = CGRect(x: CGFloat(gx) * px, y: CGFloat(gy) * px, width: px, height: px)
                ctx.fill(Path(rect), with: .color(cordColor))
                // 顶部加 1px 极细高光增强电线立体感
                ctx.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: px, height: 0.7)), with: .color(cordHighlight.opacity(0.45)))
            }
        }
    }
}

/// 16×16 纯粹像素台灯（无脚，还原 pixel.png：暖黄灯罩 + 高光大眼 + 腮红 + 橄榄绿底座与开关）
private struct PixelDengzaiSprite: View {
    let facingRight: Bool
    let blinking: Bool
    let warmGlow: Bool

    private static let palette: [Character: Color] = [
        "O": Color(hex: 0x8F4D12), // 灯罩深琥珀描边
        "H": Color(hex: 0xFFF3B0), // 灯罩高光 / 底部发光
        "Y": Color(hex: 0xFFD25A), // 灯罩主暖黄
        "S": Color(hex: 0xEE9D2B), // 灯罩阴影橙黄
        "E": Color(hex: 0x221712), // 眼睛深黑棕
        "W": Color(hex: 0xFFFFFF), // 眼神高光
        "C": Color(hex: 0xF08774), // 腮红
        "D": Color(hex: 0x3D5229), // 底座深绿描边
        "G": Color(hex: 0x7A9351), // 底座主橄榄绿
        "L": Color(hex: 0xACC378), // 底座高光浅绿
        "K": Color(hex: 0xC6D98E), // 底座中间小开关
    ]

    private var grid: [String] {
        let eyeRow1 = blinking ? "..OYYYYYYYYYYO.." : "..OYWEYYYYWEYO.."
        let eyeRow2 = "..OYEEYYYYEEYO.."
        let glowRow = warmGlow ? "..OHHHHHHHHHHO.." : "..OYYHHHHHHYYO.."
        return [
            ".....OOOOOO.....",
            "....OOHYYYOO....",
            "...OOHYYYYYSO...",
            "...OHYYYYYYSO...",
            "..OYYYYYYYYYSO..",
            "..OYYYYYYYYYSO..",
            eyeRow1,
            eyeRow2,
            ".OYCYYYYYYYYCYO.",
            ".OYYYYYYYYYYYSO.",
            glowRow,
            "......DGGD......",
            "....DDLGGLDD....",
            "...DLGGGGGGGD...",
            "...DGGDKKDGGD...",
            "....DDDDDDDD....",
        ]
    }

    var body: some View {
        Canvas(opaque: false, rendersAsynchronously: false) { ctx, size in
            let rows = grid
            let cols = 16
            let cellW = size.width / CGFloat(cols)
            let cellH = size.height / CGFloat(rows.count)
            for (r, line) in rows.enumerated() {
                for (c, ch) in line.enumerated() where ch != "." {
                    guard let color = Self.palette[ch] else { continue }
                    let drawCol = facingRight ? c : (cols - 1 - c)
                    let rect = CGRect(
                        x: (CGFloat(drawCol) * cellW).rounded(.down),
                        y: (CGFloat(r) * cellH).rounded(.down),
                        width: ceil(cellW),
                        height: ceil(cellH)
                    )
                    ctx.fill(Path(rect), with: .color(color))
                }
            }
        }
    }
}

/// 像素十字小星星
private struct PixelSparklesView: View {
    var body: some View {
        Canvas { ctx, size in
            let gold = Color(hex: 0xF5B82E)
            let cream = Color(hex: 0xFFF4B8)
            func drawStar(cx: CGFloat, cy: CGFloat, unit: CGFloat) {
                let rects = [
                    CGRect(x: cx, y: cy - unit, width: unit, height: unit * 3),
                    CGRect(x: cx - unit, y: cy, width: unit * 3, height: unit),
                ]
                for r in rects { ctx.fill(Path(r), with: .color(gold)) }
                ctx.fill(Path(CGRect(x: cx, y: cy, width: unit, height: unit)), with: .color(cream))
            }
            drawStar(cx: 6, cy: 6, unit: 2)
            drawStar(cx: size.width - 10, cy: 4, unit: 1.5)
        }
    }
}
