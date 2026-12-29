import AppKit
import SwiftUI
let titlebarHeight: CGFloat = 40
let titlebarHit: CGFloat = 22
private enum ThemePickerLayout { static let width: CGFloat = 296
    static let inset: CGFloat = 12
    static let columnGap: CGFloat = 10 }
enum ThemePresetGroup: String, CaseIterable {
    case presets = "预设", custom = "定制", collaborations = "联名"
    var localizedTitle: String { L(rawValue) }
    var presets: [ThemePreset] { switch self {
        case .presets: return ThemePresets.standard
        case .custom: return ThemePresets.custom
        case .collaborations: return ThemePresets.collaborations } }
    static func containing(_ id: String?) -> ThemePresetGroup { guard let id else { return .presets }
        return allCases.first { group in group.presets.contains { $0.id == id } } ?? .presets } }
final class ThemeOrbModel: ObservableObject {
    @Published var open = false
    @Published var group: ThemePresetGroup = .presets
    @Published var hovering = false
    @Published var dragging = false
    @Published var contentHeight: CGFloat = 600
    @Published var availableHeight: CGFloat = 680 }
struct ThemeOrbButton: View {
    @ObservedObject var theme: ThemeStore
    var compact = false
    var onOpenChange: ((Bool) -> Void)? = nil
    @StateObject private var model = ThemeOrbModel()
    private var orbColors: [Color] { theme.palette.stops }
    private var orbAccent: Color { theme.palette.accent }
    @MainActor private static var measuredHeights: [ThemePresetGroup: CGFloat] = [:]
    var body: some View { Button { if !model.open { model.group = .containing(theme.presetID)
                let screen = NSApp.keyWindow?.screen ?? NSApp.mainWindow?.screen ?? NSScreen.main
                model.availableHeight = max(240, (screen?.visibleFrame.height ?? 800) - 96)
                if let cached = Self.measuredHeights[model.group] {
                    model.contentHeight = cached
                } else {
                    let measurement = NSHostingView(rootView: ThemePickerContent(theme: theme, model: model))
                    measurement.layoutSubtreeIfNeeded()
                    let height = ceil(measurement.fittingSize.height)
                    Self.measuredHeights[model.group] = height
                    model.contentHeight = height
                } }
            model.open.toggle()
        } label: { ZStack { Circle().fill(AngularGradient(colors: orbColors + [orbColors.first ?? orbAccent], center: .center))
                Circle().fill(RadialGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.05), .clear], center: .topLeading, startRadius: 0, endRadius: 10))
            }.frame(width: compact ? 12 : 14, height: compact ? 12 : 14).overlay { let orbSize: CGFloat = compact ? 12 : 14
                if theme.palette.isTiga { ZStack { Circle().stroke(LinearGradient(colors: [TigaColors.gold, TigaColors.cyan], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
                        TigaDiamondGlyph(size: 4.5, color: TigaColors.gold, glow: TigaColors.cyan).offset(y: -(orbSize * 0.5 + 1.5))
                    }.allowsHitTesting(false)
                } else if theme.palette.heroSkin == .ironMan { Circle().stroke(HeroSkin.ironMan.display.opacity(theme.palette.isDark ? 0.92 : 0.78), style: StrokeStyle(lineWidth: 1.25, dash: [4.2, 2.2]))
                        .frame(width: orbSize + 3, height: orbSize + 3).shadow(color: HeroSkin.ironMan.display.opacity(0.45), radius: 1.5).allowsHitTesting(false)
                } else if theme.palette.heroSkin == .wukong { ZStack { Circle().stroke(HeroSkin.wukong.foil, lineWidth: 1.2)
                        WukongCrestGlyph(size: 6, color: HeroSkin.wukong.foil).offset(y: -(orbSize * 0.5 + 1.5))
                    }.allowsHitTesting(false)
                } else if theme.palette.heroSkin == .batman { ZStack { Circle().stroke(HeroSkin.batman.foil, lineWidth: 1.2)
                        Canvas { ctx, sz in
                            let cx = sz.width * 0.5
                            for side: CGFloat in [-1, 1] { var ear = Path()
                                ear.move(to: CGPoint(x: cx + side * 4.8, y: 4.2))
                                ear.addLine(to: CGPoint(x: cx + side * 5.8, y: 0.2))
                                ear.addLine(to: CGPoint(x: cx + side * 2.2, y: 2.8))
                                ear.closeSubpath()
                                ctx.fill(ear, with: .color(Color(hex: 0x181D27)))
                                ctx.stroke(ear, with: .color(HeroSkin.batman.foil), lineWidth: 0.75) }
                        }.frame(width: orbSize + 4, height: orbSize + 6).offset(y: -2)
                    }.allowsHitTesting(false)
                } else { Circle().stroke(Color.white.opacity(0.7), lineWidth: 1) }
            }.shadow(color: orbAccent.opacity(0.35), radius: model.hovering ? 5 : 2, y: 0.5).scaleEffect(model.hovering ? 1.08 : 1).frame(width: titlebarHit, height: titlebarHeight).contentShape(Rectangle())
        }.buttonStyle(SiliconeIconButtonStyle()).onHover { model.hovering = $0 }.accessibilityLabel(L("创作主题")).popover(isPresented: $model.open, arrowEdge: .bottom) { ThemePickerPopover(theme: theme, model: model)
        }.onChange(of: model.open) { open in
            onOpenChange?(open) } } }
private struct ThemePanelHeight: PreferenceKey { static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) } }
struct ThemePickerPopover: View {
    @ObservedObject var theme: ThemeStore
    @ObservedObject var model: ThemeOrbModel
    var body: some View { ScrollView(.vertical, showsIndicators: model.contentHeight > model.availableHeight) { ThemePickerContent(theme: theme, model: model).background(GeometryReader { geometry in
                    Color.clear.preference(key: ThemePanelHeight.self, value: geometry.size.height)})
        }.onPreferenceChange(ThemePanelHeight.self) { height in
            if height > 0 && abs(model.contentHeight - ceil(height)) > 0.5 { model.contentHeight = ceil(height) }
        }.frame(width: ThemePickerLayout.width, height: min(model.contentHeight, model.availableHeight)).background(theme.palette.paper).foregroundStyle(theme.palette.ink)
        .tint(theme.palette.accent).preferredColorScheme(theme.palette.isDark ? .dark : .light).modifier(PopoverPaper(color: theme.palette.paper)) } }
private struct ThemePickerContent: View {
    @ObservedObject var theme: ThemeStore
    @ObservedObject var model: ThemeOrbModel
    @ObservedObject private var languageStore = AppLanguageStore.shared
    private var palette: ThemePalette { theme.palette }
    var body: some View { let _ = languageStore.effective
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                ThemeGroupTabs(selection: $model.group, palette: palette)
                Spacer(minLength: 0)
                Text(ThemePresets.all.first { $0.id == theme.presetID }?.localizedName ?? L("自定义"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
            }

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
                .padding(.top, 10)
                .contentShape(Rectangle())
                .simultaneousGesture(groupSwipeGesture)

                divider
                HStack(alignment: .top, spacing: ThemePickerLayout.columnGap) {
                    stackedOption(L("外观")) {
                        PillPicker(options: AppearanceMode.allCases.map { ($0, $0.title) }, selection: theme.appearance, palette: palette, enabled: theme.mono == nil, horizontalPadding: 10) { mode in
                            theme.setAppearance(mode)
                        }
                    }
                    Spacer(minLength: 0)
                    stackedOption(L("小形象")) {
                        PillPicker(options: CompanionColorMode.allCases.map { ($0, $0.compactTitle) }, selection: theme.companionColorMode, palette: palette, horizontalPadding: 10) { mode in
                            theme.setCompanionColorMode(mode)
                        }
                    }
                }
            } else {
                // Dotted color pad with integrated Auto / Light / Dark toggles, #HEX pill, and − / + harmony controls
                ArcPolarField(theme: theme, model: model)
                    .frame(height: 172)
                    .padding(.top, 10)

                // Preset swatches directly under the pad
                HStack(spacing: 0) {
                    ForEach(model.group.presets) { preset in
                        presetButton(preset) {
                            ThemeSwatch(colors: preset.swatchColors(dark: theme.night), selected: theme.presetID == preset.id, ring: palette.ink, size: 21)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(ColorPillButtonStyle())
                    }
                }
                .padding(.horizontal, -3)
                .padding(.top, 10)
                .contentShape(Rectangle())
                .simultaneousGesture(groupSwipeGesture)

                // Wave intensity slider + dotted grain & material dial (vertically centered together)
                VStack(spacing: 4) {
                    HStack(alignment: .center, spacing: 14) {
                        WaveSlider(
                            value: theme.intensity,
                            palette: palette,
                            onChange: { theme.setIntensity($0) },
                            onBegin: { theme.beginLiveEdit() },
                            onEnd: { theme.endLiveEdit() }
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)

                        GrainDial(
                            value: theme.grain,
                            material: theme.material,
                            hue: theme.textureHueBucket,
                            palette: palette,
                            onChangeGrain: { theme.setGrain($0) },
                            onCycleMaterial: { cycleMaterial() },
                            onBegin: { theme.beginLiveEdit() },
                            onEnd: { theme.endLiveEdit() }
                        )
                        .frame(width: 54, height: 54)
                    }

                    // Shared baseline captions for both controls
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        HStack(spacing: 4) {
                            Text(L("染色"))
                                .foregroundStyle(palette.muted)
                            Text("\(Int((theme.intensity * 100).rounded()))%")
                                .monospacedDigit()
                                .foregroundStyle(palette.ink.opacity(0.65))
                        }
                        .padding(.leading, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Text(theme.grain <= 0.001 ? L("纹理") : theme.material.title)
                            .foregroundStyle(palette.muted)
                            .lineLimit(1)
                            .frame(width: 54, alignment: .center)
                    }
                    .font(.system(size: 10, weight: .medium))
                }
                .padding(.top, 10)

                divider
                HStack(alignment: .center, spacing: 10) {
                    Text(L("小形象"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.muted)
                    Spacer(minLength: 0)
                    PillPicker(options: CompanionColorMode.allCases.map { ($0, $0.compactTitle) }, selection: theme.companionColorMode, palette: palette, horizontalPadding: 9, itemHeight: 20, fontSize: 10.5) { mode in
                        theme.setCompanionColorMode(mode)
                    }
                }
            }
        }
        .padding(.horizontal, ThemePickerLayout.inset)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: ThemePickerLayout.width)
    }

    private var groupSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 20).onEnded { value in
            guard abs(value.translation.width) > abs(value.translation.height),
                  abs(value.translation.width) > 32,
                  let index = ThemePresetGroup.allCases.firstIndex(of: model.group) else { return }
            let next = min(ThemePresetGroup.allCases.count - 1, max(0, index + (value.translation.width < 0 ? 1 : -1)))
            model.group = ThemePresetGroup.allCases[next]
        }
    }

    private func cycleMaterial() {
        let all = ThemeMaterial.allCases
        if theme.grain <= 0.001 {
            theme.setMaterial(all[0])
            theme.setGrain(0.6)
            return
        }
        if let idx = all.firstIndex(of: theme.material), idx + 1 < all.count {
            theme.setMaterial(all[idx + 1])
        } else {
            theme.setGrain(0)
        }
    }

    private func presetButton<Label: View>(_ preset: ThemePreset, @ViewBuilder label: () -> Label) -> some View {
        Button { theme.applyPreset(preset) } label: { label() }
            .buttonStyle(.plain)
            .accessibilityLabel(LF("主题：%@", preset.localizedName))
            .accessibilityValue(theme.presetID == preset.id ? L("已选中") : L("未选中"))
    }
    private var divider: some View { Rectangle().fill(palette.ink.opacity(0.08)).frame(height: 0.5).padding(.vertical, 9) }
    private func stackedOption<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 11)).foregroundStyle(palette.muted)
            control()
        }
    }
}

private struct ColorPillButtonStyle: ButtonStyle {
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : (isHovered ? 1.08 : 1))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }
}
private struct ThemeGroupTabs: View {
    @Binding var selection: ThemePresetGroup
    let palette: ThemePalette
    private let tabWidth: CGFloat = 52
    var body: some View { PillPicker(options: ThemePresetGroup.allCases.map { ($0, $0.localizedTitle) }, selection: selection, palette: palette,
                   itemWidth: tabWidth, itemHeight: 24, fontSize: 11.5) { selection = $0 }.simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                let index = min(ThemePresetGroup.allCases.count - 1, max(0, Int((value.location.x - 2) / (tabWidth + 2))))
                selection = ThemePresetGroup.allCases[index]}) } }
private struct PopoverPaper: ViewModifier { var color: Color
    func body(content: Content) -> some View { if #available(macOS 13.3, *) { content.presentationBackground(color)
        } else { content } } }
struct ThemeSwatch: View { let colors: [Color]
    var selected = false
    var ring: Color = .black
    var size: CGFloat = 22
    var body: some View { Circle().fill(AngularGradient(colors: colors + [colors.first ?? .gray], center: .center, angle: .degrees(-90))).frame(width: size, height: size)
            .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 1.2)).overlay(Circle().stroke(Color.gray.opacity(0.35), lineWidth: 0.5))
            .shadow(color: (colors.first ?? .black).opacity(0.3), radius: selected ? 4 : 1.5, y: 0.5).padding(3).overlay(Circle().strokeBorder(ring.opacity(selected ? 0.55 : 0), lineWidth: 1.5)).contentShape(Circle()) } }
struct PillPicker<Value: Hashable>: View { let options: [(Value, String)]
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
    var body: some View { HStack(spacing: 2) { ForEach(options, id: \.0) { value, title in
                let selected = value == selection
                Button { onSelect(value) } label: { Text(title).font(.system(size: fontSize, weight: .medium)).foregroundStyle(selected ? palette.ink : palette.muted)
                        .padding(.horizontal, itemWidth == nil ? horizontalPadding : 0).frame(width: itemWidth, height: itemHeight).background { if selected {
                                Capsule().fill(palette.cardStrong).matchedGeometryEffect(id: "selection", in: highlight).shadow(color: .black.opacity(palette.isDark ? 0.3 : 0.08), radius: 1.5, y: 0.5) }
                        }.contentShape(Capsule())
                }.buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(selected ? .isSelected : []) }
        }.padding(2).background(palette.ink.opacity(0.07), in: Capsule()).animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.86), value: selection).opacity(enabled ? 1 : 0.45).disabled(!enabled) } }
struct ArcPolarField: View {
    var clock: ClockModel? = nil
    @ObservedObject var theme: ThemeStore
    @ObservedObject var model: ThemeOrbModel
    @State private var hoveredKnob: Int?
    @State private var copiedHex = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var displayedPrimaryColor: NSColor {
        let palette = theme.palette
        if theme.mono == .terminal { return palette.nsAccent }
        switch theme.presetID {
        case ThemePresets.mono.id:
            return palette.nsPaper
        case ThemePresets.glass.id:
            return theme.night ? ThemePalette.rgb(0x8A91B8) : ThemePalette.rgb(0xC6C2EE)
        case ThemePresets.silicone.id:
            return palette.nsAccent
        case ThemePresets.blueprint.id:
            return palette.nsPaper
        case ThemePresets.pixel.id:
            return ThemePalette.rgb(0xFFD565)
        default:
            return theme.colorCount == 3 && theme.colors.count > 1 ? theme.colors[1] : (theme.colors.first ?? .gray)
        }
    }

    private var primaryHex: String {
        let color = displayedPrimaryColor
        guard let rgb = color.usingColorSpace(.sRGB) else { return "#------" }
        let r = max(0, min(255, Int((rgb.redComponent * 255).rounded())))
        let g = max(0, min(255, Int((rgb.greenComponent * 255).rounded())))
        let b = max(0, min(255, Int((rgb.blueComponent * 255).rounded())))
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    var body: some View {
        let palette = theme.palette
        let ink = palette.ink
        GeometryReader { geo in
            let size = geo.size
            // Reserve safe vertical bands for the top appearance bar and bottom #HEX / − + bar
            // so color knobs never collide with controls even at radius = 1.0.
            let safeTop: CGFloat = 41
            let safeBottom: CGFloat = size.height - 34
            let center = CGPoint(x: size.width / 2, y: (safeTop + safeBottom) / 2)
            let maxR = max(20, min((size.width / 2) - 22, (safeBottom - safeTop) / 2 - 15))
            ZStack {
                // Cached dotted pad background (Equatable so 120fps knob drags don't redraw ~1,800 dots)
                DottedPadGrid(ink: ink, isDark: palette.isDark)
                    .equatable()
                    .allowsHitTesting(false)

                // Interactive drag surface (sits underneath top/bottom controls)
                Color.clear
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

                // Floating color knobs (Arc/Cra style)
                ForEach(Array(handles(center: center, maxR: maxR).enumerated()), id: \.offset) { idx, item in
                    let diameter: CGFloat = item.isPrimary ? 28 : 19
                    let ringWidth: CGFloat = item.isPrimary ? 3.0 : 2.0
                    let scale: CGFloat = model.dragging ? 0.94 : (hoveredKnob != nil ? 1.07 : 1)
                    Circle()
                        .fill(Color(nsColor: item.color))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.96), lineWidth: ringWidth))
                        .shadow(color: .black.opacity(0.22), radius: item.isPrimary ? 3 : 2, y: 1)
                        .frame(width: diameter, height: diameter)
                        .scaleEffect(scale)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hoveredKnob != nil)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: model.dragging)
                        .onHover { inside in
                            if inside { hoveredKnob = idx } else if hoveredKnob == idx { hoveredKnob = nil }
                        }
                        .position(item.point)
                        .allowsHitTesting(false)
                }

                // Top: Auto / Light / Dark icon toggles
                VStack(spacing: 0) {
                    PadAppearanceToggles(
                        selection: theme.appearance,
                        palette: palette,
                        enabled: theme.mono == nil
                    ) { mode in
                        theme.setAppearance(mode)
                    }
                    .padding(.top, 9)

                    Spacer(minLength: 0)

                    // Bottom: #HEX badge (left) and − / + controls (center)
                    ZStack {
                        HStack {
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(primaryHex, forType: .string)
                                withAnimation(.easeOut(duration: 0.14)) { copiedHex = true }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                    withAnimation(.easeOut(duration: 0.18)) { copiedHex = false }
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    if copiedHex {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 8, weight: .bold))
                                    }
                                    Text(primaryHex)
                                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                                }
                                .foregroundStyle(ink.opacity(copiedHex ? 0.88 : 0.58))
                                .padding(.horizontal, 6.5)
                                .frame(height: 20)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(ink.opacity(palette.isDark ? 0.11 : 0.07))
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .help(L("复制主色 Hex"))
                            Spacer(minLength: 0)
                        }

                        HStack(spacing: 14) {
                            padCountButton("minus", enabled: theme.colorCount > 1, help: L("减少和谐色")) {
                                theme.removeLastColor()
                            }
                            padCountButton("plus", enabled: theme.colorCount < 3, help: L("增加和谐色")) {
                                theme.addColor()
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 9)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(ink.opacity(0.055), lineWidth: 0.6)
        )
    }

    private func padCountButton(_ symbol: String, enabled: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(theme.palette.ink.opacity(enabled ? 0.58 : 0.2))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .help(help)
    }

    private struct Handle {
        var point: CGPoint
        var color: NSColor
        var isPrimary: Bool
    }

    private func handles(center: CGPoint, maxR: CGFloat) -> [Handle] {
        let palette = theme.palette
        if theme.presetID == ThemePresets.mono.id {
            return [
                Handle(point: CGPoint(x: center.x - 10, y: center.y), color: palette.nsPaper, isPrimary: true),
                Handle(point: CGPoint(x: center.x + 12, y: center.y), color: palette.nsInk, isPrimary: false)
            ]
        }
        if theme.mono == .terminal ||
            theme.presetID == ThemePresets.glass.id ||
            theme.presetID == ThemePresets.silicone.id ||
            theme.presetID == ThemePresets.blueprint.id ||
            theme.presetID == ThemePresets.pixel.id {
            let color = displayedPrimaryColor
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
            (color.usingColorSpace(.sRGB) ?? color).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            let angle = CGFloat(Double(h) * 2 * .pi)
            let dist = maxR * CGFloat(max(0.25, min(0.82, Double(s) * 0.85)))
            return [Handle(point: CGPoint(x: center.x + cos(angle) * dist, y: center.y + sin(angle) * dist), color: color, isPrimary: true)]
        }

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

private struct DottedPadGrid: View, Equatable {
    let ink: Color
    let isDark: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(ink.opacity(isDark ? 0.055 : 0.038))
            Canvas { ctx, s in
                var path = Path()
                for x in stride(from: 4.5, to: s.width - 2, by: 5) {
                    for y in stride(from: 4.5, to: s.height - 2, by: 5) {
                        path.addEllipse(in: CGRect(x: x - 0.5, y: y - 0.5, width: 1, height: 1))
                    }
                }
                ctx.fill(path, with: .color(ink.opacity(isDark ? 0.14 : 0.11)))
            }
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .drawingGroup()
    }
}

private struct PadAppearanceToggles: View {
    let selection: AppearanceMode
    let palette: ThemePalette
    var enabled: Bool = true
    let onSelect: (AppearanceMode) -> Void
    @State private var hovered: AppearanceMode?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let items: [(AppearanceMode, String)] = [
        (.system, "sparkles"),
        (.light, "sun.max.fill"),
        (.dark, "moon.stars.fill")
    ]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Self.items, id: \.0) { mode, symbol in
                let chosen = selection == mode
                let hot = hovered == mode
                Button { onSelect(mode) } label: {
                    Image(systemName: symbol)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(palette.ink.opacity(chosen ? 0.86 : 0.52))
                        .scaleEffect(hot && enabled && !reduceMotion ? 1.1 : 1)
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(palette.ink.opacity((chosen || (hot && enabled)) ? (palette.isDark ? 0.16 : 0.11) : 0))
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { hovered = mode } else if hovered == mode { hovered = nil }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hot)
                .accessibilityLabel(mode.title)
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .help(mode.title)
            }
        }
        .opacity(enabled ? 1 : 0.4)
        .disabled(!enabled)
    }
}

/// Arc/Cra-inspired wave slider for color intensity (染色).
private struct WaveSlider: View {
    let value: Double
    let palette: ThemePalette
    let onChange: (Double) -> Void
    var onBegin: () -> Void = {}
    var onEnd: () -> Void = {}
    @State private var hovered = false
    @State private var dragging = false
    @State private var lastStep = -1

    var body: some View {
        let ink = palette.ink
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let inset: CGFloat = 10
            let span = max(w - 2 * inset, 1)
            let clamped = min(1, max(0, value))
            let x = inset + span * CGFloat(clamped)
            let amp = CGFloat(clamped) * 7.5
            let wave = Path { p in
                for px in stride(from: inset, through: w - inset, by: 1.5) {
                    let progress = (px - inset) / span
                    let y = h / 2 - amp * sin(progress * CGFloat.pi * 12)
                    if px == inset { p.move(to: CGPoint(x: px, y: y)) } else { p.addLine(to: CGPoint(x: px, y: y)) }
                }
            }
            let style = StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round)
            let held = hovered || dragging
            let thumbW: CGFloat = (9.5 + CGFloat(clamped) * 3.0) * (held ? 1.08 : 1)
            let thumbH: CGFloat = (24 + CGFloat(clamped) * 6.0) * (held ? 1.06 : 1)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(ink.opacity(palette.isDark ? 0.12 : 0.085))
                    .frame(height: 11)
                wave.stroke(ink.opacity(palette.isDark ? 0.22 : 0.13), style: style)
                wave.stroke(ink.opacity(palette.isDark ? 0.72 : 0.46), style: style)
                    .mask(Rectangle().frame(width: x).frame(maxWidth: .infinity, alignment: .leading))
                Capsule()
                    .fill(Color.white)
                    .shadow(color: .black.opacity(palette.isDark ? 0.35 : 0.16), radius: 2.5, y: 1)
                    .frame(width: thumbW, height: thumbH)
                    .position(x: x, y: h / 2)
                    .animation(.spring(response: 0.22, dampingFraction: 0.76), value: held)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        if !dragging {
                            dragging = true
                            onBegin()
                        }
                        let next = min(1, max(0, Double((g.location.x - inset) / span)))
                        let step = Int((next * 10).rounded())
                        if step != lastStep {
                            lastStep = step
                            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        }
                        onChange(next)
                    }
                    .onEnded { _ in
                        dragging = false
                        onEnd()
                    }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("染色"))
        .accessibilityValue("\(Int((value * 100).rounded()))%")
        .accessibilityAdjustableAction { direction in
            onChange(min(1, max(0, value + (direction == .increment ? 0.05 : -0.05))))
        }
    }
}

/// Arc/Cra-inspired circular dotted dial for grain strength (纹理) & paper material cycling (纸面).
private struct GrainDial: View {
    let value: Double
    let material: ThemeMaterial
    let hue: Int
    let palette: ThemePalette
    let onChangeGrain: (Double) -> Void
    let onCycleMaterial: () -> Void
    var onBegin: () -> Void = {}
    var onEnd: () -> Void = {}

    @State private var dragging = false
    @State private var lastStep = -1

    private let dotCount = 20
    private let ringRadius: CGFloat = 23.5
    private let discSize: CGFloat = 30

    private func isOnCentre(_ p: CGPoint, _ c: CGPoint) -> Bool {
        hypot(p.x - c.x, p.y - c.y) <= discSize / 2
    }

    var body: some View {
        let ink = palette.ink
        let clamped = min(1, max(0, value))
        let litCount = Int((clamped * Double(dotCount)).rounded())
        GeometryReader { geo in
            let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let knobAngle = clamped * 2 * .pi - .pi / 2
            ZStack {
                ForEach(0..<dotCount, id: \.self) { i in
                    let a = Double(i) / Double(dotCount) * 2 * .pi - .pi / 2
                    let lit = clamped > 0.001 && i <= litCount
                    Circle()
                        .fill(ink.opacity(lit ? (palette.isDark ? 0.72 : 0.56) : (palette.isDark ? 0.18 : 0.14)))
                        .frame(width: 3.5, height: 3.5)
                        .position(x: c.x + ringRadius * cos(a), y: c.y + ringRadius * sin(a))
                }

                if clamped > 0.001 {
                    Circle()
                        .fill(ink.opacity(palette.isDark ? 0.14 : 0.09))
                        .overlay(
                            PaperGrainView(key: .init(material: material, amount: max(0.55, clamped), hue: hue, dark: palette.isDark))
                                .equatable()
                        )
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(ink.opacity(0.16), lineWidth: 0.9))
                        .frame(width: discSize, height: discSize)
                } else {
                    Circle()
                        .strokeBorder(ink.opacity(0.16), lineWidth: 1)
                        .frame(width: discSize, height: discSize)
                }

                Capsule()
                    .fill(Color.white)
                    .shadow(color: .black.opacity(palette.isDark ? 0.35 : 0.18), radius: 2, y: 0.8)
                    .frame(width: 5.5, height: 11.5)
                    .rotationEffect(.radians(knobAngle + .pi / 2))
                    .position(x: c.x + ringRadius * cos(knobAngle), y: c.y + ringRadius * sin(knobAngle))
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        guard !isOnCentre(g.startLocation, c) else { return }
                        if !dragging {
                            dragging = true
                            onBegin()
                        }
                        var a = atan2(g.location.y - c.y, g.location.x - c.x) + .pi / 2
                        if a < 0 { a += 2 * .pi }
                        let step = Int((a / (2 * .pi) * Double(dotCount)).rounded()) % (dotCount + 1)
                        let stepped = min(1, max(0, Double(step) / Double(dotCount)))
                        if step != lastStep {
                            lastStep = step
                            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        }
                        onChangeGrain(stepped)
                    }
                    .onEnded { g in
                        if dragging {
                            dragging = false
                            onEnd()
                            return
                        }
                        if isOnCentre(g.startLocation, c), isOnCentre(g.location, c) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                            onCycleMaterial()
                        }
                    }
            )
        }
        .help(L("拖动外圈调节纹理，点击中心切换纸面"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LF("纹理：%@", material.title))
        .accessibilityValue("\(Int((value * 100).rounded()))%")
    }
}
