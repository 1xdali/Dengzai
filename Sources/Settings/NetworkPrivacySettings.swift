import AppKit
import SwiftUI
struct NetworkPrivacySettingsView: View { let market: MarketStore?
    let palette: ThemePalette
    let clearLocalData: () -> Void
    @State private var storageText: String = "…"
    var body: some View { VStack(alignment: .leading, spacing: 16) { SettingsSection(title: "联网控制", palette: palette) { if let market { MarketNetworkControls(market: market) }
                WeatherNetworkControls(store: .shared) }
            VStack(alignment: .leading, spacing: 7) { HStack(alignment: .top, spacing: 12) { SettingsSection(title: "笔记写入", divided: false, palette: palette) { note(.notion, title: "Notion", detail: L("HTTPS POST · 笔记与链接"))
                        note(.flomo, title: "flomo", detail: L("HTTPS POST · 正文"))
                        note(.appleNotes, title: L("Apple 备忘录"), detail: L("AppleScript · 写入备忘录"))
                        note(.obsidian, title: "Obsidian", detail: L("写入本地 Markdown"))
                        note(.cardToaster, title: L("吐卡机"), detail: L("写入本地卡包 · 不联网")) }
                    SettingsSection(title: "媒体控制", divided: false, palette: palette) {
                        PrivacyServiceRow(title: "Apple Music", detail: L("AppleScript / JXA · 本机控制")) { Image(nsImage: Self.musicIcon).resizable().scaledToFit() }
                        PrivacyServiceRow(title: "Spotify", detail: L("JXA · 封面来自 i.scdn.co")) { SpotifyMark().frame(width: 21, height: 21) }
                        PrivacyServiceRow(title: L("推文卡片"), detail: L("HTTPS GET · api.fxtwitter.com / twimg.com")) {
                            XBrandMark().fill(SettingsMetrics.ink, style: FillStyle(eoFill: true)).frame(width: 15, height: 15)
                        } } }
                Label(L("联网服务可看到连接的 IP 地址。"), systemImage: "info.circle").font(.system(size: 11)).foregroundStyle(SettingsMetrics.muted).padding(.horizontal, SettingsMetrics.cardInset) }
            localDataVaultSection }
        .onAppear { refreshStorageSize() } }
    private var localDataVaultSection: some View {
        let rootPath = DengzaiData.current.root.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        return SettingsSection(
            title: "本机数据",
            detail: "100% 本地优先，零遥测；所有草稿、卡片与偏好仅保存在这台 Mac",
            palette: palette
        ) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(hex: 0x16A34A))
                            .frame(width: 6.5, height: 6.5)
                        Text(LF("本机存档占用 %@", storageText))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SettingsMetrics.ink)
                    }
                    Text(rootPath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(SettingsMetrics.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 10)
                HStack(spacing: 8) {
                    Button(L("在 Finder 中查看")) {
                        NSWorkspace.shared.open(DengzaiData.current.root)
                    }
                    .buttonStyle(SettingsActionStyle())
                    Button(L("清空数据"), action: clearLocalData)
                        .buttonStyle(SettingsActionStyle(role: .destructive))
                }
            }
            .padding(.vertical, 4)
        }
    }
    private func refreshStorageSize() {
        let root = DengzaiData.current.root
        Task.detached(priority: .utility) {
            let bytes = Self.directorySize(at: root)
            let formatted = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            await MainActor.run { storageText = formatted }
        }
    }
    nonisolated private static func directorySize(at url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey], options: [.skipsHiddenFiles]) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true, let size = values.fileSize else { continue }
            total += Int64(size)
        }
        return total
    }
    private static let musicIcon = NSWorkspace.shared.icon(forFile: "/System/Applications/Music.app")
    private func note(_ service: NoteService, title: String, detail: String) -> some View { PrivacyServiceRow(title: title, detail: detail) { NoteServiceIcon(service: service, size: 24) } } }
private struct PrivacyServiceRow<Icon: View>: View { let title: String
    let detail: String
    @ViewBuilder let icon: Icon
    var body: some View { HStack(spacing: 10) { icon.frame(width: 24, height: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) { Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(SettingsMetrics.ink)
                Text(detail).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, minHeight: SettingsMetrics.rowHeight, alignment: .leading) } }
struct BinanceMark: Shape { func path(in rect: CGRect) -> Path { Path { path in
            let pieces = [[(5, 8), (12, 1), (19, 8), (16, 11), (12, 7), (8, 11)], [(5, 16), (8, 13), (12, 17), (16, 13), (19, 16), (12, 23)],
                [(9, 12), (12, 9), (15, 12), (12, 15)], [(0, 12), (3, 9), (6, 12), (3, 15)], [(18, 12), (21, 9), (24, 12), (21, 15)]]
            for piece in pieces { let points = piece.map { x, y in
                    CGPoint(x: rect.minX + CGFloat(x) * rect.width / 24, y: rect.minY + CGFloat(y) * rect.height / 24) }
                path.addLines(points)
                path.closeSubpath() } } } }
private struct SpotifyMark: View {
    var body: some View {
        Circle()
            .fill(Color(hex: 0x1ED760))
            .shadow(color: .black.opacity(0.14), radius: 1, y: 0.5)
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
    }
}
private struct MarketNetworkControls: View { let market: MarketStore
    @State private var allowed: Bool?
    var body: some View { let enabled = allowed ?? market.networkAllowed
        PrivacySourceDisclosure(title: L("币安 · 合约行情"), detail: L("时钟与陪伴栏共用行情联网"), sourceLabel: L("币安数据来源")) { BinanceMark().fill(Color(hex: 0xBC8200)).frame(width: 18, height: 18)
        } accessory: { Toggle(L("合约行情联网"), isOn: Binding(get: { enabled }, set: { market.networkAllowed = $0 })).labelsHidden().toggleStyle(.switch).fixedSize()
        } sources: { PrivacySourceLine(title: L("报价"), hosts: ["\(BinanceMarketData.streamEndpoint.host ?? "") · WebSocket", "\(BinanceMarketData.tickerEndpoint.host ?? "") · HTTPS"])
            PrivacySourceLine(title: L("目录"), hosts: [BinanceMarketData.catalogEndpoint.host ?? ""])
            PrivacySourceLine(title: L("图标"), hosts: [BinanceMarketArtwork.host, TradingViewMarketArtwork.searchHost, TradingViewMarketArtwork.logoHost])
        }.onReceive(market.$networkAllowed.removeDuplicates()) { allowed = $0 } } }
private struct WeatherNetworkControls: View { let store: WeatherStore
    @State private var allowed: Bool?
    var body: some View { PrivacySourceDisclosure(title: L("Open-Meteo · 天气"), detail: L("搜索城市并获取天气"), sourceLabel: L("天气数据来源")) {
            Image(systemName: "cloud.sun.fill").font(.system(size: 17, weight: .medium)).foregroundStyle(Color(hex: 0x3875A4))
        } accessory: { Toggle(L("天气联网"), isOn: Binding(get: { allowed ?? store.networkAllowed }, set: { store.networkAllowed = $0 })).labelsHidden().toggleStyle(.switch).fixedSize()
        } sources: { PrivacySourceLine(title: L("城市"), hosts: [OpenMeteoWeather.geocodingHost])
            PrivacySourceLine(title: L("天气"), hosts: [OpenMeteoWeather.forecastHost])
        }.onReceive(store.$networkAllowed.removeDuplicates()) { allowed = $0 } } }
private struct PrivacySourceDisclosure<Icon: View, Accessory: View, Sources: View>: View { let title: String
    let detail: String
    let sourceLabel: String
    @ViewBuilder let icon: () -> Icon
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let sources: () -> Sources
    @State private var expanded = false
    var body: some View { VStack(alignment: .leading, spacing: 8) { HStack(spacing: 16) { Button { expanded.toggle()
                } label: { HStack(spacing: 8) { PrivacyServiceRow(title: title, detail: detail, icon: icon)
                        Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(SettingsMetrics.muted).frame(width: 16, height: 30)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).help(LF("查看%@", sourceLabel)).accessibilityLabel(sourceLabel).accessibilityValue(expanded ? L("已展开") : L("已折叠"))
                accessory() }
            if expanded { VStack(alignment: .leading, spacing: 4, content: sources).frame(maxWidth: .infinity, alignment: .leading).padding(8).background(SettingsMetrics.raised.opacity(0.65), in: RoundedRectangle(cornerRadius: 7)).padding(.leading, 34) } }
    } }
private struct PrivacySourceLine: View { let title: String
    let hosts: [String]
    var body: some View { HStack(alignment: .firstTextBaseline, spacing: 8) { Text(title).font(.system(size: 11)).foregroundStyle(SettingsMetrics.muted).frame(width: 27, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) { ForEach(hosts, id: \.self) { host in
                    PrivacyHostText(host: host) } } } } }
private struct PrivacyHostText: View { let host: String
    var body: some View { Text(host).font(.system(size: 11, design: .monospaced)).foregroundStyle(SettingsMetrics.ink).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) } }
