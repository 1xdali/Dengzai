import AppKit
import SwiftUI

let titlebarHeight: CGFloat = 40
let titlebarHit: CGFloat = 22

final class ThemeOrbModel: ObservableObject {
    @Published var open = false
    @Published var hovering = false
    @Published var dragging = false
    @Published var contentHeight: CGFloat = 600
    @Published var availableHeight: CGFloat = 680
}

/// 标题栏 Arc 风格主题色球。
struct ThemeOrbButton: View {
    @ObservedObject var theme: ThemeStore
    var compact = false
    @StateObject private var model = ThemeOrbModel()
    private var orbColors: [Color] { theme.palette.stops }
    private var orbAccent: Color { theme.palette.accent }

    var body: some View {
        Button {
            if !model.open {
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
            .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 1))
            .shadow(color: orbAccent.opacity(0.35), radius: model.hovering ? 5 : 2, y: 0.5)
            .scaleEffect(model.hovering ? 1.08 : 1)
            .frame(width: titlebarHit, height: titlebarHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { model.hovering = $0 }

        .accessibilityLabel("文本主题")
        .popover(isPresented: $model.open, arrowEdge: .bottom) {
            ThemePickerPopover(theme: theme, model: model)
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
        .frame(width: 372, height: min(model.contentHeight, model.availableHeight))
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
    private var palette: ThemePalette { theme.palette }
    private static let width: CGFloat = 372
    private static let inset: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header("预设", trailing: ThemePresets.all.first { $0.id == theme.presetID }?.name ?? "自定义")
            // 色样均分整行；-3 抵消选中描边留出的外圈，让首尾色样贴齐内容线
            HStack(spacing: 0) {
                ForEach(ThemePresets.all.filter { $0.glintIndex == nil }) { preset in
                    if preset.id == "white" {
                        Rectangle().fill(palette.ink.opacity(0.18)).frame(width: 1, height: 24).padding(.horizontal, 5)
                    }
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { theme.applyPreset(preset) }
                    } label: {
                        ThemeSwatch(colors: preset.resultColors.map { Color(nsColor: $0) }, selected: theme.presetID == preset.id, ring: palette.ink)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("预设：\(preset.name)")
                }
            }
            .padding(.horizontal, -3)
            .padding(.top, 8)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 8) {
                ForEach(ThemePresets.glint.filter { $0.name != "Phosphor" }) { preset in
                    Button { theme.applyPreset(preset) } label: {
                        VStack(spacing: 3) {
                            ThemeSwatch(colors: preset.resultColors.map { Color(nsColor: $0) }, selected: theme.presetID == preset.id, ring: palette.ink)
                            Text(preset.name).font(.system(size: 10)).foregroundStyle(palette.muted).lineLimit(1)
                        }
                    }.buttonStyle(.plain).accessibilityLabel("主题：" + preset.name)
                }
            }.padding(.top, 6)

            divider
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    header("颜色", trailing: nil)
                    ArcPolarField(theme: theme, model: model)
                        .frame(width: 164).frame(maxHeight: .infinity)
                }
                VStack(alignment: .leading, spacing: 8) {
                    header("纸面", trailing: theme.material.title)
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
                        title: "纹理",
                        value: theme.grain,
                        colors: [palette.ink.opacity(0.12), palette.ink.opacity(0.55)],
                        palette: palette,
                        onChange: { theme.setGrain($0) },
                        onBegin: { theme.beginLiveEdit() },
                        onEnd: { theme.endLiveEdit() }
                    ).padding(.top, 4)
                    ThemeSlider(
                        title: "染色",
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

            divider
            HStack(alignment: .top, spacing: 16) {
                stackedOption("外观") {
                    PillPicker(
                        options: AppearanceMode.allCases.map { ($0, $0.title) },
                        selection: theme.appearance,
                        palette: palette,
                        enabled: theme.mono == nil && !theme.isGlint,
                        horizontalPadding: 10
                    ) { mode in
                        withAnimation(.easeInOut(duration: 0.18)) { theme.setAppearance(mode) }
                    }
                }
                Spacer(minLength: 0)
                stackedOption("小形象") {
                    PillPicker(options: CompanionColorMode.allCases.map { ($0, $0.compactTitle) },
                        selection: theme.companionColorMode, palette: palette, horizontalPadding: 10) { mode in
                        theme.setCompanionColorMode(mode)
                    }
                }
            }
        }
        .padding(.horizontal, Self.inset)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: Self.width)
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
    let onSelect: (Value) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                let selected = value == selection
                Button { onSelect(value) } label: {
                    Text(title)
                        .font(.system(size: 11, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? palette.ink : palette.muted)
                        .padding(.horizontal, horizontalPadding)
                        .frame(height: 22)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(palette.cardStrong)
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
        .accessibilityLabel("材质：\(material.title)")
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
                countButton("minus", enabled: theme.colorCount > 1, help: "减少和谐色") { theme.removeLastColor() }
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
                countButton("plus", enabled: theme.colorCount < 3, help: "增加和谐色") { theme.addColor() }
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

struct ClockThemeCatalog: View {
    @ObservedObject var model: ClockModel
    var body: some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:3),spacing:10) {
            ForEach(clockThemes.indices,id:\.self) { index in
                let theme = clockThemes[index]
                Button { model.themeIndex = index } label: {
                    ClockThemePreview(theme:theme,style:model.fontStyle)
                        .frame(height:54)
                        .overlay(RoundedRectangle(cornerRadius:theme.isPhosphor ? 0 : 8)
                            .stroke(Color(hex:theme.glow).opacity(model.themeIndex == index ? 1 : 0.2),lineWidth:model.themeIndex == index ? 2 : 0.5))
                }.buttonStyle(.plain).accessibilityLabel("时钟主题：" + (theme.isPhosphor ? "终端 · Phosphor" : theme.name))
                    .accessibilityAddTraits(model.themeIndex == index ? .isSelected : [])
            }
        }
    }
}
struct ClockThemePreview: View {
    let theme:ClockTheme
    let style:ClockFontStyle
    var body: some View {
        ClockDigits(text:"12:30",size:20,style:style,terminal:theme.isPhosphor)
            .foregroundStyle(theme.isPhosphor ? Color(hex:theme.glow) : .white)
            .shadow(color:Color(hex:theme.glow).opacity(theme.isPhosphor ? 0.3 : 0.7),radius:3)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(LinearGradient(colors:[Color(hex:theme.baseTop),Color(hex:theme.baseBottom)],startPoint:.topLeading,endPoint:.bottomTrailing))
            .overlay { if theme.isPhosphor { PhosphorScreenTexture().allowsHitTesting(false) } }
            .clipShape(RoundedRectangle(cornerRadius:theme.isPhosphor ? 0 : 8))
    }
}

/// Clock-only theme entry. Uses the same arrowless, theme-colored panel as flights.
struct ClockThemeOrbButton: View {
    @ObservedObject var model: ClockModel
    @State private var selection: ClockControlPanel?
    @State private var hovering = false
    var body: some View {
        Button { selection = selection == nil ? .theme : nil } label: {
            RoundedRectangle(cornerRadius:3).fill(AngularGradient(colors:[Color(hex:model.theme.baseTop),Color(hex:model.theme.glow),Color(hex:model.theme.baseBottom),Color(hex:model.theme.baseTop)],center:.center))
                .overlay(RoundedRectangle(cornerRadius:3).stroke(Color.white.opacity(0.7),lineWidth:1))
                .frame(width:18,height:12)
                .shadow(color:Color(hex:model.theme.glow).opacity(0.35),radius:hovering ? 5 : 2)
                .frame(width:22,height:28).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovering = $0 }
            .accessibilityLabel("时钟主题")
            .background(ArrowlessControlPanel(selection:$selection,content:AnyView(ClockThemePanel(model:model))))
    }
}
struct ClockThemePanel: View {
    @ObservedObject var model: ClockModel
    private var palette:ThemePalette { .glint(model.theme) }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
                HStack {
                    Text("时钟主题").font(.system(size:12,weight:.semibold))
                    Spacer()
                    Text(model.theme.isPhosphor ? "终端 · Phosphor" : model.theme.name)
                        .font(.system(size:11)).foregroundStyle(palette.muted)
                }
                ClockThemeCatalog(model:model).padding(2)
                Divider().overlay(palette.ink.opacity(0.1))
                Text("时钟外观").font(.system(size:12,weight:.semibold))
                ClockAppearanceControls(model:model)
        }.padding(14)
            .frame(width:320)
            .fixedSize(horizontal:false,vertical:true)
            .background(palette.paper).foregroundStyle(palette.ink).tint(palette.accent)
            .preferredColorScheme(.dark)
    }
}
