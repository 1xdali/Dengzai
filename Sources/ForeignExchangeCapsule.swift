import SwiftUI

struct ForeignExchangeCapsule: View {
    @ObservedObject var store: ForeignExchangeStore
    let palette: ThemePalette
    private var oldQuote: Bool {
        guard let quote = store.quote else { return true }
        return Date().timeIntervalSince(quote.timestamp) > 15 * 60
    }
    private var description: String {
        let timestamp = store.quote.map { $0.timestamp.formatted(date: .numeric, time: .standard) } ?? "暂无报价"
        let state: String
        switch store.status {
        case .offline: state = "连接失败，保留上次报价"
        case .limited: state = "请求已暂停，稍后更新"
        case .paused: state = "更新已暂停"
        default: state = oldQuote ? "源报价较早，可能休市" : "每 60 秒同步一次"
        }
        return "美元兑在岸人民币 USD/CNY · 新浪财经盘中参考价\n1 美元约合 \(store.quote?.formattedRate ?? "—") 元人民币\n报价时间：\(timestamp)\n\(state)"
    }
    var body: some View {
        Text("$1 ≈ ¥" + (store.quote?.formattedRate ?? "—"))
            .font(.system(size: 10, weight: .medium, design: .rounded)).monospacedDigit()
            .foregroundStyle(palette.accent.opacity(oldQuote || store.status == .offline || store.status == .limited ? 0.6 : 0.9))
            .padding(.horizontal, 8).frame(height: 22)
            .background(palette.accent.opacity(0.075), in: Capsule())
            .overlay(Capsule().strokeBorder(palette.accent.opacity(0.12), lineWidth: 0.5))
            .fixedSize(horizontal: true, vertical: false)
            .help(description)
            .accessibilityLabel("美元兑人民币汇率")
            .accessibilityValue(store.quote.map { "1 美元约合 \($0.formattedRate) 元人民币" } ?? "暂无报价")
    }
}
