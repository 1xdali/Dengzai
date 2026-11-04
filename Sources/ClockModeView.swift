import SwiftUI

enum ClockControlPanel: Equatable { case timer, sitting }
final class ClockControlsState: ObservableObject {
    @Published var writeHovered = false
    @Published var handleHovered = false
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
            .overlay(alignment: .top) {
                if market?.enabled != true {
                    Button { ClockClick.perform { NotchPreferences.shared.enabled = true } } label: {
                        Capsule().fill(Color.white.opacity(controls.handleHovered ? 1 : 0.42)).frame(width: 28, height: 3)
                            .animation(.easeOut(duration: 0.12), value: controls.handleHovered)
                            .frame(width: 44, height: 12).contentShape(Rectangle())
                    }.buttonStyle(.plain).padding(.top, 3)
                        .onHover { controls.handleHovered = $0 }
                        .accessibilityLabel("切换到 Notch 模式")
                }
            }
    }
    private var marketHeader: AnyView {
        guard let market, market.enabled else { return AnyView(EmptyView()) }
        return AnyView(HStack(spacing: 4) {
            Button { ClockClick.perform { NotchPreferences.shared.enabled = true } } label: {
                NotchModeIcon(size: 20)
                    .foregroundStyle(Color(hex: model.theme.glow).opacity(0.7))
                    .frame(width: 24, height: 26).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("切换到 Notch 模式")
            Rectangle().fill(Color.white.opacity(0.18)).frame(width: 1, height: 14).padding(.horizontal, 2)
            MarketHeaderView(store: market, theme: model.theme, scale: CGFloat(model.size.scale))
        }.padding(.horizontal, 8).padding(.top, 8))
    }
    private var footer: some View {
        VStack(spacing: 0) {
            toolbar
        }

    }
    private var toolbar: some View {
        HStack(spacing: 3) {
            Button { ClockClick.perform(write) } label: {
                PhosphorIcon("pencil-simple", size: 20).frame(width: 30, height: 28).contentShape(Rectangle())
            }.buttonStyle(ClockWriteButtonStyle(accent: Color(hex: model.theme.glow), ink: Color(hex: model.theme.baseBottom), hovered: controls.writeHovered, anticipation: ClockAnticipation.fraction(at: model.date) * model.intensity.scale))
                .onHover { controls.writeHovered = $0 }.accessibilityLabel("进入创作")
            Rectangle().fill(Color.white.opacity(0.14)).frame(width: 1, height: 14).padding(.horizontal, 2)
            tool(model.soundSuppressed ? "speaker-slash" : "speaker-high", help: model.muted ? "取消静音" : "静音") { AppleMusicStore.shared.toggleClockSound(model) }
                .opacity(model.soundSuppressed ? 0.65 : 1)
                .accessibilityValue(model.muted ? "已静音" : model.callActive && model.autoMuteInCalls ? "通话中自动静音" : "声音已开启")
            tool("timer", help: "专注倒计时与秒表") { controls.panel = .timer }
            PostureControl(model: model) { controls.panel = .sitting }
            tool("gear", help: "时钟设置", action: settings)
        }
        .padding(.horizontal, 8).padding(.bottom, 8)
        .background(ArrowlessControlPanel(selection: $controls.panel, content: AnyView(controlPanel)))
    }
    private func tool(_ icon: String, text: String? = nil, help: String, action: @escaping () -> Void) -> some View {
        Button { ClockClick.perform(action) } label: {
            HStack(spacing: 4) {
                PhosphorIcon(icon, size: 20)
                if let text { Text(text).font(.system(size: 11, weight: .medium, design: .rounded)).monospacedDigit() }
            }.padding(.horizontal, text == nil ? 3 : 4).frame(minHeight: 28)
                .contentShape(RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(ClockToolButtonStyle()).accessibilityLabel(help)
    }
    @ViewBuilder private var controlPanel: some View {
        if controls.panel == .timer {
            FocusTimerPanel(model: model) { controls.panel = nil }
        } else {
            PosturePanel(model: model) { controls.panel = nil }
        }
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
    var anticipation: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(ink)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous).fill(ClockAnticipation.gradient)
                    .opacity(anticipation).animation(.easeInOut(duration: 0.3), value: anticipation)
            }
            .background(LinearGradient(colors: [accent, accent.opacity(0.82)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color.white.opacity(hovered ? 0.65 : 0.3), lineWidth: 1))
            .shadow(color: (anticipation > 0 ? ClockAnticipation.glowRed : accent).opacity(configuration.isPressed ? 0.12 : hovered ? 0.4 : 0.22), radius: hovered ? 7 : 4, y: 2)
            .scaleEffect(reduceMotion ? 1 : configuration.isPressed ? 0.94 : hovered ? 1.035 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hovered)
    }
}
