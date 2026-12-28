import AppKit
import ApplicationServices
import SwiftUI

enum VolumeKeyEvent: Equatable, Sendable {
    case up(fine: Bool)
    case down(fine: Bool)
    case mute

    static let nxKeyTypeSoundUp: Int32 = 0
    static let nxKeyTypeSoundDown: Int32 = 1
    static let nxKeyTypeMute: Int32 = 7
    static let standardStep: Float = 1.0 / 16.0
    static let fineStep: Float = 1.0 / 64.0

    /// Parses an `NSSystemDefined` (subtype 8) AUX media key payload into a volume key action.
    static func parse(subtype: Int16, data1: Int, modifierFlags: NSEvent.ModifierFlags) -> VolumeKeyEvent? {
        guard subtype == 8 else { return nil }
        let keyCode = Int32((data1 & 0xFFFF_0000) >> 16)
        let keyFlags = data1 & 0x0000_FFFF
        let keyState = (keyFlags & 0xFF00) >> 8
        let isKeyDown = keyState == 0x0A
        guard isKeyDown else { return nil }
        let isRepeat = (keyFlags & 0x01) != 0
        let fine = modifierFlags.contains([.option, .shift])

        switch keyCode {
        case nxKeyTypeSoundUp:
            return .up(fine: fine)
        case nxKeyTypeSoundDown:
            return .down(fine: fine)
        case nxKeyTypeMute:
            return isRepeat ? nil : .mute
        default:
            return nil
        }
    }
}

/// Intercepts macOS hardware Volume Up / Volume Down / Mute keys (`NX_SYSDEFINED`)
/// strictly while Multi-Output mode is active, suppressing the native "prohibited" OSD
/// and routing them to Dengzai's Linked Master Volume.
@MainActor
final class CompanionVolumeKeyInterceptor {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isEnabled = false
    private let onEvent: @MainActor (VolumeKeyEvent) -> Void

    var isRunning: Bool { eventTap != nil }

    init(onEvent: @escaping @MainActor (VolumeKeyEvent) -> Void) {
        self.onEvent = onEvent
    }

    deinit {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
    }

    @discardableResult
    func setActive(_ active: Bool) -> Bool {
        isEnabled = active
        if active {
            return startIfNeeded()
        } else {
            stop()
            return false
        }
    }

    static func hasAccessibilityPermission() -> Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    static func requestAccessibilityPermission() -> Bool {
        if AXIsProcessTrusted() { return true }
        return AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    @discardableResult
    private func startIfNeeded() -> Bool {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
            return true
        }
        guard AXIsProcessTrusted() else { return false }

        let systemDefinedMask = CGEventMask(1 << 14) // NX_SYSDEFINED
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, cgEvent, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(cgEvent) }
            let interceptor = Unmanaged<CompanionVolumeKeyInterceptor>.fromOpaque(userInfo).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = interceptor.eventTap, interceptor.isEnabled {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                return Unmanaged.passUnretained(cgEvent)
            }
            guard type.rawValue == 14, interceptor.isEnabled,
                  let nsEvent = NSEvent(cgEvent: cgEvent) else {
                return Unmanaged.passUnretained(cgEvent)
            }
            let subtype = nsEvent.subtype.rawValue
            let data1 = nsEvent.data1
            let keyCode = Int32((data1 & 0xFFFF_0000) >> 16)
            let isVolumeKey = subtype == 8 && (
                keyCode == VolumeKeyEvent.nxKeyTypeSoundUp
                || keyCode == VolumeKeyEvent.nxKeyTypeSoundDown
                || keyCode == VolumeKeyEvent.nxKeyTypeMute
            )
            guard isVolumeKey else {
                return Unmanaged.passUnretained(cgEvent)
            }
            if let parsed = VolumeKeyEvent.parse(subtype: subtype, data1: data1, modifierFlags: nsEvent.modifierFlags) {
                DispatchQueue.main.async {
                    interceptor.onEvent(parsed)
                }
            }
            // Consume both keyDown and keyUp for volume keys so macOS does not flash the prohibited OSD.
            return nil
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: systemDefinedMask,
            callback: callback,
            userInfo: userInfo
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        eventTap = tap
        runLoopSource = source
        return true
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
    }
}

// MARK: - Precision Instrument Floating Volume HUD (Non-Activating OSD)

@MainActor
final class CompanionVolumeHUDController {
    static let shared = CompanionVolumeHUDController()

    private final class HUDPanel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    private lazy var panel: HUDPanel = {
        let p = HUDPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.level = .popUpMenu
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        p.appearance = NSAppearance(named: .darkAqua)
        return p
    }()

    private var dismissWorkItem: DispatchWorkItem?

    func show(volume: Float, isMuted: Bool, deviceCount: Int, style: CompanionAppearanceStyle) {
        dismissWorkItem?.cancel()

        let view = CompanionVolumeHUDView(
            volume: volume,
            isMuted: isMuted,
            deviceCount: deviceCount,
            style: style
        )
        let hosting = NSHostingView(rootView: view)
        hosting.appearance = NSAppearance(named: .darkAqua)
        let size = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: size)

        let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens.first
        let full = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let visible = screen?.visibleFrame ?? full
        let x: CGFloat
        let y: CGFloat
        if let notch = NSApp.windows.first(where: { win in
            win !== panel && win.isVisible && win.frame.height >= 24 && win.frame.height <= 180
                && win.frame.width >= 180 && win.frame.width <= 1200
                && abs(win.frame.midX - full.midX) < 120 && win.frame.maxY >= full.maxY - 8
        }) {
            x = max(visible.minX + 12, min(visible.maxX - size.width - 12, (notch.frame.midX - size.width * 0.5).rounded()))
            y = (notch.frame.minY - size.height - 10).rounded()
        } else {
            x = (full.midX - size.width * 0.5).rounded()
            y = (visible.maxY - size.height - 12).rounded()
        }

        panel.contentView = hosting
        panel.setFrame(NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.24
                self.panel.animator().alphaValue = 0
            }, completionHandler: {
                Task { @MainActor in
                    if self.panel.alphaValue <= 0.01 {
                        self.panel.orderOut(nil)
                    }
                }
            })
        }
        dismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05, execute: work)
    }
}

private struct CompanionVolumeHUDView: View {
    let volume: Float
    let isMuted: Bool
    let deviceCount: Int
    let style: CompanionAppearanceStyle

    private var signalStart: Color {
        style == .obsidianGlass ? Color(hex: 0x7DD3FC) : Color(hex: 0xFF9F43)
    }
    private var signalEnd: Color {
        style == .obsidianGlass ? Color(hex: 0x38BDF8) : Color(hex: 0xF04A1A)
    }

    private var speakerSymbol: String {
        if isMuted || volume <= 0.001 { return "speaker.slash.fill" }
        if volume < 0.35 { return "speaker.wave.1.fill" }
        if volume < 0.7 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    var body: some View {
        let ticks = 16
        let ratio = isMuted ? 0 : CGFloat(max(0, min(1, volume)))
        let litCount = Int((ratio * CGFloat(ticks)).rounded())

        HStack(spacing: 10) {
            Image(systemName: speakerSymbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isMuted ? Color(hex: 0xF87171) : Color(hex: 0xF4F2EC))
                .frame(width: 18)

            HStack(spacing: 3.5) {
                ForEach(0..<ticks, id: \.self) { i in
                    let isLit = !isMuted && i < litCount
                    let isTip = !isMuted && litCount > 0 && i == min(ticks - 1, litCount - 1)
                    let progress = CGFloat(i) / CGFloat(ticks - 1)
                    Capsule(style: .continuous)
                        .fill(
                            isTip ? Color(hex: 0xF4F2EC)
                                : (isLit ? (progress > 0.6 ? signalStart : signalEnd) : Color.white.opacity(0.14))
                        )
                        .frame(width: isTip ? 3.2 : 2.6, height: isTip ? 14 : (isLit ? 11.5 : 8))
                        .shadow(color: isTip ? signalStart.opacity(0.75) : .clear, radius: isTip ? 3 : 0)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(Color(hex: 0x08090C), in: Capsule(style: .continuous))
            .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6))

            Text(isMuted ? L("已静音") : "\(Int((max(0, min(1, volume)) * 100).rounded()))%")
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced).monospacedDigit())
                .foregroundStyle(isMuted ? Color(hex: 0xF87171) : Color(hex: 0xF4F2EC))
                .frame(minWidth: 34, alignment: .trailing)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .background(Color(hex: 0x0C0D10).opacity(0.95), in: Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.18), Color.white.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
        )
        .preferredColorScheme(.dark)
    }
}
