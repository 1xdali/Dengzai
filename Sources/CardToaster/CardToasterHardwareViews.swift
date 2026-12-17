import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 右侧机械拉杆（非线性阻尼 + 5 档棘轮刻度 + 机械音效）

struct CardToasterLever: View {
    let offset: CGFloat
    let onBegin: () -> Void
    let onClick: () -> Void
    let onPull: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var leverOffset: CGFloat = 0
    @State private var tracking = false
    @State private var dragging = false
    @State private var lastNotch = -1
    @State private var triggered = false

    private var displayedOffset: CGFloat { tracking ? leverOffset : offset + leverOffset }
    private let triggerThreshold: CGFloat = 32

    private func dampedTravel(_ rawY: CGFloat) -> CGFloat {
        guard rawY > 0 else { return 0 }
        if rawY <= 56 { return (1.0 - pow(1.0 - rawY / 56.0, 1.55)) * 48.0 }
        return 48.0 + 6.0 * (1.0 - exp(-(rawY - 56.0) / 38.0))
    }

    var body: some View {
        let litCount = displayedOffset > 2 ? min(5, Int(displayedOffset / 9.5) + 1) : 0
        ZStack(alignment: .topLeading) {
            VStack(spacing: 11) {
                ForEach(0..<5, id: \.self) { i in
                    let lit = i < litCount
                    Capsule()
                        .fill(lit ? SpecimenPalette.vermilion.opacity(i == 4 ? 1 : 0.88) : Color(hex: 0x62655E).opacity(i == 4 ? 0.85 : 0.42))
                        .frame(width: i == 4 ? 5.5 : 3.5, height: lit ? 1.3 : 1)
                }
            }.offset(x: -3, y: 14)

            ZStack {
                Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0x8F928A), Color(hex: 0xECEEE8)], startPoint: .leading, endPoint: .trailing)).frame(width: 9.5, height: 82)
                Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0x09090B), Color(hex: 0x1F2024)], startPoint: .leading, endPoint: .trailing)).frame(width: 6.5, height: 78)
                    .overlay(Capsule(style: .continuous).strokeBorder(.black.opacity(0.75), lineWidth: 0.7))
            }.offset(x: 3.5, y: 2)

            HStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xE6E9E2), Color(hex: 0x9CA198), Color(hex: 0x5E625B)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 12, height: 6)
                    .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(.black.opacity(0.25), lineWidth: 0.4))
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(LinearGradient(stops: [.init(color: Color(hex: 0xFF834D), location: 0), .init(color: SpecimenPalette.vermilion, location: 0.42),
                                                     .init(color: Color(hex: 0xC63208), location: 0.85), .init(color: Color(hex: 0x9C2404), location: 1)], startPoint: .top, endPoint: .bottom))
                    Capsule().fill(.white.opacity(dragging ? 0.44 : 0.34)).frame(width: 18, height: 2.2).offset(y: -4.2)
                    HStack(spacing: 3.5) {
                        ForEach(0..<3, id: \.self) { _ in
                            Capsule().fill(.black.opacity(0.22)).frame(width: 1, height: 7)
                                .overlay(Capsule().fill(.white.opacity(0.22)).frame(width: 0.6, height: 7).offset(x: 0.7))
                        }
                    }.offset(x: 2, y: 0.5)
                }
                .frame(width: 27, height: 16)
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .black.opacity(0.32)], startPoint: .top, endPoint: .bottom), lineWidth: 0.7))
                .scaleEffect(dragging ? 0.97 : 1)
                .shadow(color: .black.opacity(0.28), radius: 2.5, y: 1.5)
            }.offset(x: 6, y: 8 + displayedOffset)
        }
        .frame(width: 50, height: 92, alignment: .topLeading)
        .background(LeverDragBlocker()).contentShape(Rectangle())
        .help(L("下拉或点按拉杆，随机吐出一张小卡"))
        .highPriorityGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if !tracking { tracking = true; onBegin() }
                    if !dragging && abs(v.translation.height) >= 2 { dragging = true }
                    let travel = dampedTravel(v.translation.height)
                    leverOffset = travel
                    let notch = min(4, Int(travel / 9.5))
                    if notch > lastNotch && travel >= 7 {
                        lastNotch = notch
                        CardToasterSound.shared.playRatchetNotch(step: notch)
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    } else if notch < lastNotch { lastNotch = notch }
                    if travel >= triggerThreshold && !triggered {
                        triggered = true
                        CardToasterSound.shared.playLatchClick()
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    }
                }
                .onEnded { v in
                    let fire = leverOffset >= triggerThreshold || triggered
                    dragging = false; lastNotch = -1; triggered = false
                    withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.76)) { leverOffset = 0 }
                    tracking = false
                    if hypot(v.translation.width, v.translation.height) < 4 { onClick(); return }
                    if fire { CardToasterSound.shared.playSpringPop(); onPull() }
                }
        )
        .padding(.bottom, 28)
    }
}

// MARK: - 统一实体 3D 陶瓷按键样式 & 桥接辅助视图

struct TactileKeyStyle: ButtonStyle {
    let compact: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        let rim: CGFloat = compact ? -1.2 : -1.6
        let wallY: CGFloat = pressed ? (compact ? 0.2 : 0.3) : (compact ? 1.1 : 1.4)
        let shape = Capsule(style: .continuous)
        configuration.label
            .opacity(isEnabled ? 1 : 0.55)
            .background {
                ZStack {
                    shape.fill(Color(hex: 0x8F8C84).opacity(compact ? 0.45 : 0.55)).padding(rim)
                        .overlay(shape.strokeBorder(LinearGradient(colors: [.black.opacity(0.22), .white.opacity(0.84)], startPoint: .top, endPoint: .bottom), lineWidth: 0.65).padding(rim))
                    shape.fill(Color(hex: 0xC6C2B8)).offset(y: wallY)
                        .shadow(color: .black.opacity(pressed ? 0.07 : 0.20), radius: pressed ? 0.4 : 1.3, y: pressed ? 0.25 : 0.95)
                    shape.fill(LinearGradient(colors: [Color(hex: 0xFCFBF8), Color(hex: 0xE7E3DA)], startPoint: .top, endPoint: .bottom))
                        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.92), Color(hex: 0xB8B4AA).opacity(0.68)], startPoint: .top, endPoint: .bottom), lineWidth: 0.68))
                }
            }
            .offset(y: pressed ? (compact ? 0.9 : 1.1) : 0)
            .contentShape(shape)
    }
}

struct BraunVentGrid: View {
    var body: some View {
        Canvas { ctx, _ in
            for r in 0..<3 {
                for c in 0..<8 {
                    let x = CGFloat(c) * 5.4 + 1, y = CGFloat(r) * 5.4 + 1
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(Color(hex: 0x6E6B63).opacity(0.45)))
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y + 0.75, width: 2, height: 1.3)), with: .color(.white.opacity(0.65)))
                }
            }
        }
    }
}

struct HardwareDockShareKey: View {
    let icon: String
    let help: String
    let share: (NSView) -> Void
    @State private var anchorView: NSView?

    var body: some View {
        Button { if let anchorView { share(anchorView) } } label: {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(hex: 0x3F3E3A)).frame(width: 28, height: 28)
        }
        .buttonStyle(TactileKeyStyle(compact: false))
        .background(AnchorViewResolver(anchor: $anchorView))
        .help(help)
    }
}

struct AnchorViewResolver: NSViewRepresentable {
    @Binding var anchor: NSView?
    func makeNSView(context: Context) -> NSView { let v = NSView(); DispatchQueue.main.async { anchor = v }; return v }
    func updateNSView(_ nsView: NSView, context: Context) { if anchor !== nsView { DispatchQueue.main.async { anchor = nsView } } }
}

struct LeverDragBlocker: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NonDraggableView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
    private final class NonDraggableView: NSView { override var mouseDownCanMoveWindow: Bool { false } }
}

// MARK: - Metal 缓存硬件静物层 & 状态隔离高频子视图

struct ToasterChassisBackdrop: View, Equatable {
    let shellWidth: CGFloat
    let shellHeight: CGFloat
    let slotWidth: CGFloat

    var body: some View {
        let shell = RoundedRectangle(cornerRadius: 29, style: .continuous)
        ZStack(alignment: .top) {
            Capsule(style: .continuous).fill(.black.opacity(0.11)).frame(width: shellWidth - 44, height: 10)
                .blur(radius: 10).offset(y: shellHeight - 1).allowsHitTesting(false)

            HStack { rubberFoot; Spacer(); rubberFoot }.frame(width: shellWidth - 64).offset(y: shellHeight - 4.5)

            shell
                .fill(LinearGradient(stops: [.init(color: Color(hex: 0xF1F2EE), location: 0), .init(color: Color(hex: 0xDCDED8), location: 0.18),
                                             .init(color: Color(hex: 0xC6C8C1), location: 0.58), .init(color: Color(hex: 0xA8ABA3), location: 1)], startPoint: .top, endPoint: .bottom))
                .overlay(Image(nsImage: ClockMetalGrain.image).resizable().opacity(0.15).clipShape(shell))
                .overlay(shell.fill(LinearGradient(colors: [.white.opacity(0.26), .clear, .black.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                .overlay(shell.inset(by: 0.5).strokeBorder(LinearGradient(colors: [.white.opacity(0.92), .white.opacity(0.22), Color(hex: 0x6E716A).opacity(0.65)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .overlay(shell.inset(by: 2.2).strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .clear, .black.opacity(0.14)], startPoint: .top, endPoint: .bottom), lineWidth: 0.6))
                .frame(width: shellWidth, height: shellHeight)
                .shadow(color: .black.opacity(0.11), radius: 2, y: 1.5)
                .shadow(color: .black.opacity(0.09), radius: 18, y: 10)

            ZStack {
                Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0x9C9F97), Color(hex: 0xE6E8E2)], startPoint: .top, endPoint: .bottom)).frame(width: slotWidth + 6, height: 18)
                Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0x060607), Color(hex: 0x161619), Color(hex: 0x242429)], startPoint: .top, endPoint: .bottom)).frame(width: slotWidth, height: 13)
                    .overlay(Capsule(style: .continuous).strokeBorder(.black.opacity(0.72), lineWidth: 1))
            }.padding(.top, 9).offset(x: -11)
        }
        .frame(width: shellWidth, height: shellHeight)
        .padding(.horizontal, 48).padding(.top, 32).padding(.bottom, 50)
        .drawingGroup()
        .padding(.horizontal, -48).padding(.top, -32).padding(.bottom, -50)
    }

    private var rubberFoot: some View {
        Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0x2C2D2B), Color(hex: 0x141514)], startPoint: .top, endPoint: .bottom))
            .frame(width: 28, height: 6.5).shadow(color: .black.opacity(0.28), radius: 2.2, y: 1.5)
    }
}

struct ToasterFrontFaceBackdrop: View, Equatable {
    let frontWidth: CGFloat
    let frontHeight: CGFloat

    var body: some View {
        let face = RoundedRectangle(cornerRadius: 22, style: .continuous)
        ZStack(alignment: .bottomLeading) {
            face
                .fill(LinearGradient(stops: [.init(color: Color(hex: 0xFAF9F5), location: 0), .init(color: Color(hex: 0xF3F0E9), location: 0.45), .init(color: Color(hex: 0xE7E3D9), location: 1)], startPoint: .top, endPoint: .bottom))
                .overlay(Image(nsImage: ClockMetalGrain.image).resizable().opacity(0.04).clipShape(face))
                .overlay(face.strokeBorder(Color(hex: 0x7A7D76).opacity(0.24), lineWidth: 0.8))
                .overlay(face.inset(by: 0.9).strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.18), .black.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 0.9))
            VStack(alignment: .leading, spacing: 6) {
                BraunVentGrid().frame(width: 44, height: 14)
                Text("Delight").font(.system(size: 9.5, weight: .semibold, design: .monospaced)).tracking(1.1).foregroundStyle(Color(hex: 0x7D7A72).opacity(0.78))
            }.padding(.leading, 16).padding(.bottom, 13)
        }
        .frame(width: frontWidth, height: frontHeight)
        .drawingGroup()
    }
}

struct SoundToggleMicroKey: View {
    @ObservedObject private var sound = CardToasterSound.shared
    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            sound.toggleMuted()
        } label: {
            Image(systemName: sound.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(sound.muted ? Color(hex: 0xA6A29A) : Color(hex: 0x3D3B37))
                .frame(width: 22, height: 22)
        }
        .buttonStyle(TactileKeyStyle(compact: true))
        .help(sound.muted ? L("开启机械音效") : L("关闭机械音效"))
    }
}

struct AspectRatioMicroKey: View {
    @ObservedObject private var exportPrefs = CardExportPreferences.shared

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            CardToasterSound.shared.playRatchetNotch(step: 1)
            exportPrefs.aspectRatio = exportPrefs.aspectRatio.next
            if exportPrefs.aspectRatio != .auto {
                exportPrefs.splitLongCard = true
            }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "aspectratio")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(exportPrefs.aspectRatio == .auto ? Color(hex: 0x6E6B64) : SpecimenPalette.vermilion)
                Text(exportPrefs.aspectRatio.shortHardwareLabel)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(Color(hex: 0x3D3B37))
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
        }
        .buttonStyle(TactileKeyStyle(compact: true))
        .help(LF("导出画幅：%@（点击切换）", exportPrefs.aspectRatio.label))
        .accessibilityLabel(LF("导出画幅：%@", exportPrefs.aspectRatio.label))
    }
}

struct RecessedLEDCounterView: View, Equatable {
    let count: Int
    let ledPulse: Bool

    var body: some View {
        let lens = Capsule(style: .continuous)
        ZStack {
            Text("888").font(.system(size: 13, weight: .bold, design: .monospaced)).monospacedDigit().tracking(1.6).foregroundStyle(Color(hex: 0xFF9F2E).opacity(0.11))
            Text(String(format: "%03d", count)).font(.system(size: 13, weight: .bold, design: .monospaced)).monospacedDigit().tracking(1.6)
                .foregroundStyle(ledPulse ? Color(hex: 0xFFE09E) : Color(hex: 0xFFB84D))
                .shadow(color: Color(hex: 0xFF8C00).opacity(ledPulse ? 1 : 0.85), radius: ledPulse ? 6 : 3)
                .scaleEffect(ledPulse ? 1.08 : 1)
        }
        .padding(.horizontal, 11).frame(height: 27)
        .background(lens.fill(LinearGradient(colors: [Color(hex: 0x0C0907), Color(hex: 0x1D1610), Color(hex: 0x130E0A)], startPoint: .top, endPoint: .bottom)))
        .overlay(lens.fill(LinearGradient(stops: [.init(color: .white.opacity(0.16), location: 0), .init(color: .white.opacity(0.03), location: 0.42), .init(color: .clear, location: 0.48)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        .overlay(lens.strokeBorder(LinearGradient(colors: [.black.opacity(0.88), .black.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom), lineWidth: 2))
        .overlay(lens.strokeBorder(.black.opacity(0.65), lineWidth: 0.75))
        .padding(2)
        .background(Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0xB8B5AC), Color(hex: 0xF8F7F3)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Capsule(style: .continuous).strokeBorder(.black.opacity(0.12), lineWidth: 0.5)))
    }
}
