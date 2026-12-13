import AppKit
import SwiftUI

@MainActor final class HydrationReminderToastController: NSObject {
    static let shared = HydrationReminderToastController()
    static let toastSize = HealthReminderToastShell<EmptyView, EmptyView, EmptyView>.defaultSize

    private let host = HealthToastPanelHost(size: toastSize, level: .statusBar, followMouseScreen: false)
    var isVisible: Bool { host.isVisible }

    func show(
        headline: String? = nil,
        detail: String? = nil,
        doneHeadline: String? = nil,
        actionTitle: String? = nil,
        duration: TimeInterval = 20
    ) {
        HydrationReminderScheduler.shared.triggerReminder()
        let nextTimeText = Self.nextScheduledTimeText()
        var acknowledged = false
        let root = HydrationReminderToastView(
            headline: headline ?? L("该喝口水啦"),
            detail: detail ?? L("歇口气，喝一口水"),
            doneHeadline: doneHeadline ?? L("已喝水"),
            actionTitle: actionTitle ?? L("喝了"),
            nextTimeText: nextTimeText,
            autoDismissDuration: duration,
            onAcknowledge: { [weak self] in
                guard let self, self.isVisible else { return HydrationPreferences.shared.todayDrinkCount }
                acknowledged = true
                let preferences = HydrationPreferences.shared
                preferences.recordDrink()
                HealthRhythmCoordinator.shared.recordDrink()
                EdgeLightOverlayController.shared.hide()
                self.host.scheduleAutoDismiss(after: 2.8, ignoreHover: true)
                return preferences.todayDrinkCount
            },
            onSnooze: { [weak self] in
                guard let self, self.isVisible else { return "" }
                acknowledged = true
                HydrationReminderScheduler.shared.snooze(minutes: 15)
                EdgeLightOverlayController.shared.hide()
                self.host.scheduleAutoDismiss(after: 1.8, ignoreHover: true)
                return Self.timeFormatter.string(from: Date().addingTimeInterval(15 * 60))
            },
            onDismiss: { [weak self] in
                guard let self, self.isVisible else { return }
                HydrationReminderScheduler.shared.clearReminder()
                HealthRhythmCoordinator.shared.dismissActiveEvent(ignored: true)
                self.hide()
            },
            onHoverChange: { [weak self] hovering in
                guard let self, self.isVisible, !acknowledged else { return }
                self.host.isHovered = hovering
                if !hovering { self.host.scheduleAutoDismiss(after: 10) }
            }
        )
        host.present(rootView: root, autoDismissAfter: duration)
    }

    func hide() {
        host.hide {
            if !HydrationPreferences.shared.reminderEnabled {
                HydrationReminderScheduler.shared.clearReminder()
            }
        }
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private static func nextScheduledTimeText() -> String {
        let prefs = HydrationPreferences.shared
        guard prefs.reminderEnabled else { return "" }
        let next = HealthRhythmCoordinator.shared.nextHydrationEstimatedDate()
            ?? HydrationReminderScheduler.plan(from: Date(), preferences: prefs, limit: 1).first
        guard let next else { return "" }
        return timeFormatter.string(from: next)
    }
}

// MARK: - Liquid Vessel Pill Toast

private struct HydrationReminderToastView: View {
    @ObservedObject private var languageStore = AppLanguageStore.shared
    let headline: String
    let detail: String
    let doneHeadline: String
    let actionTitle: String
    let nextTimeText: String
    let autoDismissDuration: TimeInterval
    let onAcknowledge: () -> Int
    let onSnooze: () -> String
    let onDismiss: () -> Void
    let onHoverChange: (Bool) -> Void

    @State private var drinkCount: Int?
    @State private var snoozedUntilText: String?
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
    private var snoozed: Bool { snoozedUntilText != nil }

    var body: some View {
        if let until = snoozedUntilText {
            // Minimalist dark snooze confirmation capsule inspired by recent.design
            HStack(spacing: 8) {
                Image(systemName: "clock")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(aquaCore.opacity(0.9))
                Text(L("已推迟"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(warmIvory.opacity(0.92))
                Text(until)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(warmIvory.opacity(0.54))
            }
            .padding(.horizontal, 16)
            .frame(height: 36)
            .background(Color(hex: 0x121418).opacity(0.96), in: Capsule(style: .continuous))
            .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.7))
            .shadow(color: .black.opacity(0.28), radius: 12, y: 4)
            .transition(.scale(scale: 0.92).combined(with: .opacity))
        } else {
        HealthReminderToastShell(
            accent: aquaCore,
            highlight: iceLight,
            acknowledged: acknowledged,
            title: acknowledged ? doneHeadline : headline,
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
                HealthToastSubtitleDotRow(accent: aquaCore, text: detail)
            }
        } actions: {
            if acknowledged {
                if !nextTimeText.isEmpty {
                    nextReminder
                        .transition(.opacity)
                }
            } else {
                HStack(spacing: 6) {
                    HealthToastPrimaryButton(title: actionTitle, accent: aquaCore, highlight: iceLight) {
                        triggerAcknowledge()
                    }

                    Button {
                        let until = onSnooze()
                        if !until.isEmpty {
                            withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82)) {
                                snoozedUntilText = until
                            }
                        }
                    } label: {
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
