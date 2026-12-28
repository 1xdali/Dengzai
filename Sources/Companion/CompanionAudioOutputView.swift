import AppKit
import SwiftUI

/// Multi-output audio glyph tailored to Classic (pixel), Braun Charcoal (dot-matrix + vermilion), and Obsidian Glass.
struct CompanionAudioOutputGlyph: View {
    let size: CGFloat
    var multiActive: Bool = false
    var style: CompanionAppearanceStyle = .classic

    private static let speakerRows: [String] = [
        "000100000",
        "001100000",
        "111100000",
        "111100000",
        "111100000",
        "001100000",
        "000100000"
    ]

    private static let innerWaveRows: [String] = [
        "000000000",
        "000001000",
        "000000100",
        "000000100",
        "000000100",
        "000001000",
        "000000000"
    ]

    private static let outerWaveRows: [String] = [
        "000000010",
        "000000001",
        "000000001",
        "000000001",
        "000000001",
        "000000001",
        "000000010"
    ]

    var body: some View {
        Group {
            switch style {
            case .classic:
                ZStack {
                    PixelMatrixShape(rows: Self.speakerRows, dotMatrix: false)
                        .fill(multiActive ? Color(hex: 0xFF7A29) : Color.primary)
                    PixelMatrixShape(rows: Self.innerWaveRows, dotMatrix: false)
                        .fill(multiActive ? Color(hex: 0xFFA25B) : Color.primary.opacity(0.85))
                    if multiActive {
                        PixelMatrixShape(rows: Self.outerWaveRows, dotMatrix: false)
                            .fill(Color(hex: 0xFF7A29))
                    }
                }
            case .braunCharcoal:
                ZStack {
                    PixelMatrixShape(rows: Self.speakerRows, dotMatrix: true)
                        .fill(Color(hex: 0xF2F0E8).opacity(multiActive ? 0.96 : 0.85))
                    PixelMatrixShape(rows: Self.innerWaveRows, dotMatrix: true)
                        .fill(multiActive ? Color(hex: 0xF04A1A) : Color(hex: 0xF2F0E8).opacity(0.75))
                    if multiActive {
                        PixelMatrixShape(rows: Self.outerWaveRows, dotMatrix: true)
                            .fill(Color(hex: 0xF04A1A))
                    }
                }
            case .obsidianGlass:
                Image(systemName: multiActive ? "hifispeaker.2.fill" : "hifispeaker.2")
                    .font(.system(size: size * 0.78, weight: .semibold))
                    .foregroundStyle(multiActive ? Color(hex: 0xFF8A3D) : Color.white.opacity(0.92))
                    .shadow(color: .black.opacity(0.38), radius: 1.5, y: 0.6)
            }
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.16), value: multiActive)
        .accessibilityHidden(true)
    }
}

struct CompanionAudioOutputButton: View {
    let context: CompanionItemView.Context
    var style: CompanionAppearanceStyle = .classic
    @ObservedObject private var store = CompanionAudioOutputStore.shared
    @State private var hovering = false

    var body: some View {
        let iconSize: CGFloat = context == .bar ? 16.5 : 15
        let toggle: (NSView) -> Void = { anchor in
            store.refresh()
            CompanionFloatingPopoverController.shared.toggle(id: "audioOutput", anchorView: anchor) {
                CompanionAudioOutputPopover(store: store, style: style)
            }
        }

        CompanionAudioOutputGlyph(size: iconSize, multiActive: store.isMultiOutputActive, style: style)
            .trayInk()
            .frame(width: CompanionItem.audioOutput.slotWidth(), height: context == .bar ? 24 : 26)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(hovering ? 0.12 : 0)))
            .contentShape(Rectangle())
            .overlay { CompanionAnchorButtonOverlay(onLeftClick: toggle, onRightClick: toggle) }
            .onHover { hovering = $0 }
            .onAppear { store.startIfNeeded() }
            .accessibilityLabel(L("音频输出"))
            .accessibilityValue(activeSummary)
            .help(tooltipText)
    }

    private var activeSummary: String {
        let names = store.devices.filter(\.isSelected).map(\.name)
        guard !names.isEmpty else { return L("无可用输出设备") }
        return names.joined(separator: " + ")
    }

    private var tooltipText: String {
        if store.isMultiOutputActive {
            return LF("多输出：%@ · 点按独立调节各设备音量", activeSummary)
        }
        return LF("音频输出：%@ · 点按多设备播放与调音", activeSummary)
    }
}

// MARK: - Precision Audio Instrument Deck Popover

private enum AudioDeckPalette {
    static let chassis = Color(hex: 0x0C0D10)
    static let module = Color(hex: 0x14161B)
    static let trough = Color(hex: 0x08090C)
    static let ink = Color(hex: 0xF4F2EC)
    static let muted = Color(hex: 0x8E929B)
    static let hairline = Color.white.opacity(0.075)
    static let catchlight = Color.white.opacity(0.14)
    static let emberStart = Color(hex: 0xFF9F43)
    static let emberEnd = Color(hex: 0xF04A1A)
    static let cyanStart = Color(hex: 0x7DD3FC)
    static let cyanEnd = Color(hex: 0x38BDF8)
    static let coral = Color(hex: 0xF87171)
}

private struct CompanionAudioOutputPopover: View {
    @ObservedObject var store: CompanionAudioOutputStore
    let style: CompanionAppearanceStyle
    @State private var refreshHover = false
    @State private var refreshSpinCount = 0

    private var activeDevices: [AudioOutputDevice] { store.devices.filter(\.isSelected) }
    private var inactiveDevices: [AudioOutputDevice] { store.devices.filter { !$0.isSelected } }

    private var signalColors: (start: Color, end: Color) {
        style == .obsidianGlass
            ? (AudioDeckPalette.cyanStart, AudioDeckPalette.cyanEnd)
            : (AudioDeckPalette.emberStart, AudioDeckPalette.emberEnd)
    }

    var body: some View {
        let multi = store.isMultiOutputActive

        VStack(alignment: .leading, spacing: 10) {
            // Minimal Instrument Header
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(multi ? signalColors.end : Color(hex: 0x34D399))
                        .frame(width: 5.5, height: 5.5)
                        .opacity(store.isRouting ? 0.45 : 1)
                        .shadow(color: (multi ? signalColors.end : Color(hex: 0x34D399)).opacity(0.8), radius: 3.5)
                        .animation(store.isRouting ? .easeInOut(duration: 0.45).repeatForever(autoreverses: true) : .default, value: store.isRouting)
                    Text(L("音频输出"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .tracking(0.2)
                        .foregroundStyle(AudioDeckPalette.ink)
                }

                if multi {
                    Text(LF("%d 台同时播放", activeDevices.count))
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced).monospacedDigit())
                        .foregroundStyle(signalColors.start)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(signalColors.end.opacity(0.16), in: Capsule())
                        .overlay(Capsule().strokeBorder(signalColors.start.opacity(0.28), lineWidth: 0.5))
                }

                Spacer(minLength: 6)

                Button {
                    refreshSpinCount += 1
                    store.refresh()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(refreshHover ? AudioDeckPalette.ink : AudioDeckPalette.muted)
                        .rotationEffect(.degrees(Double(refreshSpinCount) * 180))
                        .animation(.easeInOut(duration: 0.36), value: refreshSpinCount)
                        .frame(width: 22, height: 22)
                        .background(
                            Circle().fill(refreshHover ? Color.white.opacity(0.09) : AudioDeckPalette.module)
                        )
                        .overlay(Circle().strokeBorder(refreshHover ? AudioDeckPalette.catchlight : AudioDeckPalette.hairline, lineWidth: 0.6))
                }
                .buttonStyle(CompanionPressStyle())
                .clipShape(Circle())
                .onHover { refreshHover = $0 }
                .help(L("立即刷新"))
            }
            .padding(.horizontal, 2)

            if store.devices.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "speaker.slash")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(AudioDeckPalette.muted.opacity(0.55))
                    Text(L("未检测到可用的音频输出设备"))
                        .font(.system(size: 11))
                        .foregroundStyle(AudioDeckPalette.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .background(AudioDeckPalette.module, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                // Active Instrument Channels
                VStack(spacing: 7) {
                    ForEach(activeDevices) { device in
                        InstrumentChannelModule(
                            device: device,
                            signalStart: signalColors.start,
                            signalEnd: signalColors.end,
                            isMulti: multi,
                            isMasterClock: multi && store.masterClockUID == device.id,
                            driftCorrectionOn: store.isDriftCorrectionEnabled(for: device.id),
                            onSolo: { store.selectSingleDevice(device.id) },
                            onRemove: { store.toggleDevice(device.id) },
                            onToggleDrift: { store.toggleDriftCorrection(for: device.id) },
                            onVolumeChange: { store.setVolume($0, for: device.id) },
                            onToggleMute: { store.toggleMute(for: device.id) }
                        )
                    }

                    // Precision Master Ruler when 2+ controllable devices are active
                    if multi && store.activeControllableDevices.count >= 2 {
                        MasterRulerModule(
                            volume: Binding(
                                get: { store.masterVolume },
                                set: { store.setMasterVolume($0) }
                            ),
                            isAllMuted: store.isAllActiveMuted,
                            volumeKeyActive: store.volumeKeyTapActive,
                            volumeKeyNeedsPermission: store.volumeKeyNeedsPermission,
                            signalStart: signalColors.start,
                            signalEnd: signalColors.end,
                            onToggleAllMute: { store.toggleMasterMute() },
                            onEnableVolumeKeys: { store.requestVolumeKeyPermission() }
                        )
                    }
                }

                // Compact Dock for Other Outputs
                if !inactiveDevices.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(L("添加同时播放"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(AudioDeckPalette.muted.opacity(0.8))
                            Rectangle()
                                .fill(AudioDeckPalette.hairline)
                                .frame(height: 0.5)
                        }
                        .padding(.horizontal, 2)
                        .padding(.top, 2)

                        inactiveDock
                    }
                }
            }

            if let error = store.lastError {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9.5))
                    Text(error)
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(2)
                }
                .foregroundStyle(AudioDeckPalette.coral)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AudioDeckPalette.coral.opacity(0.11), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(AudioDeckPalette.coral.opacity(0.24), lineWidth: 0.5))
            }
        }
        .padding(12)
        .frame(width: 298)
        .background(
            ZStack {
                AudioDeckPalette.chassis
                LinearGradient(
                    colors: [Color.white.opacity(0.04), Color.clear],
                    startPoint: .top,
                    endPoint: UnitPoint(x: 0.5, y: 0.35)
                )
            }
        )
        .preferredColorScheme(.dark)
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: store.activeDeviceUIDs)
        .onAppear { store.refresh() }
        .onChange(of: store.devices.count) { _ in resizePopover() }
        .onChange(of: store.activeDeviceUIDs) { _ in resizePopover() }
        .onChange(of: store.lastError) { _ in resizePopover() }
    }

    @ViewBuilder
    private var inactiveDock: some View {
        let rows = VStack(spacing: 2) {
            ForEach(inactiveDevices) { device in
                InactiveOutputDockRow(
                    device: device,
                    accent: signalColors.start,
                    onAddToMulti: { store.toggleDevice(device.id) },
                    onSwitchOnly: { store.selectSingleDevice(device.id) }
                )
            }
        }
        .padding(4)
        .background(AudioDeckPalette.module.opacity(0.65), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(AudioDeckPalette.hairline, lineWidth: 0.6))

        if inactiveDevices.count > 4 {
            ScrollView(.vertical, showsIndicators: true) {
                rows
            }
            .frame(maxHeight: 158)
        } else {
            rows
        }
    }

    private func resizePopover() {
        DispatchQueue.main.async {
            CompanionFloatingPopoverController.shared.resizeToFitIfVisible()
        }
    }
}

// MARK: - Active Channel Module (Machined Dark Plate + Precision 28-Tick Meter Fader)

private struct InstrumentChannelModule: View {
    let device: AudioOutputDevice
    let signalStart: Color
    let signalEnd: Color
    let isMulti: Bool
    let isMasterClock: Bool
    let driftCorrectionOn: Bool
    let onSolo: () -> Void
    let onRemove: () -> Void
    let onToggleDrift: () -> Void
    let onVolumeChange: (Float) -> Void
    let onToggleMute: () -> Void

    @State private var hovering = false

    private var speakerSymbol: String {
        if device.isMuted || device.volume <= 0.001 { return "speaker.slash.fill" }
        if device.volume < 0.35 { return "speaker.wave.1.fill" }
        if device.volume < 0.7 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            // Top Row: Device Identity + Hero Monospaced Readout
            HStack(alignment: .center, spacing: 7) {
                Image(systemName: device.transport.symbolName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(device.isMuted ? AudioDeckPalette.muted : signalStart)
                    .frame(width: 16)

                Text(device.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(device.isMuted ? AudioDeckPalette.muted : AudioDeckPalette.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if isMulti {
                    if isMasterClock {
                        Text(L("主时钟"))
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(AudioDeckPalette.muted)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color.white.opacity(0.06), in: Capsule())
                            .fixedSize()
                    } else {
                        Button(action: onToggleDrift) {
                            HStack(spacing: 3) {
                                Circle()
                                    .fill(driftCorrectionOn ? signalStart : AudioDeckPalette.muted.opacity(0.45))
                                    .frame(width: 4, height: 4)
                                Text(L("漂移校正"))
                                    .font(.system(size: 8.5, weight: .semibold))
                            }
                            .foregroundStyle(driftCorrectionOn ? signalStart : AudioDeckPalette.muted.opacity(0.7))
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(
                                (driftCorrectionOn ? signalEnd.opacity(0.14) : Color.white.opacity(0.05)),
                                in: Capsule()
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    driftCorrectionOn ? signalStart.opacity(0.28) : AudioDeckPalette.hairline,
                                    lineWidth: 0.5
                                )
                            )
                        }
                        .buttonStyle(.plain)
                        .fixedSize()
                        .help(driftCorrectionOn ? L("已开启漂移校正，点按关闭") : L("点按开启漂移校正，保持多设备声画同步"))
                    }
                }

                Spacer(minLength: 4)

                if isMulti && hovering {
                    HStack(spacing: 4) {
                        Button(action: onSolo) {
                            Text(L("仅此"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(AudioDeckPalette.ink.opacity(0.85))
                                .padding(.horizontal, 6.5)
                                .frame(height: 19)
                                .background(Color.white.opacity(0.09), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(L("仅使用此设备播放"))

                        Button(action: onRemove) {
                            Image(systemName: "xmark")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(AudioDeckPalette.muted)
                                .frame(width: 19, height: 19)
                                .background(Color.white.opacity(0.08), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help(L("取消勾选以移出同时播放"))
                    }
                    .transition(.opacity)
                } else if device.canControlVolume {
                    if device.isMuted {
                        Text(L("已静音"))
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AudioDeckPalette.coral)
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 1) {
                            Text("\(device.volumePercent)")
                                .font(.system(size: 14, weight: .semibold, design: .monospaced).monospacedDigit())
                                .foregroundStyle(AudioDeckPalette.ink)
                            Text("%")
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(AudioDeckPalette.muted)
                        }
                    }
                }
            }

            // Bottom Row: Tactile Mute Keycap + 28-Tick Precision Meter Fader
            if device.canControlVolume {
                HStack(spacing: 7) {
                    Button(action: onToggleMute) {
                        Image(systemName: speakerSymbol)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(device.isMuted ? AudioDeckPalette.coral : AudioDeckPalette.ink.opacity(0.85))
                            .frame(width: 28, height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(device.isMuted ? AudioDeckPalette.coral.opacity(0.14) : AudioDeckPalette.trough)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(device.isMuted ? AudioDeckPalette.coral.opacity(0.35) : AudioDeckPalette.hairline, lineWidth: 0.65)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(!device.canMute)
                    .help(device.isMuted ? L("取消静音") : L("静音"))

                    InstrumentTickFader(
                        value: Binding(
                            get: { device.isMuted ? 0 : device.volume },
                            set: { onVolumeChange($0) }
                        ),
                        isMuted: device.isMuted,
                        signalStart: signalStart,
                        signalEnd: signalEnd
                    )
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9.5))
                    Text(L("由设备端控制音量"))
                        .font(.system(size: 10.5, weight: .medium))
                }
                .foregroundStyle(AudioDeckPalette.muted.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(AudioDeckPalette.trough, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(AudioDeckPalette.hairline, lineWidth: 0.6))
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(AudioDeckPalette.module)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [AudioDeckPalette.catchlight, AudioDeckPalette.hairline],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.65
                )
        )
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
    }
}

// MARK: - 28-Bar Precision Tick-Matrix Fader (Drag + Click + Scroll Wheel)

private struct InstrumentTickFader: View {
    @Binding var value: Float
    let isMuted: Bool
    let signalStart: Color
    let signalEnd: Color

    @State private var dragging = false
    private let tickCount = 28

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let horizontalInset: CGFloat = 7
            let innerWidth = max(1, width - horizontalInset * 2)
            let ratio = isMuted ? 0 : CGFloat(max(0, min(1, value)))
            let activeFloat = ratio * CGFloat(tickCount)
            let activeIndex = Int(activeFloat.rounded(.down))

            ZStack(alignment: .leading) {
                // Deep recessed instrument trough
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(AudioDeckPalette.trough)

                // Subtle ambient glow under active ticks
                if ratio > 0.01 && !isMuted {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [signalEnd.opacity(0.14), signalStart.opacity(0.20)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(10, horizontalInset + innerWidth * ratio), height: 24)
                        .blur(radius: 4)
                        .padding(.leading, 2)
                }

                // Precision vertical tick bars
                HStack(spacing: 0) {
                    ForEach(0..<tickCount, id: \.self) { index in
                        let progress = CGFloat(index) / CGFloat(max(1, tickCount - 1))
                        let isLit = !isMuted && index < activeIndex
                        let isCursor = !isMuted && activeIndex > 0 && index == min(tickCount - 1, activeIndex - 1)
                        let isMajor = index % 7 == 0 || index == tickCount - 1
                        let barHeight: CGFloat = isCursor ? 16 : (isLit ? 13 : (isMajor ? 11 : 8.5))

                        Capsule(style: .continuous)
                            .fill(tickColor(progress: progress, isLit: isLit, isCursor: isCursor, isMajor: isMajor))
                            .frame(width: isCursor ? 2.6 : 2.0, height: barHeight)
                            .shadow(color: isCursor ? signalStart.opacity(0.75) : .clear, radius: isCursor ? 3 : 0)

                        if index < tickCount - 1 {
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(.horizontal, horizontalInset)
                .allowsHitTesting(false)

                // Hairline inner bezel
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        dragging ? signalStart.opacity(0.42) : AudioDeckPalette.hairline,
                        lineWidth: 0.65
                    )
            }
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay {
                ScrollWheelOverlay { delta in
                    let step: Float = delta > 0 ? 0.04 : -0.04
                    let base = isMuted ? 0 : value
                    value = max(0, min(1, base + step))
                }
                .allowsHitTesting(false)
            }
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        dragging = true
                        let x = gesture.location.x - horizontalInset
                        value = Float(max(0, min(1, x / innerWidth)))
                    }
                    .onEnded { gesture in
                        let x = gesture.location.x - horizontalInset
                        value = Float(max(0, min(1, x / innerWidth)))
                        dragging = false
                    }
            )
        }
        .frame(height: 28)
    }

    private func tickColor(progress: CGFloat, isLit: Bool, isCursor: Bool, isMajor: Bool) -> Color {
        if isCursor { return AudioDeckPalette.ink }
        if isLit {
            // Interpolate from signalEnd (low/warm) to signalStart (high/bright)
            return progress > 0.62 ? signalStart : signalEnd.opacity(0.88 + Double(progress) * 0.12)
        }
        if isMuted {
            return AudioDeckPalette.coral.opacity(isMajor ? 0.22 : 0.10)
        }
        return Color.white.opacity(isMajor ? 0.19 : 0.095)
    }
}

// MARK: - Precision Master Ruler Scrubber (Multi-Output Linked Volume)

private struct MasterRulerModule: View {
    @Binding var volume: Float
    let isAllMuted: Bool
    let volumeKeyActive: Bool
    let volumeKeyNeedsPermission: Bool
    let signalStart: Color
    let signalEnd: Color
    let onToggleAllMute: () -> Void
    let onEnableVolumeKeys: () -> Void

    @State private var dragging = false
    private let rulerTicks = 33

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button(action: onToggleAllMute) {
                    Image(systemName: isAllMuted ? "speaker.slash.fill" : "slider.horizontal.3")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(isAllMuted ? AudioDeckPalette.coral : signalStart)
                }
                .buttonStyle(.plain)
                .help(isAllMuted ? L("取消静音") : L("静音"))

                Text(L("联动总音量"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(AudioDeckPalette.ink.opacity(0.9))

                if volumeKeyActive {
                    Image(systemName: "keyboard")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(signalStart.opacity(0.85))
                        .help(L("已接管键盘音量键控制联动总音量"))
                } else if volumeKeyNeedsPermission {
                    Button(action: onEnableVolumeKeys) {
                        HStack(spacing: 3) {
                            Image(systemName: "keyboard")
                                .font(.system(size: 8.5, weight: .semibold))
                            Text(L("授权音量键"))
                                .font(.system(size: 8.5, weight: .semibold))
                        }
                        .foregroundStyle(AudioDeckPalette.muted)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Color.white.opacity(0.06), in: Capsule())
                        .overlay(Capsule().strokeBorder(AudioDeckPalette.hairline, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .help(L("授予辅助功能权限后，可用键盘音量键控制多输出总音量"))
                }

                Spacer(minLength: 4)

                Text(isAllMuted ? L("已静音") : "\(Int((max(0, min(1, volume)) * 100).rounded()))%")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced).monospacedDigit())
                    .foregroundStyle(isAllMuted ? AudioDeckPalette.coral : signalStart)
            }

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let inset: CGFloat = 8
                let innerWidth = max(1, width - inset * 2)
                let ratio = isAllMuted ? 0 : CGFloat(max(0, min(1, volume)))
                let thumbX = inset + innerWidth * ratio

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(AudioDeckPalette.trough)

                    // Precision horizontal ruler ticks
                    HStack(spacing: 0) {
                        ForEach(0..<rulerTicks, id: \.self) { i in
                            let isMajor = i % 8 == 0
                            let isMid = i % 4 == 0
                            let tickRatio = CGFloat(i) / CGFloat(rulerTicks - 1)
                            let passed = !isAllMuted && tickRatio <= ratio + 0.001
                            Rectangle()
                                .fill(
                                    passed
                                        ? signalStart.opacity(isMajor ? 0.85 : 0.45)
                                        : Color.white.opacity(isMajor ? 0.22 : (isMid ? 0.13 : 0.07))
                                )
                                .frame(width: isMajor ? 1.3 : 1.0, height: isMajor ? 10 : (isMid ? 7 : 4.5))
                            if i < rulerTicks - 1 { Spacer(minLength: 0) }
                        }
                    }
                    .padding(.horizontal, inset)
                    .allowsHitTesting(false)

                    // Tactile glowing dial thumb
                    Capsule(style: .continuous)
                        .fill(isAllMuted ? AudioDeckPalette.coral : AudioDeckPalette.ink)
                        .frame(width: dragging ? 6 : 5, height: 15)
                        .shadow(color: (isAllMuted ? AudioDeckPalette.coral : signalStart).opacity(0.75), radius: 3.5)
                        .position(x: thumbX, y: 11)
                        .allowsHitTesting(false)

                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(dragging ? signalStart.opacity(0.45) : AudioDeckPalette.hairline, lineWidth: 0.6)
                }
                .overlay {
                    ScrollWheelOverlay { delta in
                        let step: Float = delta > 0 ? 0.04 : -0.04
                        let base = isAllMuted ? 0 : volume
                        volume = max(0, min(1, base + step))
                    }
                    .allowsHitTesting(false)
                }
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            dragging = true
                            volume = Float(max(0, min(1, (gesture.location.x - inset) / innerWidth)))
                        }
                        .onEnded { gesture in
                            volume = Float(max(0, min(1, (gesture.location.x - inset) / innerWidth)))
                            dragging = false
                        }
                )
            }
            .frame(height: 22)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(AudioDeckPalette.module.opacity(0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(signalEnd.opacity(0.22), lineWidth: 0.65)
        )
    }
}

// MARK: - Compact Inactive Output Dock Row

private struct InactiveOutputDockRow: View {
    let device: AudioOutputDevice
    let accent: Color
    let onAddToMulti: () -> Void
    let onSwitchOnly: () -> Void

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 7) {
            Button(action: onAddToMulti) {
                HStack(spacing: 7) {
                    Image(systemName: device.transport.symbolName)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(hovering ? AudioDeckPalette.ink : AudioDeckPalette.muted)
                        .frame(width: 16)

                    Text(device.name)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(hovering ? AudioDeckPalette.ink : AudioDeckPalette.ink.opacity(0.8))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 4)

                    if hovering {
                        HStack(spacing: 2.5) {
                            Image(systemName: "plus")
                                .font(.system(size: 8.5, weight: .bold))
                            Text(L("同时播放"))
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        .foregroundStyle(accent)
                        .padding(.horizontal, 6.5)
                        .frame(height: 19)
                        .background(accent.opacity(0.15), in: Capsule())
                    } else {
                        Text(device.transport.label)
                            .font(.system(size: 9.5))
                            .foregroundStyle(AudioDeckPalette.muted.opacity(0.65))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("勾选加入同时播放"))

            if hovering {
                Button(action: onSwitchOnly) {
                    Image(systemName: "arrow.right.circle")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(AudioDeckPalette.muted)
                        .frame(width: 19, height: 19)
                }
                .buttonStyle(.plain)
                .help(L("切换为此设备"))
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 7)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .fill(hovering ? Color.white.opacity(0.065) : Color.clear)
        )
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.13), value: hovering)
    }
}

// MARK: - Scroll Wheel Event Monitor for Fine Volume Scrubbing

private struct ScrollWheelOverlay: NSViewRepresentable {
    let onScroll: (CGFloat) -> Void

    func makeNSView(context: Context) -> ScrollWheelMonitorView {
        let view = ScrollWheelMonitorView()
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ nsView: ScrollWheelMonitorView, context: Context) {
        nsView.onScroll = onScroll
    }

    final class ScrollWheelMonitorView: NSView {
        var onScroll: ((CGFloat) -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, let win = self.window, event.window === win else { return event }
                let loc = self.convert(event.locationInWindow, from: nil)
                guard self.bounds.contains(loc) else { return event }
                let delta = abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX)
                    ? event.scrollingDeltaY
                    : event.scrollingDeltaX
                guard abs(delta) > 0.2 else { return event }
                self.onScroll?(delta)
                return nil
            }
        }

        deinit { removeMonitor() }

        private func removeMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }
    }
}
