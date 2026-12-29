import SwiftUI
struct CompanionMarketRow: View {
    let store: MarketStore
    @ObservedObject var preferences = NotchPreferences.shared
    @State private var choosing = false
    @State private var artwork: CGImage?

    var body: some View {
        SettingsRow(title: "行情交易对", detail: "币安 USDT 永续合约") {
            Button { choosing = true } label: {
                HStack(spacing: 6) {
                    ContractLabel(asset: preferences.marketAsset, artwork: artwork)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(SettingsMetrics.muted)
                }
            }
            .buttonStyle(SettingsActionStyle(horizontalPadding: 10))
            .accessibilityLabel(LF("交易对 %@，更换", preferences.marketAsset.symbol))
        }
        .onReceive(store.$artworks.combineLatest(preferences.$marketAsset).map { $0[$1] }.removeDuplicates()) { artwork = $0 }
        .sheet(isPresented: $choosing) {
            MarketContractPicker(store: store, excluding: [preferences.marketAsset]) { preferences.marketAsset = $0 }
        }
    }
}

struct ClockContractSettings: View {
    @ObservedObject var store: MarketStore
    @State private var choosing = false
    var body: some View {
        SettingsToggleRow(title: "显示合约行情", detail: "在桌面时钟顶部轮播展示", value: $store.enabled)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("轮播交易对"))
                    Text(LF("最多 %d 个，按添加顺序轮播。", MarketStore.maxClockAssets))
                        .font(SettingsMetrics.caption)
                        .foregroundStyle(SettingsMetrics.muted)
                }
                Spacer()
                Button(L("添加…")) { choosing = true }
                    .buttonStyle(SettingsActionStyle())
                    .disabled(!store.enabled || store.clockAssets.count >= MarketStore.maxClockAssets)
            }
            ContractCapsuleLayout {
                ForEach(store.clockAssets) { asset in
                    HStack(spacing: 2) {
                        ContractLabel(asset: asset, artwork: store.artworks[asset])
                        if store.clockAssets.count > 1 {
                            Button {
                                store.setClockAssets(store.clockAssets.filter { $0 != asset })
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(SettingsMetrics.muted)
                                    .frame(width: 24, height: 28)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(LF("移除 %@", asset.symbol))
                        }
                    }
                    .padding(.leading, 9)
                    .padding(.trailing, store.clockAssets.count > 1 ? 3 : 9)
                    .frame(minHeight: 28)
                    .background(.white, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.black.opacity(0.06), lineWidth: 0.6))
                }
            }
        }
        .padding(.vertical, 4)
        .disabled(!store.enabled)
        .opacity(store.enabled ? 1 : 0.45)
        .sheet(isPresented: $choosing) {
            MarketContractPicker(store: store, excluding: Set(store.clockAssets)) {
                store.setClockAssets(store.clockAssets + [$0])
            }
        }
    }
}
private struct ContractCapsuleLayout: Layout { private let gap: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { arrangement(width: proposal.width ?? .infinity, subviews: subviews).size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { let layout = arrangement(width: bounds.width, subviews: subviews)
        for (view, frame) in zip(subviews, layout.frames) { view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading, proposal: ProposedViewSize(frame.size)) } }
    private func arrangement(width: CGFloat, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) { var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews { let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { x = 0; y += row + gap; row = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            widest = max(widest, x + size.width)
            row = max(row, size.height)
            x += size.width + gap }
        return (CGSize(width: widest, height: y + row), frames) } }
private struct ContractLabel: View {
    let asset: MarketAsset
    var artwork: CGImage? = nil

    var body: some View {
        HStack(spacing: 6) {
            MarketAssetIcon(asset: asset, size: 16, artwork: artwork)
            Text(asset.symbol).lineLimit(1)
        }
    }
}

private struct PickerRow: View {
    static let height: CGFloat = 36

    private static let friendlyNames: [String: String] = [
        "BTC": "Bitcoin",
        "ETH": "Ethereum",
        "SOL": "Solana",
        "HYPE": "Hyperliquid",
        "XAU": "黄金",
        "BNB": "BNB Chain",
        "XRP": "Ripple",
        "DOGE": "Dogecoin",
        "NVDA": "英伟达",
        "QQQ": "纳指 100",
        "ADA": "Cardano",
        "LINK": "Chainlink",
        "DOT": "Polkadot",
        "LTC": "Litecoin"
    ]

    let asset: MarketAsset
    let artwork: CGImage?
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    private var active: Bool { hovering || selected }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                MarketAssetIcon(asset: asset, size: 20, artwork: artwork)

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(asset.rawValue)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SettingsMetrics.ink)
                        .lineLimit(1)

                    if let subtitle = Self.friendlyNames[asset.rawValue] {
                        Text(subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(SettingsMetrics.muted)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                Text(asset.symbol)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(SettingsMetrics.muted.opacity(active ? 0.9 : 0.65))
                    .lineLimit(1)

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(SettingsMetrics.muted.opacity(0.85))
                    .opacity(active ? 1 : 0)
                    .frame(width: 8)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .frame(height: Self.height)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(active ? SettingsMetrics.raised : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: active)
        .accessibilityLabel(asset.symbol)
    }
}

struct MarketContractPicker: View {
    let store: MarketStore
    let excluding: Set<MarketAsset>
    let select: (MarketAsset) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var query = ""
    @State private var contracts = MarketAsset.catalogShortcuts
    @State private var isLoading = false
    @State private var hasCatalog = false
    @State private var status: String?
    @State private var attempt = 0
    @State private var networkAllowed = true
    @State private var selectedIndex: Int?
    @State private var closeHover = false

    private static let popular = MarketAsset.catalogShortcuts + ["BNB", "XRP", "DOGE", "NVDA", "QQQ"].compactMap(MarketAsset.init(rawValue:))
    private static let searchAliases = ["英伟达": "NVDA", "纳斯达克100": "QQQ", "纳指100": "QQQ", "黄金": "XAU"]

    private var search: String {
        let normalized = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .replacingOccurrences(of: "/", with: "")
            .replacingOccurrences(of: "-", with: "")
        return Self.searchAliases[normalized] ?? normalized
    }

    private var manualContract: MarketAsset? {
        guard !hasCatalog, !isLoading,
              let asset = MarketAsset(symbol: search),
              !excluding.contains(asset),
              !contracts.contains(asset) else { return nil }
        return asset
    }

    private var matching: [MarketAsset] {
        let available = contracts.filter { !excluding.contains($0) }
        let term = search
        if term.isEmpty {
            let symbols = Set(available)
            return Self.popular.filter(symbols.contains)
        }
        var exact: [MarketAsset] = []
        var partial: [MarketAsset] = []
        for asset in available {
            if asset.rawValue == term || asset.symbol == term {
                exact.append(asset)
            } else if asset.symbol.contains(term) {
                partial.append(asset)
            }
        }
        return exact + partial
    }

    var body: some View {
        let results = matching
        VStack(alignment: .leading, spacing: 12) {
            header
            searchField(results)
            VStack(alignment: .leading, spacing: 0) {
                if let status {
                    HStack(spacing: 8) {
                        Text(status)
                            .font(SettingsMetrics.caption)
                            .foregroundStyle(SettingsMetrics.muted)
                        Spacer()
                        if networkAllowed {
                            Button(L("重试")) { attempt += 1 }.buttonStyle(SettingsActionStyle())
                        } else {
                            Button(L("恢复行情联网")) { store.networkAllowed = true }.buttonStyle(SettingsActionStyle())
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                } else if !isLoading {
                    HStack(spacing: 5) {
                        Image(systemName: search.isEmpty ? "chart.line.uptrend.xyaxis" : "line.3.horizontal.decrease")
                            .font(.system(size: 10.5, weight: .medium))
                            .accessibilityHidden(true)
                        Text(search.isEmpty ? L("热门交易对") : LF("%d 个匹配结果", results.count))
                        Spacer()
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(SettingsMetrics.muted)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                }

                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, asset in
                                PickerRow(
                                    asset: asset,
                                    artwork: store.artworks[asset],
                                    selected: selectedIndex == index
                                ) {
                                    choose(asset)
                                }
                                .id(asset.id)
                            }
                            if let manualContract {
                                Button(LF("使用 %@", manualContract.symbol)) { choose(manualContract) }
                                    .buttonStyle(SettingsActionStyle())
                                    .padding(.vertical, 16)
                            } else if results.isEmpty && !isLoading {
                                Text(hasCatalog ? L("没有匹配的交易对") : L("输入完整交易对，例如 SOLUSDT"))
                                    .font(SettingsMetrics.caption)
                                    .foregroundStyle(SettingsMetrics.muted)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 32)
                            }
                        }
                        .padding(6)
                    }
                    .onChange(of: selectedIndex) { next in
                        guard let next, results.indices.contains(next) else { return }
                        withAnimation(.easeOut(duration: 0.12)) {
                            proxy.scrollTo(results[next].id, anchor: .center)
                        }
                    }
                }
                .background(alignment: .top) {
                    if !isLoading {
                        Rectangle()
                            .fill(SettingsMetrics.divider)
                            .frame(height: 0.5)
                            .padding(.horizontal, 12)
                    }
                }
            }
            .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SettingsMetrics.border, lineWidth: 0.8))
        }
        .padding(16)
        .frame(width: 344, height: 400)
        .font(SettingsMetrics.body)
        .foregroundStyle(SettingsMetrics.ink)
        .background(SettingsMetrics.page)
        .onAppear { focused = true }
        .onChange(of: query) { _ in selectedIndex = nil }
        .modifier(PickerArrowNavigation(count: results.count, selectedIndex: $selectedIndex))
        .onReceive(store.$networkAllowed.removeDuplicates()) { networkAllowed = $0 }
        .task(id: "\(attempt)-\(networkAllowed)") { await load() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            BinanceMark()
                .fill(Color(hex: 0x9E6C03))
                .frame(width: 16, height: 16)
                .frame(width: 32, height: 32)
                .background(Color(hex: 0xFFF1D3), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color(hex: 0x9E6C03).opacity(0.12), lineWidth: 0.6))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("选择交易对"))
                    .font(.system(size: 14.5, weight: .semibold))
                Text(L("币安 · USDT 永续合约"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsMetrics.muted)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(closeHover ? SettingsMetrics.ink : SettingsMetrics.muted)
                    .frame(width: 26, height: 26)
                    .background(closeHover ? SettingsMetrics.raised : SettingsMetrics.card.opacity(0.85), in: Circle())
                    .overlay(Circle().strokeBorder(SettingsMetrics.border, lineWidth: 0.6))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { closeHover = $0 }
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel(L("取消"))
            .help(L("取消"))
        }
    }

    private func searchField(_ results: [MarketAsset]) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(focused ? SettingsMetrics.accent : SettingsMetrics.muted)
                .accessibilityHidden(true)
            TextField(L("搜索 SOL、QQQ 或英伟达"), text: $query)
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit {
                    if let idx = selectedIndex, results.indices.contains(idx) {
                        choose(results[idx])
                    } else if !search.isEmpty, results.count == 1, let asset = results.first {
                        choose(asset)
                    } else if let manualContract {
                        choose(manualContract)
                    }
                }
            if isLoading {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel(L("正在加载币安交易对"))
            } else if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("清除搜索"))
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(focused ? SettingsMetrics.accent.opacity(0.55) : SettingsMetrics.border, lineWidth: focused ? 1.2 : 0.8)
        )
    }

    private func choose(_ asset: MarketAsset) {
        select(asset)
        dismiss()
    }

    @MainActor private func load() async {
        guard store.networkAllowed else {
            contracts = MarketAsset.catalogShortcuts
            hasCatalog = false
            status = L("合约行情联网已关闭。")
            isLoading = false
            return
        }
        isLoading = true
        status = nil
        do {
            let loaded = try await store.loadContracts()
            guard !Task.isCancelled else { return }
            contracts = loaded
            hasCatalog = true
        } catch {
            guard !Task.isCancelled else { return }
            status = L("币安目录暂不可用；可选常用交易对或输入完整符号。")
        }
        isLoading = false
    }
}

private struct PickerArrowNavigation: ViewModifier {
    let count: Int
    @Binding var selectedIndex: Int?

    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content
                .onKeyPress(.downArrow) {
                    guard count > 0 else { return .ignored }
                    selectedIndex = selectedIndex.map { min($0 + 1, count - 1) } ?? 0
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    guard count > 0 else { return .ignored }
                    if let current = selectedIndex {
                        selectedIndex = current > 0 ? current - 1 : nil
                    }
                    return .handled
                }
        } else {
            content
        }
    }
}
