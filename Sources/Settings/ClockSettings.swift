import SwiftUI

struct ClockSettingsView: View {
    @ObservedObject var model: ClockModel
    var market: MarketStore? = nil
    var weather: WeatherStore? = nil
    var installedPluginsOverride: Set<String>? = nil
    let palette: ThemePalette
    @ObservedObject private var plugins = PluginManager.shared
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {
                themeSection
                displaySection
                screenSection
                if let market {
                    section("合约行情", detail: "在桌面时钟顶部显示 Binance 永续合约价格") {
                        ClockContractSettings(store: market)
                    }
                }
            }.padding(SettingsMetrics.pageInset).frame(maxWidth:.infinity,alignment:.leading)
        }.font(SettingsMetrics.body).tint(palette.accent)
            .toggleStyle(.switch).controlSize(.regular)
    }

    private var themeSection: some View {
        section("时钟主题", detail: "机身、屏幕、按键与读数一起更换") {
            ClockThemeCatalog(selection: $model.themeIndex, palette: palette).padding(.vertical, 6)
            SettingsToggleRow(title: "显示摇杆", detail: "在桌面时钟左侧显示换肤摇杆", value: $model.showsThemeLever)
        }
    }
    private var displaySection: some View {
        section("时间显示", detail: "时钟主屏的读数方式") {
            SettingsToggleRow(title: "24 小时制", detail: model.use24Hour ? "例如 18:05" : "例如 6:05 PM", value: $model.use24Hour)
        }
    }
    /// Everything about the square screen on the clock's left lives together.
    private var screenSection: some View {
        section("左侧小屏", footer: screenFooter) {
            SettingsToggleRow(title: "显示小屏", value: $model.showsFlightDisplay)
            let choices = ClockScreenContent.choices(installed: installedScreens)
            if choices.count > 1 {
                ClockScreenContentChoice(model: model, choices: choices, palette: palette)
                    .disabled(!model.showsFlightDisplay).opacity(model.showsFlightDisplay ? 1 : 0.45)
            }
            if installedScreens.isEmpty || model.screenContent == .weather || model.screenContent.rotates {
                ClockWeatherSettings(store: weather ?? .shared)
                    .disabled(!model.showsFlightDisplay).opacity(model.showsFlightDisplay ? 1 : 0.45)
            }
        }
    }
    private var installedScreens: [ClockScreenPanel] { ClockScreenPanel.installed(in: installedPluginsOverride ?? plugins.installed) }
    private var screenFooter: String? {
        guard model.showsFlightDisplay else { return nil }
        if installedScreens.isEmpty || model.screenContent == .weather { return nil }
        if model.screenContent.rotates {
            return "每分钟轮换；天气选好城市后加入。"
        }
        return model.screenPanel(installed: installedScreens) == .snake
            ? "点击小屏打开使用记录。"
            : "点击小屏打开航程面板。"
    }

    private func section<Content: View>(_ title: String, detail: String? = nil, footer: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        SettingsSection(title: title, detail: detail, footer: footer, palette: palette, content: content)
    }
}

struct ClockScreenContentChoice: View {
    @ObservedObject var model: ClockModel
    let choices: [ClockScreenContent]
    let palette: ThemePalette
    var body: some View {
        VStack(spacing: 0) {
            ForEach(choices) { item in
                let selected = (choices.contains(model.screenContent) ? model.screenContent : choices[0]) == item
                Button { model.screenContentRaw = item.rawValue } label: {
                    HStack(spacing: 10) {
                        Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                            .font(.system(size: 13))
                            .foregroundStyle(selected ? palette.accent : palette.muted.opacity(0.6))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L(item.label)).foregroundStyle(palette.ink)
                            Text(L(item.detail)).font(SettingsMetrics.caption).foregroundStyle(palette.muted)
                        }
                        Spacer(minLength: 8)
                    }
                    .padding(.vertical, 6).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityLabel(L(item.label))
                    .accessibilityValue(L(item.detail))
                if item != choices.last {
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
                Text(L(title)).font(SettingsMetrics.sectionTitle).foregroundStyle(palette.ink)
                if let detail { Text(L(detail)).font(SettingsMetrics.caption).foregroundStyle(palette.muted).fixedSize(horizontal:false,vertical:true) }
            }.padding(.horizontal,SettingsMetrics.cardInset)
            SettingsDividedStack(divider:palette.isDark ? palette.ink.opacity(0.1) : SettingsMetrics.divider,showsDividers:divided,content:content)
                .font(SettingsMetrics.body).controlSize(.regular)
                .padding(.horizontal,SettingsMetrics.cardInset).padding(.vertical,4)
                .frame(maxWidth:.infinity,alignment:.leading)
                .background(palette.isDark ? palette.panel : SettingsMetrics.card,in:RoundedRectangle(cornerRadius:SettingsMetrics.cardRadius,style:.continuous))
            if let footer { Text(L(footer)).font(SettingsMetrics.caption).foregroundStyle(palette.muted).fixedSize(horizontal:false,vertical:true).padding(.horizontal,SettingsMetrics.cardInset) }
        }
    }
}
