import SwiftUI
import AppKit
import UniformTypeIdentifiers

private let bodyFontSize: CGFloat = 16
/// 固定行高（min=max）；字形与光标在行内垂直居中，见 PaperLayoutDelegate。
private let bodyFixedLineHeight: CGFloat = 25
private let bodyTopInset: CGFloat = 2
private let titlebarHeight: CGFloat = 40
private let titlebarSideInset: CGFloat = 18
private let titlebarIconSize: CGFloat = 12
private let titlebarHit: CGFloat = 22
private let contentSideInset: CGFloat = 20

/// Arc 四种材质：颗粒 / 细沙 / 牛仔斜纹 / 花呢交错。
struct PaperTexture: View, Equatable {
    var material: ThemeMaterial = .grain
    var intensity: Double = 0.7
    /// 0...23，拖主题色时按桶跳变，避免纸纹每帧重绘
    var tintHueBucket: Int = 6
    /// 画布尺寸按 canvasStep 向上取整：拖动窗口大小时只在跨档时重画，而不是每帧重撒上万个点
    var canvasSize: CGSize = .zero

    static let canvasStep: CGFloat = 192
    static func canvasSize(for size: CGSize) -> CGSize {
        CGSize(
            width: max(1, (size.width / canvasStep).rounded(.up)) * canvasStep,
            height: max(1, (size.height / canvasStep).rounded(.up)) * canvasStep
        )
    }

    static func == (lhs: PaperTexture, rhs: PaperTexture) -> Bool {
        lhs.material == rhs.material
            && Int((lhs.intensity * 20).rounded()) == Int((rhs.intensity * 20).rounded())
            && lhs.tintHueBucket == rhs.tintHueBucket
            && lhs.canvasSize == rhs.canvasSize
    }

    private var tint: Color {
        Color(hue: Double(tintHueBucket) / 24, saturation: 0.22, brightness: 0.48)
    }

    /// 拨盘 0...1 → 可见强度：0% 仍有淡纹理，50% 已清楚，100% 最重。
    private var visualStrength: Double {
        let t = max(0, min(1, intensity))
        return 0.36 + pow(t, 0.72) * 0.64
    }

    var body: some View {
        let strength = visualStrength
        let tintColor = tint
        Canvas { context, size in
            var seed: UInt64 = 71429
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
            }
            switch material {
            case .grain:
                drawGrain(context: context, size: size, strength: strength, tint: tintColor, random: random)
            case .sand:
                drawSand(context: context, size: size, strength: strength, tint: tintColor, random: random)
            case .denim:
                drawDenim(context: context, size: size, strength: strength, tint: tintColor, random: random)
            case .tweed:
                drawTweed(context: context, size: size, strength: strength, tint: tintColor, random: random)
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
        .opacity(0.55 + 0.45 * strength)
        .drawingGroup(opaque: false)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func drawGrain(context: GraphicsContext, size: CGSize, strength: Double, tint: Color, random: () -> CGFloat) {
        // 密度保底，低档不靠「变稀」而是「变淡」
        let count = Int(size.width * size.height / (16 + (1 - strength) * 12))
        for index in 0..<count {
            let x = random() * size.width, y = random() * size.height
            let length = 0.35 + random() * 1.25
            let rect = CGRect(x: x, y: y, width: length, height: 0.35 + random() * 0.7)
            let shade: Color = index % 4 == 0
                ? Color.brown.opacity(0.08 + 0.14 * strength)
                : index % 4 == 1 ? Color.white.opacity(0.22 + 0.32 * strength) : tint.opacity(0.06 + 0.12 * strength)
            context.fill(Path(ellipseIn: rect), with: .color(shade))
        }
    }

    private func drawSand(context: GraphicsContext, size: CGSize, strength: Double, tint: Color, random: () -> CGFloat) {
        let count = Int(size.width * size.height / (20 + (1 - strength) * 16))
        for index in 0..<count {
            let x = random() * size.width, y = random() * size.height
            let r = 0.6 + random() * 1.8
            let rect = CGRect(x: x, y: y, width: r, height: r * (0.55 + random() * 0.7))
            let shade: Color = index % 3 == 0
                ? tint.opacity(0.10 + 0.18 * strength)
                : Color.white.opacity(0.16 + 0.26 * strength)
            context.fill(Path(ellipseIn: rect), with: .color(shade))
        }
    }

    private func drawDenim(context: GraphicsContext, size: CGSize, strength: Double, tint: Color, random: () -> CGFloat) {
        let step: CGFloat = 3.0 + CGFloat(1 - strength) * 0.6
        var y: CGFloat = -size.width
        while y < size.height + size.width {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y + size.width * 0.55))
            context.stroke(path, with: .color(tint.opacity(0.07 + 0.14 * strength)), lineWidth: 0.7)
            y += step
        }
        y = -size.width
        while y < size.height + size.width {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y - size.width * 0.35))
            context.stroke(path, with: .color(Color.white.opacity(0.05 + 0.10 * strength)), lineWidth: 0.55)
            y += step * 1.6
        }
        for _ in 0..<Int(size.width * size.height / 420) {
            let x = random() * size.width, yy = random() * size.height
            context.fill(Path(ellipseIn: CGRect(x: x, y: yy, width: 0.8, height: 0.8)), with: .color(tint.opacity(0.07 + 0.12 * strength)))
        }
    }

    private func drawTweed(context: GraphicsContext, size: CGSize, strength: Double, tint: Color, random: () -> CGFloat) {
        let step: CGFloat = 4.8 + CGFloat(1 - strength) * 1.2
        var x: CGFloat = 0
        while x < size.width {
            var path = Path()
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(path, with: .color(tint.opacity(0.06 + 0.12 * strength)), lineWidth: 0.6)
            x += step
        }
        var y: CGFloat = 0
        while y < size.height {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(path, with: .color(Color.white.opacity(0.05 + 0.10 * strength)), lineWidth: 0.55)
            y += step
        }
        for _ in 0..<Int(size.width * size.height / 300) {
            let px = random() * size.width, py = random() * size.height
            var fleck = Path()
            fleck.move(to: CGPoint(x: px, y: py))
            fleck.addLine(to: CGPoint(x: px + 1.5 + random() * 2, y: py + random() * 1.2 - 0.4))
            context.stroke(fleck, with: .color(indexColor(random: random, tint: tint, strength: strength)), lineWidth: 0.7)
        }
    }

    private func indexColor(random: () -> CGFloat, tint: Color, strength: Double) -> Color {
        random() > 0.5
            ? tint.opacity(0.08 + 0.14 * strength)
            : Color.white.opacity(0.08 + 0.12 * strength)
    }
}

struct TitlebarIcon: View {
    let systemName: String
    var active = false
    var ink: Color = Color(red: 0.30, green: 0.26, blue: 0.20)
    var accent: Color? = nil
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: titlebarIconSize, weight: .medium))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(active ? (accent ?? ink).opacity(0.9) : ink.opacity(0.40))
            .frame(width: titlebarHit, height: titlebarHeight)
            .offset(y: 0.5)
            .contentShape(Rectangle())
    }
}

final class ThemeOrbModel: ObservableObject {
    @Published var open = false
    @Published var hovering = false
    @Published var dragging = false
}

struct ThemeSwatch: View {
    let colors: [Color]
    var selected = false
    var size: CGFloat = 22

    var body: some View {
        Circle()
            .fill(AngularGradient(colors: colors + [colors.first ?? .gray], center: .center, angle: .degrees(-90)))
            .frame(width: size, height: size)
            .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 1.2))
            .shadow(color: (colors.first ?? .black).opacity(0.3), radius: selected ? 4 : 1.5, y: 0.5)
            .padding(3)
            .overlay(
                Circle().strokeBorder(Color.black.opacity(selected ? 0.32 : 0), lineWidth: 1.5)
            )
            .contentShape(Circle())
    }
}

/// 标题栏 Arc 风格主题色球。
struct ThemeOrbButton: View {
    @ObservedObject var theme: ThemeStore
    @StateObject private var model = ThemeOrbModel()

    var body: some View {
        Button { model.open.toggle() } label: {
            ZStack {
                Circle()
                    .fill(
                        AngularGradient(
                            colors: theme.palette.stops + [theme.palette.stops.first ?? theme.palette.accent],
                            center: .center
                        )
                    )
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.white.opacity(0.55), Color.white.opacity(0.05), .clear],
                            center: .topLeading,
                            startRadius: 0,
                            endRadius: 10
                        )
                    )
            }
            .frame(width: 14, height: 14)
            .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 1))
            .shadow(color: theme.palette.accent.opacity(0.35), radius: model.hovering ? 5 : 2, y: 0.5)
            .scaleEffect(model.hovering ? 1.08 : 1)
            .frame(width: titlebarHit, height: titlebarHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { model.hovering = $0 }
        .help("主题色")
        .accessibilityLabel("主题色")
        .popover(isPresented: $model.open, arrowEdge: .bottom) {
            ThemePickerPopover(theme: theme, model: model)
        }
    }
}

/// 预设 → 色场 + 材质拨盘 → 强度；三段左右边缘对齐同一条内容线。
struct ThemePickerPopover: View {
    @ObservedObject var theme: ThemeStore
    @ObservedObject var model: ThemeOrbModel
    private var palette: ThemePalette { theme.palette }
    private static let width: CGFloat = 320
    private static let inset: CGFloat = 16
    private static let columnGap: CGFloat = 14
    private static let dialColumn: CGFloat = 80
    private static let fieldWidth: CGFloat = width - inset * 2 - columnGap - dialColumn
    private static let fieldFooter: CGFloat = 44
    private static let fieldHeight: CGFloat = fieldWidth + fieldFooter - 12

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionLabel("预设", trailing: ThemePresets.all.first { $0.id == theme.presetID }?.name ?? "自定义")
                .padding(.bottom, 6)

            // 1. 预设色样：均分整行，选中描边不会挤到邻居
            HStack(spacing: 0) {
                ForEach(ThemePresets.all) { preset in
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { theme.applyPreset(preset) }
                    } label: {
                        ThemeSwatch(
                            colors: preset.resultColors.map { Color(nsColor: $0) },
                            selected: theme.presetID == preset.id
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .help(preset.name)
                    .accessibilityLabel("预设：\(preset.name)")
                }
            }
            .padding(.horizontal, -3)
            .padding(.bottom, 14)

            // 2. 色场 + 拨盘（拨盘相对上半拖色区垂直居中）
            HStack(alignment: .top, spacing: Self.columnGap) {
                ArcPolarField(theme: theme, model: model, footerHeight: Self.fieldFooter)
                    .frame(width: Self.fieldWidth, height: Self.fieldHeight)

                ArcTextureDial(theme: theme)
                    .frame(width: Self.dialColumn, height: Self.fieldHeight - Self.fieldFooter)
            }
            .padding(.bottom, 16)

            // 3. 强度
            VStack(alignment: .leading, spacing: 8) {
                sectionLabel("强度", trailing: "\(Int((theme.intensity * 100).rounded()))%")
                ArcIntensityBar(
                    value: Binding(
                        get: { theme.intensity },
                        set: { theme.setIntensity($0) }
                    ),
                    colors: theme.colors.map { Color(nsColor: $0) },
                    tint: palette.accent,
                    onDragStart: { theme.beginLiveEdit() },
                    onDragEnd: { theme.endLiveEdit() }
                )
                .frame(height: 18)
            }
        }
        .padding(.horizontal, Self.inset)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .frame(width: Self.width)
        .background(palette.paper)
        .modifier(PopoverPaper(color: palette.paper))
    }

    private func sectionLabel(_ title: String, trailing: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.ink.opacity(0.55))
            Spacer(minLength: 0)
            Text(trailing)
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(palette.muted)
        }
    }
}

/// 让 popover 箭头也用纸色，不露出系统灰底。
private struct PopoverPaper: ViewModifier {
    var color: Color
    func body(content: Content) -> some View {
        if #available(macOS 13.3, *) {
            content.presentationBackground(color)
        } else {
            content
        }
    }
}

/// 色场专用材质预览：四种模式视觉差拉大，便于拨盘切换时一眼看出变化。
struct FieldMaterialPreview: View, Equatable {
    var material: ThemeMaterial
    var intensity: Double
    var tint: Color
    var ink: Color
    var bold: Bool = false
    /// 与 tint 对应的色相桶；拖色时按桶比较，纹理不必每帧重画几千个点
    var tintKey: Int = 0

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.material == rhs.material && lhs.bold == rhs.bold && lhs.tintKey == rhs.tintKey
            && Int((lhs.intensity * 20).rounded()) == Int((rhs.intensity * 20).rounded())
    }

    var body: some View {
        // 与主界面纸纹同一套保底曲线，预览区低档也看得清
        let t = max(0, min(1, intensity))
        let strength = (0.4 + pow(t, 0.72) * 0.6) * (bold ? 1.25 : 1)
        Canvas { context, size in
            switch material {
            case .grain:
                drawGrain(context: context, size: size, strength: strength)
            case .sand:
                drawSand(context: context, size: size, strength: strength)
            case .denim:
                drawDenim(context: context, size: size, strength: strength)
            case .tweed:
                drawTweed(context: context, size: size, strength: strength)
            }
        }
        .drawingGroup(opaque: false)
        .allowsHitTesting(false)
    }

    private func drawGrain(context: GraphicsContext, size: CGSize, strength: Double) {
        var seed: UInt64 = 0xA11CE
        func rnd() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1
            return CGFloat(seed % 10_000) / 10_000
        }
        let count = Int(size.width * size.height / (bold ? 14 : 22))
        for i in 0..<count {
            let x = rnd() * size.width, y = rnd() * size.height
            let w = (bold ? 1.1 : 0.7) + rnd() * (bold ? 1.8 : 1.1)
            let shade: Color = i % 3 == 0 ? ink.opacity(0.22 * strength) : tint.opacity(0.16 * strength)
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: w * 0.7)), with: .color(shade))
        }
    }

    private func drawSand(context: GraphicsContext, size: CGSize, strength: Double) {
        var seed: UInt64 = 0x5A17D
        func rnd() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1
            return CGFloat(seed % 10_000) / 10_000
        }
        let count = Int(size.width * size.height / (bold ? 18 : 28))
        for i in 0..<count {
            let x = rnd() * size.width, y = rnd() * size.height
            let r = (bold ? 1.6 : 1.0) + rnd() * (bold ? 2.4 : 1.6)
            let shade: Color = i % 2 == 0 ? tint.opacity(0.28 * strength) : Color.white.opacity(0.45 * strength)
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r * (0.6 + rnd() * 0.5))), with: .color(shade))
        }
    }

    private func drawDenim(context: GraphicsContext, size: CGSize, strength: Double) {
        let step: CGFloat = bold ? 4.2 : 5.2
        var y: CGFloat = -size.width
        while y < size.height + size.width {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y + size.width * 0.55))
            context.stroke(path, with: .color(tint.opacity(0.28 * strength)), lineWidth: bold ? 1.05 : 0.75)
            y += step
        }
        y = -size.width
        while y < size.height + size.width {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y - size.width * 0.35))
            context.stroke(path, with: .color(ink.opacity(0.12 * strength)), lineWidth: bold ? 0.8 : 0.55)
            y += step * 1.55
        }
    }

    private func drawTweed(context: GraphicsContext, size: CGSize, strength: Double) {
        let step: CGFloat = bold ? 5.2 : 6.2
        var x: CGFloat = 0
        while x < size.width {
            var path = Path()
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(path, with: .color(tint.opacity(0.26 * strength)), lineWidth: bold ? 0.95 : 0.7)
            x += step
        }
        var y: CGFloat = 0
        while y < size.height {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(path, with: .color(ink.opacity(0.14 * strength)), lineWidth: bold ? 0.85 : 0.6)
            y += step
        }
        var seed: UInt64 = 0x7EED
        func rnd() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1
            return CGFloat(seed % 10_000) / 10_000
        }
        for _ in 0..<Int(size.width * size.height / (bold ? 120 : 180)) {
            let px = rnd() * size.width, py = rnd() * size.height
            var fleck = Path()
            fleck.move(to: CGPoint(x: px, y: py))
            fleck.addLine(to: CGPoint(x: px + 2 + rnd() * 2.5, y: py + rnd() * 1.4 - 0.5))
            context.stroke(fleck, with: .color(tint.opacity(0.34 * strength)), lineWidth: 0.9)
        }
    }
}

/// 色场上半拖色 + 材质纹理；底栏 − · 色点 · +。
struct ArcPolarField: View {
    @ObservedObject var theme: ThemeStore
    @ObservedObject var model: ThemeOrbModel
    var footerHeight: CGFloat = 44

    var body: some View {
        let palette = theme.palette
        VStack(spacing: 0) {
            GeometryReader { geo in
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                let maxR = min(center.x, center.y) - 12

                ZStack {
                    Color.white.opacity(0.82)

                    // 色相盘：角度 = 色相，半径 = 明度（与 ThemeStore.buildColors 一致），拖之前就知道往哪走
                    Circle()
                        .fill(AngularGradient(colors: Self.hueRing, center: .center))
                        .overlay(
                            Circle().fill(RadialGradient(
                                colors: [Color.black.opacity(0.55), Color.black.opacity(0.12), .clear],
                                center: .center, startRadius: 0, endRadius: maxR
                            ))
                        )
                        .frame(width: maxR * 2, height: maxR * 2)
                        .opacity(0.32)
                        .position(center)
                        .allowsHitTesting(false)

                    FieldMaterialPreview(
                        material: theme.material,
                        intensity: max(0.55, theme.grain),
                        tint: palette.accent,
                        ink: palette.ink,
                        tintKey: theme.textureHueBucket
                    )
                    .equatable()
                    .opacity(0.5)
                    .allowsHitTesting(false)

                    Circle()
                        .stroke(palette.ink.opacity(0.07), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                        .frame(width: maxR * 2, height: maxR * 2)
                        .position(center)
                        .allowsHitTesting(false)

                    Circle()
                        .fill(Color(nsColor: theme.seed).opacity(0.22))
                        .frame(width: maxR * 0.8, height: maxR * 0.8)
                        .blur(radius: 12)
                        .position(primaryPoint(center: center, maxR: maxR))
                        .allowsHitTesting(false)

                    ForEach(Array(handles(center: center, maxR: maxR).enumerated()), id: \.offset) { _, item in
                        ZStack {
                            Circle()
                                .fill(Color(nsColor: item.color).opacity(0.42))
                                .blur(radius: item.isPrimary ? 9 : 5)
                                .frame(width: item.isPrimary ? 34 : 22, height: item.isPrimary ? 34 : 22)
                            Circle()
                                .fill(Color(nsColor: item.color))
                                .frame(width: item.isPrimary ? 20 : 13, height: item.isPrimary ? 20 : 13)
                                .overlay(Circle().stroke(Color.white.opacity(0.95), lineWidth: item.isPrimary ? 2.4 : 1.7))
                                .shadow(color: Color(nsColor: item.color).opacity(0.5), radius: item.isPrimary ? 7 : 3.5, y: 1)
                        }
                        .position(item.point)
                        .allowsHitTesting(false)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if !model.dragging {
                                model.dragging = true
                                theme.beginLiveEdit()
                            }
                            let dx = value.location.x - center.x
                            let dy = value.location.y - center.y
                            let dist = min(Double(maxR), max(0, Double(sqrt(dx * dx + dy * dy))))
                            theme.setFromPolar(
                                angleRadians: Double(atan2(dy, dx)),
                                normalizedRadius: dist / Double(maxR)
                            )
                        }
                        .onEnded { _ in
                            model.dragging = false
                            theme.endLiveEdit()
                        }
                )
            }

            HStack(spacing: 12) {
                colorCountButton(systemName: "minus", enabled: theme.colorCount > 1) {
                    theme.removeLastColor()
                }

                HStack(spacing: 7) {
                    ForEach(theme.colors.indices, id: \.self) { index in
                        let isPrimary = theme.colorCount == 3 ? index == 1 : index == 0
                        Circle()
                            .fill(Color(nsColor: theme.colors[index]))
                            .frame(width: isPrimary ? 12 : 9, height: isPrimary ? 12 : 9)
                            .overlay(Circle().stroke(Color.white.opacity(0.95), lineWidth: 1.2))
                            .shadow(color: Color(nsColor: theme.colors[index]).opacity(0.35), radius: 2, y: 0.5)
                    }
                }
                .frame(minWidth: 44)

                colorCountButton(systemName: "plus", enabled: theme.colorCount < 3) {
                    theme.addColor()
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: footerHeight)
            .background(Color.white.opacity(0.72))
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(palette.ink.opacity(0.07))
                    .frame(height: 0.7)
            }
        }
        .background(Color.white.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(palette.ink.opacity(0.08), lineWidth: 0.8)
        )
    }

    private func colorCountButton(systemName: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        let ink = theme.palette.ink
        return Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(ink.opacity(enabled ? 0.82 : 0.28))
                .frame(width: 28, height: 28)
                .background(Circle().fill(paletteSoftFill))
                .overlay(Circle().stroke(ink.opacity(enabled ? 0.16 : 0.08), lineWidth: 0.9))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .help(systemName == "plus" ? "增加和谐色" : "减少和谐色")
    }

    private var paletteSoftFill: Color {
        theme.palette.paper.opacity(0.95)
    }

    private static let hueRing: [Color] = stride(from: 0.0, through: 1.0, by: 1.0 / 12).map {
        Color(hue: $0, saturation: 0.92, brightness: 0.9)
    }

    private struct Handle {
        var point: CGPoint
        var color: NSColor
        var isPrimary: Bool
    }

    private func primaryPoint(center: CGPoint, maxR: CGFloat) -> CGPoint {
        let a = CGFloat(theme.hue * 2 * .pi)
        let r = maxR * CGFloat(theme.radius)
        return CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
    }

    private func handles(center: CGPoint, maxR: CGFloat) -> [Handle] {
        let r = maxR * CGFloat(theme.radius)
        let sp = theme.spreadTurns
        func pt(_ h: Double) -> CGPoint {
            let a = CGFloat(h * 2 * .pi)
            return CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
        }
        switch theme.colorCount {
        case 1:
            return [Handle(point: pt(theme.hue), color: theme.colors[0], isPrimary: true)]
        case 2:
            return [
                Handle(point: pt(theme.hue), color: theme.colors[0], isPrimary: true),
                Handle(point: pt(theme.hue + sp), color: theme.colors[1], isPrimary: false)
            ]
        default:
            return [
                Handle(point: pt(theme.hue - sp), color: theme.colors[0], isPrimary: false),
                Handle(point: pt(theme.hue), color: theme.colors[1], isPrimary: true),
                Handle(point: pt(theme.hue + sp), color: theme.colors[2], isPrimary: false)
            ]
        }
    }
}

struct ArcIntensityBar: View {
    @Binding var value: Double
    var colors: [Color]
    var tint: Color
    var onDragStart: (() -> Void)? = nil
    var onDragEnd: (() -> Void)? = nil

    var body: some View {
        GeometryReader { geo in
            let thumb: CGFloat = 16
            let x = max(0, min(geo.size.width - thumb, CGFloat(value) * (geo.size.width - thumb)))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: colors.isEmpty ? [tint.opacity(0.35), tint] : colors,
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 8)
                    .frame(maxHeight: .infinity, alignment: .center)
                Circle()
                    .fill(Color.white)
                    .overlay(Circle().stroke(tint.opacity(0.45), lineWidth: 1))
                    .shadow(color: .black.opacity(0.12), radius: 1.5, y: 0.5)
                    .frame(width: thumb, height: thumb)
                    .offset(x: x)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        onDragStart?()
                        let span = max(geo.size.width - thumb, 1)
                        value = min(1, max(0, (drag.location.x - thumb / 2) / span))
                    }
                    .onEnded { _ in
                        onDragEnd?()
                    }
            )
        }
    }
}

/// 拖环状态只给手势用，不发布、不触发重绘。
final class DialRingState: ObservableObject {
    var dragging = false
}

/// 右侧材质旋钮：轨道/滑块同圆心；标题贴在旋钮正下方。
struct ArcTextureDial: View {
    @ObservedObject var theme: ThemeStore
    @StateObject private var ring = DialRingState()
    private let dialSize: CGFloat = 76
    private let lineWidth: CGFloat = 5.5
    private var ringRadius: CGFloat { (dialSize - lineWidth) / 2 }
    private let startAngle = 135.0 * Double.pi / 180
    private let sweep = 270.0 * Double.pi / 180

    var body: some View {
        let center = CGPoint(x: dialSize / 2, y: dialSize / 2)
        let knob = point(at: theme.grain, center: center, radius: ringRadius)
        let palette = theme.palette

        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(palette.muted.opacity(0.2), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .frame(width: dialSize - lineWidth, height: dialSize - lineWidth)

                Circle()
                    .trim(from: 0, to: 0.75 * theme.grain)
                    .stroke(palette.accent.opacity(0.95), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .frame(width: dialSize - lineWidth, height: dialSize - lineWidth)

                ForEach([0.0, 1.0], id: \.self) { stop in
                    Circle()
                        .fill(palette.ink.opacity(0.22))
                        .frame(width: 3, height: 3)
                        .position(point(at: stop, center: center, radius: ringRadius))
                }

                Circle()
                    .fill(Color.white)
                    .overlay(Circle().stroke(palette.accent.opacity(0.5), lineWidth: 1))
                    .shadow(color: .black.opacity(0.12), radius: 1.2, y: 0.5)
                    .frame(width: 11, height: 11)
                    .position(knob)

                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { theme.cycleMaterial() }
                } label: {
                    Image(systemName: materialIcon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.ink.opacity(0.82))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.92), in: Circle())
                        .overlay(Circle().stroke(palette.ink.opacity(0.08), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .help("点击切换材质")
            }
            .frame(width: dialSize, height: dialSize)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard let next = grain(at: value.location, center: center, hub: 18) else { return }
                        if !ring.dragging {
                            ring.dragging = true
                            theme.beginLiveEdit()
                        }
                        theme.setGrain(next)
                    }
                    .onEnded { _ in
                        // 点中心按钮不算拖环，不必重建调色板与落盘
                        guard ring.dragging else { return }
                        ring.dragging = false
                        theme.endLiveEdit()
                    }
            )

            VStack(spacing: 2) {
                Text("材质")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.muted.opacity(0.85))
                Text(theme.material.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.ink.opacity(0.78))
            }
            .frame(width: dialSize)
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func point(at amount: Double, center: CGPoint, radius: CGFloat) -> CGPoint {
        let angle = startAngle + sweep * amount
        return CGPoint(
            x: center.x + CGFloat(cos(angle)) * radius,
            y: center.y + CGFloat(sin(angle)) * radius
        )
    }

    private func grain(at point: CGPoint, center: CGPoint, hub: CGFloat) -> Double? {
        let dx = point.x - center.x
        let dy = point.y - center.y
        let dist = hypot(dx, dy)
        // 只响应环带拖动，中心留给切换按钮
        if dist < hub || dist > ringRadius + lineWidth + 6 { return nil }
        var angle = atan2(dy, dx)
        if angle < 0 { angle += 2 * .pi }
        let end = startAngle + sweep - 2 * .pi
        if angle >= startAngle {
            return min(1, max(0, (angle - startAngle) / sweep))
        }
        if angle <= end {
            return min(1, max(0, (angle + 2 * .pi - startAngle) / sweep))
        }
        return angle < .pi / 2 ? 1 : 0
    }

    private var materialIcon: String {
        switch theme.material {
        case .grain: return "circle.grid.3x3.fill"
        case .sand: return "sparkles"
        case .denim: return "line.3.horizontal"
        case .tweed: return "square.grid.3x3.fill"
        }
    }
}

struct QuietTextButton: ButtonStyle {
    var ink: Color
    var accent: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(configuration.isPressed ? accent : ink.opacity(0.72))
    }
}

struct PressedButton: ButtonStyle {
    var accent: Color
    var onAccent: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            // 明确指定 label 颜色，避免系统 disabled / ProgressView 冲掉主题字色
            .foregroundStyle(onAccent)
            .tint(onAccent)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(accent.opacity(configuration.isPressed ? 0.86 : 1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(onAccent.opacity(0.16), lineWidth: 1)
                    .padding(0.5)
            )
            .shadow(color: accent.opacity(configuration.isPressed ? 0.08 : 0.22), radius: configuration.isPressed ? 1 : 4, y: 1)
            .offset(y: configuration.isPressed ? 1 : 0)
            .opacity(configuration.isPressed ? 0.96 : 1)
    }
}

struct GhostButton: ButtonStyle {
    var ink: Color
    var muted: Color
    var accent: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(configuration.isPressed ? accent : ink.opacity(0.82))
            .tint(accent)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(accent.opacity(configuration.isPressed ? 0.16 : 0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(accent.opacity(0.34), lineWidth: 0.9)
            )
            .offset(y: configuration.isPressed ? 1 : 0)
    }
}

private let bodyFont = NSFont.systemFont(ofSize: bodyFontSize)
/// 字形盒（上伸 + 下伸）；光标只画这么高，并与字形一起在固定行高里垂直居中。
private let bodyGlyphHeight: CGFloat = ceil(bodyFont.ascender - bodyFont.descender)
/// 行顶到基线：中英混排（PingFang 回退）也用同一条基线，行与行不跳。
private let bodyBaselineOffset: CGFloat = (bodyFixedLineHeight - bodyGlyphHeight) / 2 + bodyFont.ascender
private let listContinuation = try! NSRegularExpression(pattern: #"^(\s*)([-+*]|[0-9]+[.)]) (\[[ xX]\] )?(.*)$"#)

private let bodyParagraphStyle: NSParagraphStyle = {
    let paragraph = NSMutableParagraphStyle()
    paragraph.minimumLineHeight = bodyFixedLineHeight
    paragraph.maximumLineHeight = bodyFixedLineHeight
    paragraph.lineSpacing = 0
    paragraph.paragraphSpacing = 0
    paragraph.paragraphSpacingBefore = 0
    paragraph.lineHeightMultiple = 1
    return paragraph.copy() as! NSParagraphStyle
}()

/// 固定行高 + 居中基线：系统默认把字形压在行底，上方空一截，光标也被撑满整行。
final class PaperLayoutDelegate: NSObject, NSLayoutManagerDelegate {
    func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<NSRect>,
        baselineOffset: UnsafeMutablePointer<CGFloat>,
        in textContainer: NSTextContainer,
        forGlyphRange glyphRange: NSRange
    ) -> Bool {
        lineFragmentRect.pointee.size.height = bodyFixedLineHeight
        lineFragmentUsedRect.pointee.size.height = bodyFixedLineHeight
        baselineOffset.pointee = bodyBaselineOffset
        return true
    }
}

final class PaperTextView: NSTextView, NSTextStorageDelegate {
    private let layoutDelegate = PaperLayoutDelegate()
    private(set) var ink: NSColor = .labelColor

    /// 显式走 TextKit 1：避免先建 TextKit 2、首次访问 layoutManager 时再中途降级（光标/行高会跳一次）。
    static func make() -> PaperTextView {
        let view = PaperTextView(usingTextLayoutManager: false)
        view.layoutManager?.delegate = view.layoutDelegate
        view.layoutManager?.allowsNonContiguousLayout = true
        view.textStorage?.delegate = view
        return view
    }

    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        // 系统给的是整行高；收成字形高度并居中，跨行、空行、中英混排都一致
        var caret = rect
        caret.size.height = min(rect.height, bodyGlyphHeight)
        caret.origin.y = rect.midY - caret.height / 2
        super.drawInsertionPoint(in: caret, color: color, turnedOn: flag)
    }

    override func draw(_ rect: NSRect) {
        super.draw(rect)
        drawDividerRules(in: rect)
        guard string.isEmpty, !hasMarkedText() else { return }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: bodyFont,
            .foregroundColor: NSColor.secondaryLabelColor
        ]
        // 与正文同一条基线：按行手动定位，占位符不会比光标低半行
        for (index, line) in ["刚刚想到什么？", "先放在这里。"].enumerated() {
            let top = textContainerOrigin.y + CGFloat(index) * bodyFixedLineHeight
            let y = top + bodyBaselineOffset - bodyFont.ascender
            (line as NSString).draw(at: NSPoint(x: textContainerOrigin.x, y: y), withAttributes: attrs)
        }
    }

    /// 把 `---` 行画成 Notion 式横线（源码仍保留 markdown，保存时能解析成 divider）。
    /// 只扫描脏区内的行，长文滚动/输入不再每帧遍历全文。
    private func drawDividerRules(in dirtyRect: NSRect) {
        guard let layoutManager, let textContainer, !string.isEmpty else { return }
        let containerRect = dirtyRect.offsetBy(dx: -textContainerOrigin.x, dy: -textContainerOrigin.y)
        let glyphs = layoutManager.glyphRange(forBoundingRectWithoutAdditionalLayout: containerRect, in: textContainer)
        guard glyphs.length > 0 else { return }
        let ns = string as NSString
        let chars = ns.paragraphRange(for: layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
        let stroke = ink.withAlphaComponent(0.28)
        var location = chars.location
        while location < NSMaxRange(chars) {
            let lineRange = ns.lineRange(for: NSRange(location: location, length: 0))
            let contentRange = Self.contentRange(of: lineRange, in: ns)
            if contentRange.length >= 3, NoteMarkup.isDividerMarker(ns.substring(with: contentRange)) {
                let glyphIndex = layoutManager.glyphIndexForCharacter(at: contentRange.location)
                let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
                    .offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
                if fragment.intersects(dirtyRect) {
                    let y = fragment.midY.rounded(.down) + 0.5
                    let path = NSBezierPath()
                    path.lineWidth = 1
                    path.move(to: NSPoint(x: fragment.minX, y: y))
                    path.line(to: NSPoint(x: max(fragment.minX, bounds.maxX - textContainerOrigin.x), y: y))
                    stroke.setStroke()
                    path.stroke()
                }
            }
            let next = NSMaxRange(lineRange)
            if next <= location { break }
            location = next
        }
    }

    private static func contentRange(of lineRange: NSRange, in ns: NSString) -> NSRange {
        var range = lineRange
        while range.length > 0 {
            let last = ns.character(at: NSMaxRange(range) - 1)
            if last == 10 || last == 13 { range.length -= 1; continue }
            break
        }
        return range
    }

    /// 给一段（整段落）套正文字体、行高与字色；分割线行把字符涂透明，只露出横线。
    private func style(_ storage: NSTextStorage, paragraphs range: NSRange, layout: Bool) {
        guard storage.length > 0 else { return }
        let ns = storage.string as NSString
        let target = ns.paragraphRange(for: NSRange(location: min(range.location, ns.length), length: min(range.length, ns.length - min(range.location, ns.length))))
        if layout {
            storage.addAttributes([.font: bodyFont, .paragraphStyle: bodyParagraphStyle], range: target)
        }
        var location = target.location
        while location < NSMaxRange(target) {
            let lineRange = ns.lineRange(for: NSRange(location: location, length: 0))
            let contentRange = Self.contentRange(of: lineRange, in: ns)
            if contentRange.length > 0 {
                let divider = contentRange.length >= 3 && NoteMarkup.isDividerMarker(ns.substring(with: contentRange))
                storage.addAttribute(.foregroundColor, value: divider ? NSColor.clear : ink, range: contentRange)
            }
            let next = NSMaxRange(lineRange)
            if next <= location { break }
            location = next
        }
    }

    /// 只重排被编辑的段落：原先每次按键都给全文重设属性，长文会整篇重新排版。
    func textStorage(_ textStorage: NSTextStorage, willProcessEditing editedMask: NSTextStorageEditActions, range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else { return }
        style(textStorage, paragraphs: editedRange, layout: true)
    }

    func applyBodyTypography(ink: NSColor) {
        self.ink = ink
        font = bodyFont
        insertionPointColor = ink
        defaultParagraphStyle = bodyParagraphStyle
        typingAttributes = [
            .font: bodyFont,
            .foregroundColor: ink,
            .paragraphStyle: bodyParagraphStyle
        ]
        if let storage = textStorage, storage.length > 0 {
            storage.beginEditing()
            style(storage, paragraphs: NSRange(location: 0, length: storage.length), layout: true)
            storage.endEditing()
        }
        needsDisplay = true
    }

    /// 换主题只换字色，不动字体与行高，避免整篇重新排版。
    func applyInk(_ ink: NSColor) {
        guard ink != self.ink else { return }
        self.ink = ink
        insertionPointColor = ink
        typingAttributes[.foregroundColor] = ink
        if let storage = textStorage, storage.length > 0 {
            storage.beginEditing()
            style(storage, paragraphs: NSRange(location: 0, length: storage.length), layout: false)
            storage.endEditing()
        }
        needsDisplay = true
    }

    override func insertNewline(_ sender: Any?) {
        guard !hasMarkedText(), selectedRange().length == 0 else { super.insertNewline(sender); return }
        let ns = string as NSString, cursor = selectedRange().location
        let line = ns.lineRange(for: NSRange(location: cursor, length: 0))
        let contentRange = Self.contentRange(of: line, in: ns)
        let lineText = ns.substring(with: contentRange)
        // 回车确认分割线：规范化为 ---，并另起一行（与 Notion 块行为接近）
        if NoteMarkup.isDividerMarker(lineText) {
            if lineText != "---" {
                replaceCharacters(in: contentRange, with: "---")
            }
            let insertAt = contentRange.location + 3
            setSelectedRange(NSRange(location: insertAt, length: 0))
            insertText("\n", replacementRange: selectedRange())
            return
        }
        let prefix = ns.substring(with: NSRange(location: line.location, length: cursor - line.location)) as NSString
        guard let m = listContinuation.firstMatch(in: prefix as String, range: NSRange(location: 0, length: prefix.length)) else { super.insertNewline(sender); return }
        if prefix.substring(with: m.range(at: 4)).trimmingCharacters(in: .whitespaces).isEmpty {
            insertText("", replacementRange: NSRange(location: line.location, length: cursor - line.location)); return
        }
        let marker = prefix.substring(with: m.range(at: 2))
        let next = Int(marker.dropLast()).map { String($0 + 1) + marker.suffix(1) } ?? marker
        let task = m.range(at: 3).location == NSNotFound ? "" : "[ ] "
        insertText("\n" + prefix.substring(with: m.range(at: 1)) + next + " " + task, replacementRange: selectedRange())
    }

    var onPasteImage: ((Data, UTType) -> Void)?
    override func paste(_ sender: Any?) {
        let board = NSPasteboard.general
        if let data = board.data(forType: .png) {
            onPasteImage?(data, .png); return
        }
        if let data = board.data(forType: .tiff) {
            onPasteImage?(data, .tiff); return
        }
        if let urls = board.readObjects(forClasses: [NSURL.self], options: nil) as? [URL],
           let url = urls.first,
           let type = UTType(filenameExtension: url.pathExtension),
           type.conforms(to: .image),
           let data = try? Data(contentsOf: url) {
            onPasteImage?(data, type); return
        }
        if let image = NSImage(pasteboard: board), let tiff = image.tiffRepresentation {
            onPasteImage?(tiff, .tiff); return
        }
        super.paste(sender)
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isEditable, !hasMarkedText(), event.modifierFlags.contains(.command), let chars = event.charactersIgnoringModifiers else {
            return super.performKeyEquivalent(with: event)
        }
        switch chars {
        case "b": wrapSelection(open: "**", close: "**"); return true
        case "i": wrapSelection(open: "*", close: "*"); return true
        default: return super.performKeyEquivalent(with: event)
        }
    }
    private func wrapSelection(open: String, close: String) {
        let range = selectedRange()
        let selected = (string as NSString).substring(with: range)
        let replacement = open + selected + close
        if shouldChangeText(in: range, replacementString: replacement) {
            replaceCharacters(in: range, with: replacement)
            didChangeText()
            let cursor = range.location + open.utf16.count
            setSelectedRange(NSRange(location: cursor, length: selected.utf16.count))
        }
    }
}

struct PaperEditor: NSViewRepresentable {
    @Binding var text: String
    var editable: Bool
    var mediaDirectory: URL
    var inkColor: NSColor
    var onImagePasted: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let editor = PaperTextView.make()
        editor.isRichText = false
        editor.drawsBackground = false
        editor.isHorizontallyResizable = false
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.textContainerInset = NSSize(width: 0, height: bodyTopInset)
        editor.textContainer?.lineFragmentPadding = 0
        editor.applyBodyTypography(ink: inkColor)
        editor.allowsUndo = true
        // Markdown 源码：智能引号/破折号会把 `---` 换成「—」，分割线就失效了
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.delegate = context.coordinator
        editor.setAccessibilityLabel("笔记正文")
        context.coordinator.editor = editor
        editor.onPasteImage = { [weak coordinator = context.coordinator] data, type in
            coordinator?.pasteImage(data, type: type)
        }
        scroll.documentView = editor
        return scroll
    }
    func updateNSView(_ view: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = view.documentView as? PaperTextView else { return }
        context.coordinator.editor = editor
        // 打字时 text 正是刚从编辑器回传的值，先比长度再比内容，省掉大多数整串比较
        if !editor.hasMarkedText(), (editor.string as NSString).length != (text as NSString).length || editor.string != text {
            editor.string = text
            editor.undoManager?.removeAllActions()
            editor.applyBodyTypography(ink: inkColor)
        } else {
            editor.applyInk(inkColor)
        }
        if editor.isEditable != editable { editor.isEditable = editable }
    }
    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PaperEditor
        weak var editor: PaperTextView?
        init(_ parent: PaperEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
        }
        func pasteImage(_ data: Data, type: UTType) {
            guard let editor else { return }
            do {
                let disk = DraftDisk(directory: parent.mediaDirectory.deletingLastPathComponent())
                let relative = try disk.saveImage(data, type: type)
                let location = editor.selectedRange().location
                let needsBreak = location > 0 && (editor.string as NSString).character(at: location - 1) != 10
                let marker = (needsBreak ? "\n" : "") + "![](\(relative))\n"
                let range = editor.selectedRange()
                if editor.shouldChangeText(in: range, replacementString: marker) {
                    editor.replaceCharacters(in: range, with: marker)
                    editor.didChangeText()
                    let cursor = range.location + marker.utf16.count
                    editor.setSelectedRange(NSRange(location: cursor, length: 0))
                    parent.onImagePasted()
                }
            } catch {
                NSSound.beep()
            }
        }
    }
}

struct NotebookView: View {
    @ObservedObject var store: NoteStore
    @ObservedObject private var theme = ThemeStore.shared
    var binding: (WritableKeyPath<Draft, String>) -> Binding<String> {
        { key in Binding(get: { store.draft[keyPath: key] }, set: { store.edit(key, $0) }) }
    }
    private var palette: ThemePalette { theme.palette }
    var body: some View {
        ZStack {
            palette.paper
            LinearGradient(
                colors: palette.stops.map { $0.opacity(0.38) } + [.clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            GeometryReader { geo in
                PaperTexture(
                    material: theme.material,
                    intensity: theme.grain,
                    tintHueBucket: theme.textureHueBucket,
                    canvasSize: PaperTexture.canvasSize(for: geo.size)
                )
                .equatable()
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 2) {
                    Spacer(minLength: 78)
                    Button {
                        store.pinned.toggle()
                        NotificationCenter.default.post(name: .pinNote, object: store.pinned)
                    } label: {
                        TitlebarIcon(systemName: store.pinned ? "pin.fill" : "pin", active: store.pinned, ink: palette.ink, accent: palette.accent)
                    }
                    .buttonStyle(.plain)
                    .help("切换窗口置顶")
                    .accessibilityLabel("置顶")

                    ThemeOrbButton(theme: theme)

                    Button { store.showSettings.toggle() } label: {
                        TitlebarIcon(systemName: "gearshape", active: store.showSettings, ink: palette.ink, accent: palette.accent)
                    }
                    .buttonStyle(.plain)
                    .help("连接 Notion 与设置")
                    .accessibilityLabel("设置")
                    .keyboardShortcut(",", modifiers: .command)
                }
                .padding(.trailing, titlebarSideInset)
                .frame(height: titlebarHeight, alignment: .center)

                if store.showSettings {
                    ConnectionView(store: store)
                } else {
                    noteBody
                }
            }
        }
        .frame(minWidth: 320, minHeight: 380)
        .preferredColorScheme(.light)
    }

    private var noteBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("日期 · 想给它起个什么标题？", text: binding(\.title), axis: .vertical)
                .font(.system(size: 18, weight: .medium, design: .rounded)).textFieldStyle(.plain)
                .foregroundStyle(palette.ink).lineLimit(1...2).disabled(store.locked).accessibilityLabel("笔记标题")
                .padding(.bottom, 8)
            ZStack(alignment: .topLeading) {
                PaperEditor(
                    text: binding(\.body),
                    editable: !store.locked,
                    mediaDirectory: store.disk.media,
                    inkColor: palette.nsInk,
                    onImagePasted: {
                        store.flush()
                        store.message = "已插入图片，保存时会上传到 Notion"
                        store.isError = false
                    }
                )
            }
            .frame(minHeight: 100)
            HStack(spacing: 7) {
                Image(systemName: "link")
                    .font(.system(size: titlebarIconSize, weight: .regular))
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(palette.muted.opacity(0.9))
                TextField("贴一个链接…", text: binding(\.link)).textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(palette.ink).disabled(store.locked).accessibilityLabel("原文链接")
            }.padding(.vertical, 8).padding(.horizontal, 10)
                .background(palette.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.accent.opacity(0.16), lineWidth: 0.7))
                .padding(.top, 8)
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 4) {
                    Circle().fill(store.isError ? Color.orange : palette.accent).frame(width: 4, height: 4)
                    Text(store.draft.body.isEmpty ? "等一个小念头" : "\(store.draft.body.count) 字 · 草稿在这里")
                        .font(.system(size: 11)).foregroundStyle(palette.muted)
                }.frame(height: 34, alignment: .center).help(store.message)
                Spacer(minLength: 0)
                Button { Task { await store.save() } } label: {
                    HStack(spacing: 5) {
                        if store.busy {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(palette.onAccent)
                        }
                        Text(store.busy ? "收好中…" : store.draft.savedURL != nil ? "完成保存" : store.draft.awaitingConfirmation ? "确认结果" : "收好")
                        if !store.busy { Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold)) }
                    }
                }
                .buttonStyle(PressedButton(accent: palette.accent, onAccent: palette.onAccent))
                .help("保存到 Notion")
                    .accessibilityLabel(store.draft.awaitingConfirmation ? "确认保存结果" : "保存到 Notion")
                    .disabled(store.busy || store.loadFailed || !store.draft.body.contains(where: { !$0.isWhitespace })).keyboardShortcut("s", modifiers: .command)
            }.padding(.top, 12)
            if store.isError || store.draft.awaitingConfirmation {
                Text(store.message).font(.system(size: 10)).foregroundStyle(Color(red: 0.65, green: 0.30, blue: 0.22))
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
        }
        .padding(.horizontal, contentSideInset)
        .padding(.top, 4)
        .padding(.bottom, 18)
    }
}

final class ConnectionForm: ObservableObject {
    @Published var token = ""
    @Published var checking = false
    @Published var status = ""
    @Published var confirmReset = false
}

struct ConnectionView: View {
    @ObservedObject var store: NoteStore
    @ObservedObject private var theme = ThemeStore.shared
    @StateObject private var form = ConnectionForm()
    private var palette: ThemePalette { theme.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("连接 Notion")
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(palette.ink)
            Text("保存到「学习笔记」，连接一次即可。密钥只进本机钥匙串。")
                .font(.system(size: 12))
                .foregroundStyle(palette.muted)
                .padding(.top, 6)

            VStack(alignment: .leading, spacing: 5) {
                Text("1. 创建内部集成，打开读取与插入权限")
                Text("2. 在「学习笔记」页面菜单里连接该集成")
                Text("3. 粘贴密钥，验证并连接")
            }
            .font(.system(size: 12))
            .foregroundStyle(palette.ink.opacity(0.72))
            .padding(.top, 14)

            HStack(spacing: 16) {
                Link("创建集成 ↗", destination: URL(string: "https://www.notion.so/profile/integrations")!)
                    .foregroundStyle(palette.ink.opacity(0.62))
                Link("打开学习笔记 ↗", destination: URL(string: Notebook.databaseURL)!)
                    .foregroundStyle(palette.accent)
            }
            .font(.system(size: 12, weight: .semibold))
            .tint(palette.accent)
            .padding(.top, 10)

            SecureField(store.connected ? "已有密钥，输入可替换" : "Notion 集成密钥", text: $form.token)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(palette.accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.accent.opacity(0.18), lineWidth: 0.7))
                .padding(.top, 16)

            HStack(spacing: 8) {
                Button(form.checking ? "验证中…" : "验证并连接") {
                    form.checking = true; form.status = ""
                    Task {
                        do {
                            let value = form.token.trimmingCharacters(in: .whitespacesAndNewlines)
                            let candidate = value.isEmpty ? Secret.read() : value
                            guard !candidate.isEmpty else { throw NoteError(message: "请先输入集成密钥。") }
                            try await NotionClient(token: candidate).checkConnection()
                            try Secret.write(candidate)
                            form.token = ""; store.connected = true; form.status = "已连接，可以开始保存。"
                        } catch { form.status = error.localizedDescription }
                        form.checking = false
                    }
                }
                .buttonStyle(PressedButton(accent: palette.accent, onAccent: palette.onAccent))
                .disabled(form.checking || store.busy)

                Button("打开本地草稿") { NSWorkspace.shared.open(store.disk.directory) }
                    .buttonStyle(GhostButton(ink: palette.ink, muted: palette.muted, accent: palette.accent))

                Spacer(minLength: 0)
            }
            .padding(.top, 12)

            if !form.status.isEmpty {
                Text(form.status)
                    .font(.system(size: 11))
                    .foregroundStyle(form.status.contains("已连接") ? palette.muted : Color(red: 0.65, green: 0.30, blue: 0.22))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }

            if store.draft.awaitingConfirmation {
                Button("已核对未保存，解除等待") { form.confirmReset = true }
                    .buttonStyle(QuietTextButton(ink: palette.ink, accent: palette.accent))
                    .disabled(store.busy)
                    .padding(.top, 14)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, contentSideInset)
        .padding(.top, 4)
        .padding(.bottom, 18)
        .alert("已确认 Notion 中没有这篇笔记？", isPresented: $form.confirmReset) {
            Button("取消", role: .cancel) {}
            Button("确认未保存，恢复编辑") { store.clearPendingAfterVerification() }
        } message: { Text("请先核对数据库里确实没有这篇，再解除等待，以免重复保存。") }
    }
}

extension Notification.Name { static let pinNote = Notification.Name("LearningNotes.Pin") }
