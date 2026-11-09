import SwiftUI
import AppKit

struct UnifiedSettingsView: View {
    @ObservedObject var store: NoteStore
    @ObservedObject var modes: ModeState
    let clock: ClockModel
    @ObservedObject var clockPalette: ClockPaletteState
    var market: MarketStore? = nil
    @ObservedObject var startup = LaunchAtLoginStore.shared
    @ObservedObject private var theme = ThemeStore.shared
    private var palette: ThemePalette { modes.settingsTab.palette(text: theme.palette, clock: clockPalette.theme) }
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                SettingsModeSlider(selection: $modes.settingsTab, palette: palette, indicator: modes.tabIndicator)
                    .frame(maxWidth: 196).frame(height: 30)
                Spacer(minLength: 8)
                Button("完成") {
                    modes.closeSettings(store)
                }
                    .buttonStyle(GhostButton(ink: palette.ink, accent: palette.accent))
                    .keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 20)
            if modes.settingsTab == .text { SettingsView(embedded: true, store: store) }
            else { ClockSettingsView(model: clock, market: market) }
            startupControl
        }
        .onAppear { startup.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in startup.refresh() }
        .foregroundStyle(palette.ink).tint(palette.accent)
            .preferredColorScheme(palette.isDark ? .dark : .light)
    }
    private var startupControl: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("开机自启动").font(.system(size: 12))
                Spacer(minLength: 8)
                Toggle("开机自启动", isOn: Binding(get: { startup.state.requested }, set: { value in
                    Task { await startup.setEnabled(value) }
                }))
                .labelsHidden().toggleStyle(.switch).controlSize(.small).fixedSize()
                .disabled(startup.busy)
                .accessibilityValue(startup.state == .requiresApproval ? "等待系统允许" : startup.state == .enabled ? "已开启" : "已关闭")
            }.frame(minHeight: 30)
            if startup.state == .requiresApproval || startup.message != nil {
                HStack(alignment: .top, spacing: 8) {
                    Text(startup.message ?? "需在系统登录项中允许。")
                        .font(.system(size: 10)).foregroundStyle(startup.message == nil ? palette.muted : palette.danger)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("前往设置") { startup.openSettings() }.buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accent)
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
        .background(palette.panel, in: RoundedRectangle(cornerRadius: 9))
        .padding(.horizontal, 20).padding(.bottom, 12)
    }

}

struct ClockSettingsView: View {
    @ObservedObject var model: ClockModel
    var market: MarketStore? = nil
    private var p: ThemePalette { .glint(model.theme) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                NotchDisplaySettingsCard(palette: p)
                section("专注航程", detail: "工作即出发，休息即抵达") {
                    FlightPreferences(palette: p)
                }
                if let market {
                    section("合约行情") { MarketSettingsView(store:market,palette:p) }
                }
                if !model.timeTimerMode {
                    section("时间进度", detail: "显示距下次提醒或整点的剩余时间；专注航程按实际投入正向记录。") {
                        choiceRow("显示样式", options: [(0, "关闭"), (1, "环形"), (2, "圆盘")], selection: Binding(get: { model.showDepletion ? model.depletionStyle.rawValue + 1 : 0 }, set: { value in
                            model.showDepletion = value != 0
                            if value != 0 { model.depletionStyleRaw = value - 1 }
                        }))
                        if model.showDepletion {
                            Text(model.depletionStyle == .ring ? "沿整个时钟窗口外缘显示剩余进度。" : "小圆盘位于时间右侧，不额外占用下方空间。")
                                .font(.system(size: 10)).foregroundStyle(p.muted)
                        }
                    }
                }
                section("提醒与声音", detail: "在创作和设置页保持安静") {
                    HStack(spacing: 12) {
                        Text("定时提醒").foregroundStyle(p.ink.opacity(0.85))
                        Spacer(minLength: 8)
                        Picker("定时提醒", selection: $model.nudgeInterval) {
                            Text("关闭").tag(0)
                            ForEach([15, 25, 30, 60], id: \.self) { Text("每 \($0) 分钟").tag($0) }
                        }.labelsHidden().pickerStyle(.menu).fixedSize()
                    }.frame(maxWidth: .infinity)
                    switchRow("平静模式", isOn: $model.calmMode)
                    if !model.calmMode {
                        choiceRow("提醒强度", options: FlashIntensity.allCases.map { ($0, $0.label) }, selection: $model.intensity)
                    }
                    switchRow("静音", isOn: $model.muted)
                    switchRow("通话时自动静音", isOn: $model.autoMuteInCalls)
                    Text("系统开启“减少动态效果”时，自动停用闪光脉冲。")
                        .font(.system(size: 10)).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true)
                }
            }.padding(.horizontal, 20).padding(.bottom, 18)
        }.font(.system(size: 12)).tint(p.accent)
            .toggleStyle(.switch).controlSize(.small)
    }
    private func switchRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Text(title).foregroundStyle(p.ink.opacity(0.85)).accessibilityHidden(true)
            Spacer(minLength: 8)
            Toggle(title, isOn: isOn).labelsHidden().fixedSize()
                .accessibilityLabel(title)
        }.frame(maxWidth: .infinity)
    }
    private func choiceRow<Value: Hashable>(_ title: String, options: [(Value, String)], selection: Binding<Value>) -> some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(p.ink.opacity(0.85))
            Spacer(minLength: 4)
            HStack(spacing: 2) {
                ForEach(options, id: \.0) { value, label in
                    Button { selection.wrappedValue = value } label: {
                        Text(label).font(.system(size: 11, weight: selection.wrappedValue == value ? .semibold : .regular))
                            .foregroundStyle(selection.wrappedValue == value ? p.ink : p.muted)
                            .padding(.horizontal, 8).frame(height: 25)
                            .background(selection.wrappedValue == value ? p.cardStrong : .clear, in: RoundedRectangle(cornerRadius: 6))
                    }.buttonStyle(.plain).accessibilityAddTraits(selection.wrappedValue == value ? .isSelected : [])
                }
            }.padding(2).background(p.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 8)).fixedSize()
        }
    }
    private func section<Content: View>(_ title: String, detail: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        SettingsSection(title: title, detail: detail, palette: p, content: content)
    }
}

struct SettingsSection<Content: View>: View {
    let title: String
    var detail: String? = nil
    let palette: ThemePalette
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 12, weight: .semibold))
                if let detail { Text(detail).font(.system(size: 10)).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true) }
            }
            content()
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.panel, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.ink.opacity(0.06), lineWidth: 0.8))
    }
}

/// Shared appearance controls live with theme selection, rather than general settings.
struct ClockAppearanceControls: View {
    @ObservedObject var model: ClockModel
    private var p:ThemePalette { .glint(model.theme) }
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
                    choiceRow("显示方式", options: [(false, "数字时钟"), (true, "分钟表盘")], selection: $model.timeTimerMode)
                    choiceRow("窗口大小", options: ClockSize.allCases.map { ($0, $0.label) }, selection: $model.size)
                    if model.timeTimerMode {
                        choiceRow("表盘配色", options: DialAppearance.allCases.map { ($0, $0.label) }, selection: $model.dialAppearance)
                        HStack {
                            Spacer()
                            TimeTimerFace(fraction: model.dialFraction, size: 136, accent: Color(hex: model.theme.glow), appearance: model.dialAppearance)
                            Spacer()
                        }.padding(10).background(Color(hex: model.theme.baseBottom), in: RoundedRectangle(cornerRadius: 9))
                        Text("色块表示还剩多少分钟，刻度始终是 0–60 分钟；下方同时显示剩余时间和当前时间。")
                            .font(.system(size: 10)).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true)
                    } else {
                        choiceRow("数字字体", options: ClockFontStyle.allCases.map { ($0, $0.label) }, selection: $model.fontStyle)
                            .disabled(model.theme.isPhosphor)
                            .opacity(model.theme.isPhosphor ? 0.4 : 1)
                        if model.theme.isPhosphor { Text("终端主题固定使用等宽字体").font(.system(size: 10)).foregroundStyle(p.muted) }
                        ClockDigits(text: "12:30", size: 28, style: model.fontStyle, terminal:model.theme.isPhosphor)
                            .foregroundStyle(Color(hex: model.theme.glow))
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                            .background(Color(hex: model.theme.baseBottom), in: RoundedRectangle(cornerRadius: 8))
                        switchRow("24 小时制", isOn: $model.use24Hour)
                        switchRow("显示秒数", isOn: Binding(get: { model.numberVisibility == .full }, set: { model.numberVisibilityRaw = ($0 ? NumberVisibility.full : .hideSeconds).rawValue }))
                    }

        }.font(.system(size:12)).toggleStyle(.switch).controlSize(.small)
    }
    private func switchRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Text(title).foregroundStyle(p.ink.opacity(0.85)).accessibilityHidden(true)
            Spacer(minLength: 8)
            Toggle(title, isOn: isOn).labelsHidden().fixedSize()
                .accessibilityLabel(title)
        }.frame(maxWidth: .infinity)
    }
    private func choiceRow<Value: Hashable>(_ title: String, options: [(Value, String)], selection: Binding<Value>) -> some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(p.ink.opacity(0.85))
            Spacer(minLength: 4)
            HStack(spacing: 2) {
                ForEach(options, id: \.0) { value, label in
                    Button { selection.wrappedValue = value } label: {
                        Text(label).font(.system(size: 11, weight: selection.wrappedValue == value ? .semibold : .regular))
                            .foregroundStyle(selection.wrappedValue == value ? p.ink : p.muted)
                            .padding(.horizontal, 8).frame(height: 25)
                            .background(selection.wrappedValue == value ? p.cardStrong : .clear, in: RoundedRectangle(cornerRadius: 6))
                    }.buttonStyle(.plain).accessibilityAddTraits(selection.wrappedValue == value ? .isSelected : [])
                }
            }.padding(2).background(p.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 8)).fixedSize()
        }
    }

}
