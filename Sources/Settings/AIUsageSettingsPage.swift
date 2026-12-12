import AppKit
import SwiftUI

struct AIUsageSettingsPage: View {
    let palette: ThemePalette
    var openPage: (PreferencesPage) -> Void = { _ in }
    @ObservedObject private var store = AIUsageStore.shared
    @ObservedObject private var languageStore = AppLanguageStore.shared
    @State private var antigravityCodeInput = ""

    var body: some View {
        let _ = languageStore.effective
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {
                headerToolbar

                VStack(spacing: 12) {
                    ForEach(AIUsageProvider.allCases) { provider in
                        providerDetailCard(provider)
                    }
                }

                SettingsSection(
                    title: "展示位置",
                    detail: "在桌面时钟顶部轮播条或顶部陪伴栏中实时查看已选中的 AI 账号。",
                    palette: palette
                ) {
                    SettingsRow(
                        title: "快捷前往",
                        detail: "调整桌面时钟顶部轮播或陪伴栏槽位"
                    ) {
                        HStack(spacing: 8) {
                            Button(L("时钟设置")) { openPage(.clock) }
                                .buttonStyle(SettingsActionStyle())
                            Button(L("陪伴设置")) { openPage(.companion) }
                                .buttonStyle(SettingsActionStyle())
                        }
                    }
                }
            }
            .padding(.horizontal, SettingsMetrics.pageInset)
            .padding(.top, 8)
            .padding(.bottom, SettingsMetrics.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(SettingsMetrics.body)
        .tint(palette.accent)
        .toggleStyle(.switch)
        .controlSize(.regular)
        .onAppear { store.refresh() }
    }

    // MARK: - Top Header Bar

    private var headerToolbar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("AI 订阅用量"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(SettingsMetrics.ink)
                    Text(L("用你已有的账号本机直连查询，凭证与日志不经任何第三方服务器。"))
                        .font(SettingsMetrics.caption)
                        .foregroundStyle(SettingsMetrics.muted)
                }
                Spacer(minLength: 8)

                Button {
                    store.refresh(force: true)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(store.isRefreshing ? L("刷新中…") : L("刷新"))
                            .font(.system(size: 12, weight: .medium))
                    }
                }
                .buttonStyle(SettingsActionStyle())
                .disabled(store.isRefreshing)
            }

            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Text(L("显示周期"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(SettingsMetrics.muted)
                    SettingsSegmentedControl(
                        options: AIUsageWindowPreference.allCases,
                        selection: $store.preferredWindow
                    ) { $0.title }
                }

                Divider()
                    .frame(height: 16)

                HStack(spacing: 6) {
                    Text(L("显示口径"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(SettingsMetrics.muted)
                    SettingsSegmentedControl(
                        options: AIUsageDisplayMode.allCases,
                        selection: $store.displayMode
                    ) { $0.title }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(SettingsMetrics.raised, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(SettingsMetrics.divider, lineWidth: 0.7)
            )
        }
        .padding(.bottom, 2)
    }

    // MARK: - Per-Provider Quota & Account Card

    private func providerDetailCard(_ provider: AIUsageProvider) -> some View {
        let snap = store.snapshot(for: provider)
        let subtitle: String = {
            let updated = AIUsageFormat.relativeUpdatedText(from: snap.updatedAt)
            if let account = snap.accountLabel, !account.isEmpty {
                return "\(account) · \(updated)"
            }
            if provider == .antigravity && !snap.windows.isEmpty {
                return "agy CLI · \(provider.hostDomain) · \(updated)"
            }
            return "→ \(provider.hostDomain) · \(updated)"
        }()

        return VStack(alignment: .leading, spacing: 11) {
            // Card Header: Official Icon + Name + Account + Status (hide login button once signed in)
            HStack(alignment: .center, spacing: 9) {
                AIProviderBadge(provider: provider, size: 24, onLightSurface: true)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(provider.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(SettingsMetrics.ink)
                        if snap.isAuthenticated {
                            Text(provider == .antigravity && snap.accountLabel == nil ? L("CLI 已授权") : L("已登录"))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color(hex: 0x059669))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Color(hex: 0x10B981).opacity(0.12), in: Capsule())
                        } else if snap.hasData {
                            Text(L("本地已检测"))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(SettingsMetrics.muted)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Color.black.opacity(0.05), in: Capsule())
                        }
                    }
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(SettingsMetrics.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 8)

                if snap.isAuthenticated {
                    Button(L("切换账号")) {
                        if provider == .antigravity {
                            antigravityCodeInput = ""
                            store.startAntigravitySignIn()
                        } else {
                            NSWorkspace.shared.open(provider.loginURL)
                        }
                    }
                    .buttonStyle(SettingsActionStyle())
                    .disabled(provider == .antigravity && (store.antigravityAuthPhase == .starting || store.antigravityAuthPhase == .verifying))
                } else {
                    if provider == .antigravity {
                        Button(L("授权码登录")) {
                            antigravityCodeInput = ""
                            store.startAntigravitySignIn()
                        }
                        .buttonStyle(SettingsActionStyle())
                        .disabled(store.antigravityAuthPhase == .starting || store.antigravityAuthPhase == .verifying)
                    } else if provider == .grok {
                        Button(L("Grok CLI 文档")) {
                            NSWorkspace.shared.open(provider.loginURL)
                        }
                        .buttonStyle(SettingsActionStyle())
                    } else {
                        Button(L("浏览器登录")) {
                            NSWorkspace.shared.open(provider.loginURL)
                        }
                        .buttonStyle(SettingsActionStyle())
                    }
                }
            }

            if provider == .antigravity, store.antigravityAuthPhase != .idle {
                antigravityAuthPanel
            }

            // Inner quota progress panel
            VStack(alignment: .leading, spacing: 11) {
                if !snap.windows.isEmpty {
                    ForEach(snap.windows) { window in
                        quotaWindowBar(provider: provider, window: window)
                    }
                } else {
                    HStack(alignment: .center, spacing: 8) {
                        let emptyHint: String = {
                            switch provider {
                            case .antigravity:
                                return L("点击右上角「授权码登录」，通过 agy CLI 完成授权后即可读取配额")
                            case .grok:
                                return snap.isAuthenticated
                                    ? L("已检测到 Grok CLI 会话，暂未获取到每周额度数据")
                                    : L("未登录 Grok CLI：在终端运行 grok login，然后点击刷新")
                            case .codex, .claude:
                                return snap.isAuthenticated
                                    ? L("已登录账号，今日暂无本地配额窗口记录")
                                    : L("今日暂无本地配额窗口记录，可点右上角浏览器登录或启动本地客户端")
                            }
                        }()
                        Text(snap.todayTokens > 0 || snap.todaySessions > 0 ? snap.detailLine(mode: store.displayMode) : emptyHint)
                            .font(.system(size: 12))
                            .foregroundStyle(SettingsMetrics.muted)
                        Spacer(minLength: 8)
                        if snap.hasData {
                            Text(snap.compactReadout(mode: store.displayMode))
                                .font(.system(size: 13, weight: .semibold, design: .monospaced).monospacedDigit())
                                .foregroundStyle(SettingsMetrics.ink)
                        }
                    }
                }

                if snap.todayTokens > 0 || snap.todaySessions > 0 {
                    HStack(spacing: 10) {
                        if snap.todayTokens > 0 {
                            Label(LF("今日 %@", AIUsageFormat.tokens(snap.todayTokens)), systemImage: "chart.bar.fill")
                        }
                        if snap.todaySessions > 0 {
                            Label(LF("%d 个会话", snap.todaySessions), systemImage: "bubble.left.and.bubble.right")
                        }
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(SettingsMetrics.muted)
                    .padding(.top, snap.windows.isEmpty ? 0 : 2)
                }
            }
            .padding(12)
            .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.05), lineWidth: 0.6)
            )
        }
        .padding(14)
        .background(SettingsMetrics.raised, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(SettingsMetrics.divider, lineWidth: 0.7)
        )
        .shadow(color: .black.opacity(0.025), radius: 4, y: 1.5)
    }

    private func quotaWindowBar(provider: AIUsageProvider, window: AIUsageWindow) -> some View {
        let pct = window.displayPercent(mode: store.displayMode)
        let ratio = CGFloat(max(0, min(100, pct))) / 100.0
        let resetText = window.resetText()
        let barColor: Color = {
            if store.displayMode == .used {
                if pct >= 85 { return Color(hex: 0xEF4444) }
                if pct >= 65 { return Color(hex: 0xF59E0B) }
                return Color(hex: 0x059669)
            } else {
                if pct <= 15 { return Color(hex: 0xEF4444) }
                if pct <= 35 { return Color(hex: 0xF59E0B) }
                return Color(hex: 0x059669)
            }
        }()

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(window.label.contains(" · ") ? window.label : "\(provider.name) · \(window.label)")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(SettingsMetrics.ink)
                if !resetText.isEmpty {
                    Text("· \(resetText)")
                        .font(.system(size: 12))
                        .foregroundStyle(SettingsMetrics.muted)
                }
                Spacer(minLength: 8)
                Text("\(pct)%")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced).monospacedDigit())
                    .foregroundStyle(SettingsMetrics.ink)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.09))
                    if ratio > 0 {
                        Capsule()
                            .fill(barColor)
                            .frame(width: max(6, geo.size.width * ratio))
                    }
                }
            }
            .frame(height: 6)
        }
    }

    @ViewBuilder
    private var antigravityAuthPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch store.antigravityAuthPhase {
            case .idle:
                EmptyView()
            case .starting:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("正在获取 Google 授权链接…"))
                        .font(.system(size: 12))
                        .foregroundStyle(SettingsMetrics.muted)
                    Spacer()
                    Button(L("取消")) { store.cancelAntigravitySignIn() }
                        .buttonStyle(SettingsActionStyle())
                }
            case .waitingForCode(let url):
                Text(L("已在系统浏览器打开授权页，登录完成后复制授权码或回调链接粘贴到下方："))
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsMetrics.muted)
                HStack(spacing: 8) {
                    TextField(L("粘贴授权码或回调链接"), text: $antigravityCodeInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .onSubmit {
                            store.submitAntigravityAuthCode(antigravityCodeInput)
                        }
                    Button(L("提交授权码")) {
                        store.submitAntigravityAuthCode(antigravityCodeInput)
                    }
                    .buttonStyle(SettingsActionStyle())
                    .disabled(antigravityCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                HStack(spacing: 8) {
                    Button(L("重新打开浏览器")) {
                        NSWorkspace.shared.open(url)
                    }
                    .buttonStyle(SettingsActionStyle())
                    Button(L("取消")) {
                        antigravityCodeInput = ""
                        store.cancelAntigravitySignIn()
                    }
                    .buttonStyle(SettingsActionStyle())
                }
            case .verifying:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(L("正在验证授权码…"))
                        .font(.system(size: 12))
                        .foregroundStyle(SettingsMetrics.muted)
                }
            case .failed(let message):
                HStack(spacing: 8) {
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(hex: 0xDC2626))
                    Spacer()
                    Button(L("重试")) {
                        antigravityCodeInput = ""
                        store.startAntigravitySignIn()
                    }
                    .buttonStyle(SettingsActionStyle())
                    Button(L("关闭")) {
                        antigravityCodeInput = ""
                        store.cancelAntigravitySignIn()
                    }
                    .buttonStyle(SettingsActionStyle())
                }
            }
        }
        .padding(11)
        .background(SettingsMetrics.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color(hex: 0x3B82F6).opacity(0.22), lineWidth: 0.7)
        )
    }
}
