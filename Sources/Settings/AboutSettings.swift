import AppKit
import SwiftUI

struct AboutSettingsView: View {
    let icon: Image
    let version: String

    var body: some View {
        VStack(spacing: 14) {
            identity
            SettingsCard {
                AppUpdateSettingsRow(updates: .shared)
                SettingsRow(title: "新手引导") {
                    Button(L("查看新手引导")) {
                        NSApp.sendAction(#selector(AppDelegate.showOnboarding), to: NSApp.delegate, from: nil)
                    }
                    .buttonStyle(SettingsActionStyle())
                }
            }
            SettingsCard { OpenSourceCreditsView() }
        }
    }

    private var identity: some View {
        VStack(spacing: 4) {
            icon.resizable().scaledToFit().frame(width: 64, height: 64)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            Text(L("灯仔"))
                .font(.system(size: 28, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text(version)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(SettingsMetrics.muted)
        }
        .foregroundStyle(SettingsMetrics.ink)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
    }
}
