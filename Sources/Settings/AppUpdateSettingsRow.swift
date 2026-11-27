import Combine
import SwiftUI

struct AppUpdateSettingsRow: View {
    @ObservedObject var updates: AppUpdates

    var body: some View {
        SettingsRow(title: "软件更新", detail: detail) {
            if updates.isEnabled {
                switch updates.state {
                case .idle, .current:
                    Button(action: updates.check) { Label(L("检查更新"), systemImage: "arrow.clockwise") }
                        .buttonStyle(SettingsActionStyle()).disabled(updates.isProbing)
                case .available:
                    Button(L("下载更新"), action: updates.download).buttonStyle(SettingsActionStyle(role: .prominent))
                case .ready, .retryRestart:
                    Button(L("重启更新"), action: updates.restart).buttonStyle(SettingsActionStyle(role: .prominent))
                case .failure:
                    Button(L("重试"), action: updates.check).buttonStyle(SettingsActionStyle())
                case .downloading:
                    if let progress = updates.progress {
                        ProgressView(value: progress).frame(width: 92).accessibilityLabel(L("下载更新进度"))
                    } else { spinner }
                case .checking, .preparing, .restarting:
                    spinner
                }
            }
        }
    }

    private var spinner: some View {
        ProgressView().controlSize(.small).accessibilityHidden(true)
    }

    private var detail: String {
        guard updates.isEnabled else { return L("当前版本未启用应用内更新。") }
        switch updates.state {
        case .idle: return L("检查是否有新版灯仔。")
        case .checking: return L("正在检查更新…")
        case .current: return L("已是最新版本。")
        case .available(let version): return LF("发现新版本 %@。", version)
        case .downloading:
            if let progress = updates.progress { return LF("下载中… %@", progress.formatted(.percent.precision(.fractionLength(0)))) }
            return L("下载中…")
        case .preparing: return L("正在验证并准备更新…")
        case .ready: return L("下载完成，重启灯仔即可更新。")
        case .restarting: return L("正在重启灯仔…")
        case .retryRestart: return L("灯仔尚未退出，可以重新尝试。")
        case .failure(let message): return message
        }
    }
}

/// Keeps progress callbacks local to the update row. The sidebar only observes badge changes.
struct AppUpdateSidebarBadge: View {
    var shouldProbe = true
    var compact = false
    @State private var badge = AppUpdates.shared.state.badge

    var body: some View {
        Group {
            if let badge {
                Image(systemName: badge.symbol)
                    .font(.system(size: compact ? 11 : 18, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.trailing, compact ? 1 : 8)
                    .help(badge.text)
                    .accessibilityLabel(badge.text)
                    .accessibilityIdentifier("app-update-sidebar-badge")
                    .allowsHitTesting(false)
            }
        }
        .onReceive(AppUpdates.shared.$state.map(\.badge).removeDuplicates()) { badge = $0 }
        .task(id: shouldProbe) { if shouldProbe { AppUpdates.shared.probeOnce() } }
    }
}
