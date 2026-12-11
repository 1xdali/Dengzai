import AppKit
import SwiftUI

struct GeneralSettingsView: View {
    let palette: ThemePalette

    @ObservedObject private var startup = LaunchAtLoginStore.shared
    @ObservedObject private var presence = AppPresenceStore.shared
    @ObservedObject private var language = AppLanguageStore.shared
    @ObservedObject private var appIcons = AppIconStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                desktopPresenceHeroCard
                SettingsCard { AppIconGallery() }
            }
            .padding(.horizontal, SettingsMetrics.pageInset)
            .padding(.top, 8)
            .padding(.bottom, SettingsMetrics.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear {
            startup.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            startup.refresh()
        }
    }

    private var desktopPresenceHeroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                Circle()
                    .fill(Color(hex: 0xBA6847))
                    .frame(width: 7, height: 7)
                Text("DESKTOP PRESENCE")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(SettingsMetrics.ink)
                Text("·")
                    .foregroundStyle(SettingsMetrics.muted.opacity(0.6))
                Text(L("决定灯仔如何驻留在你的 macOS 桌面"))
                    .font(SettingsMetrics.caption)
                    .foregroundStyle(SettingsMetrics.muted)
                    .lineLimit(1)
                Spacer(minLength: 8)
                loginLaunchChip
            }

            if let message = startup.message {
                Text(L(message))
                    .font(SettingsMetrics.caption)
                    .foregroundStyle(Color(hex: 0xCE2828))
            }

            if startup.state == .requiresApproval {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color(hex: 0xD97706))
                    Text(L("等待系统允许：请在系统设置的「登录项」中允许灯仔"))
                        .font(SettingsMetrics.caption)
                        .foregroundStyle(SettingsMetrics.ink)
                    Spacer(minLength: 8)
                    Button(L("打开系统设置")) { startup.openSettings() }
                        .buttonStyle(SettingsActionStyle(horizontalPadding: 10))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color(hex: 0xF59E0B).opacity(0.11), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }

            HStack(spacing: 10) {
                ForEach(AppPresence.allCases) { mode in
                    presenceModeCard(mode)
                }
            }

            HStack(spacing: 10) {
                Text(L("界面语言"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SettingsMetrics.muted)
                Spacer(minLength: 4)
                HStack(spacing: 5) {
                    ForEach(AppLanguage.allCases) { item in
                        let selected = language.selection == item
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                language.selection = item
                            }
                        } label: {
                            Text(item.menuTitle)
                                .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? SettingsMetrics.ink : SettingsMetrics.muted)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(
                                    selected ? Color.white : Color.black.opacity(0.045),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            selected ? Color.black.opacity(0.14) : Color.black.opacity(0.05),
                                            lineWidth: selected ? 0.9 : 0.5
                                        )
                                )
                                .shadow(color: Color.black.opacity(selected ? 0.05 : 0), radius: 2, x: 0, y: 1)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.top, 2)
        }
        .padding(16)
        .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.black.opacity(0.07), lineWidth: 0.75)
        )
    }

    private var loginLaunchChip: some View {
        let on = startup.state.requested
        return Button {
            guard !startup.busy else { return }
            Task { await startup.setEnabled(!on) }
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(on ? Color(hex: 0x16A34A) : Color.black.opacity(0.20))
                    .frame(width: 6.5, height: 6.5)
                Text(L("登录时启动"))
                    .font(.system(size: 11.5, weight: on ? .semibold : .medium))
                    .foregroundStyle(on ? SettingsMetrics.ink : SettingsMetrics.muted)
                Text(on ? L("开") : L("关"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(on ? Color(hex: 0x16A34A) : SettingsMetrics.muted.opacity(0.75))
            }
            .padding(.horizontal, 10)
            .frame(height: 25)
            .background(on ? Color.white : Color.black.opacity(0.055), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(on ? Color.black.opacity(0.12) : Color.black.opacity(0.06), lineWidth: 0.7)
            )
        }
        .buttonStyle(.plain)
        .disabled(startup.busy)
        .opacity(startup.busy ? 0.55 : 1)
    }

    private func presenceModeCard(_ mode: AppPresence) -> some View {
        let selected = presence.mode == mode
        let showsMenuBar = mode == .both || mode == .menuBar
        let showsDock = mode == .both || mode == .dock
        let subtitle: String = {
            switch mode {
            case .both: return L("全场景最顺手")
            case .dock: return L("菜单栏零占用")
            case .menuBar: return L("后台静默常驻")
            }
        }()

        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                presence.mode = mode
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                miniMacDesktopPreview(showsMenuBar: showsMenuBar, showsDock: showsDock, selected: selected)

                HStack(alignment: .center, spacing: 4) {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(mode.title)
                            .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? SettingsMetrics.ink : SettingsMetrics.muted)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.system(size: 10.5))
                            .foregroundStyle(SettingsMetrics.muted.opacity(0.85))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Color(hex: 0xBA6847))
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                selected ? Color.white : Color.black.opacity(0.035),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        selected ? Color(hex: 0xBA6847).opacity(0.8) : Color.black.opacity(0.06),
                        lineWidth: selected ? 1.25 : 0.65
                    )
            )
            .shadow(color: Color.black.opacity(selected ? 0.06 : 0), radius: 5, x: 0, y: 2)
        }
        .buttonStyle(.plain)
    }

    private func miniMacDesktopPreview(showsMenuBar: Bool, showsDock: Bool, selected: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: selected
                            ? [Color(hex: 0xEAE6DF), Color(hex: 0xDCD7CE)]
                            : [Color(hex: 0xECECEB), Color(hex: 0xE2E2E0)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            VStack(spacing: 0) {
                HStack(spacing: 3) {
                    Circle().fill(Color.black.opacity(0.18)).frame(width: 3, height: 3)
                    RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.12)).frame(width: 14, height: 2.5)
                    Spacer()
                    if showsMenuBar {
                        Circle()
                            .fill(Color(hex: 0xF04A1A))
                            .frame(width: 5.5, height: 5.5)
                            .shadow(color: Color(hex: 0xF04A1A).opacity(0.45), radius: 2)
                    }
                    RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.16)).frame(width: 10, height: 2.5)
                }
                .padding(.horizontal, 6)
                .frame(height: 11)
                .background(Color.white.opacity(0.75))

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2.5).fill(Color.black.opacity(0.12)).frame(width: 11, height: 11)
                    if showsDock {
                        Image(nsImage: appIcons.image(for: appIcons.selected))
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .frame(width: 15, height: 15)
                            .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
                    } else {
                        RoundedRectangle(cornerRadius: 2.5).fill(Color.black.opacity(0.08)).frame(width: 11, height: 11)
                    }
                    RoundedRectangle(cornerRadius: 2.5).fill(Color.black.opacity(0.12)).frame(width: 11, height: 11)
                }
                .padding(.horizontal, 7)
                .frame(height: 19)
                .background(Color.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.5)
                )
                .padding(.bottom, 5)
            }
        }
        .frame(height: 62)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.6)
        )
    }
}
