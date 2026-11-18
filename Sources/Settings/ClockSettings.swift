import SwiftUI

struct ClockSettingsView: View {
    @ObservedObject var model: ClockModel
    var market: MarketStore? = nil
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
                        ClockMarketToggle(store: market)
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
        section("左侧小屏", detail: "时钟左边这块方形屏幕显示什么", footer: screenFooter) {
            SettingsToggleRow(title: "显示小屏", detail: "关闭后时钟收窄；航程与使用记录仍在后台记录", value: $model.showsFlightDisplay)
            ClockScreenContentChoice(model: model, palette: palette)
                .disabled(!model.showsFlightDisplay)
                .opacity(model.showsFlightDisplay ? 1 : 0.45)
        }
    }
    private var screenFooter: String? {
        guard model.showsFlightDisplay else { return nil }
        let carriesSnake = model.screenContent.panels.contains(.snake) && plugins.installed.contains("hissory")
        if model.screenContent.rotates {
            return carriesSnake
                ? "每分钟向上轮换一次。显示小蛇时，点击小屏打开使用记录。"
                : "每分钟向上轮换一次；未安装的插件不参与轮换。"
        }
        if model.screenContent == .snake {
            return carriesSnake ? "点击小屏打开使用记录，再点一次收起。" : "安装时间小蛇后才能显示。"
        }
        return "点击小屏打开航程面板。"
    }

    private func section<Content: View>(_ title: String, detail: String? = nil, footer: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        SettingsSection(title: title, detail: detail, footer: footer, palette: palette, content: content)
    }
}

private struct ClockMarketToggle: View {
    @ObservedObject var store: MarketStore
    var body: some View {
        SettingsToggleRow(title: "显示合约行情", detail: "点击行情可跳转 TradingView", value: $store.enabled)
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
