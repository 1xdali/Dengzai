import SwiftUI

struct ClockSettingsView: View {
    @ObservedObject var model: ClockModel
    var market: MarketStore? = nil
    var weather: WeatherStore? = nil
    let palette: ThemePalette
    var openAIUsage: () -> Void = {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {
                appearanceSection
                leftScreenSection
                topTickerSection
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

    private var topTickerSection: some View {
        section("顶部轮播条", detail: "在桌面时钟顶部选择轮播合约行情或 AI 订阅用量") {
            SettingsRow(title: "轮播内容") {
                SettingsSegmentedControl(
                    options: ClockTopTickerMode.allCases,
                    selection: $model.topTickerMode,
                    title: \.title
                )
            }

            if model.topTickerMode == .aiUsage {
                ClockAIUsagePicker(openAIUsage: openAIUsage)
            } else if let market {
                ClockContractSettings(store: market)
            }
        }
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

private struct ClockAIUsagePicker: View {
    let openAIUsage: () -> Void
    @ObservedObject private var store = AIUsageStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("轮播的 AI 账号"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SettingsMetrics.ink)
                Text(L("选择要在桌面时钟顶部轮播展示的账号"))
                    .font(SettingsMetrics.caption)
                    .foregroundStyle(SettingsMetrics.muted)
            }

            HStack(spacing: 8) {
                ForEach(AIUsageProvider.allCases) { provider in
                    let included = store.enabledProviders.contains(provider)
                    let locked = included && store.enabledProviders.count <= 1
                    Button {
                        store.toggleProvider(provider)
                    } label: {
                        HStack(spacing: 6) {
                            AIProviderBadge(provider: provider, size: 16, onLightSurface: true)
                            Text(provider.name)
                                .font(.system(size: 12, weight: included ? .semibold : .medium))
                                .foregroundStyle(included ? SettingsMetrics.ink : SettingsMetrics.muted)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .padding(.horizontal, 11)
                        .frame(height: 28)
                        .background(
                            included ? Color.white : Color.black.opacity(0.04),
                            in: Capsule(style: .continuous)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    included ? Color(hex: provider.lightSurfaceHex).opacity(0.55) : Color.black.opacity(0.06),
                                    lineWidth: included ? 1.0 : 0.6
                                )
                        )
                        .shadow(color: included ? .black.opacity(0.06) : .clear, radius: 2, y: 1)
                    }
                    .buttonStyle(.plain)
                    .disabled(locked)
                    .opacity(included ? 1 : 0.68)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.vertical, 2)

        SettingsRow(
            title: "账号与用量管理",
            detail: "登录 Codex、Claude、Antigravity 或 Grok 账号并查看明细"
        ) {
            Button(L("管理 AI 账号…"), action: openAIUsage)
                .buttonStyle(SettingsActionStyle())
        }
    }
}
