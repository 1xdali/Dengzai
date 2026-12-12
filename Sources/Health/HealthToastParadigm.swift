import AppKit
import SwiftUI

/// Shared capsule toast paradigm for all Health reminders (Hydration, Look Far, Stand Up, Deep Breath).
/// Provides the precision matte-charcoal capsule shell, radial left-orb ambient reflection,
/// confirmation ripple ring, machined specular hairline border, and ultra-fine 1.5pt bottom filament progress bar.
struct HealthReminderToastShell<Orb: View, Subtitle: View, Actions: View>: View {
    static var defaultSize: NSSize { NSSize(width: 376, height: 66) }
    static var warmIvory: Color { Color(hex: 0xF4F3EE) }
    static var mintDone: Color { Color(hex: 0x34D399) }

    let accent: Color
    let highlight: Color
    let acknowledged: Bool
    let title: String
    let autoDismissDuration: TimeInterval
    let rippleScale: CGFloat
    let rippleOpacity: Double
    let onHoverChange: (Bool) -> Void
    @ViewBuilder let orb: () -> Orb
    @ViewBuilder let subtitle: () -> Subtitle
    @ViewBuilder let actions: () -> Actions

    @State private var progress: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let capsule = Capsule(style: .continuous)
        let activeAccent = acknowledged ? Self.mintDone : accent

        ZStack {
            // Precision matte charcoal shell (harmonized with Braun companion bar)
            capsule
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color(hex: 0x222328), location: 0),
                            .init(color: Color(hex: 0x15161A), location: 0.52),
                            .init(color: Color(hex: 0x0E0F12), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RadialGradient(
                        colors: [
                            activeAccent.opacity(acknowledged ? 0.24 : 0.16),
                            Color.clear
                        ],
                        center: UnitPoint(x: 0.12, y: 0.5),
                        startRadius: 2,
                        endRadius: 96
                    )
                    .clipShape(capsule)
                )

            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .strokeBorder(activeAccent.opacity(rippleOpacity), lineWidth: 1.5)
                        .frame(width: 40, height: 40)
                        .scaleEffect(rippleScale)

                    orb()
                        .frame(width: 38, height: 38)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: acknowledged ? 15 : 13.5, weight: .semibold))
                        .tracking(-0.2)
                        .foregroundStyle(Self.warmIvory)
                        .lineLimit(1)

                    subtitle()
                }

                Spacer(minLength: 2)

                actions()
            }
            .padding(.leading, 14)
            .padding(.trailing, 12)
            .padding(.vertical, 12)

            // Ultra-fine bottom liquid progress filament (inset 28pt from capsule ends)
            if !acknowledged {
                GeometryReader { geo in
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [accent.opacity(0.0), accent.opacity(0.75), highlight.opacity(0.9)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, (geo.size.width - 56) * progress), height: 1.5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(.leading, 28)
                        .padding(.bottom, 1)
                }
                .allowsHitTesting(false)
            }
        }
        .frame(width: Self.defaultSize.width, height: Self.defaultSize.height)
        .clipShape(capsule)
        .overlay(
            capsule
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.24), location: 0),
                            .init(color: Color.white.opacity(0.07), location: 0.45),
                            .init(color: activeAccent.opacity(0.22), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )
        )
        .preferredColorScheme(.dark)
        .onAppear {
            if !reduceMotion {
                withAnimation(.linear(duration: autoDismissDuration)) {
                    progress = 0
                }
            }
        }
        .onHover { over in
            if !acknowledged { onHoverChange(over) }
        }
    }
}

struct HealthToastPrimaryButton: View {
    let title: String
    let accent: Color
    let highlight: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(Color(hex: 0x09131C))
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(
                    LinearGradient(
                        colors: [highlight, accent],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    in: Capsule(style: .continuous)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(0.45), lineWidth: 0.65)
                )
                .shadow(color: accent.opacity(0.32), radius: 6, y: 2)
        }
        .buttonStyle(HealthToastPressStyle())
    }
}

struct HealthToastCloseButton: View {
    let hovering: Bool
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(HealthReminderToastShell<EmptyView, EmptyView, EmptyView>.warmIvory.opacity(hovering ? 0.65 : 0.36))
                .frame(width: 24, height: 24)
                .background(Color.white.opacity(hovering ? 0.09 : 0.04), in: Circle())
        }
        .buttonStyle(HealthToastPressStyle())
        .accessibilityLabel(accessibilityLabel)
    }
}

struct HealthToastSubtitleDotRow: View {
    let accent: Color
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(accent)
                .frame(width: 4.5, height: 4.5)
                .shadow(color: accent.opacity(0.8), radius: 3)
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(HealthReminderToastShell<EmptyView, EmptyView, EmptyView>.warmIvory.opacity(0.54))
                .lineLimit(1)
        }
    }
}

struct HealthToastPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .brightness(configuration.isPressed ? -0.05 : 0)
            .animation(.spring(response: 0.2, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

/// Shared floating NSPanel host for Health reminder toasts (EdgeLight & Hydration).
@MainActor
final class HealthToastPanelHost {
    let size: NSSize
    let level: NSWindow.Level
    let followMouseScreen: Bool

    private var panel: NSPanel?
    private var dismissTimer: Timer?
    var isHovered = false
    private(set) var isVisible = false
    private var presentationGeneration = UUID()

    init(
        size: NSSize,
        level: NSWindow.Level,
        followMouseScreen: Bool
    ) {
        self.size = size
        self.level = level
        self.followMouseScreen = followMouseScreen
    }

    func present<Content: View>(rootView: Content, autoDismissAfter duration: TimeInterval) {
        dismissTimer?.invalidate()
        dismissTimer = nil
        isHovered = false
        presentationGeneration = UUID()

        let panel = self.panel ?? makePanel()
        let host = NSHostingView(rootView: rootView)
        host.frame = NSRect(origin: .zero, size: size)
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = host

        let targetFrame = computeTargetFrame()
        let startFrame = NSRect(x: targetFrame.origin.x, y: targetFrame.origin.y + 16, width: targetFrame.width, height: targetFrame.height)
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
        scheduleAutoDismiss(after: duration)
    }

    func hide(beforeFade: (() -> Void)? = nil) {
        dismissTimer?.invalidate()
        dismissTimer = nil
        guard let panel, isVisible else { return }
        isVisible = false
        isHovered = false
        beforeFade?()
        let token = presentationGeneration
        let endFrame = NSRect(x: panel.frame.origin.x, y: panel.frame.origin.y + 12, width: panel.frame.width, height: panel.frame.height)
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

    func scheduleAutoDismiss(after seconds: TimeInterval, completion: (@MainActor () -> Void)? = nil) {
        dismissTimer?.invalidate()
        dismissTimer = nil
        guard isVisible else { return }
        dismissTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] timer in
            Task { @MainActor in
                guard let self, self.isVisible, self.dismissTimer === timer, !self.isHovered || seconds <= 1.3 else { return }
                self.hide()
                completion?()
            }
        }
    }

    private func computeTargetFrame() -> NSRect {
        let screen: NSScreen? = if followMouseScreen {
            NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens.first
        } else {
            NSScreen.main ?? NSScreen.screens.first
        }
        let full = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let visible = screen?.visibleFrame ?? full
        let w = size.width
        let h = size.height
        if let notch = NSApp.windows.first(where: { win in
            win !== panel && win.isVisible && win.frame.height >= 24 && win.frame.height <= 96
                && win.frame.width >= 180 && win.frame.width <= 720
                && abs(win.frame.midX - full.midX) < 120 && win.frame.maxY >= full.maxY - 8
        }) {
            let x = (notch.frame.midX - w / 2).rounded()
            let y = (notch.frame.minY - h - 10).rounded()
            return NSRect(x: max(visible.minX + 12, min(visible.maxX - w - 12, x)), y: y, width: w, height: h)
        }
        return NSRect(x: (full.midX - w / 2).rounded(), y: (visible.maxY - h - 12).rounded(), width: w, height: h)
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = level
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.isMovable = false
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        panel = p
        return p
    }
}
