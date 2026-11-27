import AppKit
import SwiftUI
import QuartzCore

/// Scrolling presents the configured watchlist without changing the subscription.
struct ClockMarketMarquee: View {
    @ObservedObject var store: MarketStore
    @Environment(\.clockInstrumentStyle) private var style
    var width: CGFloat = ClockInstrumentLayout.contentWidth - 4
    var enabledOverride: Bool? = nil
    @StateObject private var visibility = WindowVisibilityState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var notice: String?
    var body: some View {
        if enabledOverride ?? store.enabled {
            Button {
                openTradingView()
            } label: {
                ClockMarketStrip(quotes: store.quotes, assets: store.clockAssets, selected: store.asset,
                    active: visibility.visible && !reduceMotion,
                    staleAssets: store.staleAssets, style: style, artworks: store.artworks)
            }.buttonStyle(.plain)
                .frame(width: width, height: 20)
                .clockPointerAction(openTradingView)
                .background(Color(hex: style.marketGlass), in: RoundedRectangle(cornerRadius: 4))
                .modifier(ClockRecessedScreen(radius: 4))
                .background(WindowVisibilityReader(state: visibility))
                .accessibilityLabel(LF("币安 USDT 永续合约行情，%@", store.connection.label))
                .accessibilityValue(store.clockAssets.map { asset in
                    asset.rawValue + " " + (store.quotes[asset].map {
                        MarketFormat.price($0.price, asset: asset) + "，" + MarketFormat.change($0.changePercent)
                            + (store.staleAssets.contains(asset) ? L("，更新延迟") : "")
                    } ?? L("暂无报价"))
                }.joined(separator: "；"))
                .accessibilityHint(L("打开 TradingView"))
                .alert(L("无法打开 TradingView"), isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                    Button(L("好")) { notice = nil }
                } message: { Text(notice ?? L("请重试")) }
                .contextMenu {
                    Text(LF("币安 USDT 永续 · %@", store.connection.label))
                    Button(L("重新连接行情")) { store.retry() }
                }
        }
    }

    private func openTradingView() {
        Task { @MainActor in notice = await TradingViewLauncher.open() }
    }

}

private struct ClockMarketStrip: NSViewRepresentable {
    let quotes: [MarketAsset: MarketQuote]
    let assets: [MarketAsset]
    let selected: MarketAsset
    let active: Bool
    let staleAssets: Set<MarketAsset>
    let style: ClockInstrumentStyle
    let artworks: [MarketAsset: CGImage]
    func makeNSView(context: Context) -> ClockMarketStripView { ClockMarketStripView() }
    func updateNSView(_ view: ClockMarketStripView, context: Context) {
        view.configure(quotes: quotes, assets: assets, selected: selected, active: active, staleAssets: staleAssets, style: style, artworks: artworks)
    }
    static func dismantleNSView(_ view: ClockMarketStripView, coordinator: ()) { view.stop() }
}

/// Native scrolling with intrinsic cell widths and one constant gap. Width changes retain the visible asset anchor.
final class ClockMarketStripView: NSView {
    private let track = CALayer()
    private var cells: [CALayer] = []
    private var assets = MarketAsset.presets
    private var rendered: [String: [MarketAsset: (String, CGImage, CGFloat)]] = [:]
    private var widths = Array(repeating: CGFloat(60), count: MarketAsset.presets.count)
    private let gap: CGFloat = 12
    private var cycle: CGFloat { widths.reduce(0, +) + gap * CGFloat(widths.count) }
    private var offsets: [CGFloat] {
        var x: CGFloat = 0
        return widths.map { width in defer { x += width + gap }; return x }
    }
    private var resumeOffset: CGFloat = 0
    private var active = false
    private var selected: MarketAsset = .btc
    private var tracking: NSTrackingArea?
    private var hovered = false
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true; layer?.masksToBounds = true; layer?.addSublayer(track)
    }
    required init?(coder: NSCoder) { nil }
    func configure(quotes: [MarketAsset: MarketQuote], assets: [MarketAsset] = MarketAsset.presets, selected: MarketAsset, active: Bool, staleAssets: Set<MarketAsset> = [], style: ClockInstrumentStyle = .metal, artworks: [MarketAsset: CGImage] = [:]) {
        let oldCycle = cycle
        let oldOffsets = offsets
        let currentOffset = max(0, -(track.presentation()?.transform.m41 ?? track.transform.m41)).truncatingRemainder(dividingBy: oldCycle)
        let oldAssets = self.assets
        self.active = active && assets.count > 1
        self.selected = selected
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if oldAssets != assets {
            self.assets = assets
            for style in Array(rendered.keys) { rendered[style] = rendered[style]?.filter { assets.contains($0.key) } }
        }
        let copies = assets.count > 1 ? 2 : 1
        if cells.count != assets.count * copies {
            cells.forEach { $0.removeFromSuperlayer() }
            cells = (0..<(assets.count * copies)).map { _ in
                let cell = CALayer()
                cell.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
                cell.contentsGravity = .left
                cell.magnificationFilter = .nearest
                cell.minificationFilter = .nearest
                track.addSublayer(cell)
                return cell
            }
        }
        var images = rendered[style.id] ?? [:]
        for (index, asset) in assets.enumerated() {
            let quote = quotes[asset]
            let stale = staleAssets.contains(asset)
            let price = quote.map { MarketFormat.price($0.price, asset: asset) } ?? "—"
            let change = quote.map { MarketFormat.change($0.changePercent) } ?? "—"
            let artwork = artworks[asset]
            let signature = price + change + String(stale) + String(artwork != nil)
            if images[asset]?.0 != signature {
                let color = quote.map { $0.changePercent < 0 ? Color(hex: style.lossInk) : Color(hex: style.gainInk) } ?? Color(hex: style.marketInk)
                let content = HStack(spacing: 4) {
                    if artwork != nil || (NotchPixelAssetIcon.hasArtwork(for: asset) && (style.isPixel || !MarketAsset.presets.contains(asset))) {
                        NotchPixelAssetIcon(asset: asset, size: 12, artwork: artwork)
                    } else if MarketAsset.presets.contains(asset) && (style.isCRT || style.isBlueprint || style.isMonochrome) {
                        MonochromeMarketAssetIcon(asset: asset, tint: Color(hex: style.marketInk))
                    } else if MarketAsset.presets.contains(asset) { MarketAssetIcon(asset: asset, size: 12) }
                    if !MarketAsset.presets.contains(asset) {
                        Text(asset.rawValue).font(style.font(size: 8)).lineLimit(1).truncationMode(.tail)
                            .frame(maxWidth: 52).foregroundStyle(Color(hex: style.marketInk))
                    }
                    if style.isPixel {
                        // The original pixel ticker: 5×7 dot glyphs on whole device pixels.
                        PixelClockText(text: price, pixel: 1.5).foregroundStyle(Color(hex: style.marketInk))
                        PixelClockText(text: change, pixel: 1.5).foregroundStyle(color)
                    } else {
                        Text(price).font(style.font(size: 10)).monospacedDigit()
                            .foregroundStyle(Color(hex: style.marketInk))
                        Text(change).font(style.font(size: 10)).monospacedDigit().foregroundStyle(color)
                    }
                }.opacity(stale ? 0.65 : 1).fixedSize().frame(height: 16)
                let renderer = ImageRenderer(content: content)
                let scale = NSScreen.main?.backingScaleFactor ?? 2
                renderer.render(rasterizationScale: scale) { size, draw in
                    let width = max(1, Int(ceil(size.width * scale)))
                    let height = max(1, Int(ceil(size.height * scale)))
                    guard let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                    bitmap.scaleBy(x: scale, y: scale)
                    draw(bitmap)
                    if let image = bitmap.makeImage() { images[asset] = (signature, image, CGFloat(width) / scale) }
                }
            }
            let image = images[asset]?.1
            for copy in 0..<copies { cells[index + copy * assets.count].contents = image }
        }
        rendered[style.id] = images
        let newWidths = assets.map { images[$0]?.2 ?? 60 }
        if widths != newWidths || oldAssets != assets {
            let previousIndex = oldOffsets.lastIndex(where: { $0 <= currentOffset }) ?? 0
            let within = currentOffset - oldOffsets[previousIndex]
            widths = newWidths
            if let anchor = assets.firstIndex(of: oldAssets[previousIndex]) {
                resumeOffset = min(cycle - 0.5, offsets[anchor] + min(within, widths[anchor] + gap))
            } else { resumeOffset = 0 }
            stop()
        }
        CATransaction.commit()
        needsLayout = true
        layoutSubtreeIfNeeded()
        updateMotion()
    }
    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let trackWidth = cycle * CGFloat(cells.count / assets.count)
        track.bounds = CGRect(x: 0, y: 0, width: trackWidth, height: bounds.height)
        track.position = CGPoint(x: 8 + trackWidth / 2, y: bounds.height / 2)
        let positions = offsets
        let overflows = cycle - gap > bounds.width - 16
        for (index, cell) in cells.enumerated() {
            let assetIndex = index % assets.count
            cell.isHidden = index >= assets.count && !overflows
            cell.frame = CGRect(x: positions[assetIndex] + CGFloat(index / assets.count) * cycle, y: (bounds.height - 16) / 2, width: widths[assetIndex], height: 16)
        }
        CATransaction.commit()
        updateMotion()
    }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); updateMotion() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area); tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hovered = true; updateMotion() }
    override func mouseExited(with event: NSEvent) { hovered = false; updateMotion() }
    func stop() { track.removeAllAnimations(); track.speed = 1; track.timeOffset = 0; track.beginTime = 0 }
    private func updateMotion() {
        let overflows = cycle - gap > bounds.width - 16
        guard window != nil, active, overflows else {
            stop()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            track.transform = CATransform3DMakeTranslation(overflows ? -offsets[assets.firstIndex(of: selected) ?? 0] : 0, 0, 0)
            CATransaction.commit()
            return
        }
        if track.animation(forKey: "ticker") == nil {
            track.transform = CATransform3DIdentity
            let motion = CABasicAnimation(keyPath: "transform.translation.x")
            motion.fromValue = 0; motion.toValue = -cycle
            motion.duration = Double(cycle / 20); motion.repeatCount = .infinity
            motion.beginTime = track.convertTime(CACurrentMediaTime(), from: nil) - Double(resumeOffset / 20)
            resumeOffset = 0
            motion.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            track.add(motion, forKey: "ticker")
        }
        if hovered && track.speed != 0 {
            let paused = track.convertTime(CACurrentMediaTime(), from: nil)
            track.speed = 0; track.timeOffset = paused
        } else if !hovered && track.speed == 0 {
            let paused = track.timeOffset
            track.speed = 1; track.timeOffset = 0; track.beginTime = 0
            track.beginTime = track.convertTime(CACurrentMediaTime(), from: nil) - paused
        }
    }
}
