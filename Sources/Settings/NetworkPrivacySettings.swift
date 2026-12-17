import AppKit
import SwiftUI

struct NetworkPrivacySettingsView: View {
    let market: MarketStore?
    let palette: ThemePalette
    let clearLocalData: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var marketAllowed: Bool = false
    @State private var weatherAllowed: Bool = WeatherStore.shared.networkAllowed
    @State private var selectedBoundary: ServiceBoundaryFilter = .all
    @State private var storageText: String = "…"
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
        enum Icon {
            case note(NoteService)
            case appleMusic
            case spotify
            case tweetCard
        }

        let id: String
        let title: String
        let detail: String
        let kind: Kind
        let icon: Icon
    }

    private static let boundaryServices: [BoundaryServiceItem] = [
        .init(id: "notion", title: "Notion", detail: "HTTPS POST · 笔记与链接", kind: .network, icon: .note(.notion)),
        .init(id: "flomo", title: "flomo", detail: "HTTPS POST · 正文", kind: .network, icon: .note(.flomo)),
        .init(id: "spotify", title: "Spotify", detail: "JXA · 封面来自 i.scdn.co", kind: .network, icon: .spotify),
        .init(id: "tweet", title: "推文卡片", detail: "HTTPS GET · api.fxtwitter.com / twimg.com", kind: .network, icon: .tweetCard),
        .init(id: "apple-notes", title: "Apple 备忘录", detail: "AppleScript · 写入备忘录", kind: .local, icon: .note(.appleNotes)),
        .init(id: "obsidian", title: "Obsidian", detail: "写入本地 Markdown", kind: .local, icon: .note(.obsidian)),
        .init(id: "card-toaster", title: "吐卡机", detail: "写入本地卡包 · 不联网", kind: .local, icon: .note(.cardToaster)),
        .init(id: "apple-music", title: "Apple Music", detail: "AppleScript / JXA · 本机控制", kind: .local, icon: .appleMusic)
    ]

    private var visibleServices: [BoundaryServiceItem] {
        switch selectedBoundary {
        case .all: return Self.boundaryServices
        case .network: return Self.boundaryServices.filter { $0.kind == .network }
        case .local: return Self.boundaryServices.filter { $0.kind == .local }
        }
    }

    private var totalLiveControls: Int { (market != nil ? 1 : 0) + 1 }
    private var enabledLiveControls: Int {
        (market != nil && marketAllowed ? 1 : 0) + (weatherAllowed ? 1 : 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            privacyOverviewHeroCard
            networkControlsCard
            serviceBoundariesCard
            localDataVaultCard
        }
        .tint(palette.accent)
        .onAppear {
            marketAllowed = market?.networkAllowed ?? false
            weatherAllowed = WeatherStore.shared.networkAllowed
            refreshStorageMetrics()
        }
        .onReceive(WeatherStore.shared.$networkAllowed.removeDuplicates()) { weatherAllowed = $0 }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshStorageMetrics()
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
        .background {
            if let market {
                Color.clear
                    .onReceive(market.$networkAllowed.removeDuplicates()) { marketAllowed = $0 }
            }
        }
    }

    // MARK: - 1. Hero Privacy Posture Card

    private var privacyOverviewHeroCard: some View {
        let isDark = colorScheme == .dark
        let emerald = SettingsMetrics.adaptive(0x16805B, 0x4AD4A2)
        let activeColor = enabledLiveControls > 0
            ? SettingsMetrics.adaptive(0x2563EB, 0x60A5FA)
            : emerald
        let statusTitle = enabledLiveControls > 0
            ? LF("联网服务 %d/%d", enabledLiveControls, totalLiveControls)
            : L("仅本地运行")

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    emerald.opacity(isDark ? 0.24 : 0.16),
                                    emerald.opacity(isDark ? 0.10 : 0.06)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(emerald.opacity(isDark ? 0.34 : 0.22), lineWidth: 0.75)
                        )
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(emerald)
                }
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(L("本地优先 · 零遥测"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(SettingsMetrics.ink)
                    Text(L("无数据上报与埋点；仅在你主动开启或触发时连接外部服务"))
                        .font(SettingsMetrics.caption)
                        .foregroundStyle(SettingsMetrics.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 10)

                HStack(spacing: 6) {
                    Circle()
                        .fill(activeColor)
                        .frame(width: 6.5, height: 6.5)
                    Text(statusTitle)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(SettingsMetrics.ink)
                        .monospacedDigit()
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(activeColor.opacity(isDark ? 0.16 : 0.09), in: Capsule())
                .overlay(Capsule().strokeBorder(activeColor.opacity(isDark ? 0.30 : 0.18), lineWidth: 0.65))
                .fixedSize()
            }

            Rectangle()
                .fill(SettingsMetrics.divider)
                .frame(height: 0.5)

            HStack(spacing: 16) {
                principlePill(icon: "eye.slash", title: L("零遥测统计"))
                principlePill(icon: "key.horizontal", title: L("凭据仅存本机"))
                principlePill(icon: "hand.raised", title: L("按需显式联网"))
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(SettingsMetrics.card)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [emerald.opacity(isDark ? 0.11 : 0.065), .clear],
                                startPoint: .topTrailing,
                                endPoint: .bottomLeading
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(SettingsMetrics.border, lineWidth: 0.75)
        )
    }

    private func principlePill(icon: String, title: String) -> some View {
        HStack(spacing: 5.5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(SettingsMetrics.accent)
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(SettingsMetrics.muted)
        }
    }

    // MARK: - 2. Network Controls Card

    private var networkControlsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L("联网控制"))
                    .font(SettingsMetrics.sectionTitle)
                    .foregroundStyle(SettingsMetrics.ink.opacity(0.86))
                Spacer(minLength: 8)
                Text(enabledLiveControls > 0 ? LF("%d 项已开启", enabledLiveControls) : L("全部已关闭"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(SettingsMetrics.muted)
                    .monospacedDigit()
            }
            .padding(.horizontal, Spacing.xxs)

            SettingsDividedStack {
                if let market {
                    MarketNetworkControls(market: market, reduceMotion: reduceMotion)
                }
                WeatherNetworkControls(store: .shared, reduceMotion: reduceMotion)
            }
            .font(SettingsMetrics.body)
            .padding(.horizontal, SettingsMetrics.cardInset)
            .padding(.vertical, Spacing.xxs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)
                    .strokeBorder(SettingsMetrics.border, lineWidth: 0.65)
            )
        }
    }

    // MARK: - 3. External Services & Data Boundaries Grid

    private var serviceBoundariesCard: some View {
        let items = visibleServices
        let rowCount = (items.count + 1) / 2

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Text(L("外部交互与数据边界"))
                    .font(SettingsMetrics.sectionTitle)
                    .foregroundStyle(SettingsMetrics.ink)
                Spacer(minLength: 8)
                SettingsSegmentedControl(
                    options: ServiceBoundaryFilter.allCases,
                    selection: $selectedBoundary
                ) { $0.title }
            }

            VStack(spacing: 10) {
                ForEach(0..<rowCount, id: \.self) { row in
                    HStack(spacing: 10) {
                        serviceBoundaryTile(items[row * 2])
                        if row * 2 + 1 < items.count {
                            serviceBoundaryTile(items[row * 2 + 1])
                        } else {
                            Color.clear.frame(maxWidth: .infinity)
                        }
                    }
                }
            }

            HStack(alignment: .center, spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsMetrics.muted)
                Text(L("仅在主动使用对应功能时发起请求；联网服务可看到连接的 IP 地址。"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsMetrics.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
        .padding(16)
        .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(SettingsMetrics.border, lineWidth: 0.65)
        )
    }

    private func serviceBoundaryTile(_ item: BoundaryServiceItem) -> some View {
        let isNetwork = item.kind == .network
        let badgeColor = isNetwork
            ? SettingsMetrics.adaptive(0x2563EB, 0x60A5FA)
            : SettingsMetrics.adaptive(0x16805B, 0x4AD4A2)
        let isDark = colorScheme == .dark

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 9) {
                serviceIconBadge(item.icon)

                Text(L(item.title))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SettingsMetrics.ink)
                    .lineLimit(1)

                Spacer(minLength: 4)

                HStack(spacing: 3.5) {
                    Image(systemName: isNetwork ? "globe" : "desktopcomputer")
                        .font(.system(size: 9, weight: .semibold))
                    Text(isNetwork ? L("联网") : L("本机"))
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(badgeColor)
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(badgeColor.opacity(isDark ? 0.16 : 0.095), in: Capsule())
                .overlay(Capsule().strokeBorder(badgeColor.opacity(isDark ? 0.28 : 0.16), lineWidth: 0.5))
                .fixedSize()
            }

            Text(L(item.detail))
                .font(.system(size: 11.5))
                .foregroundStyle(SettingsMetrics.muted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(11)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
        .background(
            SettingsMetrics.raised.opacity(isDark ? 0.62 : 0.56),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(SettingsMetrics.border, lineWidth: 0.6)
        )
    }

    @ViewBuilder
    private func serviceIconBadge(_ icon: BoundaryServiceItem.Icon) -> some View {
        Group {
            switch icon {
            case .note(let service):
                NoteServiceIcon(service: service, size: 24)
            case .appleMusic:
                Image(nsImage: Self.musicIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
            case .spotify:
                SpotifyMark()
                    .frame(width: 22, height: 22)
            case .tweetCard:
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(SettingsMetrics.ink)
                    XBrandMark()
                        .fill(SettingsMetrics.card, style: FillStyle(eoFill: true))
                        .frame(width: 13, height: 13)
                }
                .frame(width: 22, height: 22)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }

    // MARK: - 4. Local Data Vault Card

    private var localDataVaultCard: some View {
        let rootURL = DengzaiData.current.root
        let rootPath = rootURL.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        let emerald = SettingsMetrics.adaptive(0x16805B, 0x4AD4A2)
        let isDark = colorScheme == .dark

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L("本机数据"))
                    .font(SettingsMetrics.sectionTitle)
                    .foregroundStyle(SettingsMetrics.ink.opacity(0.86))
                Spacer(minLength: 8)
                Text(L("所有草稿、卡片与偏好仅保存在这台 Mac"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsMetrics.muted)
                    .lineLimit(1)
            }
            .padding(.horizontal, Spacing.xxs)

            VStack(alignment: .leading, spacing: 11) {
                HStack(alignment: .center, spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(emerald.opacity(isDark ? 0.18 : 0.10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(emerald.opacity(isDark ? 0.30 : 0.18), lineWidth: 0.65)
                            )
                        Image(systemName: "internaldrive.fill")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(emerald)
                    }
                    .frame(width: 36, height: 36)
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(L("本机存档"))
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(SettingsMetrics.ink)

                            Text(storageText)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(emerald)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(emerald.opacity(isDark ? 0.16 : 0.095), in: Capsule())
                        }

                        if let fileCount {
                            Text(LF("%d 个文件", fileCount))
                                .font(.system(size: 11.5))
                                .foregroundStyle(SettingsMetrics.muted)
                                .monospacedDigit()
                        }
                    }

                    Spacer(minLength: 10)

                    HStack(spacing: 8) {
                        Button(L("在 Finder 中查看")) {
                            NSWorkspace.shared.open(rootURL)
                        }
                        .buttonStyle(SettingsActionStyle())
                        Button(L("清空数据"), action: clearLocalData)
                            .buttonStyle(SettingsActionStyle(role: .destructive))
                    }
                }

                HStack(spacing: 8) {
                    Image(systemName: "folder")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(SettingsMetrics.muted)
                    Text(rootPath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(SettingsMetrics.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 6)
                    Button {
                        copyRootPath(rootURL.path)
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: copiedPath ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(copiedPath ? L("已复制") : L("复制路径"))
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(copiedPath ? emerald : SettingsMetrics.muted)
                        .padding(.horizontal, 8)
                        .frame(height: 21)
                        .background(SettingsMetrics.card, in: Capsule())
                        .overlay(Capsule().strokeBorder(SettingsMetrics.border, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .help(L("复制路径"))
                    .accessibilityLabel(L("复制路径"))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    SettingsMetrics.raised.opacity(isDark ? 0.65 : 0.60),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(SettingsMetrics.border, lineWidth: 0.5)
                )
            }
            .padding(14)
            .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)
                    .strokeBorder(SettingsMetrics.border, lineWidth: 0.65)
            )
        }
    }

    private func copyRootPath(_ path: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
        copiedPath = true
        copyResetTask?.cancel()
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
            await MainActor.run {
                storageText = formatted
                fileCount = stats.files
            }
        }
    }

    nonisolated private static func directoryStats(at url: URL) -> (bytes: Int64, files: Int) {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return (0, 0)
        }
        var totalBytes: Int64 = 0
        var totalFiles = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true,
                  let size = values.fileSize else { continue }
            totalBytes += Int64(size)
            totalFiles += 1
        }
        return (totalBytes, totalFiles)
    }

    private static let musicIcon = NSWorkspace.shared.icon(forFile: "/System/Applications/Music.app")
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
                let points = piece.map { x, y in
                    CGPoint(x: rect.minX + CGFloat(x) * rect.width / 24, y: rect.minY + CGFloat(y) * rect.height / 24)
                }
                path.addLines(points)
                path.closeSubpath()
            }
        }
    }
}

private struct SpotifyMark: View {
    var body: some View {
        Circle()
            .fill(Color(hex: 0x1ED760))
            .overlay {
                Canvas { context, size in
                    let sx = size.width / 24
                    let sy = size.height / 24
                    func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * sx, y: y * sy) }
                    let arcs: [(CGPoint, CGPoint, CGPoint, CGPoint, CGFloat)] = [
                        (pt(5.6, 9.6), pt(10.5, 8.0), pt(15.7, 8.4), pt(18.8, 10.3), 2.15 * sx),
                        (pt(6.7, 13.0), pt(10.7, 11.7), pt(15.0, 12.1), pt(17.6, 13.6), 1.75 * sx),
                        (pt(7.7, 16.1), pt(10.9, 15.2), pt(14.2, 15.5), pt(16.3, 16.8), 1.45 * sx)
                    ]
                    for (start, c1, c2, end, width) in arcs {
                        let path = Path { p in
                            p.move(to: start)
                            p.addCurve(to: end, control1: c1, control2: c2)
                        }
                        context.stroke(path, with: .color(Color(hex: 0x121212)), style: StrokeStyle(lineWidth: width, lineCap: .round))
                    }
                }
            }
            .drawingGroup()
    }
}

// MARK: - Live Network Control Rows

private struct PrivacyEndpoint: Identifiable {
    let host: String
    let transport: String?
    var id: String { "\(host)-\(transport ?? "")" }
}

private struct MarketNetworkControls: View {
    let market: MarketStore
    let reduceMotion: Bool
    @State private var allowed: Bool?

    var body: some View {
        let enabled = allowed ?? market.networkAllowed
        PrivacySourceDisclosure(
            title: L("币安 · 合约行情"),
            detail: L("时钟与陪伴栏共用行情联网"),
            sourceLabel: L("币安数据来源"),
            enabled: enabled,
            tint: Color(hex: 0xD98B00),
            reduceMotion: reduceMotion
        ) {
            BinanceMark()
                .fill(Color(hex: 0xBC8200))
                .frame(width: 17, height: 17)
        } accessory: {
            Toggle(
                L("合约行情联网"),
                isOn: Binding(get: { enabled }, set: { market.networkAllowed = $0 })
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .fixedSize()
        } sources: {
            PrivacySourceLine(
                title: L("报价"),
                endpoints: [
                    .init(host: BinanceMarketData.streamEndpoint.host ?? "", transport: "WebSocket"),
                    .init(host: BinanceMarketData.tickerEndpoint.host ?? "", transport: "HTTPS")
                ]
            )
            PrivacySourceLine(
                title: L("目录"),
                endpoints: [
                    .init(host: BinanceMarketData.catalogEndpoint.host ?? "", transport: "HTTPS")
                ]
            )
            PrivacySourceLine(
                title: L("图标"),
                endpoints: [
                    .init(host: BinanceMarketArtwork.host, transport: "HTTPS"),
                    .init(host: TradingViewMarketArtwork.searchHost, transport: "HTTPS"),
                    .init(host: TradingViewMarketArtwork.logoHost, transport: "HTTPS")
                ]
            )
        }
        .onReceive(market.$networkAllowed.removeDuplicates()) { allowed = $0 }
    }
}

private struct WeatherNetworkControls: View {
    let store: WeatherStore
    let reduceMotion: Bool
    @State private var allowed: Bool?

    var body: some View {
        let enabled = allowed ?? store.networkAllowed
        PrivacySourceDisclosure(
            title: L("Open-Meteo · 天气"),
            detail: L("搜索城市并获取天气"),
            sourceLabel: L("天气数据来源"),
            enabled: enabled,
            tint: Color(hex: 0x3875A4),
            reduceMotion: reduceMotion
        ) {
            Image(systemName: "cloud.sun.fill")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color(hex: 0x3875A4))
        } accessory: {
            Toggle(
                L("天气联网"),
                isOn: Binding(get: { enabled }, set: { store.networkAllowed = $0 })
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .fixedSize()
        } sources: {
            PrivacySourceLine(
                title: L("城市"),
                endpoints: [.init(host: OpenMeteoWeather.geocodingHost, transport: "HTTPS")]
            )
            PrivacySourceLine(
                title: L("天气"),
                endpoints: [.init(host: OpenMeteoWeather.forecastHost, transport: "HTTPS")]
            )
        }
        .onReceive(store.$networkAllowed.removeDuplicates()) { allowed = $0 }
    }
}

private struct PrivacySourceDisclosure<Icon: View, Accessory: View, Sources: View>: View {
    let title: String
    let detail: String
    let sourceLabel: String
    let enabled: Bool
    let tint: Color
    let reduceMotion: Bool
    @ViewBuilder let icon: () -> Icon
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let sources: () -> Sources

    @Environment(\.colorScheme) private var colorScheme
    @State private var expanded = false

    var body: some View {
        let isDark = colorScheme == .dark
        let statusColor = enabled
            ? SettingsMetrics.adaptive(0x16805B, 0x4AD4A2)
            : SettingsMetrics.muted

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                        expanded.toggle()
                    }
                } label: {
                    HStack(spacing: 11) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(tint.opacity(isDark ? 0.18 : 0.11))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(tint.opacity(isDark ? 0.30 : 0.18), lineWidth: 0.6)
                                )
                            icon()
                        }
                        .frame(width: 34, height: 34)
                        .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2.5) {
                            HStack(spacing: 7) {
                                Text(title)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(SettingsMetrics.ink)
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(statusColor)
                                        .frame(width: 5.5, height: 5.5)
                                    Text(enabled ? L("已开启") : L("已关闭"))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(statusColor)
                                }
                                .padding(.horizontal, 6.5)
                                .frame(height: 19)
                                .background(statusColor.opacity(isDark ? 0.15 : 0.09), in: Capsule())
                            }
                            Text(detail)
                                .font(SettingsMetrics.caption)
                                .foregroundStyle(SettingsMetrics.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 8)

                        HStack(spacing: 4) {
                            Text(L("端点"))
                                .font(.system(size: 11, weight: .medium))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9.5, weight: .semibold))
                                .rotationEffect(.degrees(expanded ? 90 : 0))
                        }
                        .foregroundStyle(expanded ? SettingsMetrics.ink : SettingsMetrics.muted)
                        .padding(.horizontal, 8)
                        .frame(height: 24)
                        .background(
                            expanded ? SettingsMetrics.raised : SettingsMetrics.ink.opacity(0.045),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(SettingsMetrics.border, lineWidth: 0.5)
                        )
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(LF("查看%@", sourceLabel))
                .accessibilityLabel(sourceLabel)
                .accessibilityValue(expanded ? L("已展开") : L("已折叠"))

                accessory()
            }
            .padding(.vertical, 2)

            if expanded {
                VStack(alignment: .leading, spacing: 6, content: sources)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 9)
                    .background(
                        SettingsMetrics.raised.opacity(isDark ? 0.72 : 0.65),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(SettingsMetrics.border, lineWidth: 0.5)
                    )
                    .padding(.leading, 45)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

private struct PrivacySourceLine: View {
    let title: String
    let endpoints: [PrivacyEndpoint]

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(SettingsMetrics.muted)
                .frame(minWidth: 36, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(endpoints) { endpoint in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(endpoint.host)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(SettingsMetrics.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)

                        if let transport = endpoint.transport {
                            Text(transport)
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(SettingsMetrics.muted)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .strokeBorder(SettingsMetrics.border, lineWidth: 0.5)
                                )
                        }
                    }
                }
            }
        }
    }
}
