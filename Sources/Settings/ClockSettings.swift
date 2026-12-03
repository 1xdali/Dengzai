import SwiftUI

struct ClockSettingsView: View {
    @ObservedObject var model: ClockModel
    var market: MarketStore? = nil
    var weather: WeatherStore? = nil
    let palette: ThemePalette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {
                appearanceSection
                leftScreenSection
                if let market {
                    section("合约行情", detail: "在桌面时钟顶部显示币安永续合约价格，点击打开 TradingView") {
                        ClockContractSettings(store: market)
                    }
                }
            }
            .padding(.horizontal, SettingsMetrics.pageInset)
            .padding(.top, 8)
            .padding(.bottom, SettingsMetrics.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(SettingsMetrics.body)
        .tint(palette.accent)
        .toggleStyle(.switch)
        .controlSize(.regular)
    }

    private var appearanceSection: some View {
        section("外观与显示", detail: "机身、屏幕、按键与读数一起更换") {
            ClockThemeCatalog(selection: $model.themeIndex, palette: palette)
                .padding(.vertical, 6)
            SettingsToggleRow(
                title: "24 小时制",
                detail: model.use24Hour ? "例如 18:05（与陪伴栏共用）" : "例如 6:05 PM（与陪伴栏共用）",
                value: $model.use24Hour
            )
            SettingsToggleRow(
                title: "显示换肤摇杆",
                detail: "在桌面时钟左侧显示快速切换主题的摇杆",
                value: $model.showsThemeLever
            )
        }
    }

    private var leftScreenSection: some View {
        section("左侧小屏", detail: "平时显示天气，喝水提醒到点时自动切换为喝水") {
            SettingsToggleRow(title: "显示左侧小屏", value: $model.showsFlightDisplay)
            ClockWeatherSettings(store: weather ?? .shared)
                .disabled(!model.showsFlightDisplay)
                .opacity(model.showsFlightDisplay ? 1 : 0.45)
        }
    }

    private func section<Content: View>(
        _ title: String,
        detail: String? = nil,
        footer: String? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        SettingsSection(title: title, detail: detail, footer: footer, palette: palette, content: content)
    }
}
