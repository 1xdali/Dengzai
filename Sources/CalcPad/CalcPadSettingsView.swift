import SwiftUI

struct CalcPadSettingsView: View {
    @ObservedObject private var languageStore = AppLanguageStore.shared
    let palette: ThemePalette
    let market: MarketStore?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SettingsSection(title: L("投资算盘"), footer: L("左侧自由书写，右侧逐行实时出数，点按结果插入引用，右键复制或查看明细。"), palette: palette) {
                    SettingsRow(title: L("打开投资算盘"), detail: L("支持多张草稿自动保存与窗口置顶")) {
                        Button(L("打开")) { CalcPadWindow.shared.show(market: market) }
                            .buttonStyle(SettingsActionStyle())
                    }
                    SettingsRow(title: L("示例草稿"), detail: L("添加年化换算和建仓示例，保留已有算稿")) {
                        Button(L("打开示例")) {
                            CalcPadStore.shared.addExamples()
                            CalcPadWindow.shared.show(market: market)
                        }
                            .buttonStyle(SettingsActionStyle())
                    }
                }

                SettingsSection(title: L("常用写法速查"), palette: palette) {
                    syntaxRow(L("APR ↔ APY"), "12% APR to APY  /  12% APR to APY monthly  /  12.75% APY to APR")
                    syntaxRow(L("月化 / 日化"), "12% APR in month  /  12% APR in day  /  0.05% 日化 to APR")
                    syntaxRow(L("持有期年化"), "年化(10万, 11.5万, 3年)  /  1万 存 3年 3%  /  10万 存 30天 12% APR")
                    syntaxRow(L("涨跌幅"), "100 到 120 是百分之多少  /  100 to 120 as %")
                    syntaxRow(L("金字塔建仓"), "金字塔 100 到 80 投 10万 分 5 单  /  金字塔(100, 80, 10万, 5) 到 90 是百分之多少")
                    syntaxRow(L("DCA 加仓"), "dca 1万 分 5 次 每跌 5% 从 100  /  均价 2万@100 3万@85")
                    syntaxRow(L("胜率与回本"), "胜率 40% 盈亏比 2:1  /  盈亏比 3:1 保本胜率  /  亏损 30% 回本")
                    syntaxRow(L("定义变量"), "本金 = $10000  /  本金 + 15%")
                }
            }
            .padding(.horizontal, SettingsMetrics.pageInset)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func syntaxRow(_ title: String, _ example: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12.5, weight: .semibold))
            Text(example)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
