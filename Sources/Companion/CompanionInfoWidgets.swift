import AppKit
import SwiftUI

// MARK: - Reusable Native NSPanel Popover Host (Single Pooled Panel, Zero NSPopover Vibrancy Lag)

private final class CompanionPopoverPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class CompanionFloatingPopoverController {
    static let shared = CompanionFloatingPopoverController()

    private lazy var panel: CompanionPopoverPanel = {
        let p = CompanionPopoverPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .popUpMenu
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        p.appearance = NSAppearance(named: .darkAqua)
        return p
    }()
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var activeID: String?
    private var lastAnchorRect: NSRect = .zero
    private var lastScreenFrame: NSRect = NSRect(x: 0, y: 0, width: 1440, height: 900)

    func toggle<Content: View>(id: String, anchorView: NSView, @ViewBuilder content: () -> Content) {
        if activeID == id, panel.isVisible { dismiss(); return }
        show(id: id, anchorView: anchorView, content: content())
    }

    func resizeToFitIfVisible() {
        guard panel.isVisible, let hosting = panel.contentView else { return }
        let size = hosting.fittingSize
        guard size.width > 0, size.height > 0 else { return }
        let x = min(max(lastScreenFrame.minX + 8, lastAnchorRect.midX - size.width * 0.5), lastScreenFrame.maxX - size.width - 8)
        let y = lastAnchorRect.minY - size.height - 6
        panel.setFrame(NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height), display: true)
    }

    private func show<Content: View>(id: String, anchorView: NSView, content: Content) {
        dismiss()
        guard let anchorWindow = anchorView.window else { return }

        let root = content
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(CompanionPopoverTheme.border, lineWidth: 0.75))

        let hosting = NSHostingView(rootView: root)
        hosting.appearance = NSAppearance(named: .darkAqua)
        let size = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: size)

        let rectOnScreen = anchorWindow.convertToScreen(anchorView.convert(anchorView.bounds, to: nil))
        let screenFrame = (anchorWindow.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        lastAnchorRect = rectOnScreen
        lastScreenFrame = screenFrame
        let x = min(max(screenFrame.minX + 8, rectOnScreen.midX - size.width * 0.5), screenFrame.maxX - size.width - 8)
        let y = rectOnScreen.minY - size.height - 6

        panel.contentView = hosting
        panel.setFrame(NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height), display: true)
        panel.makeKeyAndOrderFront(nil)
        activeID = id

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.dismiss() }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            if event.type == .keyDown, event.keyCode == 53 { self.dismiss(); return nil }
            if (event.type == .leftMouseDown || event.type == .rightMouseDown), event.window !== self.panel { self.dismiss() }
            return event
        }
    }

    func dismiss() {
        if let g = globalMonitor { NSEvent.removeMonitor(g); globalMonitor = nil }
        if let l = localMonitor { NSEvent.removeMonitor(l); localMonitor = nil }
        panel.orderOut(nil)
        panel.contentView = nil
        activeID = nil
    }
}

struct CompanionAnchorButtonOverlay: NSViewRepresentable {
    var onLeftClick: ((NSView) -> Void)? = nil
    var onRightClick: ((NSView) -> Void)? = nil

    func makeNSView(context: Context) -> AnchorClickNSView {
        let v = AnchorClickNSView(); v.onLeftClick = onLeftClick; v.onRightClick = onRightClick; return v
    }
    func updateNSView(_ nsView: AnchorClickNSView, context: Context) {
        nsView.onLeftClick = onLeftClick; nsView.onRightClick = onRightClick
    }

    final class AnchorClickNSView: NSView {
        var onLeftClick: ((NSView) -> Void)?
        var onRightClick: ((NSView) -> Void)?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? {
            guard bounds.contains(convert(point, from: superview)), let type = NSApp.currentEvent?.type else { return nil }
            if (type == .rightMouseDown || type == .rightMouseUp), onRightClick != nil { return self }
            if (type == .leftMouseDown || type == .leftMouseUp), onLeftClick != nil { return self }
            return nil
        }
        override func mouseDown(with event: NSEvent) { onLeftClick?(self) }
        override func rightMouseDown(with event: NSEvent) { onRightClick?(self) }
    }
}

enum CompanionPopoverTheme {
    static let surface = Color(hex: 0x18191B)
    static let raised = Color.white.opacity(0.065)
    static let hover = Color.white.opacity(0.095)
    static let border = Color.white.opacity(0.09)
    static let ink = Color(hex: 0xF2F0E8)
    static let muted = Color(hex: 0xF2F0E8).opacity(0.54)
    static let accent = Color(hex: 0xF04A1A)
    static let emerald = Color(hex: 0x34D399)
    static let coral = Color(hex: 0xF87171)
}

// MARK: - Shared List Popover & Single-Row Hover Shell

private struct CompanionListPopover<Item: Identifiable & Equatable, Leading: View, Trailing: View>: View {
    let title: String
    let dotColor: Color
    let width: CGFloat
    let items: [Item]
    let selectedItem: Item
    let onRefresh: () -> Void
    let onSelect: (Item) -> Void
    @ViewBuilder let leading: (Item, Bool) -> Leading
    @ViewBuilder let trailing: (Item) -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                HStack(spacing: 5) {
                    Circle().fill(dotColor).frame(width: 5, height: 5)
                    Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(CompanionPopoverTheme.ink)
                }
                Spacer(minLength: 6)
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise").font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(CompanionPopoverTheme.muted).frame(width: 20, height: 20)
                        .background(CompanionPopoverTheme.raised, in: Circle())
                }
                .buttonStyle(.plain).help(L("立即刷新"))
            }
            .padding(.horizontal, 4)

            Rectangle().fill(CompanionPopoverTheme.border).frame(height: 0.5)

            VStack(spacing: 2) {
                ForEach(items) { item in
                    let isSelected = item == selectedItem
                    CompanionPopoverRow(dotColor: dotColor, selected: isSelected, onSelect: { onSelect(item) }) {
                        leading(item, isSelected)
                    } trailing: {
                        trailing(item)
                    }
                }
            }
        }
        .padding(8).frame(width: width).background(CompanionPopoverTheme.surface).preferredColorScheme(.dark)
    }
}

private struct CompanionPopoverRow<Leading: View, Trailing: View>: View {
    let dotColor: Color
    let selected: Bool
    let onSelect: () -> Void
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing
    @State private var hovering = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 6) {
                Circle().fill(selected ? dotColor : CompanionPopoverTheme.muted.opacity(0.25)).frame(width: 4.5, height: 4.5)
                leading()
                Spacer(minLength: 8)
                trailing()
            }
            .padding(.horizontal, 7).padding(.vertical, 4.5)
            .background(selected ? CompanionPopoverTheme.hover : (hovering ? CompanionPopoverTheme.raised : Color.clear),
                        in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .strokeBorder(selected ? CompanionPopoverTheme.border : Color.clear, lineWidth: 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - Unified Theme-Aware Metric Text & Shared Pixel Matrix Shape

struct CompanionThemedMetricText: View {
    let text: String
    let style: CompanionAppearanceStyle
    var color: Color? = nil
    var glassSize: CGFloat = 12.5
    var pixelSize: CGFloat? = nil

    var body: some View {
        let resolved: Color = color ?? (style == .braunCharcoal ? Color(hex: 0xF2F0E8).opacity(0.94) : Color.white.opacity(style == .obsidianGlass ? 0.95 : 0.92))
        if style == .obsidianGlass {
            Text(text).font(.system(size: glassSize, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(resolved).shadow(color: .black.opacity(0.45), radius: 1.5, y: 0.6).lineLimit(1).fixedSize()
        } else if PixelClockGlyph.supports(text) {
            let dot = style == .braunCharcoal
            PixelClockText(text: text, pixel: pixelSize ?? (dot ? 1.6 : 1.5), dotMatrix: dot).foregroundStyle(resolved).fixedSize()
        } else {
            Text(text).font(.system(size: glassSize - 0.5, weight: .semibold, design: .monospaced).monospacedDigit())
                .foregroundStyle(resolved).lineLimit(1).fixedSize()
        }
    }
}

struct CompanionThemedTagText: View {
    let text: String
    let style: CompanionAppearanceStyle
    var tint: Color? = nil

    var body: some View {
        let color: Color = tint ?? (style == .braunCharcoal ? Color(hex: 0xF2F0E8).opacity(0.76) : Color.white.opacity(style == .obsidianGlass ? 0.82 : 0.76))
        if style != .obsidianGlass, PixelClockGlyph.supports(text) {
            let dot = style == .braunCharcoal
            PixelClockText(text: text, pixel: dot ? 1.6 : 1.5, dotMatrix: dot).foregroundStyle(color).fixedSize()
        } else {
            Text(text)
                .font(.system(size: style == .obsidianGlass ? 11.5 : 11, weight: .semibold, design: style == .obsidianGlass ? .rounded : .monospaced))
                .foregroundStyle(color).shadow(color: style == .obsidianGlass ? .black.opacity(0.4) : .clear, radius: 1.2, y: 0.5)
                .lineLimit(1).fixedSize()
        }
    }
}

struct PixelMatrixShape: Shape {
    let rows: [String]
    let dotMatrix: Bool

    func path(in rect: CGRect) -> Path {
        guard let cols = rows.first?.count, cols > 0, !rows.isEmpty else { return Path() }
        let unit = min(rect.width / CGFloat(cols), rect.height / CGFloat(rows.count))
        let ox = rect.minX + (rect.width - CGFloat(cols) * unit) * 0.5
        let oy = rect.minY + (rect.height - CGFloat(rows.count) * unit) * 0.5
        var path = Path()
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() where ch == "1" {
                let cell = CGRect(x: ox + CGFloat(x) * unit, y: oy + CGFloat(y) * unit, width: unit, height: unit)
                if dotMatrix {
                    let dot = unit * 0.80, inset = (unit - dot) * 0.5
                    path.addEllipse(in: CGRect(x: cell.minX + inset, y: cell.minY + inset, width: dot, height: dot))
                } else {
                    path.addRect(cell)
                }
            }
        }
        return path
    }
}

private enum CompanionPixelSprites {
    static let droplet = ["0001000", "0001000", "0011100", "0111110", "1111111", "1111111", "1111111", "0111110", "0011100"]

    static func weather(for symbol: String) -> [String] {
        if symbol.contains("moon") {
            return [
                "000110000",
                "001100000",
                "011000100",
                "011001110",
                "011000100",
                "011000000",
                "011100010",
                "001111110",
                "000111100"
            ]
        }
        if symbol.contains("sun.max") { return ["000010000", "010000010", "000111000", "001111100", "101111101", "001111100", "000111000", "010000010", "000010000"] }
        if symbol.contains("cloud.sun") { return ["000100000", "010001000", "001110000", "001111100", "011111110", "111111111", "111111111", "011111110", "000000000"] }
        if symbol.contains("bolt") { return ["001111000", "011111100", "111111111", "011111110", "000011000", "000110000", "000111000", "000010000", "000100000"] }
        if symbol.contains("rain") || symbol.contains("drizzle") { return ["001111000", "011111100", "111111111", "111111111", "011111110", "000000000", "001001001", "010010010", "000000000"] }
        if symbol.contains("snow") { return ["001111000", "011111100", "111111111", "011111110", "000000000", "010010010", "000000000", "001001000", "000000000"] }
        if symbol.contains("fog") { return ["001111000", "011111100", "111111111", "011111110", "000000000", "011111110", "000000000", "111111100", "000000000"] }
        return ["000000000", "000111000", "001111100", "011111110", "111111111", "111111111", "011111110", "000000000", "000000000"]
    }
}

// MARK: - 1. Weather Companion Widget

struct NotchWeatherView: View {
    let style: CompanionAppearanceStyle
    let openSettings: () -> Void
    @ObservedObject private var weather = WeatherStore.shared

    var body: some View {
        let reading = weather.reading
        let symbol = reading?.condition.symbol ?? "cloud.sun.fill"
        let temp = reading.map { "\(Int($0.temperature.rounded()))°" } ?? (weather.city == nil ? L("设城市") : "—°")
        let help = weather.city.map { city in
            reading.map { "\(city.name) · \($0.condition.title) \(Int($0.temperature.rounded()))°C" } ?? "\(city.name) · \(L("正在获取天气"))"
        } ?? L("未设置城市 · 点按前往时钟设置选择城市")

        Button {
            if let city = weather.city { Task { await weather.refreshWhileVisible(city) } } else { openSettings() }
        } label: {
            CompanionWeatherLabel(symbol: symbol, temperature: temp, style: style).equatable()
        }
        .buttonStyle(CompanionPressStyle()).help(help).accessibilityLabel(help)
        .task(id: weather.city?.id) { guard let city = weather.city else { return }; await weather.refreshWhileVisible(city) }
    }
}

struct CompanionWeatherLabel: View, Equatable {
    let symbol: String
    let temperature: String
    var style: CompanionAppearanceStyle = .classic

    var body: some View {
        let color: Color = style == .braunCharcoal
            ? (symbol.contains("sun") ? Color(hex: 0xF59E0B) : Color(hex: 0xF2F0E8).opacity(0.90))
            : (symbol.contains("sun") ? Color(hex: 0xFBBF24)
                : (symbol.contains("moon") ? Color(hex: 0xFDE68A)
                    : (symbol.contains("rain") || symbol.contains("drizzle") ? Color(hex: 0x60A5FA) : .white.opacity(0.92))))
        HStack(spacing: style == .obsidianGlass ? 5 : 5.5) {
            if style == .obsidianGlass {
                Image(systemName: symbol).symbolRenderingMode(.hierarchical).font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(color).shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5)
            } else {
                PixelMatrixShape(rows: CompanionPixelSprites.weather(for: symbol), dotMatrix: style == .braunCharcoal)
                    .fill(color).frame(width: 14, height: 14)
            }
            CompanionThemedMetricText(text: temperature, style: style)
        }
        .frame(minHeight: 26).padding(.horizontal, 3).contentShape(Rectangle())
    }
}

// MARK: - 2. Stocks & Indices Companion Widget

struct NotchStockView: View {
    let style: CompanionAppearanceStyle
    @ObservedObject private var store = CompanionStockStore.shared

    var body: some View {
        let symbol = store.selectedSymbol, quote = store.currentQuote
        let help = quote.map {
            let sign = $0.changePercent >= 0 ? "+" : ""
            return "\(symbol.displayLabel) \(String(format: "%.2f", $0.price)) (\(sign)\(String(format: "%.2f", $0.changePercent))%) · \(L("点按轮换 · 右键选标的"))"
        } ?? "\(symbol.displayLabel) · \(L("点按轮换 · 右键选标的"))"

        Button { store.cycleSymbol() } label: {
            CompanionStockLabel(label: symbol.displayLabel, price: quote?.price, changePercent: quote?.changePercent, style: style).equatable()
        }
        .buttonStyle(CompanionPressStyle())
        .overlay {
            CompanionAnchorButtonOverlay(onRightClick: { anchor in
                CompanionFloatingPopoverController.shared.toggle(id: "stock", anchorView: anchor) {
                    CompanionListPopover(
                        title: L("股市与指数"), dotColor: CompanionPopoverTheme.accent, width: 204,
                        items: CompanionStockSymbol.allCases, selectedItem: store.selectedSymbol,
                        onRefresh: { store.refreshIfNeeded(force: true) },
                        onSelect: { item in
                            store.selectedSymbol = item; store.refreshIfNeeded(symbol: item)
                            CompanionFloatingPopoverController.shared.dismiss()
                        }
                    ) { item, selected in
                        Text(item.displayLabel).font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                            .foregroundStyle(CompanionPopoverTheme.ink).lineLimit(1).fixedSize()
                    } trailing: { item in
                        if let q = store.quotes[item] {
                            let up = q.changePercent >= 0
                            let priceStr = q.price >= 1000 ? String(format: "%.0f", q.price) : String(format: "%.2f", q.price)
                            Text(priceStr).font(.system(size: 11, weight: .medium, design: .monospaced).monospacedDigit())
                                .foregroundStyle(CompanionPopoverTheme.ink.opacity(0.9)).lineLimit(1).fixedSize()
                            Text("\(up ? "+" : "")\(String(format: "%.1f", q.changePercent))%")
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced).monospacedDigit())
                                .foregroundStyle(up ? CompanionPopoverTheme.emerald : CompanionPopoverTheme.coral)
                                .lineLimit(1).fixedSize().padding(.horizontal, 5).padding(.vertical, 1.5)
                                .background((up ? CompanionPopoverTheme.emerald : CompanionPopoverTheme.coral).opacity(0.14), in: Capsule())
                        } else {
                            Text("--").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(CompanionPopoverTheme.muted).lineLimit(1).fixedSize()
                        }
                    }
                }
            })
        }
        .help(help).accessibilityLabel(help)
        .task(id: store.selectedSymbol) {
            store.refreshIfNeeded(symbol: store.selectedSymbol)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 300_000_000_000)
                guard !Task.isCancelled else { return }
                store.refreshIfNeeded(symbol: store.selectedSymbol)
            }
        }
    }
}

struct CompanionStockLabel: View, Equatable {
    let label: String
    let price: Double?
    let changePercent: Double?
    var style: CompanionAppearanceStyle = .classic

    var body: some View {
        let up = (changePercent ?? 0) >= 0
        let accent: Color = changePercent == nil ? .white.opacity(0.65)
            : (style == .braunCharcoal ? (up ? Color(hex: 0x4ADE80) : Color(hex: 0xF04A1A)) : (up ? Color(hex: 0x34D399) : Color(hex: 0xF87171)))
        let priceText = price.map { $0 >= 1000 ? String(format: "%.0f", $0) : String(format: "%.1f", $0) } ?? "—"
        let pctText = changePercent.map { "\($0 >= 0 ? "+" : "")\(String(format: "%.1f", $0))%" } ?? ""

        HStack(spacing: 6) {
            CompanionThemedTagText(text: label, style: style)
            CompanionThemedMetricText(text: priceText, style: style)
            if !pctText.isEmpty {
                CompanionThemedMetricText(text: pctText, style: style, color: accent, glassSize: 11.5)
            }
        }
        .frame(minHeight: 26).padding(.horizontal, 3).contentShape(Rectangle())
    }
}

// MARK: - 3. Real-Time FX Companion Widget

struct NotchFXView: View {
    let style: CompanionAppearanceStyle
    @ObservedObject private var store = CompanionFXStore.shared

    var body: some View {
        Button { store.cyclePair() } label: {
            CompanionFXLabel(code: store.selectedPair.shortCode, rateText: store.formattedRate, style: style).equatable()
        }
        .buttonStyle(CompanionPressStyle())
        .overlay {
            CompanionAnchorButtonOverlay(onRightClick: { anchor in
                CompanionFloatingPopoverController.shared.toggle(id: "fx", anchorView: anchor) {
                    CompanionListPopover(
                        title: L("实时汇率"), dotColor: Color(hex: 0x60A5FA), width: 190,
                        items: CompanionFXPair.allCases, selectedItem: store.selectedPair,
                        onRefresh: { store.refreshIfNeeded(force: true) },
                        onSelect: { pair in
                            store.selectedPair = pair; store.refreshIfNeeded()
                            CompanionFloatingPopoverController.shared.dismiss()
                        }
                    ) { pair, selected in
                        Text(pair.displayName).font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                            .foregroundStyle(CompanionPopoverTheme.ink).lineLimit(1).fixedSize()
                        Text(pair == .jpy100Cny ? "100 JPY" : pair.shortCode)
                            .font(.system(size: 9.5, design: .monospaced)).foregroundStyle(CompanionPopoverTheme.muted).lineLimit(1).fixedSize()
                    } trailing: { pair in
                        let rate = store.ratesToCNY[pair].map { String(format: "%.2f", $0) } ?? "--"
                        Text("¥\(rate)").font(.system(size: 11, weight: .semibold, design: .monospaced).monospacedDigit())
                            .foregroundStyle(CompanionPopoverTheme.ink).lineLimit(1).fixedSize()
                    }
                }
            })
        }
        .help("\(store.selectedPair.fullTitle) \(store.formattedRate) · \(L("点按轮换 · 右键选币种"))")
        .accessibilityLabel("\(store.selectedPair.fullTitle) \(store.formattedRate)")
        .task {
            store.refreshIfNeeded()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_800_000_000_000)
                guard !Task.isCancelled else { return }
                store.refreshIfNeeded()
            }
        }
    }
}

struct CompanionFXLabel: View, Equatable {
    let code: String
    let rateText: String
    var style: CompanionAppearanceStyle = .classic

    var body: some View {
        let tint: Color = style == .braunCharcoal ? Color(hex: 0xF59E0B) : Color(hex: 0x93C5FD).opacity(style == .obsidianGlass ? 1 : 0.92)
        HStack(spacing: 6) {
            CompanionThemedTagText(text: code, style: style, tint: tint)
            CompanionThemedMetricText(text: rateText == "--" ? "—" : rateText, style: style)
        }
        .frame(minHeight: 26).padding(.horizontal, 3).contentShape(Rectangle())
    }
}

// MARK: - 4. Off-Work / Target Date Countdown Widget

struct NotchCountdownView: View {
    let style: CompanionAppearanceStyle
    @Environment(\.notchExpansion) private var notchExpansion
    @ObservedObject private var store = CompanionCountdownStore.shared
    @State private var now = Date()
    @State private var hovering = false

    private var isOpen: Bool { notchExpansion?.mode == .countdown }

    var body: some View {
        let info = store.readout(at: now)
        Button {
            notchExpansion?.toggleCountdown()
        } label: {
            CompanionCountdownLabel(title: info.title, value: info.value, reached: info.reached, style: style).equatable()
                .background(
                    RoundedRectangle(cornerRadius: style == .classic ? 4 : 6, style: .continuous)
                        .fill(Color.white.opacity(isOpen ? 0.16 : (hovering ? 0.12 : 0)))
                )
        }
        .buttonStyle(CompanionPressStyle())
        .onHover { hovering = $0 }
        .help("\(info.title) \(info.value) · \(L("点按快捷设置"))")
        .accessibilityLabel("\(info.title) \(info.value)")
        .task {
            now = Date()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                guard !Task.isCancelled else { return }
                now = Date()
            }
        }
    }
}

struct CompanionCountdownLabel: View, Equatable {
    let title: String
    let value: String
    var reached: Bool = false
    var style: CompanionAppearanceStyle = .classic

    var body: some View {
        let color: Color? = reached ? (style == .braunCharcoal ? Color(hex: 0x4ADE80) : Color(hex: 0x34D399)) : nil
        HStack(spacing: 6) {
            ViewThatFits(in: .horizontal) {
                CompanionThemedTagText(text: title, style: style)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.76))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            CompanionThemedMetricText(text: value, style: style, color: color)
                .layoutPriority(1)
        }
        .frame(minHeight: 26).padding(.horizontal, 4).contentShape(Rectangle())
        .frame(maxWidth: CompanionItem.countdown.slotWidth(style: style))
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct CompanionCountdownDrawer: View {
    let store: CompanionCountdownStore
    let style: CompanionAppearanceStyle
    let width: CGFloat
    let onMeasureHeight: (CGFloat) -> Void

    @State private var direction: CompanionCountdownDirection
    @State private var mode: CompanionCountdownMode
    @State private var draftLabel: String
    @State private var draftTime: String
    @State private var draftDate: String
    @State private var dailyMinutes: Int
    @State private var targetDate: Date
    @State private var inputInvalid = false

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f
    }()

    init(store: CompanionCountdownStore, style: CompanionAppearanceStyle, width: CGFloat, onMeasureHeight: @escaping (CGFloat) -> Void) {
        self.store = store
        self.style = style
        self.width = width
        self.onMeasureHeight = onMeasureHeight
        _direction = State(initialValue: store.direction); _mode = State(initialValue: store.mode)
        _draftLabel = State(initialValue: store.label); _dailyMinutes = State(initialValue: store.dailyMinutes)
        _targetDate = State(initialValue: store.targetDate)
        _draftTime = State(initialValue: Self.fmtTime(store.dailyMinutes))
        _draftDate = State(initialValue: Self.dayFormatter.string(from: store.targetDate))
    }

    private static func fmtTime(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }

    private var accent: Color {
        switch style {
        case .classic: return Color.white
        case .braunCharcoal: return Color(hex: 0xFF9F43)
        case .obsidianGlass: return Color(hex: 0x7DD3FC)
        }
    }

    private var cardRadius: CGFloat { style == .classic ? 4 : 8.5 }
    private var controlRadius: CGFloat { style == .classic ? 3 : 6 }

    var body: some View {
        let outer = CompanionLayout.outerPadding(for: style)
        HStack(alignment: .top, spacing: 10) {
            leftColumn
            rightColumn(width: max(224, min(260, (width - outer * 2) * 0.48)))
        }
        .companionDrawerShell(style: style, width: width, onMeasureHeight: onMeasureHeight)
        .onDisappear {
            if store.label != draftLabel { store.label = draftLabel }
            mode == .dailyTime ? commitTime() : commitDate()
        }
    }

    private var leftColumn: some View {
        let quickLabels = direction == .countdown ? ["下班", "发薪", "假期"] : ["上班", "坚持", "纪念"]
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                compactSegment(CompanionCountdownDirection.allCases, selection: Binding(get: { direction }, set: { direction = $0; store.direction = $0 })) { $0.title }
                compactSegment(CompanionCountdownMode.allCases, selection: Binding(get: { mode }, set: { mode = $0; inputInvalid = false; store.mode = $0 })) { $0.title }
            }
            .frame(height: 24)

            HStack(spacing: 5) {
                labelField
                HStack(spacing: 3.5) {
                    ForEach(quickLabels, id: \.self) { raw in
                        quickLabelChip(L(raw))
                    }
                }
            }
            .frame(height: 22)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Color.white.opacity(0.075), in: RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cardRadius, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))
    }

    private var labelField: some View {
        HStack(spacing: 5) {
            Image(systemName: "tag")
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.5))
            TextField(L(direction == .countdown ? "下班" : "上班"), text: $draftLabel)
                .textFieldStyle(.plain)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.95))
                .onSubmit { if store.label != draftLabel { store.label = draftLabel } }
        }
        .padding(.horizontal, 7)
        .frame(maxWidth: .infinity)
        .frame(height: 22)
        .background(Color.black.opacity(0.26), in: RoundedRectangle(cornerRadius: controlRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: controlRadius, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))
    }

    private func quickLabelChip(_ title: String) -> some View {
        let active = draftLabel == title
        let chipRadius: CGFloat = style == .classic ? 3 : 5.5
        let fg: Color = active ? (style == .classic ? .black : .white) : .white.opacity(0.62)
        let bg: Color = active ? (style == .classic ? .white : accent.opacity(0.24)) : .white.opacity(0.07)
        let border: Color = active ? accent.opacity(0.6) : .white.opacity(0.10)
        return Button { draftLabel = title; store.label = title } label: {
            Text(title)
                .font(.system(size: 9.5, weight: active ? .semibold : .medium))
                .foregroundStyle(fg)
                .padding(.horizontal, 6.5)
                .frame(height: 22)
                .background(bg, in: RoundedRectangle(cornerRadius: chipRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: chipRadius, style: .continuous)
                        .strokeBorder(border, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .fixedSize()
    }

    private func rightColumn(width colWidth: CGFloat) -> some View {
        let timePresets = direction == .countdown
            ? [("17:30", 1050), ("18:00", 1080), ("18:30", 1110), ("19:00", 1140)]
            : [("09:00", 540), ("09:30", 570), ("10:00", 600), ("14:00", 840)]
        let dateOffsets = direction == .countdown ? [3, 7, 30, 90] : [0, -7, -30, -100]
        return VStack(alignment: .leading, spacing: 6) {
            if mode == .dailyTime {
                dialRow(placeholder: "18:00", text: $draftTime, fontSize: 13.5,
                        onMinus: { applyMinutes(max(0, dailyMinutes - 15)) },
                        onPlus: { applyMinutes(min(23 * 60 + 45, dailyMinutes + 15)) },
                        onSubmit: commitTime)
                HStack(spacing: 4) {
                    ForEach(timePresets, id: \.1) { title, mins in
                        presetChip(title, selected: dailyMinutes == mins) { applyMinutes(mins) }
                    }
                }
            } else {
                dialRow(placeholder: "2026-12-31", text: $draftDate, fontSize: 12,
                        onMinus: { applyDate(Calendar.current.date(byAdding: .day, value: -1, to: targetDate) ?? targetDate) },
                        onPlus: { applyDate(Calendar.current.date(byAdding: .day, value: 1, to: targetDate) ?? targetDate) },
                        onSubmit: commitDate)
                HStack(spacing: 4) {
                    ForEach(dateOffsets, id: \.self) { offset in
                        presetChip(offset == 0 ? L("今天") : (offset > 0 ? "+\(offset)d" : "\(offset)d"), selected: false) {
                            applyDate(Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date())
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(width: colWidth, alignment: .topLeading)
        .background(Color.white.opacity(0.075), in: RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cardRadius, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))
    }

    private func dialRow(placeholder: String, text: Binding<String>, fontSize: CGFloat, onMinus: @escaping () -> Void, onPlus: @escaping () -> Void, onSubmit: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            stepButton("minus", action: onMinus)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .font(.system(size: fontSize, weight: .semibold, design: .monospaced).monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.95))
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                .background(Color.black.opacity(0.26), in: RoundedRectangle(cornerRadius: controlRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: controlRadius, style: .continuous).strokeBorder(inputInvalid ? Color(hex: 0xF87171) : Color.white.opacity(0.11), lineWidth: 0.6))
                .onSubmit(onSubmit)
            stepButton("plus", action: onPlus)
        }
    }

    private func presetChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        let fg: Color = selected ? (style == .classic ? .black : .white) : .white.opacity(0.62)
        let bg: Color = selected ? (style == .classic ? .white : accent.opacity(0.24)) : .white.opacity(0.07)
        let border: Color = selected ? accent.opacity(0.6) : .white.opacity(0.09)
        return Button(action: action) {
            Text(title)
                .font(.system(size: 9.5, weight: selected ? .semibold : .medium, design: .monospaced))
                .foregroundStyle(fg)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 22)
                .background(bg, in: RoundedRectangle(cornerRadius: controlRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: controlRadius, style: .continuous)
                        .strokeBorder(border, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
    }

    private func compactSegment<O: Hashable & Identifiable>(_ options: [O], selection: Binding<O>, title: @escaping (O) -> String) -> some View {
        let segRadius: CGFloat = style == .classic ? 2.5 : 9.5
        let trackRadius: CGFloat = style == .classic ? 3.5 : 11
        return HStack(spacing: 1.5) {
            ForEach(options) { opt in
                let selected = selection.wrappedValue == opt
                let fg: Color = selected ? (style == .classic ? .black : .white) : .white.opacity(0.58)
                let bg: Color = selected ? (style == .classic ? .white : .white.opacity(0.18)) : .clear
                Button { selection.wrappedValue = opt } label: {
                    Text(title(opt))
                        .font(.system(size: 9.5, weight: selected ? .semibold : .medium))
                        .foregroundStyle(fg)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .frame(height: 19)
                        .background(bg, in: RoundedRectangle(cornerRadius: segRadius, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: trackRadius, style: .continuous))
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.9))
                .frame(width: 24, height: 24)
                .background(Color.black.opacity(0.26), in: RoundedRectangle(cornerRadius: controlRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: controlRadius, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
    }

    private func applyMinutes(_ m: Int) { dailyMinutes = m; draftTime = Self.fmtTime(m); inputInvalid = false; store.dailyMinutes = m }
    private func applyDate(_ d: Date) { targetDate = d; draftDate = Self.dayFormatter.string(from: d); inputInvalid = false; store.targetDate = d }
    private func commitTime() { if let m = CompanionCountdownStore.parseTimeInput(draftTime) { applyMinutes(m) } else { inputInvalid = true; draftTime = Self.fmtTime(dailyMinutes) } }
    private func commitDate() { if let d = CompanionCountdownStore.parseDateInput(draftDate) { applyDate(d) } else { inputInvalid = true; draftDate = Self.dayFormatter.string(from: targetDate) } }
}

// MARK: - 5. Today's Hydration Companion Widget

struct NotchHydrationView: View {
    let style: CompanionAppearanceStyle
    @ObservedObject private var prefs = HydrationPreferences.shared

    var body: some View {
        let count = prefs.todayDrinkCount
        let help = LF("今日已喝 %d 杯 · 点按记录喝水一次", count)
        Button {
            prefs.recordDrink()
            HealthRhythmCoordinator.shared.recordDrink()
            HydrationReminderToastController.shared.hide()
        } label: {
            CompanionHydrationLabel(count: count, style: style).equatable()
        }
        .buttonStyle(CompanionPressStyle())
        .help(help)
        .accessibilityLabel(LF("今日已喝 %d 杯", count))
        .accessibilityHint(L("点击记录已喝水"))
        .onAppear { prefs.refreshDayIfNeeded() }
    }
}

struct CompanionHydrationLabel: View, Equatable {
    let count: Int
    var style: CompanionAppearanceStyle = .classic

    var body: some View {
        HStack(spacing: 4.5) {
            if style == .obsidianGlass {
                Image(systemName: count > 0 ? "drop.fill" : "drop").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x60A5FA)).shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5)
            } else {
                PixelMatrixShape(rows: CompanionPixelSprites.droplet, dotMatrix: style == .braunCharcoal)
                    .fill(style == .braunCharcoal ? Color(hex: 0xF2F0E8).opacity(0.88) : Color(hex: 0x60A5FA))
                    .frame(width: 10, height: 13)
            }
            CompanionThemedMetricText(text: "\(count)", style: style)
        }
        .frame(minHeight: 26).padding(.horizontal, 3).contentShape(Rectangle())
    }
}
