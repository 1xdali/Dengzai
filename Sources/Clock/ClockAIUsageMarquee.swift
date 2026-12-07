import AppKit
import QuartzCore
import SwiftUI

struct ClockAIUsageMarquee: View {
    @ObservedObject var store: AIUsageStore = .shared
    @Environment(\.clockInstrumentStyle) private var style
    var width: CGFloat = ClockInstrumentLayout.contentWidth - 4
    var openSettings: () -> Void = {}
    @StateObject private var visibility = WindowVisibilityState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            store.refresh()
        } label: {
            ClockAIUsageStrip(
                snapshots: store.snapshots,
                providers: store.enabledProviders,
                displayMode: store.displayMode,
                windowPreference: store.preferredWindow,
                active: visibility.visible && !reduceMotion,
                style: style
            )
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.065),
                        .init(color: .black, location: 0.935),
                        .init(color: .clear, location: 1)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
        .buttonStyle(.plain)
        .frame(width: width, height: 20)
        .clockPointerAction { store.refresh() }
        .background(Color(hex: style.marketGlass), in: RoundedRectangle(cornerRadius: 4))
        .modifier(ClockRecessedScreen(radius: 4))
        .background(WindowVisibilityReader(state: visibility))
        .accessibilityLabel(L("AI 用量轮播"))
        .accessibilityValue(
            store.enabledProviders.map { provider in
                let snap = store.snapshot(for: provider)
                return "\(provider.name) \(snap.compactReadout(mode: store.displayMode, windowPreference: store.preferredWindow))"
            }.joined(separator: "；")
        )
        .contextMenu {
            ForEach(store.enabledProviders) { provider in
                Text("\(provider.name) · \(store.snapshot(for: provider).detailLine(mode: store.displayMode, windowPreference: store.preferredWindow))")
            }
            Divider()
            Button(store.preferredWindow == .fiveHour ? L("切换为当周") : L("切换为 5 小时")) { store.togglePreferredWindow() }
            Button(store.displayMode == .used ? L("切换为显示剩余") : L("切换为显示已用")) { store.toggleDisplayMode() }
            Button(L("立即刷新 AI 用量")) { store.refresh(force: true) }
            Button(L("打开时钟设置")) { openSettings() }
        }
    }
}

private struct ClockAIUsageStrip: NSViewRepresentable {
    let snapshots: [AIUsageProvider: AIUsageSnapshot]
    let providers: [AIUsageProvider]
    let displayMode: AIUsageDisplayMode
    let windowPreference: AIUsageWindowPreference
    let active: Bool
    let style: ClockInstrumentStyle

    func makeNSView(context: Context) -> ClockAIUsageStripView { ClockAIUsageStripView() }
    func updateNSView(_ view: ClockAIUsageStripView, context: Context) {
        view.configure(snapshots: snapshots, providers: providers, displayMode: displayMode, windowPreference: windowPreference, active: active, style: style)
    }
    static func dismantleNSView(_ view: ClockAIUsageStripView, coordinator: ()) { view.stop() }
}

final class ClockAIUsageStripView: NSView {
    private let track = CALayer()
    private var cells: [CALayer] = []
    private var providers: [AIUsageProvider] = AIUsageProvider.allCases
    private var rendered: [String: [AIUsageProvider: (String, CGImage, CGFloat)]] = [:]
    private var widths = Array(repeating: CGFloat(70), count: AIUsageProvider.allCases.count)
    private let gap: CGFloat = 14
    private var cycle: CGFloat { widths.reduce(0, +) + gap * CGFloat(widths.count) }
    private var offsets: [CGFloat] {
        var x: CGFloat = 0
        return widths.map { w in defer { x += w + gap }; return x }
    }
    private var resumeOffset: CGFloat = 0
    private var active = false
    private var tracking: NSTrackingArea?
    private var hovered = false

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(track)
    }

    required init?(coder: NSCoder) { nil }

    func configure(
        snapshots: [AIUsageProvider: AIUsageSnapshot],
        providers: [AIUsageProvider],
        displayMode: AIUsageDisplayMode,
        windowPreference: AIUsageWindowPreference,
        active: Bool,
        style: ClockInstrumentStyle
    ) {
        let oldCycle = cycle
        let oldOffsets = offsets
        let currentOffset = oldCycle > 0
            ? max(0, -(track.presentation()?.transform.m41 ?? track.transform.m41)).truncatingRemainder(dividingBy: oldCycle)
            : 0
        let oldProviders = self.providers
        guard !providers.isEmpty else {
            self.active = false
            self.providers = []
            widths = []
            stop()
            return
        }
        self.active = active && providers.count > 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if oldProviders != providers {
            self.providers = providers
            for key in Array(rendered.keys) {
                rendered[key] = rendered[key]?.filter { providers.contains($0.key) }
            }
        }
        let copies = providers.count > 1 ? 2 : 1
        if cells.count != providers.count * copies {
            cells.forEach { $0.removeFromSuperlayer() }
            cells = (0..<(providers.count * copies)).map { _ in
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
        let monoTint: Color? = (style.isCRT || style.isBlueprint || style.isMonochrome) ? Color(hex: style.marketInk) : nil

        for (index, provider) in providers.enumerated() {
            let snap = snapshots[provider] ?? .empty(for: provider)
            let readout = snap.compactReadout(mode: displayMode, windowPreference: windowPreference)
            let tag = snap.secondaryTag(windowPreference: windowPreference) ?? ""
            let signature = "\(displayMode.rawValue)|\(windowPreference.rawValue)|\(readout)|\(tag)|\(snap.hasData)"
            if images[provider]?.0 != signature {
                let ink = Color(hex: style.marketInk)
                let accentColor: Color = {
                    if let pct = snap.displayPercent(mode: displayMode, windowPreference: windowPreference) {
                        let danger = displayMode == .used ? (pct >= 85) : (pct <= 15)
                        return danger ? Color(hex: style.lossInk) : Color(hex: style.gainInk)
                    }
                    return monoTint ?? Color(hex: provider.brandHex)
                }()
                let content = HStack(spacing: 4) {
                    AIProviderBadge(provider: provider, size: 12, monochromeTint: monoTint)
                    Text(provider.shortCode)
                        .font(style.font(size: 8.5))
                        .foregroundStyle(ink.opacity(0.75))
                    if style.isPixel {
                        PixelClockText(text: readout, pixel: 1.45)
                            .foregroundStyle(snap.hasData ? ink : ink.opacity(0.45))
                    } else {
                        Text(readout)
                            .font(style.font(size: 10))
                            .monospacedDigit()
                            .foregroundStyle(snap.hasData ? ink : ink.opacity(0.45))
                    }
                    if !tag.isEmpty {
                        Text(tag)
                            .font(style.font(size: 9))
                            .monospacedDigit()
                            .foregroundStyle(accentColor)
                    }
                }
                .fixedSize()
                .frame(height: 16)

                let renderer = ImageRenderer(content: content)
                let scale = NSScreen.main?.backingScaleFactor ?? 2
                renderer.render(rasterizationScale: scale) { size, draw in
                    let w = max(1, Int(ceil(size.width * scale)))
                    let h = max(1, Int(ceil(size.height * scale)))
                    guard let bitmap = CGContext(
                        data: nil,
                        width: w,
                        height: h,
                        bitsPerComponent: 8,
                        bytesPerRow: w * 4,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                    ) else { return }
                    bitmap.scaleBy(x: scale, y: scale)
                    draw(bitmap)
                    if let cg = bitmap.makeImage() {
                        images[provider] = (signature, cg, CGFloat(w) / scale)
                    }
                }
            }
            let image = images[provider]?.1
            for copy in 0..<copies {
                cells[index + copy * providers.count].contents = image
            }
        }
        rendered[style.id] = images

        let newWidths = providers.map { images[$0]?.2 ?? 70 }
        if widths != newWidths || oldProviders != providers {
            if !oldOffsets.isEmpty && !oldProviders.isEmpty {
                let prevIdx = oldOffsets.lastIndex(where: { $0 <= currentOffset }) ?? 0
                let within = currentOffset - oldOffsets[prevIdx]
                widths = newWidths
                if let anchor = providers.firstIndex(of: oldProviders[prevIdx]) {
                    resumeOffset = min(max(0, cycle - 0.5), offsets[anchor] + min(within, widths[anchor] + gap))
                } else {
                    resumeOffset = 0
                }
            } else {
                widths = newWidths
                resumeOffset = 0
            }
            stop()
        }
        CATransaction.commit()
        needsLayout = true
        layoutSubtreeIfNeeded()
        updateMotion()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let copies = providers.count > 1 ? 2 : 1
        let start = copies == 1 ? max(0, (bounds.width - (widths.first ?? 0)) / 2) : 0
        track.frame = CGRect(x: 0, y: 0, width: max(bounds.width, cycle * CGFloat(copies)), height: bounds.height)
        for copy in 0..<copies {
            for (index, offset) in offsets.enumerated() {
                let cell = cells[index + copy * providers.count]
                cell.frame = CGRect(x: start + offset + CGFloat(copy) * cycle, y: 0, width: widths[index], height: bounds.height)
            }
        }
        CATransaction.commit()
        updateMotion()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; updateMotion() }
    override func mouseExited(with event: NSEvent) { hovered = false; updateMotion() }

    private func updateMotion() {
        guard active, !hovered, cycle > 0, bounds.width > 0 else {
            if track.animation(forKey: "marquee") != nil {
                resumeOffset = max(0, -(track.presentation()?.transform.m41 ?? track.transform.m41)).truncatingRemainder(dividingBy: max(1, cycle))
                stop()
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            track.transform = CATransform3DMakeTranslation(-resumeOffset, 0, 0)
            CATransaction.commit()
            return
        }
        guard track.animation(forKey: "marquee") == nil else { return }
        let speed: CGFloat = 18
        let anim = CABasicAnimation(keyPath: "transform.translation.x")
        anim.fromValue = -resumeOffset
        anim.toValue = -(resumeOffset + cycle)
        anim.duration = Double(cycle / speed)
        anim.repeatCount = .infinity
        anim.isRemovedOnCompletion = false
        track.add(anim, forKey: "marquee")
    }

    func stop() {
        track.removeAnimation(forKey: "marquee")
    }
}
