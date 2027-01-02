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
                    if multiActive {
                        PixelMatrixShape(rows: Self.speakerRows, dotMatrix: false)
                            .fill(Color(hex: 0xFF7A29))
                        PixelMatrixShape(rows: Self.innerWaveRows, dotMatrix: false)
                            .fill(Color(hex: 0xFFA25B))
                        PixelMatrixShape(rows: Self.outerWaveRows, dotMatrix: false)
                            .fill(Color(hex: 0xFF7A29))
                    } else {
                        PixelMatrixShape(rows: Self.speakerRows, dotMatrix: false)
                            .fill(.primary)
                        PixelMatrixShape(rows: Self.innerWaveRows, dotMatrix: false)
                            .fill(.primary.opacity(0.85))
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
    @Environment(\.notchExpansion) private var notchExpansion
    @ObservedObject private var store = CompanionAudioOutputStore.shared
    @State private var hovering = false

    private var isOpen: Bool { notchExpansion?.mode == .audio }

    var body: some View {
        let iconSize: CGFloat = context == .bar ? 16.5 : 15
        let toggle: () -> Void = {
            if let notchExpansion {
                notchExpansion.toggleAudio()
            }
        }

        Button(action: toggle) {
            CompanionAudioOutputGlyph(size: iconSize, multiActive: store.isMultiOutputActive, style: style)
                .trayInk()
                .frame(width: CompanionItem.audioOutput.slotWidth(), height: context == .bar ? 24 : 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(isOpen ? 0.18 : (hovering ? 0.12 : 0)))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(CompanionPressStyle())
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

// MARK: - Precision Audio Instrument Deck (Unified Companion Drawer)

private enum AudioDeckPalette {
    static let module = Color.white.opacity(0.08)
    static let trough = Color.black.opacity(0.26)
    static let ink = Color.white.opacity(0.95)
    static let muted = Color.white.opacity(0.56)
    static let hairline = Color.white.opacity(0.11)
    static let catchlight = Color.white.opacity(0.20)
    static let emberStart = Color(hex: 0xFF9F43)
    static let emberEnd = Color(hex: 0xF04A1A)
    static let cyanStart = Color(hex: 0x7DD3FC)
    static let cyanEnd = Color(hex: 0x38BDF8)
    static let coral = Color(hex: 0xF87171)
}

struct CompanionAudioOutputDrawer: View {
    @ObservedObject var store: CompanionAudioOutputStore
    let style: CompanionAppearanceStyle
    let width: CGFloat
    let onMeasureHeight: (CGFloat) -> Void

    @State private var refreshHover = false
    @State private var refreshSpinCount = 0

    @MainActor static func estimatedHeight(for store: CompanionAudioOutputStore) -> CGFloat {
        if store.devices.isEmpty { return 78 }
        let activeCount = max(1, store.devices.filter(\.isSelected).count)
        let inactiveCount = store.devices.filter { !$0.isSelected }.count
        let visibleActive = min(2, activeCount)
        let activeHeight = CGFloat(visibleActive) * 58 + CGFloat(max(0, visibleActive - 1)) * 6
        let showsMaster = store.isMultiOutputActive && store.activeControllableDevices.count >= 2
        let twoColumn = inactiveCount > 0 || showsMaster
        let leftHeight: CGFloat = 18 + 6 + activeHeight + (twoColumn ? 0 : (showsMaster ? 58 : 0))
        let maxInactiveRows = showsMaster ? 3 : 4
        let visibleInactive = min(maxInactiveRows, inactiveCount)
        let inactiveHeight: CGFloat = visibleInactive > 0
            ? (CGFloat(visibleInactive) * 23 + CGFloat(max(0, visibleInactive - 1)) * 2 + 6)
            : 0
        let rightContentHeight: CGFloat = (showsMaster ? 52 : 0) + (showsMaster && inactiveHeight > 0 ? 6 : 0) + inactiveHeight
        let rightHeight: CGFloat = rightContentHeight > 0 ? (18 + 6 + rightContentHeight) : 0
        let errorHeight: CGFloat = store.lastError != nil ? 34 : 0
        return min(320, max(100, ceil(max(leftHeight, rightHeight) + errorHeight + 22)))
    }

    private var activeDevices: [AudioOutputDevice] { store.devices.filter(\.isSelected) }
    private var inactiveDevices: [AudioOutputDevice] { store.devices.filter { !$0.isSelected } }

    private var signalColors: (start: Color, end: Color) {
        switch style {
        case .classic:
            return (Color.white, Color.white.opacity(0.72))
        case .obsidianGlass:
            return (AudioDeckPalette.cyanStart, AudioDeckPalette.cyanEnd)
        case .braunCharcoal:
            return (AudioDeckPalette.emberStart, AudioDeckPalette.emberEnd)
        }
    }

    private var cardRadius: CGFloat { style == .classic ? 4 : 8.5 }

    var body: some View {
        let multi = store.isMultiOutputActive
        let outer = CompanionLayout.outerPadding(for: style)
        let showsMaster = multi && store.activeControllableDevices.count >= 2
        let twoColumn = !store.devices.isEmpty && (!inactiveDevices.isEmpty || showsMaster) && width >= 460

        VStack(alignment: .leading, spacing: 7) {
            if store.devices.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "speaker.slash")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(AudioDeckPalette.muted)
                    Text(L("未检测到可用的音频输出设备"))
                        .font(.system(size: 11))
                        .foregroundStyle(AudioDeckPalette.muted)
                    Spacer()
                    refreshButton
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 14)
                .background(AudioDeckPalette.module, in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
            } else if twoColumn {
                HStack(alignment: .top, spacing: 10) {
                    // Left: Active Output Channel(s)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(multi ? signalColors.end : Color(hex: 0x34D399))
                                .frame(width: 4.5, height: 4.5)
                                .opacity(store.isRouting ? 0.45 : 1)
                                .shadow(color: (multi ? signalColors.end : Color(hex: 0x34D399)).opacity(0.75), radius: 2.5)
                                .animation(store.isRouting ? .easeInOut(duration: 0.45).repeatForever(autoreverses: true) : .default, value: store.isRouting)
                            Text(multi ? LF("%d 台同时播放", activeDevices.count) : L("音频输出"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(multi ? signalColors.start : AudioDeckPalette.muted)
                            Spacer(minLength: 0)
                        }
                        .frame(height: 18)
                        .padding(.horizontal, 2)

                        activeChannelsStack(multi: multi, includeMaster: false)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    // Right: Master Linked Volume (top) + Inactive Outputs (below)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 5) {
                            Text(showsMaster ? L("联动总控") : L("添加同时播放"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(AudioDeckPalette.muted)
                            Spacer(minLength: 4)
                            refreshButton
                        }
                        .frame(height: 18)
                        .padding(.horizontal, 2)

                        if showsMaster {
                            masterRulerView
                        }

                        if !inactiveDevices.isEmpty {
                            inactiveDock(maxVisibleRows: showsMaster ? 3 : 4)
                        }
                    }
                    .frame(width: max(204, min(244, (width - outer * 2) * 0.44)), alignment: .topLeading)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(multi ? signalColors.end : Color(hex: 0x34D399))
                            .frame(width: 4.5, height: 4.5)
                            .shadow(color: (multi ? signalColors.end : Color(hex: 0x34D399)).opacity(0.75), radius: 2.5)
                        Text(multi ? LF("%d 台同时播放", activeDevices.count) : L("音频输出"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(multi ? signalColors.start : AudioDeckPalette.muted)
                        Spacer()
                        refreshButton
                    }
                    .frame(height: 18)
                    .padding(.horizontal, 2)

                    activeChannelsStack(multi: multi, includeMaster: showsMaster)
                }
            }

            if let error = store.lastError {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9))
                    Text(error)
                        .font(.system(size: 9.5, weight: .medium))
                        .lineLimit(2)
                }
                .foregroundStyle(AudioDeckPalette.coral)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AudioDeckPalette.coral.opacity(0.14), in: RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7.5, style: .continuous).strokeBorder(AudioDeckPalette.coral.opacity(0.28), lineWidth: 0.5))
            }
        }
        .companionDrawerShell(style: style, width: width, onMeasureHeight: onMeasureHeight)
        .animation(.spring(response: 0.26, dampingFraction: 0.86), value: store.activeDeviceUIDs)
        .onAppear { store.refresh() }
    }

    private var refreshButton: some View {
        Button {
            refreshSpinCount += 1
            store.refresh()
        } label: {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(refreshHover ? AudioDeckPalette.ink : AudioDeckPalette.muted)
                .rotationEffect(.degrees(Double(refreshSpinCount) * 180))
                .animation(.easeInOut(duration: 0.36), value: refreshSpinCount)
                .frame(width: 18, height: 18)
                .background(Circle().fill(Color.white.opacity(refreshHover ? 0.14 : 0)))
        }
        .buttonStyle(CompanionPressStyle())
        .clipShape(Circle())
        .onHover { refreshHover = $0 }
        .help(L("立即刷新"))
    }

    private var masterRulerView: some View {
        MasterRulerModule(
            volume: Binding(
                get: { store.masterVolume },
                set: { store.setMasterVolume($0) }
            ),
            isAllMuted: store.isAllActiveMuted,
            volumeKeyActive: store.volumeKeyTapActive,
            volumeKeyNeedsPermission: store.volumeKeyNeedsPermission,
            style: style,
            signalStart: signalColors.start,
            signalEnd: signalColors.end,
            onToggleAllMute: { store.toggleMasterMute() },
            onEnableVolumeKeys: { store.requestVolumeKeyPermission() }
        )
    }

    @ViewBuilder
    private func activeChannelsStack(multi: Bool, includeMaster: Bool) -> some View {
        let channels = VStack(spacing: 6) {
            ForEach(activeDevices) { device in
                InstrumentChannelModule(
                    device: device,
                    style: style,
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
        }

        VStack(spacing: 6) {
            if activeDevices.count > 2 {
                ScrollView(.vertical, showsIndicators: false) {
                    channels
                }
                .frame(height: 122)
            } else {
                channels
            }

            if includeMaster {
                masterRulerView
            }
        }
    }

    @ViewBuilder
    private func inactiveDock(maxVisibleRows: Int) -> some View {
        let rows = VStack(spacing: 2) {
            ForEach(inactiveDevices) { device in
                InactiveOutputDockRow(
                    device: device,
                    style: style,
                    accent: signalColors.start,
                    onAddToMulti: { store.toggleDevice(device.id) },
                    onSwitchOnly: { store.selectSingleDevice(device.id) }
                )
            }
        }

        let scrollHeight = CGFloat(maxVisibleRows) * 23 + CGFloat(max(0, maxVisibleRows - 1)) * 2
        Group {
            if inactiveDevices.count > maxVisibleRows {
                ScrollView(.vertical, showsIndicators: false) {
                    rows
                }
                .frame(height: scrollHeight)
            } else {
                rows
            }
        }
        .padding(3)
        .background(AudioDeckPalette.module.opacity(0.85), in: RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cardRadius, style: .continuous).strokeBorder(AudioDeckPalette.hairline, lineWidth: 0.6))
    }
}

// MARK: - Active Channel Module (Machined Dark Plate + Precision 28-Tick Meter Fader)

private struct InstrumentChannelModule: View {
    let device: AudioOutputDevice
    let style: CompanionAppearanceStyle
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
        VStack(alignment: .leading, spacing: 6.5) {
            // Top Row: Device Identity + Compact Monospaced Readout
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: device.transport.symbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(device.isMuted ? AudioDeckPalette.muted : signalStart)
                    .frame(width: 14)

                Text(device.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(device.isMuted ? AudioDeckPalette.muted : AudioDeckPalette.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if isMulti {
                    if isMasterClock {
                        Text(L("主时钟"))
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(AudioDeckPalette.muted)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Color.white.opacity(0.06), in: Capsule())
                            .fixedSize()
                    } else {
                        Button(action: onToggleDrift) {
                            HStack(spacing: 2.5) {
                                Circle()
                                    .fill(driftCorrectionOn ? signalStart : AudioDeckPalette.muted.opacity(0.45))
                                    .frame(width: 3.5, height: 3.5)
                                Text(L("漂移校正"))
                                    .font(.system(size: 8, weight: .semibold))
                            }
                            .foregroundStyle(driftCorrectionOn ? signalStart : AudioDeckPalette.muted.opacity(0.7))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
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
                    HStack(spacing: 3.5) {
                        Button(action: onSolo) {
                            Text(L("仅此"))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(AudioDeckPalette.ink.opacity(0.85))
                                .padding(.horizontal, 5.5)
                                .frame(height: 17)
                                .background(Color.white.opacity(0.09), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(L("仅使用此设备播放"))

                        Button(action: onRemove) {
                            Image(systemName: "xmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(AudioDeckPalette.muted)
                                .frame(width: 17, height: 17)
                                .background(Color.white.opacity(0.08), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help(L("取消勾选以移出同时播放"))
                    }
                    .transition(.opacity)
                } else if device.canControlVolume {
                    if device.isMuted {
                        Text(L("已静音"))
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AudioDeckPalette.coral)
                    } else {
                        CompanionThemedMetricText(
                            text: "\(device.volumePercent)%",
                            style: style,
                            glassSize: 12,
                            pixelSize: style == .braunCharcoal ? 1.45 : 1.35
                        )
                    }
                }
            }

            // Bottom Row: Compact Mute Keycap + 28-Tick Precision Meter Fader
            let innerRadius: CGFloat = style == .classic ? 3 : 5.5
            if device.canControlVolume {
                HStack(spacing: 6) {
                    Button(action: onToggleMute) {
                        Image(systemName: speakerSymbol)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(device.isMuted ? AudioDeckPalette.coral : AudioDeckPalette.ink.opacity(0.85))
                            .frame(width: 22, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                                    .fill(device.isMuted ? AudioDeckPalette.coral.opacity(0.14) : AudioDeckPalette.trough)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                                    .strokeBorder(device.isMuted ? AudioDeckPalette.coral.opacity(0.35) : AudioDeckPalette.hairline, lineWidth: 0.6)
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
                        style: style,
                        signalStart: signalStart,
                        signalEnd: signalEnd
                    )
                }
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9))
                    Text(L("由设备端控制音量"))
                        .font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(AudioDeckPalette.muted.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(AudioDeckPalette.trough, in: RoundedRectangle(cornerRadius: innerRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: innerRadius, style: .continuous).strokeBorder(AudioDeckPalette.hairline, lineWidth: 0.6))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7.5)
        .background(
            RoundedRectangle(cornerRadius: style == .classic ? 4 : 8.5, style: .continuous)
                .fill(AudioDeckPalette.module)
        )
        .overlay(
            RoundedRectangle(cornerRadius: style == .classic ? 4 : 8.5, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [AudioDeckPalette.catchlight, AudioDeckPalette.hairline],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.6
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
    let style: CompanionAppearanceStyle
    let signalStart: Color
    let signalEnd: Color

    @State private var dragging = false
    private let tickCount = 28

    var body: some View {
        let isClassic = style == .classic
        let troughRadius: CGFloat = isClassic ? 3 : 5.5
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let horizontalInset: CGFloat = 7
            let innerWidth = max(1, width - horizontalInset * 2)
            let ratio = isMuted ? 0 : CGFloat(max(0, min(1, value)))
            let activeFloat = ratio * CGFloat(tickCount)
            let activeIndex = Int(activeFloat.rounded(.down))

            ZStack(alignment: .leading) {
                // Deep recessed instrument trough
                RoundedRectangle(cornerRadius: troughRadius, style: .continuous)
                    .fill(AudioDeckPalette.trough)

                // Single-pass Canvas for ambient glow + 28 precision vertical tick bars
                Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                    let inset = horizontalInset
                    let usableWidth = max(1, size.width - inset * 2)
                    let midY = size.height * 0.5

                    if ratio > 0.01 && !isMuted && !isClassic {
                        let glowRect = CGRect(
                            x: 2,
                            y: 2,
                            width: max(8, inset + usableWidth * ratio),
                            height: size.height - 4
                        )
                        context.fill(
                            Path(roundedRect: glowRect, cornerRadius: 5),
                            with: .linearGradient(
                                Gradient(colors: [signalEnd.opacity(0.11), signalStart.opacity(0.17), .clear]),
                                startPoint: CGPoint(x: glowRect.minX, y: midY),
                                endPoint: CGPoint(x: glowRect.maxX + 6, y: midY)
                            )
                        )
                    }

                    let step = tickCount > 1 ? usableWidth / CGFloat(tickCount - 1) : 0
                    for index in 0..<tickCount {
                        let progress = CGFloat(index) / CGFloat(max(1, tickCount - 1))
                        let isLit = !isMuted && index < activeIndex
                        let isCursor = !isMuted && activeIndex > 0 && index == min(tickCount - 1, activeIndex - 1)
                        let isMajor = index % 7 == 0 || index == tickCount - 1
                        let barWidth: CGFloat = isCursor ? 2.2 : 1.7
                        let barHeight: CGFloat = isCursor ? 13 : (isLit ? 10.5 : (isMajor ? 8.5 : 6.5))
                        let centerX = inset + CGFloat(index) * step
                        let rect = CGRect(
                            x: centerX - barWidth * 0.5,
                            y: midY - barHeight * 0.5,
                            width: barWidth,
                            height: barHeight
                        )
                        let color = tickColor(progress: progress, isLit: isLit, isCursor: isCursor, isMajor: isMajor)
                        if isCursor {
                            let haloRect = rect.insetBy(dx: -1.8, dy: -1.2)
                            context.fill(
                                Path(roundedRect: haloRect, cornerRadius: isClassic ? 1 : haloRect.width * 0.5),
                                with: .color(signalStart.opacity(isClassic ? 0.24 : 0.34))
                            )
                        }
                        let path = isClassic
                            ? Path(rect)
                            : Path(roundedRect: rect, cornerRadius: barWidth * 0.5)
                        context.fill(path, with: .color(color))
                    }
                }
                .allowsHitTesting(false)

                // Hairline inner bezel
                RoundedRectangle(cornerRadius: troughRadius, style: .continuous)
                    .strokeBorder(
                        dragging ? signalStart.opacity(0.42) : AudioDeckPalette.hairline,
                        lineWidth: 0.6
                    )
            }
            .clipShape(RoundedRectangle(cornerRadius: troughRadius, style: .continuous))
            .overlay {
                ScrollWheelOverlay { delta in
                    let step: Float = delta > 0 ? 0.04 : -0.04
                    let base = isMuted ? 0 : value
                    value = max(0, min(1, base + step))
                }
                .allowsHitTesting(false)
            }
            .contentShape(RoundedRectangle(cornerRadius: troughRadius, style: .continuous))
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
        .frame(height: 22)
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
    let style: CompanionAppearanceStyle
    let signalStart: Color
    let signalEnd: Color
    let onToggleAllMute: () -> Void
    let onEnableVolumeKeys: () -> Void

    @State private var dragging = false
    private let rulerTicks = 33

    var body: some View {
        let isClassic = style == .classic
        let cardRadius: CGFloat = isClassic ? 4 : 8.5
        let troughRadius: CGFloat = isClassic ? 3 : 5.5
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

                if isAllMuted {
                    Text(L("已静音"))
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(AudioDeckPalette.coral)
                } else {
                    CompanionThemedMetricText(
                        text: "\(Int((max(0, min(1, volume)) * 100).rounded()))%",
                        style: style,
                        color: signalStart,
                        glassSize: 11,
                        pixelSize: style == .braunCharcoal ? 1.35 : 1.3
                    )
                }
            }

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let inset: CGFloat = 8
                let innerWidth = max(1, width - inset * 2)
                let ratio = isAllMuted ? 0 : CGFloat(max(0, min(1, volume)))
                let thumbX = inset + innerWidth * ratio

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: troughRadius, style: .continuous)
                        .fill(AudioDeckPalette.trough)

                    // Single-pass Canvas for 33 ruler ticks + tactile glowing dial thumb
                    Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                        let usableWidth = max(1, size.width - inset * 2)
                        let midY = size.height * 0.5
                        let step = rulerTicks > 1 ? usableWidth / CGFloat(rulerTicks - 1) : 0
                        for i in 0..<rulerTicks {
                            let isMajor = i % 8 == 0
                            let isMid = i % 4 == 0
                            let tickRatio = CGFloat(i) / CGFloat(rulerTicks - 1)
                            let passed = !isAllMuted && tickRatio <= ratio + 0.001
                            let w: CGFloat = isMajor ? 1.3 : 1.0
                            let h: CGFloat = isMajor ? 10 : (isMid ? 7 : 4.5)
                            let x = inset + CGFloat(i) * step - w * 0.5
                            let color = passed
                                ? signalStart.opacity(isMajor ? 0.85 : 0.45)
                                : Color.white.opacity(isMajor ? 0.22 : (isMid ? 0.13 : 0.07))
                            context.fill(Path(CGRect(x: x, y: midY - h * 0.5, width: w, height: h)), with: .color(color))
                        }

                        let thumbW: CGFloat = dragging ? 5 : 4
                        let thumbH: CGFloat = 12
                        let thumbRect = CGRect(
                            x: thumbX - thumbW * 0.5,
                            y: midY - thumbH * 0.5,
                            width: thumbW,
                            height: thumbH
                        )
                        let haloColor = (isAllMuted ? AudioDeckPalette.coral : signalStart).opacity(isClassic ? 0.24 : 0.36)
                        let haloRect = thumbRect.insetBy(dx: -2, dy: -1.5)
                        context.fill(
                            Path(roundedRect: haloRect, cornerRadius: isClassic ? 1 : haloRect.width * 0.5),
                            with: .color(haloColor)
                        )
                        let thumbPath = isClassic
                            ? Path(thumbRect)
                            : Path(roundedRect: thumbRect, cornerRadius: thumbW * 0.5)
                        context.fill(thumbPath, with: .color(isAllMuted ? AudioDeckPalette.coral : AudioDeckPalette.ink))
                    }
                    .allowsHitTesting(false)

                    RoundedRectangle(cornerRadius: troughRadius, style: .continuous)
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
                .contentShape(RoundedRectangle(cornerRadius: troughRadius, style: .continuous))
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
            .frame(height: 18)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .background(
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .fill(AudioDeckPalette.module.opacity(0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .strokeBorder(signalEnd.opacity(0.24), lineWidth: 0.6)
        )
    }
}

// MARK: - Compact Inactive Output Dock Row

private struct InactiveOutputDockRow: View {
    let device: AudioOutputDevice
    let style: CompanionAppearanceStyle
    let accent: Color
    let onAddToMulti: () -> Void
    let onSwitchOnly: () -> Void

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 7) {
            Button(action: onAddToMulti) {
                HStack(spacing: 6) {
                    Image(systemName: device.transport.symbolName)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(hovering ? AudioDeckPalette.ink : AudioDeckPalette.muted)
                        .frame(width: 14)

                    Text(device.name)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(hovering ? AudioDeckPalette.ink : AudioDeckPalette.ink.opacity(0.84))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 4)

                    if hovering {
                        HStack(spacing: 2) {
                            Image(systemName: "plus")
                                .font(.system(size: 8, weight: .bold))
                            Text(L("同时播放"))
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(accent)
                        .padding(.horizontal, 5.5)
                        .frame(height: 17)
                        .background(accent.opacity(0.18), in: Capsule())
                    } else {
                        HStack(spacing: 4) {
                            Text(device.transport.label)
                                .font(.system(size: 9))
                                .foregroundStyle(AudioDeckPalette.muted.opacity(0.8))
                            Image(systemName: "plus.circle")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(AudioDeckPalette.muted.opacity(0.65))
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("勾选加入同时播放"))

            if hovering {
                Button(action: onSwitchOnly) {
                    Image(systemName: "arrow.right.circle")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(AudioDeckPalette.ink.opacity(0.8))
                        .frame(width: 17, height: 17)
                }
                .buttonStyle(.plain)
                .help(L("切换为此设备"))
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 23)
        .background(
            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .fill(hovering ? Color.white.opacity(0.10) : Color.clear)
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
