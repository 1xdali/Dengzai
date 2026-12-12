import AppKit
import SwiftUI

struct AboutSettingsView: View {
    let icon: Image
    let version: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nightOverride: Bool?
    @State private var hovering = false
    private var night: Bool { nightOverride ?? (scheme == .dark) }
    private var action: String { night ? L("切换到白昼") : L("点亮夜灯") }

    var body: some View {
        VStack(spacing: 16) {
            identity
            SettingsCard {
                AppUpdateSettingsRow(updates: .shared)
                SettingsRow(title: "新手引导") {
                    Button(L("查看新手引导")) {
                        NSApp.sendAction(#selector(AppDelegate.showOnboarding), to: NSApp.delegate, from: nil)
                    }.buttonStyle(SettingsActionStyle())
                }
            }
            SettingsCard { OpenSourceCreditsView() }
        }
    }

    private func toggleLight() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) { nightOverride = !night }
    }

    private var identity: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(spacing: 6) {
            Button(action: toggleLight) {
                icon.resizable().interpolation(.high).scaledToFit().frame(width: 92, height: 92)
                    .shadow(color: .black.opacity(0.16), radius: 6, y: 5)
                    .offset(y: hovering && !reduceMotion ? -3 : 0)
                    .animation(.easeOut(duration: 0.16), value: hovering)
            }.buttonStyle(.plain).help(action).accessibilityLabel(action).onHover { hovering = $0 }
            Text(L("灯仔")).font(.system(size: 30, weight: .medium, design: .serif)).accessibilityAddTraits(.isHeader)
            Text(L("一盏留在桌面上的小灯。")).font(.system(size: 14))
            HStack(spacing: 8) {
                Text(version)
                if let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String {
                    Text("·").accessibilityHidden(true)
                    Text("Build \(build)")
                }
            }.font(.system(size: 11, design: .monospaced)).opacity(0.76).padding(.top, 6)
        }.foregroundStyle(Color(hex: night ? 0xFFF4D9 : 0x1C302A))
            .padding(.vertical, 22).frame(maxWidth: .infinity)
            .background {
                DaylightBackdrop(dark: false)
                DaylightBackdrop(dark: true).opacity(night ? 1 : 0)
                RadialGradient(colors: [Color(hex: 0xFFC36B).opacity(0.52), .clear],
                               center: UnitPoint(x: 0.5, y: 0.26), startRadius: 4, endRadius: 124)
                    .opacity(night ? 1 : 0)
            }
            .clipShape(shape).overlay(shape.strokeBorder(SettingsMetrics.divider, lineWidth: 0.75))
            .overlay(alignment: .topTrailing) {
                Button(action: toggleLight) {
                    Image(systemName: night ? "moon.stars.fill" : "sun.max.fill").font(.system(size: 15))
                        .foregroundStyle(Color(hex: night ? 0xFAD994 : 0x976333))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).help(action).accessibilityHidden(true)
            }
    }
}
