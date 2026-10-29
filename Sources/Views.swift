import SwiftUI
import AppKit
import UniformTypeIdentifiers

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
    /// 夜间纸面：高光颗粒压暗，否则深色底上像满天星
    var dark = false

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
            && lhs.dark == rhs.dark
    }

    private var highlight: Color { dark ? Color.white.opacity(0.28) : .white }
    private var speck: Color { dark ? .black : .brown }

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
                ? speck.opacity(0.08 + 0.14 * strength)
                : index % 4 == 1 ? highlight.opacity(0.22 + 0.32 * strength) : tint.opacity(0.06 + 0.12 * strength)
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
                : highlight.opacity(0.16 + 0.26 * strength)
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
            context.stroke(path, with: .color(highlight.opacity(0.05 + 0.10 * strength)), lineWidth: 0.55)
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
            context.stroke(path, with: .color(highlight.opacity(0.05 + 0.10 * strength)), lineWidth: 0.55)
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
            : highlight.opacity(0.08 + 0.12 * strength)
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
    var ring: Color = .black
    var size: CGFloat = 22

    var body: some View {
        Circle()
            .fill(AngularGradient(colors: colors + [colors.first ?? .gray], center: .center, angle: .degrees(-90)))
            .frame(width: size, height: size)
            .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 1.2))
            // 纯白/纯黑色样在同色纸面上也有轮廓
            .overlay(Circle().stroke(Color.gray.opacity(0.35), lineWidth: 0.5))
            .shadow(color: (colors.first ?? .black).opacity(0.3), radius: selected ? 4 : 1.5, y: 0.5)
            .padding(3)
            .overlay(
                Circle().strokeBorder(ring.opacity(selected ? 0.55 : 0), lineWidth: 1.5)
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
                            selected: theme.presetID == preset.id,
                            ring: palette.ink
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .help(preset.name)
                    .accessibilityLabel("预设：\(preset.name)")
                }
            }
            .padding(.horizontal, -3)
            .padding(.bottom, 10)

            // 外观：每个彩色配色都有日、夜两套；纯白 / 纯黑固定不变
            HStack(alignment: .center, spacing: 10) {
                Text("外观")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.ink.opacity(0.55))
                Spacer(minLength: 0)
                Picker("外观", selection: Binding(get: { theme.appearance }, set: { mode in
                    withAnimation(.easeInOut(duration: 0.18)) { theme.setAppearance(mode) }
                })) {
                    ForEach(AppearanceMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                .frame(width: 168)
                .disabled(theme.mono != nil)
                .help(theme.mono != nil ? "纯白、纯黑不随日夜变化" : "自动：跟随系统外观切换日间 / 夜间")
            }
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
                    palette.card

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
            .background(palette.card)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(palette.ink.opacity(0.07))
                    .frame(height: 0.7)
            }
        }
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
                        .background(palette.cardStrong, in: Circle())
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

/// 主按钮：底色取主题 accent，字色取按对比度算好的 onAccent，深浅主题都清晰。
struct PressedButton: ButtonStyle {
    var accent: Color
    var onAccent: Color
    /// ButtonStyle 读不到 disabled，由调用方传入，用来把按钮压暗
    var enabled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            // 明确指定 label 颜色，避免系统 disabled / ProgressView 冲掉主题字色
            .foregroundStyle(onAccent)
            .tint(onAccent)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 30)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(accent.opacity(configuration.isPressed ? 0.86 : 1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(onAccent.opacity(0.16), lineWidth: 1)
                    .padding(0.5)
            )
            .shadow(color: accent.opacity(enabled && !configuration.isPressed ? 0.22 : 0.06), radius: configuration.isPressed ? 1 : 4, y: 1)
            .offset(y: configuration.isPressed ? 1 : 0)
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}

/// 次按钮：浅底描边，字色用正文墨色，和主按钮同高。
struct GhostButton: ButtonStyle {
    var ink: Color
    var accent: Color
    var enabled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(ink.opacity(configuration.isPressed ? 1 : 0.85))
            .tint(ink)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minHeight: 30)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(ink.opacity(configuration.isPressed ? 0.12 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(ink.opacity(0.14), lineWidth: 0.8)
            )
            .offset(y: configuration.isPressed ? 1 : 0)
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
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
            // 纯白/纯黑是平整纸面：不叠渐变与纸纹
            if !palette.isFlat {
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
                        canvasSize: PaperTexture.canvasSize(for: geo.size),
                        dark: palette.isDark
                    )
                    .equatable()
                }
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
                    SettingsView(store: store)
                } else {
                    noteBody
                }
            }
        }
        .frame(minWidth: 320, minHeight: 380)
        .preferredColorScheme(palette.isDark ? .dark : .light)
    }

    private var canSave: Bool {
        !store.busy && !store.loadFailed && store.draft.body.contains(where: { !$0.isWhitespace })
    }

    private var noteBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("笔记标题", text: binding(\.title), prompt: Text(""), axis: .vertical)
                .font(.system(size: 18, weight: .medium, design: .rounded)).textFieldStyle(.plain)
                .foregroundStyle(palette.ink)
                .placeholder(store.titleIncludesDate ? "日期 · 想给它起个什么标题？" : "起个标题（留空就用正文第一行）",
                             shown: store.draft.title.isEmpty, color: palette.muted, alignment: .topLeading).lineLimit(1...2).disabled(store.locked).accessibilityLabel("笔记标题")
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
                TextField("原文链接", text: binding(\.link), prompt: Text("")).textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(palette.ink)
                    .placeholder("贴一个链接…", shown: store.draft.link.isEmpty, color: palette.muted).disabled(store.locked).accessibilityLabel("原文链接")
            }.padding(.vertical, 8).padding(.horizontal, 10)
                .background(palette.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(palette.accent.opacity(0.16), lineWidth: 0.7))
                .padding(.top, 8)
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 4) {
                    Circle().fill(store.isError ? palette.danger : palette.accent).frame(width: 4, height: 4)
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
                .buttonStyle(PressedButton(accent: palette.accent, onAccent: palette.onAccent, enabled: canSave))
                .help("保存到 Notion")
                    .accessibilityLabel(store.draft.awaitingConfirmation ? "确认保存结果" : "保存到 Notion")
                    .disabled(!canSave).keyboardShortcut("s", modifiers: .command)
            }.padding(.top, 12)
            if store.isError || store.draft.awaitingConfirmation {
                Text(store.message).font(.system(size: 10.5)).foregroundStyle(palette.danger)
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
    @Published var succeeded = false
    @Published var confirmReset = false
}

/// 设置页：Notion 连接 / 写作 / 本地数据 三个分区，左右边缘与正文对齐。
struct SettingsView: View {
    @ObservedObject var store: NoteStore
    @ObservedObject private var theme = ThemeStore.shared
    @StateObject private var form = ConnectionForm()
    private var palette: ThemePalette { theme.palette }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    Text("设置")
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.ink)
                    Spacer(minLength: 0)
                    Button("完成") { store.showSettings = false }
                        .buttonStyle(GhostButton(ink: palette.ink, accent: palette.accent))
                        .keyboardShortcut(.cancelAction)
                        .help("回到笔记（Esc）")
                }
                .padding(.bottom, 2)

                notionSection
                writingSection
                localSection
            }
            .padding(.horizontal, contentSideInset)
            .padding(.top, 4)
            .padding(.bottom, 18)
        }
        .alert("已确认 Notion 中没有这篇笔记？", isPresented: $form.confirmReset) {
            Button("取消", role: .cancel) {}
            Button("确认未保存，恢复编辑") { store.clearPendingAfterVerification() }
        } message: { Text("请先在数据库里核对确实没有这篇，再解除等待，以免重复保存。") }
    }

    // MARK: 分区

    private var notionSection: some View {
        section("Notion 连接", trailing: AnyView(statusBadge)) {
            Text("笔记保存到 Notion 的「学习笔记」数据库。连接一次即可，密钥只存在这台 Mac 的钥匙串里。")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                step(1, "创建一个内部集成，开启「读取内容」和「插入内容」权限。",
                     link: ("前往创建", "https://www.notion.so/profile/integrations"))
                step(2, "打开「学习笔记」页面，在右上角「···」→「连接」里添加这个集成。",
                     link: ("打开页面", Notebook.databaseURL))
                step(3, "复制集成密钥，粘贴到下面。", link: nil)
            }
            .padding(.top, 2)

            SecureField("Notion 集成密钥", text: $form.token, prompt: Text(""))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(palette.ink)
                .placeholder(store.connected ? "已连接 · 粘贴新密钥可替换" : "粘贴集成密钥（ntn_ 开头）",
                             shown: form.token.isEmpty, color: palette.muted)
                .padding(.horizontal, 11)
                .frame(height: 32)
                .background(palette.paper.opacity(palette.isFlat ? 1 : 0.7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.ink.opacity(0.16), lineWidth: 0.8))
                .onSubmit(verify)

            HStack(spacing: 10) {
                Button(action: verify) {
                    HStack(spacing: 5) {
                        if form.checking { ProgressView().controlSize(.mini).tint(palette.onAccent) }
                        Text(verifyTitle)
                    }
                }
                .buttonStyle(PressedButton(accent: palette.accent, onAccent: palette.onAccent, enabled: canVerify))
                .disabled(!canVerify)

                if !form.status.isEmpty {
                    Label(form.status, systemImage: form.succeeded ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(form.succeeded ? palette.success : palette.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var writingSection: some View {
        section("写作") {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("新篇标题自动带日期")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(palette.ink.opacity(0.9))
                    Text(store.titleIncludesDate
                         ? "新篇以「\(Draft.datePrefix(Date()))」开头，再补上主题。"
                         : "标题留空；保存时没写标题就用正文第一行。")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Toggle("新篇标题自动带日期", isOn: Binding(get: { store.titleIncludesDate }, set: { store.setTitleIncludesDate($0) }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(palette.accent)
            }
        }
    }

    private var localSection: some View {
        section("本地数据") {
            Text("草稿只存在这台 Mac。点「收好」成功写入 Notion 后，本地草稿、历史记录和图片会全部清除。")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("打开草稿文件夹") { NSWorkspace.shared.open(store.disk.directory) }
                    .buttonStyle(GhostButton(ink: palette.ink, accent: palette.accent))
                Spacer(minLength: 0)
            }

            if store.draft.awaitingConfirmation {
                Rectangle().fill(palette.ink.opacity(0.08)).frame(height: 0.7).padding(.vertical, 2)
                Text("上一次保存的结果还没确认，正文已锁定以防重复写入。若已在 Notion 核对过没有这篇，可以解除等待。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("已核对，解除等待") { form.confirmReset = true }
                        .buttonStyle(GhostButton(ink: palette.danger, accent: palette.danger, enabled: !store.busy))
                        .disabled(store.busy)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    // MARK: 组件

    private var statusBadge: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(store.connected ? palette.success : palette.muted.opacity(0.6))
                .frame(width: 6, height: 6)
            Text(store.connected ? "已连接" : "未连接")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(store.connected ? palette.success : palette.muted)
        }
    }

    private func section<Content: View>(_ title: String, trailing: AnyView? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.ink.opacity(0.75))
                Spacer(minLength: 0)
                if let trailing { trailing }
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.ink.opacity(0.06), lineWidth: 0.8))
    }

    private func step(_ number: Int, _ text: String, link: (String, String)?) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Text("\(number)")
                .font(.system(size: 10, weight: .bold).monospacedDigit())
                .foregroundStyle(palette.onAccent)
                .frame(width: 17, height: 17)
                .background(palette.accent.opacity(0.85), in: Circle())
                .padding(.top, 0.5)
            VStack(alignment: .leading, spacing: 3) {
                Text(text)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.ink.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                if let link, let url = URL(string: link.1) {
                    Link(destination: url) {
                        HStack(spacing: 2) {
                            Text(link.0)
                            Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold))
                        }
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .tint(palette.accent)
                }
            }
        }
    }

    // MARK: 动作

    private var verifyTitle: String {
        if form.checking { return "验证中…" }
        if !store.connected { return "验证并连接" }
        return form.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "重新验证" : "更新密钥"
    }

    private var canVerify: Bool {
        !form.checking && !store.busy
            && (store.connected || !form.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private func verify() {
        guard canVerify else { return }
        form.checking = true; form.status = ""
        Task {
            do {
                let value = form.token.trimmingCharacters(in: .whitespacesAndNewlines)
                let candidate = value.isEmpty ? Secret.read() : value
                guard !candidate.isEmpty else { throw NoteError(message: "请先粘贴集成密钥。") }
                try await NotionClient(token: candidate).checkConnection()
                try Secret.write(candidate)
                form.token = ""; store.connected = true
                form.succeeded = true; form.status = "已连接，可以开始收好笔记。"
            } catch {
                form.succeeded = false; form.status = error.localizedDescription
            }
            form.checking = false
        }
    }
}

extension View {
    /// macOS 的 plain 输入框会把占位文字也染成 foregroundStyle 的墨色，看着像已填写；
    /// 改为空值时叠一层淡色文字，不挡点击。
    func placeholder(_ text: String, shown: Bool, color: Color, alignment: Alignment = .leading) -> some View {
        overlay(alignment: alignment) {
            if shown {
                Text(text)
                    .foregroundStyle(color.opacity(0.8))
                    .lineLimit(1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

extension Notification.Name { static let pinNote = Notification.Name("LearningNotes.Pin") }
