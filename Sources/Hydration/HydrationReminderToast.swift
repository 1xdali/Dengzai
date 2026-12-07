import AppKit
import SwiftUI

@MainActor final class HydrationReminderToastController: NSObject {
    static let shared = HydrationReminderToastController()
    static let toastSize = NSSize(width: 376, height: 66)

    private var panel: NSPanel?
    private var dismissTimer: Timer?
    private var isHovered = false
    private(set) var isVisible = false
    private var presentationGeneration = UUID()

    func show() {
        dismissTimer?.invalidate()
        dismissTimer = nil
        isHovered = false
        presentationGeneration = UUID()
        HydrationReminderScheduler.shared.triggerReminder()
        let panel = self.panel ?? makePanel()
        let nextTimeText = Self.nextScheduledTimeText()
        let root = HydrationReminderToastView(
            nextTimeText: nextTimeText,
            autoDismissDuration: 20,
            onAcknowledge: { [weak self] in
                guard let self, self.isVisible else { return HydrationPreferences.shared.todayDrinkCount }
                let preferences = HydrationPreferences.shared
                preferences.recordDrink()
                HydrationReminderScheduler.shared.clearReminder()
                self.scheduleAutoDismiss(after: 1.15)
                return preferences.todayDrinkCount
            },
            onSnooze: { [weak self] in
                guard let self, self.isVisible else { return }
                HydrationReminderScheduler.shared.snooze(minutes: 15)
                self.hide()
            },
            onDismiss: { [weak self] in
                guard let self, self.isVisible else { return }
                HydrationReminderScheduler.shared.clearReminder()
                self.hide()
            },
            onHoverChange: { [weak self] hovering in
                guard let self, self.isVisible else { return }
                self.isHovered = hovering
                if !hovering { self.scheduleAutoDismiss(after: 10) }
            }
        )
        let host = NSHostingView(rootView: root)
        host.frame = NSRect(origin: .zero, size: Self.toastSize)
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = host

        let targetFrame = computeTargetFrame()
        let startFrame = NSRect(
            x: targetFrame.origin.x,
            y: targetFrame.origin.y + 16,
            width: targetFrame.width,
            height: targetFrame.height
        )
        panel.setFrame(startFrame, display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        isVisible = true

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.34
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            panel.animator().setFrame(targetFrame, display: true)
            panel.animator().alphaValue = 1
        }
        scheduleAutoDismiss(after: 20)
    }

    func hide() {
        dismissTimer?.invalidate()
        dismissTimer = nil
        guard let panel, isVisible else { return }
        isVisible = false
        isHovered = false
        let token = presentationGeneration
        if !HydrationPreferences.shared.reminderEnabled {
            HydrationReminderScheduler.shared.clearReminder()
        }
        let endFrame = NSRect(
            x: panel.frame.origin.x,
            y: panel.frame.origin.y + 12,
            width: panel.frame.width,
            height: panel.frame.height
        )
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 1, 1)
            panel.animator().setFrame(endFrame, display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in
                if !self.isVisible && self.presentationGeneration == token {
                    panel.orderOut(nil)
                    panel.contentView = nil
                }
            }
        })
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private static func nextScheduledTimeText() -> String {
        let prefs = HydrationPreferences.shared
        guard prefs.reminderEnabled,
              let next = HydrationReminderScheduler.plan(from: Date(), preferences: prefs, limit: 1).first else {
            return ""
        }
        return timeFormatter.string(from: next)
    }

    private func scheduleAutoDismiss(after seconds: TimeInterval) {
        dismissTimer?.invalidate()
        dismissTimer = nil
        guard isVisible else { return }
        dismissTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] timer in
            Task { @MainActor in
                guard let self, self.isVisible, self.dismissTimer === timer, !self.isHovered || seconds <= 1.3 else { return }
                self.hide()
            }
        }
    }

    private func computeTargetFrame() -> NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let full = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let visible = screen?.visibleFrame ?? full
        let w = Self.toastSize.width
        let h = Self.toastSize.height
        if let notch = NSApp.windows.first(where: { win in
            win !== panel && win.isVisible && win.frame.height >= 24 && win.frame.height <= 96
                && win.frame.width >= 180 && win.frame.width <= 720
                && abs(win.frame.midX - full.midX) < 120 && win.frame.maxY >= full.maxY - 8
        }) {
            let x = (notch.frame.midX - w / 2).rounded()
            let y = (notch.frame.minY - h - 10).rounded()
            return NSRect(x: max(visible.minX + 12, min(visible.maxX - w - 12, x)), y: y, width: w, height: h)
        }
        let x = (full.midX - w / 2).rounded()
        let y = (visible.maxY - h - 12).rounded()
        return NSRect(x: x, y: y, width: w, height: h)
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.toastSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        panel = p
        return p
    }
}

// MARK: - Liquid Vessel Pill Toast

private struct HydrationReminderToastView: View {
    @ObservedObject private var languageStore = AppLanguageStore.shared
    let nextTimeText: String
    let autoDismissDuration: TimeInterval
    let onAcknowledge: () -> Int
    let onSnooze: () -> Void
    let onDismiss: () -> Void
    let onHoverChange: (Bool) -> Void

    @State private var drinkCount: Int?
    @State private var hovering = false
    @State private var rippleScale: CGFloat = 0.72
    @State private var rippleOpacity: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let iceLight = Color(hex: 0xBAE6FD)
    private let aquaCore = Color(hex: 0x38BDF8)
    private let aquaDeep = Color(hex: 0x0284C7)
    private let mintDone = Color(hex: 0x34D399)
    private let warmIvory = Color(hex: 0xF4F3EE)
    private var acknowledged: Bool { drinkCount != nil }

    var body: some View {
        HealthReminderToastShell(
            accent: aquaCore,
            highlight: iceLight,
            acknowledged: acknowledged,
            title: acknowledged ? L("已喝水") : L("该喝口水啦"),
            autoDismissDuration: autoDismissDuration,
            rippleScale: rippleScale,
            rippleOpacity: rippleOpacity,
            onHoverChange: { over in
                withAnimation(.easeOut(duration: 0.16)) { hovering = over }
                onHoverChange(over)
            }
        ) {
            LiquidVesselOrb(
                filled: acknowledged,
                animate: !reduceMotion,
                topTint: acknowledged ? Color(hex: 0x6EE7B7) : iceLight,
                bottomTint: acknowledged ? Color(hex: 0x059669) : aquaDeep
            )
        } subtitle: {
            if let drinkCount {
                Text(LF("今日已喝 %d 次", drinkCount))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(warmIvory.opacity(0.72))
                    .lineLimit(1)
            } else {
                HealthToastSubtitleDotRow(accent: aquaCore, text: L("歇口气，喝一口水"))
            }
        } actions: {
            if acknowledged {
                if !nextTimeText.isEmpty {
                    nextReminder
                        .transition(.opacity)
                }
            } else {
                HStack(spacing: 6) {
                    HealthToastPrimaryButton(title: L("喝了"), accent: aquaCore, highlight: iceLight) {
                        triggerAcknowledge()
                    }

                    Button(action: onSnooze) {
                        Text("+15m")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(warmIvory.opacity(0.8))
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .background(
                                LinearGradient(
                                    colors: [Color(hex: 0x2B2D34), Color(hex: 0x1E2026)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                in: Capsule(style: .continuous)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.11), lineWidth: 0.6)
                            )
                    }
                    .buttonStyle(HealthToastPressStyle())
                    .help(L("15 分钟后再提醒"))

                    HealthToastCloseButton(hovering: hovering, accessibilityLabel: L("关闭喝水提醒"), action: onDismiss)
                }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
    }

    private var nextReminder: some View {
        HStack(spacing: 10) {
            Image(systemName: "clock")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(mintDone)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("下次提醒"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(warmIvory.opacity(0.68))
                Text(nextTimeText)
                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    .foregroundStyle(warmIvory)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: 42)
        .background(.white.opacity(0.045), in: Capsule())
        .overlay(Capsule().strokeBorder(mintDone.opacity(0.18), lineWidth: 0.75))
        .accessibilityElement(children: .combine)
    }

    private func triggerAcknowledge() {
        guard !acknowledged else { return }
        let count = onAcknowledge()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
            drinkCount = count
        }
        guard !reduceMotion else { return }
        rippleScale = 0.72
        rippleOpacity = 0.85
        withAnimation(.easeOut(duration: 0.65)) {
            rippleScale = 1.48
            rippleOpacity = 0
        }
    }
}

// MARK: - Animated Liquid Vessel Orb

private struct LiquidVesselOrb: View {
    let filled: Bool
    let animate: Bool
    let topTint: Color
    let bottomTint: Color

    var body: some View {
        ZStack {
            // Recessed dark glass well
            Circle()
                .fill(Color(hex: 0x0B0E14))
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8)
                )

            // Animated dual-layer liquid waves
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animate || filled)) { timeline in
                let t = animate ? timeline.date.timeIntervalSinceReferenceDate : 0
                let level: CGFloat = filled ? 1.04 : 0.56

                ZStack {
                    LiquidWaveShape(phase: t * 2.1, amplitude: filled ? 1.0 : 2.3, level: level)
                        .fill(bottomTint.opacity(0.65))

                    LiquidWaveShape(phase: -t * 2.8 + 1.4, amplitude: filled ? 0.8 : 2.6, level: level - 0.02)
                        .fill(
                            LinearGradient(
                                colors: [topTint, bottomTint],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
                .animation(animate ? .easeOut(duration: 0.22) : nil, value: filled)
            }
            .clipShape(Circle())
            .padding(2)

            // Crisp specular glass dome reflection
            Circle()
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.32), location: 0),
                            .init(color: Color.white.opacity(0.04), location: 0.42),
                            .init(color: .clear, location: 0.5)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .padding(2.5)
                .allowsHitTesting(false)

            HydrationDrop()
                .fill(.white.opacity(0.96))
                .frame(width: 10, height: 14)
                .shadow(color: Color.black.opacity(0.35), radius: 2, y: 1)
        }
        .overlay(alignment: .bottomTrailing) {
            if filled {
                Image(systemName: "checkmark")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(Color(hex: 0x12332A))
                    .frame(width: 14, height: 14)
                    .background(Color(hex: 0xB5F8D9), in: Circle())
                    .overlay(Circle().strokeBorder(Color(hex: 0x172622), lineWidth: 1))
                    .transition(.opacity)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct HydrationDrop: Shape {
    func path(in rect: CGRect) -> Path {
        let top = CGPoint(x: rect.midX, y: rect.minY)
        let bottom = CGPoint(x: rect.midX, y: rect.maxY)
        let shoulder = rect.minY + rect.height * 0.63
        var path = Path()
        path.move(to: top)
        path.addCurve(to: bottom,
                      control1: CGPoint(x: rect.maxX + rect.width / 6, y: shoulder),
                      control2: CGPoint(x: rect.maxX + rect.width / 6, y: rect.maxY))
        path.addCurve(to: top,
                      control1: CGPoint(x: rect.minX - rect.width / 6, y: rect.maxY),
                      control2: CGPoint(x: rect.minX - rect.width / 6, y: shoulder))
        path.closeSubpath()
        return path
    }
}

private struct LiquidWaveShape: Shape {
    var phase: Double
    var amplitude: CGFloat
    var level: CGFloat

    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(phase, level) }
        set {
            phase = newValue.first
            level = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let baseY = rect.height * (1 - level)
        path.move(to: CGPoint(x: 0, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: baseY))
        let step: CGFloat = 2
        var x: CGFloat = 0
        while x <= rect.width {
            let rel = Double(x / max(1, rect.width))
            let y = baseY + sin(rel * .pi * 2.2 + phase) * amplitude
            path.addLine(to: CGPoint(x: x, y: y))
            x += step
        }
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.closeSubpath()
        return path
    }
}

private struct TactilePillPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.spring(response: 0.2, dampingFraction: 0.76), value: configuration.isPressed)
    }
}
