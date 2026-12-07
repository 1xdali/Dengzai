import SwiftUI

struct CompanionToolbarIcon: View {
    let item: CompanionItem
    let context: CompanionItemView.Context
    let asset: MarketAsset
    var muted = false
    var body: some View {
        CompanionItemGlyph(item: item, asset: asset, size: item == .clock || context == .bar ? 17 : 15, muted: muted)
            .trayInk()
            .frame(width: item.slotWidth(), height: context == .bar ? 24 : 26)
    }
}

struct CompanionItemGlyph: View {
    let item: CompanionItem
    let asset: MarketAsset
    var size: CGFloat
    var muted = false
    var artwork: CGImage? = nil
    var body: some View {
        switch item {
        case .market: NotchPixelAssetIcon(asset: asset, size: size + 2, artwork: artwork)
        case .aiUsage: AIProviderBadge(provider: AIUsageStore.shared.selectedProvider, size: size + 2)
        case .nowPlaying: Image(systemName: "music.note").font(.system(size: size - 1))
        case .musicControls: PhosphorIcon("play", size: size)
        case .time: Text("9:41").font(.system(size: size * 0.7, weight: .semibold, design: .monospaced)).fixedSize()
        case .sound: outline(muted ? "speaker-slash" : "speaker-high", extent: size - 1.5)
        case .notionForm: CompanionNotionFormGlyph(size: size - 0.5)
        case .cardToaster: CompanionCardToasterGlyph(size: size - 0.5)
        case .settings: outline("gear", extent: size - 0.5)
        case .clock: FloatingClockIcon(size: size)
        case .write: CompanionPencilGlyph(extent: size - 1.5)
        }
    }
}

struct CompanionPencilGlyph: View {
    let extent: CGFloat
    var body: some View { outline("pencil-simple", extent: extent) }
}

private func outline(_ name: String, extent: CGFloat) -> some View {
    let source = PhosphorShape(name: name).path(in: CGRect(x: 0, y: 0, width: 256, height: 256))
    let bounds = source.cgPath.boundingBoxOfPath
    let scale = extent / max(bounds.width, bounds.height)
    return source
        .offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        .applying(CGAffineTransform(scaleX: scale, y: scale))
        .fill()
        .frame(width: bounds.width * scale, height: bounds.height * scale)
        .accessibilityHidden(true)
}

struct CompanionNotionFormGlyph: View {
    let size: CGFloat
    var body: some View {
        let side = size * 0.94
        let radius = side * 0.22
        let stroke = max(1.05, side * 0.078)
        let inner = max(0.95, side * 0.068)
        let headerY = side * 0.34
        let colX = side * 0.38
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.primary.opacity(0.18)).frame(width: side, height: headerY)
            Rectangle().frame(width: side - stroke * 1.4, height: inner).offset(x: stroke * 0.7, y: headerY)
            Rectangle().frame(width: inner, height: side - headerY - stroke * 0.9).offset(x: colX, y: headerY)
            Capsule().frame(width: (side - colX) * 0.54, height: inner).offset(x: colX + (side - colX) * 0.22, y: headerY + (side - headerY) * 0.33)
            Capsule().frame(width: (side - colX) * 0.38, height: inner).offset(x: colX + (side - colX) * 0.22, y: headerY + (side - headerY) * 0.65)
            RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(lineWidth: stroke)
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct CompanionCardToasterGlyph: View {
    let size: CGFloat
    var body: some View {
        let side = size * 0.94
        let stroke = max(1.05, side * 0.078)
        let inner = max(0.95, side * 0.068)
        let cardW = side * 0.62
        let cardH = side * 0.56
        let bodyH = side * 0.48
        ZStack(alignment: .bottom) {
            // Popped card peeking above the toaster slot
            RoundedRectangle(cornerRadius: side * 0.12, style: .continuous)
                .strokeBorder(lineWidth: stroke)
                .overlay(alignment: .top) {
                    VStack(spacing: inner * 1.4) {
                        Capsule().frame(width: cardW * 0.52, height: inner)
                        Capsule().frame(width: cardW * 0.36, height: inner).opacity(0.65)
                    }
                    .padding(.top, stroke * 1.9)
                }
                .frame(width: cardW, height: cardH)
                .offset(y: -bodyH + stroke * 0.9)

            // Toaster lower body
            RoundedRectangle(cornerRadius: side * 0.18, style: .continuous)
                .fill(.primary.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: side * 0.18, style: .continuous)
                        .strokeBorder(lineWidth: stroke)
                )
                .overlay(alignment: .leading) {
                    Circle().frame(width: inner * 1.6, height: inner * 1.6)
                        .padding(.leading, side * 0.18)
                }
                .overlay(alignment: .trailing) {
                    Capsule().frame(width: side * 0.24, height: inner * 1.1)
                        .padding(.trailing, side * 0.16)
                }
                .frame(width: side, height: bodyH)
        }
        .frame(width: side, height: side, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
