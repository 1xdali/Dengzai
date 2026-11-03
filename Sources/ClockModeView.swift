import SwiftUI

enum ClockControlPanel { case timer, sitting }
final class ClockControlsState: ObservableObject {
    @Published var writeHovered = false
    @Published var panel: ClockControlPanel?
}

struct ClockModeView: View {
    @ObservedObject var model: ClockModel
    var showsBorder = true
    var market: MarketStore? = nil
    @StateObject private var controls = ClockControlsState()
    let write: () -> Void
    let settings: () -> Void
    var body: some View {
        ClockView(header: marketHeader, footer: AnyView(footer), showsBorder: showsBorder).environmentObject(model)
    }
    private var marketHeader: AnyView {
        guard let market else { return AnyView(EmptyView()) }
        return AnyView(MarketHeaderView(store: market, theme: model.theme, scale: CGFloat(model.size.scale)))
    }
    private var footer: some View {
        VStack(spacing: 5) {
            if !model.timeTimerMode && (model.showsTimeProgress || model.focusActive || model.stopwatchActive) {
                Text(model.showsTimeProgress && model.depletionStyle == .disk ? model.progressTitle : model.focusActive || model.showsTimeProgress ? model.progressTitle + " · " + model.progressText : "秒表 · " + model.stopwatchText)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
            }
            toolbar
        }
    }
    private var toolbar: some View {
        HStack(spacing: 3) {
            Button { ClockClick.perform(write) } label: {
                PhosphorIcon("pencil-simple", size: 24)
                    .frame(width: 38, height: 32).contentShape(RoundedRectangle(cornerRadius: 11))
            }
            .buttonStyle(ClockWriteButtonStyle(accent: Color(hex: model.theme.glow), ink: Color(hex: model.theme.baseBottom), hovered: controls.writeHovered))
            .onHover { controls.writeHovered = $0 }
            .help("展开灯仔，编辑笔记").accessibilityLabel("切换到文本模式")
            Rectangle().fill(Color.white.opacity(0.16)).frame(width: 1, height: 16).padding(.horizontal, 2)
            tool(model.soundSuppressed ? "speaker-slash" : "speaker-high", help: model.muted ? "取消静音" : "静音") { model.muted.toggle() }
                .opacity(model.soundSuppressed ? 0.65 : 1)
                .accessibilityValue(model.muted ? "已静音" : model.callActive && model.autoMuteInCalls ? "通话中自动静音" : "声音已开启")
            tool("timer", help: "专注倒计时与秒表") { controls.panel = .timer }
            Button { ClockClick.perform { controls.panel = .sitting } } label: {
                HStack(spacing: 4) {
                    AnimatedHourglass(startedAt: model.sessionStart)
                    if model.showElapsed { Text(model.elapsedText).font(.system(size: 11, weight: .medium, design: .rounded)).monospacedDigit() }
                }.padding(.horizontal, 4).frame(minHeight: 28).contentShape(RoundedRectangle(cornerRadius: 7))
            }.buttonStyle(ClockToolButtonStyle()).help("久坐统计").accessibilityLabel("久坐统计").accessibilityValue("已坐 " + model.elapsedText)
            tool("gear", help: "时钟设置", action: settings)
        }
        .padding(.horizontal, 8).padding(.bottom, 8)
        .popover(isPresented: Binding(get: { controls.panel != nil }, set: { if !$0 { controls.panel = nil } }), arrowEdge: .bottom) {
            controlPanel
        }
    }
    private func tool(_ icon: String, text: String? = nil, help: String, action: @escaping () -> Void) -> some View {
        Button { ClockClick.perform(action) } label: {
            HStack(spacing: 4) {
                PhosphorIcon(icon, size: 20)
                if let text { Text(text).font(.system(size: 11, weight: .medium, design: .rounded)).monospacedDigit() }
            }.padding(.horizontal, text == nil ? 3 : 4).frame(minHeight: 28)
                .contentShape(RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(ClockToolButtonStyle()).help(help).accessibilityLabel(help)
    }
    private var controlPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(controls.panel == .sitting ? "久坐统计" : "专注与计时").font(.system(size: 14, weight: .semibold))
                Spacer()
                Button("完成") { controls.panel = nil }.keyboardShortcut(.cancelAction)
            }
            if controls.panel == .sitting {
                HStack(spacing: 12) {
                    AnimatedHourglass(startedAt: model.sessionStart, size: 36)
                        .foregroundStyle(Color(hex: model.theme.glow))
                    Text("已坐 \(model.elapsedText)").font(.system(size: 24, weight: .medium, design: .rounded)).monospacedDigit()
                }
                Text("站起来走走，再回来继续。")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                Toggle("在底栏显示时长", isOn: $model.showElapsed)
                Button("我活动过了，重新计时") { model.resetSession() }
            } else {
                if model.focusActive {
                    Text("剩余 \(model.focusRemaining)").monospacedDigit()
                    Button("结束本段专注") { model.stopFocus() }
                } else {
                    HStack {
                        Button("专注 25 分钟") { model.startFocus(minutes: 25); controls.panel = nil }
                        Button("50 分钟") { model.startFocus(minutes: 50); controls.panel = nil }
                    }
                }
                Divider()
                HStack {
                    Text(model.stopwatchActive ? model.stopwatchText : "秒表").monospacedDigit()
                    Spacer()
                    Button(model.stopwatchRunning ? "暂停" : model.stopwatchActive ? "继续" : "开始") { model.toggleStopwatch() }
                    Button("重置") { model.resetStopwatch() }.disabled(!model.stopwatchActive)
                }
            }
        }.font(.system(size: 12)).padding(16).frame(width: 250)
            .tint(Color(hex: model.theme.glow)).preferredColorScheme(.dark)
    }
}

struct ClockToolButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.white.opacity(configuration.isPressed ? 0.16 : 0.055), in: RoundedRectangle(cornerRadius: 7))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// A mode switch is the primary action; give it its own filled silhouette.
struct ClockWriteButtonStyle: ButtonStyle {
    let accent: Color
    let ink: Color
    var hovered: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(ink)
            .background(LinearGradient(colors: [accent, accent.opacity(0.82)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color.white.opacity(hovered ? 0.65 : 0.3), lineWidth: 1))
            .shadow(color: accent.opacity(configuration.isPressed ? 0.12 : hovered ? 0.4 : 0.22), radius: hovered ? 7 : 4, y: 2)
            .scaleEffect(reduceMotion ? 1 : configuration.isPressed ? 0.94 : hovered ? 1.035 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hovered)
    }
}
