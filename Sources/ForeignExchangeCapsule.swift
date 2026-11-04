import SwiftUI

struct ForeignExchangeCapsule: View {
    @ObservedObject var store: ForeignExchangeStore
    let palette: ThemePalette
    private var oldQuote: Bool {
        guard let quote = store.quote else { return true }
        return Date().timeIntervalSince(quote.timestamp) > (quote.isReference ? 7 * 86400 : 15 * 60)
    }
    var body: some View {
        Text("$1 ≈ ¥" + (store.quote?.formattedRate ?? "—"))
            .font(.system(size: 10, weight: .medium, design: .rounded)).monospacedDigit()
            .foregroundStyle(palette.accent.opacity(oldQuote || store.status == .offline || store.status == .limited ? 0.6 : 0.9))
            .padding(.horizontal, 8).frame(height: 22)
            .background(palette.accent.opacity(0.075), in: Capsule())
            .overlay(Capsule().strokeBorder(palette.accent.opacity(0.12), lineWidth: 0.5))
            .lineLimit(1).minimumScaleFactor(0.85)

            .accessibilityLabel("美元兑人民币汇率")
            .accessibilityValue(store.quote.map { "1 美元约合 \($0.formattedRate) 元人民币，" + ($0.isReference ? "ECB 日参考汇率" : "已缓存汇率") } ?? "暂无报价")
    }
}
