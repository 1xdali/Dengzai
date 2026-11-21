import SwiftUI

struct CompanionMarketSettings: View {
    let palette: ThemePalette
    @ObservedObject var store: MarketStore
    @ObservedObject var preferences = NotchPreferences.shared
    @State private var choosing = false

    var body: some View {
        SettingsSection(title: "行情数据", footer: "币安 USDT 永续合约 · 陪伴显示一个交易对", palette: palette) {
            SettingsRow(title: "交易对") {
                // The current pair is the control itself, like the menu pickers on other pages.
                Button { choosing = true } label: {
                    HStack(spacing: 6) {
                        ContractLabel(asset: preferences.marketAsset, artwork: store.artworks[preferences.marketAsset])
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(SettingsMetrics.muted)
                    }
                }
                .buttonStyle(SettingsActionStyle(horizontalPadding: 10))
                .accessibilityLabel("交易对 \(preferences.marketAsset.symbol)，更换")
            }
        }
        .sheet(isPresented: $choosing) {
            MarketContractPicker(store: store, excluding: [preferences.marketAsset]) { preferences.marketAsset = $0 }
        }
    }
}

struct ClockContractSettings: View {
    @ObservedObject var store: MarketStore
    @State private var choosing = false

    var body: some View {
        SettingsToggleRow(title: "显示合约行情", detail: "点击行情可打开 TradingView", value: $store.enabled)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("轮播交易对")
                Spacer()
                Button("添加…") { choosing = true }.buttonStyle(SettingsActionStyle())
                    .disabled(store.clockAssets.count >= MarketStore.maxClockAssets)
            }
            ContractCapsuleLayout {
                ForEach(store.clockAssets) { asset in
                    HStack(spacing: 2) {
                        ContractLabel(asset: asset, artwork: store.artworks[asset])
                        if store.clockAssets.count > 1 {
                            Button {
                                store.setClockAssets(store.clockAssets.filter { $0 != asset })
                            } label: {
                                Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(SettingsMetrics.muted)
                                    .frame(width: 24, height: 28).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel("移除 " + asset.symbol)
                        }
                    }
                    .padding(.leading, 8).padding(.trailing, store.clockAssets.count > 1 ? 3 : 8)
                    .frame(minHeight: 28)
                    .background(.white, in: Capsule())
                }
            }
            Text("最多 \(MarketStore.maxClockAssets) 个，按添加顺序轮播。")
                .font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
        }.padding(.vertical, 6)
            .sheet(isPresented: $choosing) {
                MarketContractPicker(store: store, excluding: Set(store.clockAssets)) { store.setClockAssets(store.clockAssets + [$0]) }
            }
    }
}

/// Keep the user's display order while wrapping whole capsules at the settings edge.
private struct ContractCapsuleLayout: Layout {
    private let gap: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrangement(width: proposal.width ?? .infinity, subviews: subviews).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let layout = arrangement(width: bounds.width, subviews: subviews)
        for (view, frame) in zip(subviews, layout.frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading,
                       proposal: ProposedViewSize(frame.size))
        }
    }
    private func arrangement(width: CGFloat, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { x = 0; y += row + gap; row = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            widest = max(widest, x + size.width)
            row = max(row, size.height)
            x += size.width + gap
        }
        return (CGSize(width: widest, height: y + row), frames)
    }
}

private struct ContractLabel: View {
    let asset: MarketAsset
    var artwork: CGImage? = nil
    var body: some View {
        HStack(spacing: 6) {
            if artwork != nil || NotchPixelAssetIcon.hasArtwork(for: asset) {
                NotchPixelAssetIcon(asset: asset, size: 15, artwork: artwork)
            }
            Text(asset.symbol).lineLimit(1)
        }
    }
}

/// Only the five ready-made pixel marks appear before selection.
private struct PickerRow: View {
    let asset: MarketAsset
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if MarketAsset.catalogShortcuts.contains(asset) {
                    NotchPixelAssetIcon(asset: asset, size: 18).frame(width: 20, height: 20)
                } else {
                    Color.clear.frame(width: 20, height: 20).accessibilityHidden(true)
                }
                HStack(spacing: 0) {
                    Text(asset.rawValue).font(.system(size: 14, weight: .semibold))
                    Text(" / USDT").font(.system(size: 12)).foregroundStyle(SettingsMetrics.muted)
                }.lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 9).frame(height: 38)
            .background(hovering ? SettingsMetrics.selection : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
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

    private static let popular = MarketAsset.catalogShortcuts + ["BNB", "XRP", "DOGE", "NVDA", "QQQ"]
        .compactMap(MarketAsset.init(rawValue:))
    private static let searchAliases = ["英伟达": "NVDA", "纳斯达克100": "QQQ", "纳指100": "QQQ"]

    private var search: String {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            .replacingOccurrences(of: "/", with: "").replacingOccurrences(of: "-", with: "")
        return Self.searchAliases[normalized] ?? normalized
    }
    private var manualContract: MarketAsset? {
        guard !hasCatalog, !isLoading, let asset = MarketAsset(symbol: search),
              !excluding.contains(asset), !contracts.contains(asset) else { return nil }
        return asset
    }
    private var matching: [MarketAsset] {
        let available = contracts.filter { !excluding.contains($0) }
        let term = search
        if term.isEmpty {
            let symbols = Set(available)
            return Self.popular.filter(symbols.contains)
        }
        var exact: [MarketAsset] = [], partial: [MarketAsset] = []
        for asset in available {
            if asset.rawValue == term || asset.symbol == term { exact.append(asset) }
            else if asset.symbol.contains(term) { partial.append(asset) }
        }
        return exact + partial
    }

    var body: some View {
        let results = matching
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("选择交易对").font(.system(size: 17, weight: .semibold))
                    Text("币安 · USDT 永续合约").font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                }
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(SettingsActionStyle())
            }
            searchField(results)
            VStack(alignment: .leading, spacing: 6) {
                if let status {
                    HStack {
                        Text(status).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                        Spacer()
                        if networkAllowed { Button("重试") { attempt += 1 }.buttonStyle(SettingsActionStyle()) }
                    }
                } else if !isLoading {
                    Text(search.isEmpty ? "热门交易对" : "\(results.count) 个匹配结果")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(SettingsMetrics.muted).padding(.leading, 4)
                }
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(results) { asset in PickerRow(asset: asset) { choose(asset) } }
                        if let manualContract {
                            Button("使用 \(manualContract.symbol)") { choose(manualContract) }
                                .buttonStyle(SettingsActionStyle()).padding(.vertical, 16)
                        } else if results.isEmpty && !isLoading {
                            Text(hasCatalog ? "没有匹配的交易对" : "输入完整交易对，例如 SOLUSDT")
                                .font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                                .frame(maxWidth: .infinity).padding(.vertical, 28)
                        }
                    }.padding(5)
                }
                .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SettingsMetrics.divider))
            }
        }.padding(20).frame(width: 400, height: 400)
            .font(SettingsMetrics.body).foregroundStyle(SettingsMetrics.ink)
            .background(SettingsMetrics.page).preferredColorScheme(.light)
            .onAppear { focused = true }
            .onReceive(store.$networkAllowed.removeDuplicates()) { networkAllowed = $0 }
            .task(id: "\(attempt)-\(networkAllowed)") { await load() }
    }

    private func searchField(_ results: [MarketAsset]) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 13, weight: .medium))
                .foregroundStyle(SettingsMetrics.muted).accessibilityHidden(true)
            TextField("搜索，例如 SOL、QQQ 或英伟达", text: $query).textFieldStyle(.plain).focused($focused)
                .onSubmit {
                    if !search.isEmpty, results.count == 1, let asset = results.first { choose(asset) }
                    else if let manualContract { choose(manualContract) }
                }
            if isLoading { ProgressView().controlSize(.small).accessibilityLabel("正在加载币安交易对") }
            else if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                    .buttonStyle(.plain).accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 11).frame(height: 34)
        .background(.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(focused ? Color.accentColor.opacity(0.55) : SettingsMetrics.divider, lineWidth: focused ? 1.5 : 1))
    }
    private func choose(_ asset: MarketAsset) {
        select(asset)
        dismiss()
    }
    @MainActor private func load() async {
        guard store.networkAllowed else {
            contracts = MarketAsset.catalogShortcuts
            hasCatalog = false
            status = "合约行情联网已关闭。"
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
            status = "币安目录暂不可用；可选常用交易对或输入完整符号。"
        }
        isLoading = false
    }
}
