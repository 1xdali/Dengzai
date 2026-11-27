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
        .accessibilityLabel(L("外币兑人民币汇率"))
        .accessibilityValue(store.quote.map { q in selection.map { L($0.name) + " " + $0.label(q) }.joined(separator: "，") + "，" + (q.isReference ? L("日参考汇率") : L("已缓存汇率")) } ?? L("暂无报价"))
    }
    private func capsule(_ currency: ForeignExchangeCurrency) -> some View {
        let design: Font.Design = (palette.heroSkin == .ironMan || palette.heroSkin == .batman) ? .monospaced : palette.heroSkin == .wukong ? .serif : .rounded
        return HStack(spacing: 4) {
            if palette.isTiga {
                TigaDiamondGlyph(size: 5.5, color: palette.isDark ? TigaColors.cyan : TigaColors.gold, glow: TigaColors.cyan)
            } else if palette.heroSkin == .ironMan {
                Circle()
                    .fill(palette.isDark ? HeroSkin.ironMan.display : Color(hex: 0x1D98BD))
                    .frame(width: 4.5, height: 4.5)
                    .shadow(color: HeroSkin.ironMan.display.opacity(0.65), radius: 1.8)
            } else if palette.heroSkin == .wukong {
                Circle()
                    .fill(HeroSkin.wukong.foil)
                    .frame(width: 4.5, height: 4.5)
                    .overlay(Circle().stroke(Color(hex: 0xA6231B), lineWidth: 0.7))
            } else if palette.heroSkin == .batman {
                Circle()
                    .fill(HeroSkin.batman.foil)
                    .frame(width: 4.5, height: 4.5)
                    .overlay(Circle().stroke(Color(hex: 0x1A202C), lineWidth: 0.6))
                    .shadow(color: HeroSkin.batman.foil.opacity(0.65), radius: 1.8)
            }
            Text(currency.label(store.quote))
                .font(.system(size: 10, weight: .semibold, design: design)).monospacedDigit()
        }
        .foregroundStyle(palette.accent.opacity(oldQuote || store.status == .offline || store.status == .limited ? 0.6 : 0.92))
        .padding(.horizontal, 8).frame(height: 22)
        .background {
            if palette.isSilicone { SiliconeKeySurface(palette: palette, radius: 11) }
            else if palette.isPixel { PixelControlSurface(palette: palette) }
            else if palette.isBlueprint { BlueprintControlSurface(palette: palette, radius: 11) }
            else if palette.isShinchan { ShinchanControlSurface(palette: palette, radius: 11) }
            else if palette.isTiga { TigaControlSurface(palette: palette, radius: 11) }
            else if let skin = palette.heroSkin { HeroControlSurface(skin: skin, palette: palette, radius: 11) }
            else { Capsule().fill(palette.accent.opacity(0.075)) }
        }
        .overlay(Capsule().strokeBorder(palette.accent.opacity(palette.isPixel || palette.isShinchan || palette.isTiga || palette.heroSkin != nil ? 0 : 0.12), lineWidth: 0.5))
        .lineLimit(1).minimumScaleFactor(0.85)
    }
}
