import AppKit
import SwiftUI

struct NetworkPrivacySettingsView: View {
    let market: MarketStore?
    let palette: ThemePalette

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSection(title: "联网控制", palette: palette) {
                VStack(alignment: .leading, spacing: 11) {
                    if let market {
                        MarketNetworkControls(market: market)
                        Rectangle().fill(SettingsMetrics.divider).frame(height: 0.5)
                    } else {
                        NetworkOverview(marketAllowed: nil)
                    }
                    WeatherNetworkControls(store: .shared)
                }
                .padding(.vertical, 2)
            }
            exchangeSources
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .top, spacing: 12) {
                    SettingsSection(title: "笔记写入", divided: false, palette: palette) {
                        note(.notion, title: "Notion", detail: "HTTPS POST · 笔记与链接")
                        note(.flomo, title: "flomo", detail: "HTTPS POST · 正文")
                        note(.appleNotes, title: "Apple 备忘录", detail: "AppleScript · 写入备忘录")
                        note(.obsidian, title: "Obsidian", detail: "写入本地 Markdown")
                    }
                    SettingsSection(title: "系统与媒体", divided: false, palette: palette) {
                        PrivacyServiceRow(title: "随手投递", detail: "macOS 辅助功能 · 代发") {
                            PluginArtwork(id: "agent-dispatch", size: 24)
                        }
                        PrivacyServiceRow(title: "Apple 地图", detail: "MapKit · 加载航图底图") {
                            Image(nsImage: Self.mapsIcon).resizable().scaledToFit()
                        }
                        PrivacyServiceRow(title: "Apple Music", detail: "AppleScript / JXA · 本机控制") {
                            Image(nsImage: Self.musicIcon).resizable().scaledToFit()
                        }
                        PrivacyServiceRow(title: "Spotify", detail: "JXA · 封面来自 i.scdn.co") {
                            SpotifyMark().frame(width: 20, height: 20)
                        }
                    }
                }
                Label("联网服务可看到连接的 IP 地址。", systemImage: "info.circle")
                    .font(.system(size: 11)).foregroundStyle(SettingsMetrics.muted)
                    .padding(.horizontal, SettingsMetrics.cardInset)
            }
        }
    }

    private static let mapsIcon = NSWorkspace.shared.icon(forFile: "/System/Applications/Maps.app")
    private static let musicIcon = NSWorkspace.shared.icon(forFile: "/System/Applications/Music.app")

    private func note(_ service: NoteService, title: String, detail: String) -> some View {
        PrivacyServiceRow(title: title, detail: detail) { NoteServiceIcon(service: service, size: 24) }
    }

    private var exchangeSources: some View {
        SettingsSection(title: "汇率来源", palette: palette) {
            VStack(alignment: .leading, spacing: 8) {
                PrivacyServiceRow(title: "公开参考汇率", detail: "HTTPS GET · 主源失败时尝试备用") {
                    PluginArtwork(id: "exchange", size: 24)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8, alignment: .leading),
                                    GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 5) {
                    ForEach(ForeignExchangeEndpoints.hosts, id: \.self) { host in
                        PrivacyHostText(host: host)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 5))
                    }
                }.padding(.leading, 34)
            }.padding(.vertical, 3)
        }
    }
}

private struct PrivacyServiceRow<Icon: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let icon: Icon

    var body: some View {
        HStack(spacing: 10) {
            icon.frame(width: 24, height: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(SettingsMetrics.ink)
                Text(detail).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: SettingsMetrics.rowHeight, alignment: .leading)
    }
}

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
        Circle().fill(Color(hex: 0x1ED760)).overlay {
            Canvas { context, size in
                for index in 0..<3 {
                    let y = size.height * (0.38 + CGFloat(index) * 0.15)
                    let inset = size.width * (0.22 + CGFloat(index) * 0.04)
                    let path = Path { path in
                        path.move(to: CGPoint(x: inset, y: y))
                        path.addQuadCurve(to: CGPoint(x: size.width - inset, y: y + 2),
                                          control: CGPoint(x: size.width / 2, y: y - 3))
                    }
                    context.stroke(path, with: .color(Color(hex: 0x10251A)),
                                   style: StrokeStyle(lineWidth: 1.65 - CGFloat(index) * 0.23, lineCap: .round))
                }
            }
        }
    }
}


private struct MarketNetworkControls: View {
    let market: MarketStore
    @State private var allowed: Bool?

    var body: some View {
        let enabled = allowed ?? market.networkAllowed
        VStack(alignment: .leading, spacing: 10) {
            NetworkOverview(marketAllowed: enabled)
            PrivacyNetworkAccess(title: "币安 · 合约行情", detail: "获取实时价格、交易对目录和已选标的图标",
                                 toggleLabel: "合约行情联网", enabled: Binding(get: { enabled }, set: { market.networkAllowed = $0 })) {
                    BinanceMark().fill(Color(hex: 0xBC8200)).frame(width: 18, height: 18)
            } sources: {
                PrivacySourceLine(title: "报价", hosts: ["\(BinanceMarketData.streamEndpoint.host ?? "") · WebSocket"])
                PrivacySourceLine(title: "目录", hosts: [BinanceMarketData.catalogEndpoint.host ?? ""])
                PrivacySourceLine(title: "图标", hosts: [BinanceMarketArtwork.host, TradingViewMarketArtwork.searchHost, TradingViewMarketArtwork.logoHost])
            }
        }
        .onReceive(market.$networkAllowed.removeDuplicates()) { allowed = $0 }
    }
}

private struct WeatherNetworkControls: View {
    let store: WeatherStore
    @State private var allowed: Bool?

    var body: some View {
        PrivacyNetworkAccess(title: "Open-Meteo · 天气", detail: "搜索城市并获取天气", toggleLabel: "天气联网",
                             enabled: Binding(get: { allowed ?? store.networkAllowed }, set: { store.networkAllowed = $0 })) {
            Image(systemName: "cloud.sun.fill").font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color(hex: 0x3875A4))
        } sources: {
            PrivacySourceLine(title: "城市", hosts: [OpenMeteoWeather.geocodingHost])
            PrivacySourceLine(title: "天气", hosts: [OpenMeteoWeather.forecastHost])
        }
        .onReceive(store.$networkAllowed.removeDuplicates()) { allowed = $0 }
    }
}

private struct PrivacyNetworkAccess<Icon: View, Sources: View>: View {
    let title: String
    let detail: String
    let toggleLabel: String
    @Binding var enabled: Bool
    @ViewBuilder let icon: () -> Icon
    @ViewBuilder let sources: () -> Sources

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                PrivacyServiceRow(title: title, detail: detail, icon: icon)
                Toggle(toggleLabel, isOn: $enabled).labelsHidden().toggleStyle(.switch).fixedSize()
            }
            VStack(alignment: .leading, spacing: 4, content: sources)
                .padding(.leading, 34)
        }
    }
}

private struct PrivacySourceLine: View {
    let title: String
    let hosts: [String]

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.system(size: 11)).foregroundStyle(SettingsMetrics.muted)
                .frame(width: 27, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(hosts, id: \.self) { host in
                    PrivacyHostText(host: host)
                }
            }
        }
    }
}

private struct PrivacyHostText: View {
    let host: String

    var body: some View {
        Text(host).font(.system(size: 11, design: .monospaced))
            .foregroundStyle(SettingsMetrics.ink)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}

private struct NetworkOverview: View {
    let marketAllowed: Bool?

    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 5) {
                Text("可以离线使用")
                    .font(.system(size: 16, weight: .semibold)).foregroundStyle(SettingsMetrics.ink)
                Text("时钟、计时和本机草稿无需联网。")
                    .font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let marketAllowed { MarketConnectionDiagram(allowed: marketAllowed) }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(minHeight: 80)
        .background(Color(hex: 0xE7EAF0), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.72)))
    }
}

private struct MarketConnectionDiagram: View {
    let allowed: Bool
    private let light = Color(hex: 0xA7D5F5)
    private let dim = Color(hex: 0x8694A7)

    var body: some View {
        HStack(spacing: 7) {
            node("本机", icon: "laptopcomputer", color: light)
            HStack(spacing: 4) {
                track
                Image(systemName: allowed ? "arrow.left.arrow.right" : "lock.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(allowed ? light : dim)
                    .frame(width: 17)
                track
            }
            VStack(spacing: 5) {
                BinanceMark().fill(allowed ? Color(hex: 0xF7C75D) : dim).frame(width: 17, height: 18)
                Text("币安").font(.system(size: 9, weight: .medium)).tracking(0.8)
            }.foregroundStyle(allowed ? light : dim).frame(width: 34)
        }
        .padding(.horizontal, 10).frame(width: 174, height: 60)
        .background {
            RoundedRectangle(cornerRadius: 9)
                .fill(LinearGradient(colors: [Color(hex: 0x273647), Color(hex: 0x141E2C)], startPoint: .top, endPoint: .bottom))
        }
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.12)))
        .padding(3)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(colors: [Color(hex: 0xC5CDDA), Color(hex: 0x8D9BAC)], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .shadow(color: Color(hex: 0x3B526C).opacity(0.18), radius: 3, y: 2)
        .accessibilityHidden(true)
    }

    private var track: some View {
        Line().stroke(allowed ? light.opacity(0.7) : dim.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: allowed ? [] : [2, 2]))
            .frame(height: 1)
    }

    private func node(_ title: String, icon: String, color: Color) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).frame(height: 18)
            Text(title).font(.system(size: 9, weight: .medium)).tracking(0.8)
        }.foregroundStyle(color).frame(width: 34)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}
