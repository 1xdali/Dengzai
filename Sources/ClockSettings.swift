import SwiftUI
import AppKit

struct UnifiedSettingsView: View {
    @ObservedObject var store: NoteStore
    @ObservedObject var modes: ModeState
    let clock: ClockModel
    @ObservedObject var clockPalette: ClockPaletteState
    var market: MarketStore? = nil
    @ObservedObject var startup = LaunchAtLoginStore.shared
    @ObservedObject private var theme = ThemeStore.shared
    private var palette: ThemePalette { modes.settingsTab.palette(text: theme.palette, clock: clockPalette.theme) }
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                SettingsModeSlider(selection: $modes.settingsTab, palette: palette, indicator: modes.tabIndicator)
                    .frame(maxWidth: 196).frame(height: 30)
                Spacer(minLength: 8)
                Button("完成") {
                    modes.closeSettings(store)
                }
                    .buttonStyle(GhostButton(ink: palette.ink, accent: palette.accent))
                    .keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 20)
            if modes.settingsTab == .text { SettingsView(embedded: true, store: store) }
            else { ClockSettingsView(model: clock, market: market) }
            startupControl
        }
        .onAppear { startup.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in startup.refresh() }
        .foregroundStyle(palette.ink).tint(palette.accent)
            .preferredColorScheme(palette.isDark ? .dark : .light)
    }
    private var startupControl: some View {
        VStack(alignment: .leading, spacing: 5) {
            if modes.settingsTab == .text {
                AppShortcutControl(palette:palette)
                Divider().overlay(palette.muted.opacity(0.15))
            }
            HStack {
                Text("开机自启动").font(.system(size: 12))
                Spacer(minLength: 8)
                Toggle("开机自启动", isOn: Binding(get: { startup.state.requested }, set: { value in
                    Task { await startup.setEnabled(value) }
                }))
                .labelsHidden().toggleStyle(.switch).controlSize(.small).fixedSize()
                .disabled(startup.busy)
                .accessibilityValue(startup.state == .requiresApproval ? "等待系统允许" : startup.state == .enabled ? "已开启" : "已关闭")
            }.frame(minHeight: 30)
            if startup.state == .requiresApproval || startup.message != nil {
                HStack(alignment: .top, spacing: 8) {
                    Text(startup.message ?? "需在系统登录项中允许。")
                        .font(.system(size: 10)).foregroundStyle(startup.message == nil ? palette.muted : palette.danger)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("前往设置") { startup.openSettings() }.buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accent)
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
        .background(palette.panel, in: RoundedRectangle(cornerRadius: 9))
        .padding(.horizontal, 20).padding(.bottom, 12)
    }

}

struct ClockSettingsView: View {
    @ObservedObject var model: ClockModel
    var market: MarketStore? = nil
    var paletteOverride:ThemePalette? = nil
    var showsFlight = true
    @ObservedObject private var plugins = PluginManager.shared
    private var p: ThemePalette { paletteOverride ?? .glint(model.theme) }
    /// The full preferences page; the compact settings window keeps its smaller type.
    private var page: Bool { paletteOverride != nil }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {
                if !page { NotchDisplaySettingsCard(palette: p) }
                themeSection
                displaySection
                screenSection
                if showsFlight { section("专注航程", detail: "工作即出发，休息即抵达") {
                    FlightPreferences(palette: p)
                } }
                if let market {
                    section("合约行情", detail: "在桌面时钟顶部显示 Binance 永续合约价格") {
                        MarketSettingsView(store:market,palette:p,detail:page ? "显示在时钟顶部，点击可跳转 TradingView" : nil)
                    }
                }
            }.padding(SettingsMetrics.pageInset).frame(maxWidth:.infinity,alignment:.leading)
        }.font(page ? SettingsMetrics.body : .system(size: 12)).tint(p.accent)
            .toggleStyle(.switch).controlSize(page ? .regular : .small)
    }

    /// Themes are shown as the instruments themselves; a menu would hide the
    /// one thing the choice is about.
    private var themeSection: some View {
        section("时钟主题", detail: "机身、屏幕、按键与读数一起更换") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 2), spacing: 10) {
                ForEach(clockThemes.indices, id: \.self) { index in
                    let theme = clockThemes[index]
                    let selected = model.themeIndex == index
                    Button { model.themeIndex = index } label: {
                        VStack(spacing: 6) {
                            ClockThemePreview(theme: theme, style: model.fontStyle)
                                .frame(height: 54)
                                .overlay(RoundedRectangle(cornerRadius: theme.isPhosphor ? 0 : 8)
                                    .stroke(Color(hex: theme.glow).opacity(selected ? 1 : 0.2), lineWidth: selected ? 2 : 0.5))
                            HStack(spacing: 5) {
                                Text(theme.name).font(SettingsMetrics.caption)
                                    .foregroundStyle(selected ? p.ink : p.muted)
                                if selected { Image(systemName: "checkmark").font(.system(size: 9, weight: .semibold)).foregroundStyle(p.accent) }
                                Spacer(minLength: 0)
                            }
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityLabel("时钟主题：" + theme.name)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
    private var displaySection: some View {
        section("时间显示", detail: "时钟主屏的读数方式") {
            SettingsToggleRow(title: "24 小时制", detail: model.use24Hour ? "例如 18:05" : "例如 6:05 PM", value: $model.use24Hour)
        }
    }
    /// Everything about the square screen on the clock's left lives together.
    private var screenSection: some View {
        section("左侧小屏", detail: "时钟左边这块方形屏幕显示什么", footer: screenFooter) {
            SettingsToggleRow(title: "显示小屏", detail: "关闭后时钟收窄；航程与使用记录仍在后台记录", value: $model.showsFlightDisplay)
            ClockScreenContentChoice(model: model, palette: p)
                .disabled(!model.showsFlightDisplay)
                .opacity(model.showsFlightDisplay ? 1 : 0.45)
        }
    }
    private var screenFooter: String? {
        guard model.showsFlightDisplay else { return nil }
        let carriesSnake = model.screenContent.panels.contains(.snake) && plugins.installed.contains("hissory")
        if model.screenContent.rotates {
            return carriesSnake
                ? "每分钟向上轮换一次。小屏已经显示小蛇，屏幕边缘不再停靠一条；点击小屏打开使用记录。"
                : "每分钟向上轮换一次；未安装的插件不参与轮换。"
        }
        if model.screenContent == .snake {
            return carriesSnake ? "点击小屏打开使用记录，再点一次收起。" : "安装时间小蛇后才能显示。"
        }
        return "点击小屏打开航程面板。"
    }

    private func section<Content: View>(_ title: String, detail: String? = nil, footer: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        SettingsSection(title: title, detail: detail, footer: footer, palette: p, content: content)
    }
}

/// Three ways to fill the left screen. Each carries its own explanation, which a
/// segmented control has no room for.
struct ClockScreenContentChoice: View {
    @ObservedObject var model: ClockModel
    let palette: ThemePalette
    var body: some View {
        VStack(spacing: 0) {
            ForEach(ClockScreenContent.allCases) { item in
                let selected = model.screenContent == item
                Button { model.screenContentRaw = item.rawValue } label: {
                    HStack(spacing: 10) {
                        Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                            .font(.system(size: 13))
                            .foregroundStyle(selected ? palette.accent : palette.muted.opacity(0.6))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.label).foregroundStyle(palette.ink)
                            Text(item.detail).font(SettingsMetrics.caption).foregroundStyle(palette.muted)
                        }
                        Spacer(minLength: 8)
                    }
                    .padding(.vertical, 6).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityLabel(item.label)
                    .accessibilityValue(item.detail)
                if item != ClockScreenContent.allCases.last {
                    Rectangle().fill(SettingsMetrics.divider).frame(height: 0.5)
                }
            }
        }
    }
}

struct SettingsSection<Content:View>:View {
    let title:String
    var detail:String? = nil
    var footer:String? = nil
    /// Compact sections (for example companion display) keep rows together without hairlines.
    var divided=true
    let palette:ThemePalette
    @ViewBuilder let content:()->Content
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            VStack(alignment:.leading,spacing:3) {
                Text(title).font(SettingsMetrics.sectionTitle).foregroundStyle(palette.ink)
                if let detail { Text(detail).font(SettingsMetrics.caption).foregroundStyle(palette.muted).fixedSize(horizontal:false,vertical:true) }
            }.padding(.horizontal,SettingsMetrics.cardInset)
            SettingsDividedStack(divider:palette.isDark ? palette.ink.opacity(0.1) : SettingsMetrics.divider,showsDividers:divided,content:content)
                .font(SettingsMetrics.body).controlSize(.regular)
                .padding(.horizontal,SettingsMetrics.cardInset).padding(.vertical,4)
                .frame(maxWidth:.infinity,alignment:.leading)
                .background(palette.isDark ? palette.panel : SettingsMetrics.card,in:RoundedRectangle(cornerRadius:SettingsMetrics.cardRadius,style:.continuous))
            if let footer { Text(footer).font(SettingsMetrics.caption).foregroundStyle(palette.muted).fixedSize(horizontal:false,vertical:true).padding(.horizontal,SettingsMetrics.cardInset) }
        }
    }
}
/// Shared appearance controls live with theme selection, rather than general settings.
struct ClockAppearanceControls: View {
    @ObservedObject var model: ClockModel
    var paletteOverride:ThemePalette? = nil
    private var p:ThemePalette { paletteOverride ?? .glint(model.theme) }
    var body: some View {
        if paletteOverride != nil { Group { rows } }
        else { VStack(alignment:.leading,spacing:10) { rows }.font(SettingsMetrics.body).toggleStyle(.switch).controlSize(.regular) }
    }
    @ViewBuilder private var rows: some View {
                        SettingsRow(title: "数字字体") { Text(["terminal": "像素终端", "lamp": "电子数码", "silicone": "圆润 · SF Rounded", "pixel": "5×7 点阵", "blueprint": "制图等宽 · SF Mono"][model.theme.id] ?? "DIN Alternate").foregroundStyle(p.ink) }
                        ClockTimeText(text: "12:30", style: model.theme.instrument, size: 28)
                            .foregroundStyle(Color(hex: model.theme.glow))
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                            .background(Color(hex: model.theme.baseBottom), in: RoundedRectangle(cornerRadius: 8))
                        switchRow("24 小时制", isOn: $model.use24Hour)

    }
    private func switchRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Text(title).foregroundStyle(p.ink).accessibilityHidden(true)
            Spacer(minLength: 8)
            Toggle(title, isOn: isOn).labelsHidden().fixedSize()
                .accessibilityLabel(title)
        }.frame(maxWidth:.infinity,minHeight:SettingsMetrics.rowHeight)
    }
    private func choiceRow<Value: Hashable>(_ title: String, options: [(Value, String)], selection: Binding<Value>) -> some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(p.ink)
            Spacer(minLength: 4)
            HStack(spacing: 2) {
                ForEach(options, id: \.0) { value, label in
                    Button { selection.wrappedValue = value } label: {
                        Text(label).font(.system(size: 13, weight: selection.wrappedValue == value ? .semibold : .regular))
                            .foregroundStyle(selection.wrappedValue == value ? p.ink : p.muted)
                            .padding(.horizontal, 8).frame(height: 28)
                            .background(selection.wrappedValue == value ? p.cardStrong : .clear, in: RoundedRectangle(cornerRadius: 6))
                    }.buttonStyle(.plain).accessibilityAddTraits(selection.wrappedValue == value ? .isSelected : [])
                }
            }.padding(2).background(p.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 8)).fixedSize()
        }.frame(minHeight: SettingsMetrics.rowHeight)
    }

}
