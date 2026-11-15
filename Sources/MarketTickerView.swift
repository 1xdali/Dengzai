import SwiftUI

private final class MarketInteraction: ObservableObject {
    @Published var notice: String?
    @Published private(set) var priceDirection: MarketPriceDirection = .unchanged
    private var priceTracker = MarketPriceTracker()
    private var priceReset: Task<Void, Never>?
    deinit { priceReset?.cancel() }

    @MainActor func receive(_ sample: MarketPriceSample, reducedMotion: Bool) {
        priceReset?.cancel()
        let next = priceTracker.update(sample)
        // Respond immediately even if the previous fade has not finished.
        var transaction = Transaction()
        transaction.animation = nil
        withTransaction(transaction) { priceDirection = next }
        guard next != .unchanged else { return }
        priceReset = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 350_000_000) } catch { return }
            guard let self else { return }
            withAnimation(reducedMotion ? nil : .easeOut(duration: 0.65)) {
                self.priceDirection = .unchanged
            }
        }
    }
    func resetFeedback() {
        priceReset?.cancel(); priceReset = nil
        priceTracker = MarketPriceTracker()
        priceDirection = .unchanged
    }
}

struct MarketHeaderView: View {
    @ObservedObject var store: MarketStore
    let theme: ClockTheme
    var scale: CGFloat = 1
    var body: some View {
        if store.enabled {
            MarketTickerView(store: store, theme: theme, scale: scale)
                .frame(width: max(150, 160 * min(1, scale)))

        }
    }
}

struct MarketTickerView: View {
    @ObservedObject var store: MarketStore
    let theme: ClockTheme
    var scale: CGFloat = 1
    @StateObject private var interaction = MarketInteraction()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var priceSample: MarketPriceSample { .init(asset: store.asset, price: store.quote?.price) }
    private var priceColor: Color {
        switch interaction.priceDirection {
        case .unchanged: return .white
        case .up: return up
        case .down: return down
        }
    }
    private let up = Color(hex: 0x2DD4A8)
    private let down = Color(hex: 0xFF647C)
    private var accent: Color { Color(hex: theme.glow) }
    private var changeColor: Color {
        guard let quote = store.quote, quote.changePercent != 0 else { return .white.opacity(0.65) }
        return quote.changePercent > 0 ? up : down
    }
    var body: some View {
        HStack(spacing: 4) {
            Button(action: openTradingView) {
                HStack(spacing: 3) {
                    NotchPixelAssetIcon(asset: store.asset, size: 14)
                    Text(store.asset.rawValue)
                        .font(.system(size: 9.5, weight: .semibold)).fixedSize()
                    Text(store.quote.map { MarketFormat.price($0.price, asset: store.asset) } ?? "—")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .monospacedDigit().foregroundStyle(priceColor)
                        .lineLimit(1).minimumScaleFactor(0.75).layoutPriority(1)
                    Text(store.quote.map { MarketFormat.change($0.changePercent) } ?? "—")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(changeColor).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, minHeight: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Dim only stale quotes, keeping navigation controls discoverable.
            .opacity(store.connection == .live || store.quote == nil ? 1 : 0.6)
            .accessibilityLabel("\(store.asset.symbol) 永续合约，\(store.quote.map { MarketFormat.price($0.price, asset: store.asset) } ?? "暂无报价")，24 小时涨跌幅 \(store.quote.map { MarketFormat.change($0.changePercent) } ?? "暂无数据")，\(store.connection.label)，打开 TradingView")
            Button { ClockClick.perform { interaction.notice = nil; store.step(1) } } label: {
                PhosphorIcon("skip-forward", size: 12).frame(width: 20, height: 24).contentShape(Rectangle())
            }.buttonStyle(MarketNavigationButtonStyle(tint: accent)).accessibilityLabel("下一个合约")
        }
        .foregroundStyle(.white.opacity(0.85))
        .onAppear { interaction.receive(priceSample, reducedMotion: reduceMotion) }
        .onChange(of: priceSample) { sample in interaction.receive(sample, reducedMotion: reduceMotion) }
        .onDisappear { interaction.resetFeedback() }
        .alert("无法打开 TradingView", isPresented: Binding(
            get: { interaction.notice != nil },
            set: { if !$0 { interaction.notice = nil } }
        )) {
            Button("好") { interaction.notice = nil }
        } message: { Text(interaction.notice ?? "请重试") }
        .contextMenu {
            Text("币安 USDT 永续 · \(store.connection.label)")
            if store.connection == .limited {
                Text("暂停至 \(store.nextConnectionAt.formatted(date: .omitted, time: .standard))")
            }
            Button("重新连接行情") { store.retry() }
        }
    }
    private var details: String {
        if let notice = interaction.notice { return notice }
        let update = store.quote.map { "更新于 " + $0.time.formatted(date: .omitted, time: .standard) } ?? "等待报价"
        let state = store.connection == .limited ? "限流暂停至 \(store.nextConnectionAt.formatted(date: .omitted, time: .standard))" : store.connection.label
        return "\(store.asset.symbol) · 币安 USDT 永续 · \(state)\n最新成交价，滚动 24 小时涨跌幅；\(update)\n点击打开 Mac 版 TradingView"
    }
    private func openTradingView() {
        ClockClick.perform {
            Task { @MainActor in
                interaction.notice = await TradingViewLauncher.open()
            }
        }
    }

}

private struct MarketNavigationButtonStyle: ButtonStyle {
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(tint.opacity(configuration.isPressed ? 1 : 0.7))
            .background(Circle().fill(tint.opacity(configuration.isPressed ? 0.18 : 0.06)))
    }
}

struct MarketSettingsView: View {
    @ObservedObject var store: MarketStore
    let palette: ThemePalette
    var detail: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("显示合约行情").font(detail == nil ? .system(size: 12) : SettingsMetrics.body).foregroundStyle(detail == nil ? palette.ink.opacity(0.85) : palette.ink)
                    if let detail { Text(detail).font(SettingsMetrics.caption).foregroundStyle(palette.muted) }
                }
                Spacer(minLength: 8)
                Toggle("显示合约行情", isOn: $store.enabled).labelsHidden().fixedSize()
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
