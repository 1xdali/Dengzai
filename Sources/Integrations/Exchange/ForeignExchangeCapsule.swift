import SwiftUI

struct ForeignExchangeCapsule: View {
    @ObservedObject var store: ForeignExchangeStore
    let palette: ThemePalette
    @AppStorage(ForeignExchangeCurrency.selectionKey) private var selectionRaw = "USD"
    private var oldQuote: Bool {
        guard let quote = store.quote else { return true }
        return Date().timeIntervalSince(quote.timestamp) > (quote.isReference ? 7 * 86400 : 15 * 60)
    }
    var body: some View {
        let selection = Array(ForeignExchangeCurrency.selection(selectionRaw).prefix(1))
        capsule(selection[0])
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("外币兑人民币汇率")
        .accessibilityValue(store.quote.map { q in selection.map { $0.name + " " + $0.label(q) }.joined(separator: "，") + "，" + (q.isReference ? "日参考汇率" : "已缓存汇率") } ?? "暂无报价")
    }
    private func capsule(_ currency: ForeignExchangeCurrency) -> some View {
        Text(currency.label(store.quote))
            .font(.system(size: 10, weight: .medium, design: .rounded)).monospacedDigit()
            .foregroundStyle(palette.accent.opacity(oldQuote || store.status == .offline || store.status == .limited ? 0.6 : 0.9))
            .padding(.horizontal, 8).frame(height: 22)
            .background {
                if palette.isSilicone { SiliconeKeySurface(palette: palette, radius: 11) }
                else if palette.isPixel { PixelControlSurface(palette: palette) }
                else if palette.isBlueprint { BlueprintControlSurface(palette: palette, radius: 11) }
                else { Capsule().fill(palette.accent.opacity(0.075)) }
            }
            .overlay(Capsule().strokeBorder(palette.accent.opacity(palette.isPixel ? 0 : 0.12), lineWidth: 0.5))
            .lineLimit(1).minimumScaleFactor(0.85)
    }
}
