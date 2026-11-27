import SwiftUI

struct CompanionMarketSettings: View {
    let palette: ThemePalette
    let store: MarketStore
    @ObservedObject var preferences = NotchPreferences.shared
    @State private var choosing = false
    @State private var artwork: CGImage?

    var body: some View {
        SettingsSection(title: "行情数据", footer: "币安 USDT 永续合约 · 陪伴显示一个交易对", palette: palette) {
            SettingsRow(title: "交易对") {
                // The current pair is the control itself, like the menu pickers on other pages.
                Button { choosing = true } label: {
                    HStack(spacing: 6) {
                        ContractLabel(asset: preferences.marketAsset, artwork: artwork)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(SettingsMetrics.muted)
                    }
                }
                .buttonStyle(SettingsActionStyle(horizontalPadding: 10))
                .accessibilityLabel(LF("交易对 %@，更换", preferences.marketAsset.symbol))
            }
        }
        .onReceive(store.$artworks.combineLatest(preferences.$marketAsset)
            .map { $0[$1] }.removeDuplicates()) { artwork = $0 }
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
                Text(L("轮播交易对"))
                Spacer()
                Button(L("添加…")) { choosing = true }.buttonStyle(SettingsActionStyle())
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
                            }.buttonStyle(.plain).accessibilityLabel(LF("移除 %@", asset.symbol))
                        }
                    }
                    .padding(.leading, 8).padding(.trailing, store.clockAssets.count > 1 ? 3 : 8)
                    .frame(minHeight: 28)
                    .background(.white, in: Capsule())
                }
            }
            Text(LF("最多 %d 个，按添加顺序轮播。", MarketStore.maxClockAssets))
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
    static let height: CGFloat = 31
    let asset: MarketAsset
    let alignsMarks: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if MarketAsset.catalogShortcuts.contains(asset) {
                    NotchPixelAssetIcon(asset: asset, size: 15).frame(width: 17, height: 17)
                } else if alignsMarks {
                    Color.clear.frame(width: 17, height: 17).accessibilityHidden(true)
                }
                Text(asset.rawValue).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(SettingsMetrics.muted)
                    .opacity(hovering ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 8).frame(height: Self.height)
            .background(hovering ? SettingsMetrics.selection : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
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
        let alignsMarks = results.contains { MarketAsset.catalogShortcuts.contains($0) }
        VStack(alignment: .leading, spacing: 11) {
            header
            searchField(results)
            VStack(alignment: .leading, spacing: 0) {
                if let status {
                    HStack {
                        Text(status).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                        Spacer()
                        if networkAllowed { Button(L("重试")) { attempt += 1 }.buttonStyle(SettingsActionStyle()) }
                    }.padding(.horizontal, 12).padding(.vertical, 5)
                } else if !isLoading {
                    HStack(spacing: 5) {
                        Image(systemName: search.isEmpty ? "chart.line.uptrend.xyaxis" : "line.3.horizontal.decrease")
                            .accessibilityHidden(true)
                        Text(search.isEmpty ? L("热门交易对") : LF("%d 个匹配结果", results.count))
                    }
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(SettingsMetrics.muted)
                    .padding(.horizontal, 12).frame(height: 27)
                }
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(results) { asset in PickerRow(asset: asset, alignsMarks: alignsMarks) { choose(asset) } }
                        if let manualContract {
                            Button(LF("使用 %@", manualContract.symbol)) { choose(manualContract) }
                                .buttonStyle(SettingsActionStyle()).padding(.vertical, 16)
                        } else if results.isEmpty && !isLoading {
                            Text(hasCatalog ? L("没有匹配的交易对") : L("输入完整交易对，例如 SOLUSDT"))
                                .font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                                .frame(maxWidth: .infinity).padding(.vertical, 28)
                        }
                    }.padding(4)
                }
                .background(alignment: .top) {
                    if !isLoading {
                        Rectangle().fill(SettingsMetrics.divider).frame(height: 0.5).padding(.horizontal, 12)
                    }
                }
            }
            .background(.white, in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(SettingsMetrics.divider))
        }.padding(14).frame(width: 318, height: 337)
            .font(SettingsMetrics.body).foregroundStyle(SettingsMetrics.ink)
            .background(SettingsMetrics.page).preferredColorScheme(.light)
            .onAppear { focused = true }
            .onReceive(store.$networkAllowed.removeDuplicates()) { networkAllowed = $0 }
            .task(id: "\(attempt)-\(networkAllowed)") { await load() }
    }

    private var header: some View {
        HStack(spacing: 9) {
            BinanceMark().fill(Color(hex: 0x9E6C03)).frame(width: 17, height: 17)
                .frame(width: 34, height: 34)
                .background(Color(hex: 0xFFF1D3), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(L("选择交易对")).font(.system(size: 15, weight: .semibold))
                Text(L("币安 · USDT 永续合约")).font(.system(size: 11)).foregroundStyle(SettingsMetrics.muted)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(SettingsMetrics.muted)
                    .frame(width: 26, height: 26)
                    .background(SettingsMetrics.selection, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel(L("取消"))
            .help(L("取消"))
        }
    }

    private func searchField(_ results: [MarketAsset]) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium))
                .foregroundStyle(SettingsMetrics.muted).accessibilityHidden(true)
            TextField(L("搜索 SOL、QQQ 或英伟达"), text: $query).textFieldStyle(.plain).focused($focused)
                .onSubmit {
                    if !search.isEmpty, results.count == 1, let asset = results.first { choose(asset) }
                    else if let manualContract { choose(manualContract) }
                }
            if isLoading { ProgressView().controlSize(.small).accessibilityLabel(L("正在加载币安交易对")) }
            else if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                    .buttonStyle(.plain).accessibilityLabel(L("清除搜索"))
            }
        }
        .padding(.horizontal, 10).frame(height: 33)
        .background(.white, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9)
            .strokeBorder(focused ? Color(hex: 0xC29546).opacity(0.65) : SettingsMetrics.divider))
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
