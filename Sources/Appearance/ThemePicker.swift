import AppKit
import SwiftUI

let titlebarHeight: CGFloat = 40
let titlebarHit: CGFloat = 22

private enum ThemePickerLayout {
    static let width: CGFloat = 320
    static let inset: CGFloat = 14
    static let columnGap: CGFloat = 12
    static let colorWidth = (width - inset * 2 - columnGap) / 2
}

enum ThemePresetGroup: String, CaseIterable {
    case presets = "预设", custom = "定制", collaborations = "联名"

    var localizedTitle: String { L(rawValue) }

    var presets: [ThemePreset] {
        switch self {
        case .presets: return ThemePresets.standard
        case .custom: return ThemePresets.custom
        case .collaborations: return ThemePresets.collaborations
        }
    }

    static func containing(_ id: String?) -> ThemePresetGroup {
        guard let id else { return .presets }
        return allCases.first { group in group.presets.contains { $0.id == id } } ?? .presets
    }
}

final class ThemeOrbModel: ObservableObject {
    @Published var open = false
    @Published var group: ThemePresetGroup = .presets
    @Published var hovering = false
    @Published var dragging = false
    @Published var contentHeight: CGFloat = 600
    @Published var availableHeight: CGFloat = 680
}

/// 标题栏 Arc 风格主题色球。
struct ThemeOrbButton: View {
    @ObservedObject var theme: ThemeStore
    var compact = false
    var onOpenChange: ((Bool) -> Void)? = nil
    @StateObject private var model = ThemeOrbModel()
    private var orbColors: [Color] { theme.palette.stops }
    private var orbAccent: Color { theme.palette.accent }

    var body: some View {
        Button {
            if !model.open {
                model.group = .containing(theme.presetID)
                let screen = NSApp.keyWindow?.screen ?? NSApp.mainWindow?.screen ?? NSScreen.main
                model.availableHeight = max(240, (screen?.visibleFrame.height ?? 800) - 96)
                let measurement = NSHostingView(rootView: ThemePickerContent(theme: theme, model: model))
                measurement.layoutSubtreeIfNeeded()
                model.contentHeight = ceil(measurement.fittingSize.height)
            }
            model.open.toggle()
        } label: {
            ZStack {
                Circle()
                    .fill(AngularGradient(
                        colors: orbColors + [orbColors.first ?? orbAccent],
                        center: .center
                    ))
                Circle()
                    .fill(RadialGradient(
                        colors: [Color.white.opacity(0.55), Color.white.opacity(0.05), .clear],
                        center: .topLeading, startRadius: 0, endRadius: 10
                    ))
            }
            .frame(width: compact ? 12 : 14, height: compact ? 12 : 14)
            .overlay {
                let orbSize: CGFloat = compact ? 12 : 14
                if theme.palette.isTiga {
                    ZStack {
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [TigaColors.gold, TigaColors.cyan],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.2
                            )
                        TigaDiamondGlyph(size: 4.5, color: TigaColors.gold, glow: TigaColors.cyan)
                            .offset(y: -(orbSize * 0.5 + 1.5))
                    }
                    .allowsHitTesting(false)
                } else if theme.palette.heroSkin == .ironMan {
                    Circle()
                        .stroke(
                            HeroSkin.ironMan.display.opacity(theme.palette.isDark ? 0.92 : 0.78),
                            style: StrokeStyle(lineWidth: 1.25, dash: [4.2, 2.2])
                        )
                        .frame(width: orbSize + 3, height: orbSize + 3)
                        .shadow(color: HeroSkin.ironMan.display.opacity(0.45), radius: 1.5)
                        .allowsHitTesting(false)
                } else if theme.palette.heroSkin == .wukong {
                    ZStack {
                        Circle()
                            .stroke(HeroSkin.wukong.foil, lineWidth: 1.2)
                        WukongCrestGlyph(size: 6, color: HeroSkin.wukong.foil)
                            .offset(y: -(orbSize * 0.5 + 1.5))
                    }
                    .allowsHitTesting(false)
                } else if theme.palette.heroSkin == .batman {
                    ZStack {
                        Circle()
                            .stroke(HeroSkin.batman.foil, lineWidth: 1.2)
                        Canvas { ctx, sz in
                            let cx = sz.width * 0.5
                            for side: CGFloat in [-1, 1] {
                                var ear = Path()
                                ear.move(to: CGPoint(x: cx + side * 4.8, y: 4.2))
                                ear.addLine(to: CGPoint(x: cx + side * 5.8, y: 0.2))
                                ear.addLine(to: CGPoint(x: cx + side * 2.2, y: 2.8))
                                ear.closeSubpath()
                                ctx.fill(ear, with: .color(Color(hex: 0x181D27)))
                                ctx.stroke(ear, with: .color(HeroSkin.batman.foil), lineWidth: 0.75)
                            }
                        }
                        .frame(width: orbSize + 4, height: orbSize + 6)
                        .offset(y: -2)
                    }
                    .allowsHitTesting(false)
                } else {
                    Circle().stroke(Color.white.opacity(0.7), lineWidth: 1)
                }
            }
            .shadow(color: orbAccent.opacity(0.35), radius: model.hovering ? 5 : 2, y: 0.5)
            .scaleEffect(model.hovering ? 1.08 : 1)
            .frame(width: titlebarHit, height: titlebarHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(SiliconeIconButtonStyle())
        .onHover { model.hovering = $0 }

        .accessibilityLabel(L("创作主题"))
        .popover(isPresented: $model.open, arrowEdge: .bottom) {
            ThemePickerPopover(theme: theme, model: model)
        }
        .onChange(of: model.open) { open in
            onOpenChange?(open)
        }
    }
}

/// 预设 → 外观 → 色场 → 材质 → 纹理 / 染色。所有行左右边缘对齐同一条内容线。
private struct ThemePanelHeight: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct ThemePickerPopover: View {
    @ObservedObject var theme: ThemeStore
    @ObservedObject var model: ThemeOrbModel
    var body: some View {
        ScrollView(.vertical, showsIndicators: model.contentHeight > model.availableHeight) {
            ThemePickerContent(theme: theme, model: model)
                .background(GeometryReader { geometry in
                    Color.clear.preference(key: ThemePanelHeight.self, value: geometry.size.height)
                })
        }
        .onPreferenceChange(ThemePanelHeight.self) { height in
            if height > 0 && abs(model.contentHeight - ceil(height)) > 0.5 {
                model.contentHeight = ceil(height)
            }
        }
        .frame(width: ThemePickerLayout.width, height: min(model.contentHeight, model.availableHeight))
        .background(theme.palette.paper)
        .foregroundStyle(theme.palette.ink)
        .tint(theme.palette.accent)
        .preferredColorScheme(theme.palette.isDark ? .dark : .light)
        .modifier(PopoverPaper(color: theme.palette.paper))
    }
}

private struct ThemePickerContent: View {
    @ObservedObject var theme: ThemeStore
    @ObservedObject var model: ThemeOrbModel
    @ObservedObject private var languageStore = AppLanguageStore.shared
    private var palette: ThemePalette { theme.palette }

    var body: some View {
        let _ = languageStore.effective
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                ThemeGroupTabs(selection: $model.group, palette: palette)
                Spacer(minLength: 0)
                Text(ThemePresets.all.first { $0.id == theme.presetID }?.localizedName ?? L("自定义"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
            }
            Group {
                if model.group == .collaborations {
                    VStack(spacing: 8) {
                        ForEach(model.group.presets) { preset in
                            presetButton(preset) {
                                if preset.id == ThemePresets.shinchan.id {
                                    ShinchanCover(name: preset.localizedName, selected: theme.presetID == preset.id, dark: theme.night)
                                } else if preset.id == ThemePresets.tiga.id {
                                    TigaCover(name: preset.localizedName, selected: theme.presetID == preset.id, dark: theme.night)
                                } else if let skin = HeroSkin(rawValue: preset.id) {
                                    HeroCover(skin: skin, name: preset.localizedName, selected: theme.presetID == preset.id, dark: theme.night)
                                } else {
                                    Text(preset.localizedName).frame(maxWidth: .infinity, minHeight: 44)
                                }
                            }
                        }
                    }
                } else {
                    HStack(spacing: 0) {
                        ForEach(model.group.presets) { preset in
                            presetButton(preset) {
                                ThemeSwatch(colors: preset.swatchColors(dark: theme.night), selected: theme.presetID == preset.id, ring: palette.ink)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .padding(.horizontal, -3)
                }
            }
            .padding(.top, 10)
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 20).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height), abs(value.translation.width) > 32,
                      let index = ThemePresetGroup.allCases.firstIndex(of: model.group) else { return }
                let next = min(ThemePresetGroup.allCases.count - 1, max(0, index + (value.translation.width < 0 ? 1 : -1)))
                model.group = ThemePresetGroup.allCases[next]
            })

            if model.group != .collaborations {
                divider
                HStack(alignment: .top, spacing: ThemePickerLayout.columnGap) {
                    VStack(alignment: .leading, spacing: 8) {
                        header(L("颜色"), trailing: nil)
                        ArcPolarField(theme: theme, model: model)
                            .frame(width: ThemePickerLayout.colorWidth).frame(maxHeight: .infinity)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        header(L("纸面"), trailing: theme.material.title)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(ThemeMaterial.allCases, id: \.self) { material in
                                MaterialChip(
                                    material: material,
                                    selected: theme.material == material && !palette.isFlat,
                                    hue: theme.textureHueBucket,
                                    palette: palette
                                ) {
                                    withAnimation(.easeInOut(duration: 0.15)) { theme.setMaterial(material) }
                                }
                            }
                        }
                        ThemeSlider(
                            title: L("纹理"),
                            value: theme.grain,
                            colors: [palette.ink.opacity(0.12), palette.ink.opacity(0.55)],
                            palette: palette,
                            onChange: { theme.setGrain($0) },
                            onBegin: { theme.beginLiveEdit() },
                            onEnd: { theme.endLiveEdit() }
                        ).padding(.top, 4)
                        ThemeSlider(
                            title: L("染色"),
                            value: theme.intensity,
                            colors: theme.colors.map { Color(nsColor: $0) },
                            palette: palette,
                            onChange: { theme.setIntensity($0) },
                            onBegin: { theme.beginLiveEdit() },
                            onEnd: { theme.endLiveEdit() }
                        )
                    }
                    .frame(maxWidth: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            divider
            HStack(alignment: .top, spacing: ThemePickerLayout.columnGap) {
                stackedOption(L("外观")) {
                    PillPicker(
                        options: AppearanceMode.allCases.map { ($0, $0.title) },
                        selection: theme.appearance,
                        palette: palette,
                        enabled: theme.mono == nil,
                        horizontalPadding: 10
                    ) { mode in
                        theme.setAppearance(mode)
                    }
                }
                Spacer(minLength: 0)
                stackedOption(L("小形象")) {
                    PillPicker(options: CompanionColorMode.allCases.map { ($0, $0.compactTitle) },
                        selection: theme.companionColorMode, palette: palette, horizontalPadding: 10) { mode in
                        theme.setCompanionColorMode(mode)
                    }
                }
            }
        }
        .padding(.horizontal, ThemePickerLayout.inset)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: ThemePickerLayout.width)
    }

    private func presetButton<Label: View>(_ preset: ThemePreset, @ViewBuilder label: () -> Label) -> some View {
        Button { theme.applyPreset(preset) } label: { label() }
            .buttonStyle(.plain)
            .accessibilityLabel(LF("主题：%@", preset.localizedName))
            .accessibilityValue(theme.presetID == preset.id ? L("已选中") : L("未选中"))
    }

    private var divider: some View {
        Rectangle().fill(palette.ink.opacity(0.08)).frame(height: 0.5).padding(.vertical, 12)
    }

    private func header(_ title: String, trailing: String?) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.ink.opacity(0.8))
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.muted)
            }
        }
    }

    private func stackedOption<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 11)).foregroundStyle(palette.muted)
            control()
        }
    }
}


/// Fixed-width tabs share one sliding selection capsule. Browsing groups never applies a theme.
private struct ThemeGroupTabs: View {
    @Binding var selection: ThemePresetGroup
    let palette: ThemePalette
    private let tabWidth: CGFloat = 58
    var body: some View {
        PillPicker(options: ThemePresetGroup.allCases.map { ($0, $0.localizedTitle) },
                   selection: selection, palette: palette,
                   itemWidth: tabWidth, itemHeight: 26, fontSize: 12) { selection = $0 }
            .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                let index = min(ThemePresetGroup.allCases.count - 1, max(0, Int((value.location.x - 2) / (tabWidth + 2))))
                selection = ThemePresetGroup.allCases[index]
            })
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
            .overlay(Circle().strokeBorder(ring.opacity(selected ? 0.55 : 0), lineWidth: 1.5))
            .contentShape(Circle())
    }
}

/// 自绘分段：系统分段控件自带内边距，右缘和下面的卡片对不齐。
struct PillPicker<Value: Hashable>: View {
    let options: [(Value, String)]
    let selection: Value
    let palette: ThemePalette
    var enabled = true
    var horizontalPadding: CGFloat = 11
    var itemWidth: CGFloat? = nil
    var itemHeight: CGFloat = 22
    var fontSize: CGFloat = 11
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight
    let onSelect: (Value) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                let selected = value == selection
                Button { onSelect(value) } label: {
                    Text(title)
                        .font(.system(size: fontSize, weight: .medium))
                        .foregroundStyle(selected ? palette.ink : palette.muted)
                        .padding(.horizontal, itemWidth == nil ? horizontalPadding : 0)
                        .frame(width: itemWidth, height: itemHeight)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(palette.cardStrong)
                                    .matchedGeometryEffect(id: "selection", in: highlight)
                                    .shadow(color: .black.opacity(palette.isDark ? 0.3 : 0.08), radius: 1.5, y: 0.5)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(palette.ink.opacity(0.07), in: Capsule())
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.86), value: selection)
        .opacity(enabled ? 1 : 0.45)
        .disabled(!enabled)
    }
}

/// 材质卡片：直接用主界面同一张纹理贴图，所见即所得。
struct MaterialChip: View {
    let material: ThemeMaterial
    let selected: Bool
    let hue: Int
    let palette: ThemePalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(palette.isFlat ? palette.card : palette.paper)
                    .overlay(
                        // 预览固定用较重档位，四种材质差别一眼可见
                        PaperGrainView(key: .init(material: material, amount: 1, hue: hue, dark: palette.isDark))
                            .equatable()
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(selected ? palette.ink.opacity(0.6) : palette.ink.opacity(0.1), lineWidth: selected ? 1.5 : 0.8)
                    )
                    .frame(height: 30)
                Text(material.title)
                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? palette.ink : palette.muted)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(LF("材质：%@", material.title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 色场：角度 = 色相，半径 = 明度（与 ThemeStore.buildColors 一致）；底栏增减和谐色。
struct ArcPolarField: View {
    var clock: ClockModel? = nil
    @ObservedObject var theme: ThemeStore
    @ObservedObject var model: ThemeOrbModel
    private let footerHeight: CGFloat = 40

    var body: some View {
        let palette = theme.palette
        VStack(spacing: 0) {
            GeometryReader { geo in
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                let maxR = min(center.x, center.y) - 12

                ZStack {
                    Circle()
                        // Tinted by the current harmony colours, so the disc follows the handles instead of showing a rainbow.
                        .fill(AngularGradient(colors: (theme.colors + theme.colors.prefix(1)).map { Color(nsColor: $0) }, center: .center))
                        .overlay(Circle().fill(RadialGradient(
                            colors: [palette.card.opacity(0.85), palette.card.opacity(0.25), .clear],
                            center: .center, startRadius: 0, endRadius: maxR
                        )))
                        .frame(width: maxR * 2, height: maxR * 2)
                        .opacity(palette.isDark ? 0.7 : 0.6)
                        .position(center)

                    ForEach(Array(handles(center: center, maxR: maxR).enumerated()), id: \.offset) { _, item in
                        Circle()
                            .fill(Color(nsColor: item.color))
                            .frame(width: item.isPrimary ? 20 : 13, height: item.isPrimary ? 20 : 13)
                            .overlay(Circle().stroke(Color.white.opacity(0.95), lineWidth: item.isPrimary ? 2.4 : 1.7))
                            .shadow(color: .black.opacity(0.25), radius: item.isPrimary ? 3 : 2, y: 1)
                            .position(item.point)
                    }
                }
                .allowsHitTesting(false)
                .frame(width: geo.size.width, height: geo.size.height)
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
                            theme.setFromPolar(
                                angleRadians: Double(atan2(dy, dx)),
                                normalizedRadius: min(1, Double(hypot(dx, dy) / maxR))
                            )
                        }
                        .onEnded { _ in
                            model.dragging = false
                            theme.endLiveEdit()
                        }
                )
            }

            HStack(spacing: 12) {
                countButton("minus", enabled: theme.colorCount > 1, help: L("减少和谐色")) { theme.removeLastColor() }
                HStack(spacing: 7) {
                    ForEach(theme.colors.indices, id: \.self) { index in
                        let isPrimary = theme.colorCount == 3 ? index == 1 : index == 0
                        Circle()
                            .fill(Color(nsColor: theme.colors[index]))
                            .frame(width: isPrimary ? 12 : 9, height: isPrimary ? 12 : 9)
                            .overlay(Circle().stroke(Color.white.opacity(0.95), lineWidth: 1.2))
                    }
                }
                .frame(minWidth: 44)
                countButton("plus", enabled: theme.colorCount < 3, help: L("增加和谐色")) { theme.addColor() }
            }
            .frame(maxWidth: .infinity)
            .frame(height: footerHeight)
            .overlay(alignment: .top) {
                Rectangle().fill(palette.ink.opacity(0.07)).frame(height: 0.7)
            }
        }
        .background {
            ZStack {
                palette.card
                if !palette.isFlat {
                    PaperGrainView(key: .init(
                        material: theme.material,
                        amount: theme.grain,
                        hue: theme.textureHueBucket,
                        dark: palette.isDark
                    ))
                    .equatable()
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.ink.opacity(0.08), lineWidth: 0.8))
    }

    private func countButton(_ symbol: String, enabled: Bool, help: String, action: @escaping () -> Void) -> some View {
        let ink = theme.palette.ink
        return Button(action: action) {
            PhosphorIcon(symbol, size: 11)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(ink.opacity(enabled ? 0.82 : 0.28))
                .frame(width: 26, height: 26)
                .background(Circle().fill(theme.palette.cardStrong))
                .overlay(Circle().stroke(ink.opacity(enabled ? 0.16 : 0.08), lineWidth: 0.9))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)

    }

    private struct Handle {
        var point: CGPoint
        var color: NSColor
        var isPrimary: Bool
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

/// 标题 + 百分比 + 渐变滑杆；纹理与染色共用。
struct ThemeSlider: View {
    let title: String
    let value: Double
    let colors: [Color]
    let palette: ThemePalette
    let onChange: (Double) -> Void
    var onBegin: () -> Void = {}
    var onEnd: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.ink.opacity(0.55))
                Spacer(minLength: 0)
                Text("\(Int((value * 100).rounded()))%")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(palette.muted)
            }
            GeometryReader { geo in
                let thumb: CGFloat = 16
                let span = max(geo.size.width - thumb, 1)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(colors: colors.count > 1 ? colors : colors + colors, startPoint: .leading, endPoint: .trailing))
                        .frame(height: 6)
                        .overlay(Capsule().stroke(palette.ink.opacity(0.08), lineWidth: 0.6))
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().stroke(palette.ink.opacity(0.25), lineWidth: 0.8))
                        .shadow(color: .black.opacity(0.15), radius: 1.5, y: 0.5)
                        .frame(width: thumb, height: thumb)
                        .offset(x: CGFloat(min(1, max(0, value))) * span)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            onBegin()
                            onChange(min(1, max(0, Double((drag.location.x - thumb / 2) / span))))
                        }
                        .onEnded { _ in onEnd() }
                )
            }
            .frame(height: 18)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(Int((value * 100).rounded()))%")
        .accessibilityAdjustableAction { direction in
            onChange(min(1, max(0, value + (direction == .increment ? 0.05 : -0.05))))
        }
    }
}

