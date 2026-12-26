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

            HStack(spacing: 10) {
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
                        .minimumScaleFactor(0.9)

                    subtitle()
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                actions()
                    .fixedSize(horizontal: true, vertical: false)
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
        .shadow(color: Color.black.opacity(0.20), radius: 3, x: 0, y: 1.5)
        .shadow(color: Color.black.opacity(0.32), radius: 12, x: 0, y: 5)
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
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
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

    private static let horizontalInset: CGFloat = 44
    private static let topInset: CGFloat = 30
    private static let bottomInset: CGFloat = 48

    private var panelSize: NSSize {
        NSSize(
            width: size.width + Self.horizontalInset * 2,
            height: size.height + Self.topInset + Self.bottomInset
        )
    }

    func present<Content: View>(rootView: Content, autoDismissAfter duration: TimeInterval) {
        dismissTimer?.invalidate()
        dismissTimer = nil
        isHovered = false
        presentationGeneration = UUID()

        let panel = self.panel ?? makePanel()
        let paddedRoot = rootView
            .padding(.horizontal, Self.horizontalInset)
            .padding(.top, Self.topInset)
            .padding(.bottom, Self.bottomInset)
        let host = NSHostingView(rootView: paddedRoot)
        host.frame = NSRect(origin: .zero, size: panelSize)
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = host
        host.layoutSubtreeIfNeeded()

        let targetFrame = computeTargetFrame()
        panel.setFrame(targetFrame, display: false)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        isVisible = true

        if let layer = host.layer {
            layer.removeAllAnimations()
            layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            layer.position = CGPoint(x: panelSize.width * 0.5, y: panelSize.height * 0.5)

            let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)

            let slide = CABasicAnimation(keyPath: "transform.translation.y")
            slide.fromValue = 14.0
            slide.toValue = 0.0

            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 0.96
            scale.toValue = 1.0

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.0
            fade.toValue = 1.0

            let group = CAAnimationGroup()
            group.animations = [slide, scale, fade]
            group.duration = 0.28
            group.timingFunction = timing
            group.fillMode = .backwards

            layer.opacity = 1
            layer.transform = CATransform3DIdentity
            layer.add(group, forKey: "toastPresent")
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

        if let layer = panel.contentView?.layer {
            layer.removeAllAnimations()
            CATransaction.begin()
            CATransaction.setCompletionBlock {
                Task { @MainActor in
                    if !self.isVisible && self.presentationGeneration == token {
                        panel.orderOut(nil)
                        panel.contentView = nil
                    }
                }
            }
            let timing = CAMediaTimingFunction(controlPoints: 0.4, 0, 1, 1)

            let slide = CABasicAnimation(keyPath: "transform.translation.y")
            slide.fromValue = 0.0
            slide.toValue = 10.0

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = layer.presentation()?.opacity ?? 1.0
            fade.toValue = 0.0

            let group = CAAnimationGroup()
            group.animations = [slide, fade]
            group.duration = 0.20
            group.timingFunction = timing
            group.isRemovedOnCompletion = false
            group.fillMode = .forwards

            layer.opacity = 0
            layer.add(group, forKey: "toastDismiss")
            CATransaction.commit()
        } else {
            panel.orderOut(nil)
            panel.contentView = nil
        }
    }

    func scheduleAutoDismiss(after seconds: TimeInterval, ignoreHover: Bool = false, completion: (@MainActor () -> Void)? = nil) {
        dismissTimer?.invalidate()
        dismissTimer = nil
        guard isVisible else { return }
        dismissTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] timer in
            Task { @MainActor in
                guard let self, self.isVisible, self.dismissTimer === timer, ignoreHover || !self.isHovered else { return }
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
        let pw = panelSize.width
        let ph = panelSize.height
        if let notch = NSApp.windows.first(where: { win in
            win !== panel && win.isVisible && win.frame.height >= 24 && win.frame.height <= 96
                && win.frame.width >= 180 && win.frame.width <= 720
                && abs(win.frame.midX - full.midX) < 120 && win.frame.maxY >= full.maxY - 8
        }) {
            let capsuleX = max(visible.minX + 12, min(visible.maxX - w - 12, (notch.frame.midX - w / 2).rounded()))
            let capsuleY = (notch.frame.minY - h - 10).rounded()
            return NSRect(x: capsuleX - Self.horizontalInset, y: capsuleY - Self.bottomInset, width: pw, height: ph)
        }
        let capsuleX = (full.midX - w / 2).rounded()
        let capsuleY = (visible.maxY - h - 12).rounded()
        return NSRect(x: capsuleX - Self.horizontalInset, y: capsuleY - Self.bottomInset, width: pw, height: ph)
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = level
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.isMovable = false
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        panel = p
        return p
    }
}
