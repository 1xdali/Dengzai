import SwiftUI
struct CompanionToolbarIcon: View { let item: CompanionItem
    let context: CompanionItemView.Context
    let asset: MarketAsset
    var muted = false
    var body: some View { CompanionItemGlyph(item: item, asset: asset, size: item == .clock || context == .bar ? 17 : 15, muted: muted).trayInk().frame(width: item.slotWidth(), height: context == .bar ? 24 : 26) } }
struct CompanionItemGlyph: View { let item: CompanionItem
    let asset: MarketAsset
    var size: CGFloat
    var muted = false
    var artwork: CGImage? = nil
    var body: some View { switch item {
        case .market: NotchPixelAssetIcon(asset: asset, size: size + 2, artwork: artwork)
        case .nowPlaying: Image(systemName: "music.note").font(.system(size: size - 1))
        case .musicControls: PhosphorIcon("play", size: size)
        case .time: Text("9:41").font(.system(size: size * 0.7, weight: .semibold, design: .monospaced)).fixedSize()
        case .sound: outline(muted ? "speaker-slash" : "speaker-high", extent: size - 1.5)
        case .flight: Image(systemName: "airplane").font(.system(size: size - 1))
        case .hissory: Image(systemName: "point.topleft.down.to.point.bottomright.curvepath").font(.system(size: size - 2))
        case .dispatch: Image(systemName: "paperplane").font(.system(size: size - 2))
        case .answerBook: CompanionBookGlyph(height: size - 0.5)
        case .waterDrop: WaterDropGlyph(size: size)
        case .calcPad: Image(systemName: "percent").resizable().scaledToFit().frame(width: size - 2.5, height: size - 2.5).accessibilityHidden(true)
        case .notionForm: CompanionNotionFormGlyph(size: size - 0.5)
        case .settings: outline("gear", extent: size - 0.5)
        case .clock: FloatingClockIcon(size: size)
        case .write: outline("pencil-simple", extent: size - 1.5) } }
    private func outline(_ name: String, extent: CGFloat) -> some View { let source = PhosphorShape(name: name).path(in: CGRect(x: 0, y: 0, width: 256, height: 256))
        let bounds = source.cgPath.boundingBoxOfPath
        let scale = extent / max(bounds.width, bounds.height)
        return source.offsetBy(dx: -bounds.minX, dy: -bounds.minY).applying(CGAffineTransform(scaleX: scale, y: scale)).fill().frame(width: bounds.width * scale, height: bounds.height * scale).accessibilityHidden(true) } }
private struct CompanionBookGlyph: View { let height: CGFloat
    var body: some View { let width = height * 0.85
        let stroke = height * 0.075
        RoundedRectangle(cornerRadius: height * 0.13).strokeBorder(lineWidth: stroke).overlay(alignment: .leading) { Rectangle().frame(width: stroke).padding(.leading, width * 0.26)
            }.frame(width: width, height: height).accessibilityHidden(true) } }
private struct CompanionNotionFormGlyph: View { let size: CGFloat
    var body: some View { let side = size * 0.94
        let radius = side * 0.22
        let stroke = max(1.05, side * 0.078)
        let inner = max(0.95, side * 0.068)
        let headerY = side * 0.34
        let colX = side * 0.38
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(.primary.opacity(0.18))
                .frame(width: side, height: headerY)
            Rectangle().frame(width: side - stroke * 1.4, height: inner).offset(x: stroke * 0.7, y: headerY)
            Rectangle().frame(width: inner, height: side - headerY - stroke * 0.9).offset(x: colX, y: headerY)
            Capsule().frame(width: (side - colX) * 0.54, height: inner).offset(x: colX + (side - colX) * 0.22, y: headerY + (side - headerY) * 0.33)
            Capsule().frame(width: (side - colX) * 0.38, height: inner).offset(x: colX + (side - colX) * 0.22, y: headerY + (side - headerY) * 0.65)
            RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(lineWidth: stroke)
        }.frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)).accessibilityHidden(true) } }
