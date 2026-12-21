import AppKit
import SwiftUI

struct NetworkPrivacySettingsView: View {
    let palette: ThemePalette
    let clearLocalData: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedBoundary: ServiceBoundaryFilter = .all
    @State private var storageText = "…"
    @State private var fileCount: Int?
    @State private var copiedPath = false
    @State private var copyResetTask: Task<Void, Never>?

    private enum ServiceBoundaryFilter: String, CaseIterable, Identifiable {
        case all, network, local
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return L("全部")
            case .network: return L("按需联网")
            case .local: return L("仅本机")
            }
        }
    }

    private struct BoundaryServiceItem: Identifiable {
        enum Kind { case network, local }
        enum Icon { case binance, weather, note(NoteService), appleMusic, spotify, tweetCard, system(String, UInt) }
        let id, title, detail: String
        let kind: Kind
        let icon: Icon
        var endpoint: String?
    }

    private static let boundaryServices: [BoundaryServiceItem] = [
        .init(id: "market", title: "币安 · 合约行情", detail: "获取交易对、报价和图标", kind: .network, icon: .binance),
        .init(id: "weather", title: "Open-Meteo · 天气", detail: "按城市名搜索，按坐标查询天气", kind: .network, icon: .weather),
        .init(id: "notion", title: "Notion", detail: "发送笔记与链接", kind: .network, icon: .note(.notion), endpoint: "HTTPS · api.notion.com"),
        .init(id: "flomo", title: "flomo", detail: "发送笔记正文", kind: .network, icon: .note(.flomo), endpoint: "HTTPS POST · flomoapp.com"),
        .init(id: "spotify", title: "Spotify", detail: "控制播放，获取专辑封面", kind: .network, icon: .spotify, endpoint: "JXA · HTTPS · i.scdn.co"),
        .init(id: "netease-music", title: "网易云音乐", detail: "控制播放，获取专辑封面", kind: .network, icon: .system("music.note", 0xE60026), endpoint: "辅助功能 · HTTPS · music.126.net"),
        .init(id: "tweet", title: "推文卡片", detail: "按推文链接获取正文与图片", kind: .network, icon: .tweetCard, endpoint: "HTTPS GET · api.fxtwitter.com / twimg.com"),
        .init(id: "stock", title: "股市与指数", detail: "从 Yahoo Finance 获取报价", kind: .network, icon: .system("chart.line.uptrend.xyaxis", 0x16805B), endpoint: "HTTPS GET · query1.finance.yahoo.com"),
        .init(id: "fx", title: "实时汇率", detail: "从 Frankfurter 获取汇率", kind: .network, icon: .system("dollarsign.arrow.circlepath", 0x2563EB), endpoint: "HTTPS GET · api.frankfurter.dev"),
        .init(id: "apple-notes", title: "Apple 备忘录", detail: "AppleScript · 写入备忘录", kind: .local, icon: .note(.appleNotes)),
        .init(id: "obsidian", title: "Obsidian", detail: "写入本地 Markdown", kind: .local, icon: .note(.obsidian)),
        .init(id: "card-toaster", title: "吐卡机", detail: "写入本地卡包 · 不联网", kind: .local, icon: .note(.cardToaster)),
        .init(id: "apple-music", title: "Apple Music", detail: "AppleScript / JXA · 本机控制", kind: .local, icon: .appleMusic)
    ]

    private var isDark: Bool { colorScheme == .dark }
    private var emerald: Color { SettingsMetrics.adaptive(0x16805B, 0x4AD4A2) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            privacyOverviewHeroCard
            serviceBoundariesCard
            localDataVaultCard
        }
        .tint(palette.accent)
        .onAppear { refreshStorageMetrics() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refreshStorageMetrics() }
        .onDisappear { copyResetTask?.cancel(); copyResetTask = nil }
    }

    private var privacyOverviewHeroCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "lock.shield.fill")
                .resizable()
                .fontWeight(.medium)
                .frame(width: 26, height: 31)
                .frame(width: 32, height: 37)
                .foregroundStyle(emerald.gradient)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("本地优先 · 零遥测")).font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(SettingsMetrics.ink)
                Text(L("草稿与凭据保存在这台 Mac 上。灯仔不收集使用统计。"))
                    .font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(LinearGradient(colors: [emerald.opacity(0.10), .clear], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .privacyCardSurface(radius: 14)
    }

    private var serviceBoundariesCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L("外部交互与数据边界")).font(SettingsMetrics.sectionTitle).foregroundStyle(SettingsMetrics.ink)
                Spacer()
                SettingsSegmentedControl(options: ServiceBoundaryFilter.allCases, selection: $selectedBoundary) { $0.title }
            }
            if selectedBoundary != .local { serviceGroup(.network) }
            if selectedBoundary == .all { Rectangle().fill(SettingsMetrics.divider).frame(height: 1) }
            if selectedBoundary != .network { serviceGroup(.local) }
        }
        .padding(18).privacyCardSurface(radius: 14)
    }

    private func serviceGroup(_ kind: BoundaryServiceItem.Kind) -> some View {
        let network = kind == .network
        let items = Self.boundaryServices.filter { $0.kind == kind }
        return VStack(alignment: .leading, spacing: 13) {
            if selectedBoundary == .all {
                Label(network ? ServiceBoundaryFilter.network.title : ServiceBoundaryFilter.local.title,
                      systemImage: network ? "globe" : "desktopcomputer")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(network ? SettingsMetrics.adaptive(0x2563EB, 0x82B4FF) : emerald)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 22), GridItem(.flexible())], spacing: 16) {
                ForEach(items) { item in
                    HStack(spacing: 10) {
                        serviceIconBadge(item.icon)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(L(item.title)).font(.system(size: 13, weight: .semibold)).foregroundStyle(SettingsMetrics.ink)
                                switch item.icon {
                                case .binance: SourceButton(title: L("币安数据来源")) { marketSources }
                                case .weather: SourceButton(title: L("天气数据来源")) { weatherSources }
                                default:
                                    if let endpoint = item.endpoint {
                                        SourceButton(title: L(item.title) + " · " + L("数据来源")) {
                                            Text(endpoint).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                                        }
                                    }
                                }
                            }
                            Text(L(item.detail)).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if network {
                Text(L("天气与行情会定期刷新。联网服务可看到你的 IP 地址。"))
                    .font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private struct SourceButton<Content: View>: View {
        let title: String
        @ViewBuilder let content: () -> Content
        @State private var presented = false

        var body: some View {
            Button { presented = true } label: {
                Image(systemName: "info.circle").font(.system(size: 12)).foregroundStyle(SettingsMetrics.muted)
                    .frame(width: 18, height: 18).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(title).accessibilityLabel(title)
            .popover(isPresented: $presented) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(title).font(SettingsMetrics.sectionTitle)
                    content()
                }.padding(16)
            }
        }
    }

    @ViewBuilder private var marketSources: some View {
        PrivacySourceLine(title: L("报价"), endpoints: [
            .init(host: BinanceMarketData.streamEndpoint.host ?? "", transport: "WebSocket"),
            .init(host: BinanceMarketData.tickerEndpoint.host ?? "", transport: "HTTPS")
        ])
        PrivacySourceLine(title: L("目录"), endpoints: [.init(host: BinanceMarketData.catalogEndpoint.host ?? "", transport: "HTTPS")])
        PrivacySourceLine(title: L("图标"), endpoints: [
            .init(host: BinanceMarketArtwork.host, transport: "HTTPS"),
            .init(host: TradingViewMarketArtwork.searchHost, transport: "HTTPS"),
            .init(host: TradingViewMarketArtwork.logoHost, transport: "HTTPS")
        ])
    }

    @ViewBuilder private var weatherSources: some View {
        PrivacySourceLine(title: L("城市"), endpoints: [.init(host: OpenMeteoWeather.geocodingHost, transport: "HTTPS")])
        PrivacySourceLine(title: L("天气"), endpoints: [.init(host: OpenMeteoWeather.forecastHost, transport: "HTTPS")])
    }

    @ViewBuilder
    private func serviceIconBadge(_ icon: BoundaryServiceItem.Icon) -> some View {
        Group {
            switch icon {
            case .binance: BinanceMark().fill(Color(hex: 0xD99A00)).frame(width: 21, height: 21)
            case .weather: Image(systemName: "cloud.sun.fill")
                    .symbolRenderingMode(.palette).foregroundStyle(Color.blue, Color.orange)
                    .font(.system(size: 18))
            case .note(let service): NoteServiceIcon(service: service, size: 24)
            case .appleMusic: Image(nsImage: Self.musicIcon).resizable().scaledToFit().frame(width: 24, height: 24)
            case .spotify: SpotifyMark().frame(width: 22, height: 22)
            case .tweetCard:
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(SettingsMetrics.ink)
                    XBrandMark().fill(SettingsMetrics.card, style: FillStyle(eoFill: true)).frame(width: 13, height: 13)
                }.frame(width: 22, height: 22)
            case .system(let symbol, let hex):
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: hex).opacity(isDark ? 0.22 : 0.12))
                    Image(systemName: symbol).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Color(hex: hex))
                }.frame(width: 22, height: 22)
            }
        }
        .frame(width: 24, height: 24).accessibilityHidden(true)
    }

    // MARK: - Local data

    private var localDataVaultCard: some View {
        let rootURL = DengzaiData.current.root
        let rootPath = rootURL.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                tintedIconBox(size: 36, radius: 10, tint: emerald) {
                    Image(systemName: "internaldrive.fill").font(.system(size: 16, weight: .medium)).foregroundStyle(emerald)
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(L("本机数据")).font(SettingsMetrics.sectionTitle).foregroundStyle(SettingsMetrics.ink)
                        Text(storageText).font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(emerald).padding(.horizontal, 7).padding(.vertical, 2)
                            .background(emerald.opacity(isDark ? 0.16 : 0.095), in: Capsule())
                    }
                    if let fileCount {
                        Text(LF("%d 个文件", fileCount)).font(.system(size: 11.5)).foregroundStyle(SettingsMetrics.muted).monospacedDigit()
                    }
                }
                Spacer(minLength: 10)
                HStack(spacing: 8) {
                    Button(L("在 Finder 中查看")) { NSWorkspace.shared.open(rootURL) }.buttonStyle(SettingsActionStyle())
                    Button(L("清空数据"), action: clearLocalData).buttonStyle(SettingsActionStyle(role: .destructive))
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "folder").font(.system(size: 11, weight: .medium)).foregroundStyle(SettingsMetrics.muted)
                Text(rootPath).font(.system(size: 11, design: .monospaced)).foregroundStyle(SettingsMetrics.muted).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 6)
                Button { copyRootPath(rootURL.path) } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: copiedPath ? "checkmark" : "doc.on.doc").font(.system(size: 9.5, weight: .semibold))
                        Text(copiedPath ? L("已复制") : L("复制路径")).font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(copiedPath ? emerald : SettingsMetrics.muted)
                    .padding(.horizontal, 8).frame(height: 21)
                    .background(SettingsMetrics.card, in: Capsule())
                    .overlay(Capsule().strokeBorder(SettingsMetrics.border, lineWidth: 0.5))
                }
                .buttonStyle(.plain).help(L("复制路径")).accessibilityLabel(L("复制路径"))
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(SettingsMetrics.raised.opacity(isDark ? 0.65 : 0.60), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(SettingsMetrics.border, lineWidth: 0.5))
        }
        .padding(18).privacyCardSurface(radius: 14)
    }

    private func tintedIconBox<Icon: View>(size: CGFloat, radius: CGFloat, tint: Color, @ViewBuilder icon: () -> Icon) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(tint.opacity(isDark ? 0.18 : 0.11))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(tint.opacity(isDark ? 0.30 : 0.18), lineWidth: 0.65))
            icon()
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }

    private func copyRootPath(_ path: String) {
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(path, forType: .string)
        copiedPath = true; copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { copiedPath = false }
        }
    }

    private func refreshStorageMetrics() {
        let root = DengzaiData.current.root
        Task.detached(priority: .utility) {
            let stats = Self.directoryStats(at: root)
            let formatted = ByteCountFormatter.string(fromByteCount: stats.bytes, countStyle: .file)
            await MainActor.run { storageText = formatted; fileCount = stats.files }
        }
    }

    nonisolated private static func directoryStats(at url: URL) -> (bytes: Int64, files: Int) {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey], options: [.skipsHiddenFiles]) else { return (0, 0) }
        var bytes: Int64 = 0, files = 0
        for case let f as URL in e {
            guard let v = try? f.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]), v.isRegularFile == true, let s = v.fileSize else { continue }
            bytes += Int64(s); files += 1
        }
        return (bytes, files)
    }

    private static let musicIcon = NSWorkspace.shared.icon(forFile: "/System/Applications/Music.app")
}

private extension View {
    func privacyCardSurface(radius: CGFloat) -> some View {
        background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(SettingsMetrics.border, lineWidth: 0.65))
    }
}

// MARK: - Brand Marks

struct BinanceMark: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            let pieces = [
                [(5, 8), (12, 1), (19, 8), (16, 11), (12, 7), (8, 11)],
                [(5, 16), (8, 13), (12, 17), (16, 13), (19, 16), (12, 23)],
                [(9, 12), (12, 9), (15, 12), (12, 15)],
                [(0, 12), (3, 9), (6, 12), (3, 15)],
                [(18, 12), (21, 9), (24, 12), (21, 15)]
            ]
            for piece in pieces {
                path.addLines(piece.map { CGPoint(x: rect.minX + CGFloat($0.0) * rect.width / 24, y: rect.minY + CGFloat($0.1) * rect.height / 24) })
                path.closeSubpath()
            }
        }
    }
}

private struct SpotifyMark: View {
    var body: some View {
        Circle().fill(Color(hex: 0x1ED760)).overlay {
            Canvas { ctx, size in
                let sx = size.width / 24, sy = size.height / 24
                func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * sx, y: y * sy) }
                for (s, c1, c2, e, w) in [
                    (pt(5.6, 9.6), pt(10.5, 8.0), pt(15.7, 8.4), pt(18.8, 10.3), 2.15 * sx),
                    (pt(6.7, 13.0), pt(10.7, 11.7), pt(15.0, 12.1), pt(17.6, 13.6), 1.75 * sx),
                    (pt(7.7, 16.1), pt(10.9, 15.2), pt(14.2, 15.5), pt(16.3, 16.8), 1.45 * sx)
                ] {
                    ctx.stroke(Path { p in p.move(to: s); p.addCurve(to: e, control1: c1, control2: c2) },
                               with: .color(Color(hex: 0x121212)), style: StrokeStyle(lineWidth: w, lineCap: .round))
                }
            }
        }
        .drawingGroup()
    }
}

// MARK: - Data sources

private struct PrivacyEndpoint: Identifiable {
    let host: String
    let transport: String?
    var id: String { "\(host)-\(transport ?? "")" }
}

private struct PrivacySourceLine: View {
    let title: String
    let endpoints: [PrivacyEndpoint]

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(SettingsMetrics.muted).frame(minWidth: 36, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(endpoints) { endpoint in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(endpoint.host).font(.system(size: 11, design: .monospaced)).foregroundStyle(SettingsMetrics.ink).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        if let transport = endpoint.transport {
                            Text(transport).font(.system(size: 9.5, weight: .semibold, design: .monospaced)).foregroundStyle(SettingsMetrics.muted)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(SettingsMetrics.border, lineWidth: 0.5))
                        }
                    }
                }
            }
        }
    }
}
