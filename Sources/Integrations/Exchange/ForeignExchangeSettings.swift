import SwiftUI

/// Currency picker for the titlebar capsule; rates are always quoted in CNY.
struct ForeignExchangeSettingsCard: View {
    let palette: ThemePalette
    @AppStorage(ForeignExchangeCurrency.selectionKey) private var selectionRaw = "USD"
    @State private var cache: (quote: ForeignExchangeQuote?, fetched: Date?, failed: Bool) = (nil, nil, false)
    private var selected: String { ForeignExchangeCurrency.selection(selectionRaw).first?.code ?? "USD" }
    private let columns = [GridItem(.adaptive(minimum: 128), spacing: 8)]
    var body: some View {
        SettingsSection(title: L("汇率币种"), detail: L("以人民币计价，所选币种显示在创作标题栏。"), footer: status, divided: false, palette: palette) {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(ForeignExchangeCurrency.all) { currency in
                    let on = selected == currency.code
                    Button { selectionRaw = currency.code } label: {
                        HStack(spacing: 8) {
                            Text(currency.symbol.trimmingCharacters(in: .whitespaces))
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .lineLimit(1).minimumScaleFactor(0.6)
                                .foregroundStyle(on ? Color.white : SettingsMetrics.ink)
                                .frame(width: 34, height: 26)
                                .background(on ? Color.accentColor : Color.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(L(currency.name)).font(.system(size: 13, weight: on ? .medium : .regular)).foregroundStyle(SettingsMetrics.ink).lineLimit(1).minimumScaleFactor(0.8)
                                Text(currency.code).font(.system(size: 10.5)).foregroundStyle(SettingsMetrics.muted)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .background(on ? Color.white : Color.black.opacity(0.025), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? Color.accentColor.opacity(0.55) : Color.black.opacity(0.06), lineWidth: on ? 1.2 : 0.5))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L(currency.name))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .onAppear(perform: load)
    }
    private func load() {
        guard let d = UserDefaults(suiteName: "local.dali.dengzai.ForeignExchange") else { return }
        let quote = d.data(forKey: "quote").flatMap { try? JSONDecoder().decode(ForeignExchangeQuote.self, from: $0) }
        let fetched = d.double(forKey: "lastSuccessAt")
        cache = (quote, fetched > 0 ? Date(timeIntervalSince1970: fetched) : nil, d.bool(forKey: "lastFetchFailed"))
    }
    private var status: String {
        guard let q = cache.quote else { return L("尚无缓存；安装汇率插件并打开创作页后获取。") }
        let f = DateFormatter(); f.locale = AppLocalization.shared.currentLocale; f.dateFormat = L("M月d日 HH:mm")
        let day = DateFormatter(); day.locale = f.locale; day.dateFormat = L("M月d日")
        var text = LF("数据日期 %@", day.string(from: q.timestamp))
        if let s = q.source { text += LF("，来源 %@", s) }
        if let at = cache.fetched { text += LF("；获取于 %@", f.string(from: at)) }
        if cache.failed { text += L("。最近一次刷新失败，正在显示缓存。") }
        return text
    }
}
