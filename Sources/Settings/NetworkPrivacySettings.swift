import AppKit
import SwiftUI

struct NetworkPrivacySettingsView: View {
    let market: MarketStore?
    let palette: ThemePalette

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            MCPPrivacySettings(palette: palette)
            SettingsSection(title: "联网控制", palette: palette) {
                if let market {
                    MarketNetworkControls(market: market)
                }
                WeatherNetworkControls(store: .shared)
            }
            exchangeSources
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .top, spacing: 12) {
                    SettingsSection(title: "笔记写入", divided: false, palette: palette) {
                        note(.notion, title: "Notion", detail: L("HTTPS POST · 笔记与链接"))
                        note(.flomo, title: "flomo", detail: L("HTTPS POST · 正文"))
                        note(.appleNotes, title: L("Apple 备忘录"), detail: L("AppleScript · 写入备忘录"))
                        note(.obsidian, title: "Obsidian", detail: L("写入本地 Markdown"))
                    }
                    SettingsSection(title: "系统与媒体", divided: false, palette: palette) {
                        PrivacyServiceRow(title: L("随手投递"), detail: L("macOS 辅助功能 · 代发")) {
                            PluginArtwork(id: "agent-dispatch", size: 24)
                        }
                        PrivacyServiceRow(title: L("Apple 地图"), detail: L("MapKit · 加载航图底图")) {
                            Image(nsImage: Self.mapsIcon).resizable().scaledToFit()
                        }
                        PrivacyServiceRow(title: "Apple Music", detail: L("AppleScript / JXA · 本机控制")) {
                            Image(nsImage: Self.musicIcon).resizable().scaledToFit()
                        }
                        PrivacyServiceRow(title: "Spotify", detail: L("JXA · 封面来自 i.scdn.co")) {
                            SpotifyMark().frame(width: 20, height: 20)
                        }
                    }
                }
                Label(L("联网服务可看到连接的 IP 地址。"), systemImage: "info.circle")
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
            PrivacySourceDisclosure(title: L("公开参考汇率"), detail: L("汇率插件按来源回退，投资算盘使用 Open ER API"), sourceLabel: L("汇率数据来源")) {
                PluginArtwork(id: "exchange", size: 24)
            } accessory: {
                EmptyView()
            } sources: {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8, alignment: .leading),
                                    GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 5) {
                    ForEach(ForeignExchangeEndpoints.hosts, id: \.self) { host in
                        PrivacyHostText(host: host)
                    }
                }
            }
        }
    }
}

private struct MCPPrivacySettings: View {
    let palette: ThemePalette
    @State private var copied = false

    var body: some View {
        SettingsSection(title: "AI 访问", footer: "同一 macOS 用户下的本地客户端可调用这些功能。客户端可能把查询结果发送给所用模型。", palette: palette) {
            MCPConnectionOverview()
            SettingsRow(title: "连接 AI 客户端", detail: "把提示词粘贴给 AI，按它的提示完成连接") {
                Button(copied ? L("已复制") : L("复制接入提示词")) {
                    guard let executable = Bundle.main.executableURL,
                          let text = DengzaiMCP.connectionPrompt(executable: executable) else { return }
                    NSPasteboard.general.clearContents()
                    copied = NSPasteboard.general.setString(text, forType: .string)
                }.buttonStyle(SettingsActionStyle())
            }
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
        PrivacySourceDisclosure(title: L("币安 · 合约行情"), detail: L("时钟、陪伴与投资算盘共用行情联网"), sourceLabel: L("币安数据来源")) {
            BinanceMark().fill(Color(hex: 0xBC8200)).frame(width: 18, height: 18)
        } accessory: {
            Toggle(L("合约行情联网"), isOn: Binding(get: { enabled }, set: { market.networkAllowed = $0 }))
                .labelsHidden().toggleStyle(.switch).fixedSize()
        } sources: {
            PrivacySourceLine(title: L("报价"), hosts: ["\(BinanceMarketData.streamEndpoint.host ?? "") · WebSocket", "\(BinanceMarketData.tickerEndpoint.host ?? "") · HTTPS"])
            PrivacySourceLine(title: L("目录"), hosts: [BinanceMarketData.catalogEndpoint.host ?? ""])
            PrivacySourceLine(title: L("图标"), hosts: [BinanceMarketArtwork.host, TradingViewMarketArtwork.searchHost, TradingViewMarketArtwork.logoHost])
        }
        .onReceive(market.$networkAllowed.removeDuplicates()) { allowed = $0 }
    }
}

private struct WeatherNetworkControls: View {
    let store: WeatherStore
    @State private var allowed: Bool?

    var body: some View {
        PrivacySourceDisclosure(title: L("Open-Meteo · 天气"), detail: L("搜索城市并获取天气"), sourceLabel: L("天气数据来源")) {
            Image(systemName: "cloud.sun.fill").font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color(hex: 0x3875A4))
        } accessory: {
            Toggle(L("天气联网"), isOn: Binding(get: { allowed ?? store.networkAllowed }, set: { store.networkAllowed = $0 }))
                .labelsHidden().toggleStyle(.switch).fixedSize()
        } sources: {
            PrivacySourceLine(title: L("城市"), hosts: [OpenMeteoWeather.geocodingHost])
            PrivacySourceLine(title: L("天气"), hosts: [OpenMeteoWeather.forecastHost])
        }
        .onReceive(store.$networkAllowed.removeDuplicates()) { allowed = $0 }
    }
}

private struct PrivacySourceDisclosure<Icon: View, Accessory: View, Sources: View>: View {
    let title: String
    let detail: String
    let sourceLabel: String
    @ViewBuilder let icon: () -> Icon
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let sources: () -> Sources
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                Button {
                    expanded.toggle()
                } label: {
                    HStack(spacing: 8) {
                        PrivacyServiceRow(title: title, detail: detail, icon: icon)
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(SettingsMetrics.muted)
                            .frame(width: 16, height: 30)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(LF("查看%@", sourceLabel))
                .accessibilityLabel(sourceLabel)
                .accessibilityValue(expanded ? L("已展开") : L("已折叠"))
                accessory()
            }
            if expanded {
                VStack(alignment: .leading, spacing: 4, content: sources)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 7))
                    .padding(.leading, 34)
            }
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

private struct MCPConnectionOverview: View {
    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(L("用本机 AI 连接灯仔"))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SettingsMetrics.ink)
                Text(L("连一次，就能让 AI 换主题、切模式或查用时。"))
                    .font(SettingsMetrics.caption)
                    .foregroundStyle(SettingsMetrics.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            connectionDiagram
        }
        .padding(12)
        .background(Color(hex: 0xE7EBF3), in: RoundedRectangle(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(0.8)) }
    }

    private var connectionDiagram: some View {
        HStack(spacing: 8) {
            node(L("AI 客户端")) {
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 20, weight: .medium))
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: "sparkle").font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color(hex: 0xF6CF86)).offset(x: 4, y: -3)
                    }
            }
            VStack(spacing: 4) {
                HStack(spacing: 5) {
                    track
                    Image(systemName: "arrow.left.arrow.right").font(.system(size: 9, weight: .semibold))
                    track
                }
                Text(L("本机连接")).font(.system(size: 9, weight: .medium))
            }
            node(L("灯仔")) {
                Image(nsImage: AppIconStore.shared.image(for: .classic))
                    .resizable().scaledToFit().frame(width: 27, height: 27)
            }
        }
        .foregroundStyle(Color(hex: 0xB5D6F1))
        .padding(.horizontal, 9)
        .frame(width: 185, height: 62)
        .background(Color(hex: 0x202D3F), in: RoundedRectangle(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.13)) }
        .padding(3)
        .background(Color(hex: 0xA3AFC1), in: RoundedRectangle(cornerRadius: 11))
        .shadow(color: Color(hex: 0x3B526C).opacity(0.14), radius: 3, y: 2)
        .accessibilityHidden(true)
    }

    private var track: some View {
        Capsule().fill(Color(hex: 0x7898B8)).frame(width: 15, height: 1)
    }

    private func node(_ title: String, @ViewBuilder artwork: () -> some View) -> some View {
        VStack(spacing: 3) {
            artwork().frame(height: 27)
            Text(title).font(.system(size: 10, weight: .medium))
        }
        .frame(width: 51)
    }
}
