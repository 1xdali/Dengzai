import AppKit
import SwiftUI

@MainActor
final class EdgeLightToastController: NSObject {
    static let shared = EdgeLightToastController()
    static let toastSize = HealthReminderToastShell<EmptyView, EmptyView, EmptyView>.defaultSize

    private var panel: NSPanel?
    private var dismissTimer: Timer?
    private var isHovered = false
    private(set) var isVisible = false
    private var presentationGeneration = UUID()
    private var activeScene: EdgeLightScene?
    private var toastState = EdgeLightToastState()

    func show(scene: EdgeLightScene, color: EdgeLightColorPreset, duration: TimeInterval, onDismiss: @escaping @MainActor () -> Void) {
        guard scene != .hydration else { return }
        dismissTimer?.invalidate()
        dismissTimer = nil
        isHovered = false
        presentationGeneration = UUID()
        activeScene = scene

        let panel = self.panel ?? makePanel()
        let startedAt = Date()
        toastState.scene = scene
        toastState.color = color
        toastState.startedAt = startedAt
        toastState.duration = max(4, duration)
        toastState.runID = UUID()

        let root = EdgeLightToastView(
            state: toastState,
            onAcknowledge: { [weak self] in
                guard let self, self.isVisible else { return }
                EdgeLightOverlayController.shared.hide()
                self.scheduleAutoDismiss(after: 1.05) {
                    onDismiss()
                }
            },
            onDismiss: { [weak self] in
                guard let self, self.isVisible else { return }
                self.hide()
                onDismiss()
            },
            onHoverChange: { [weak self] hovering in
                guard let self, self.isVisible else { return }
                self.isHovered = hovering
                if !hovering {
                    let remaining = max(3, duration - Date().timeIntervalSince(startedAt))
                    self.scheduleAutoDismiss(after: remaining)
                }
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
        scheduleAutoDismiss(after: duration)
    }

    func updateColor(_ color: EdgeLightColorPreset, for scene: EdgeLightScene) {
        if isVisible && activeScene == scene {
            toastState.color = color
        }
    }

    func hide() {
        dismissTimer?.invalidate()
        dismissTimer = nil
        guard let panel, isVisible else { return }
        isVisible = false
        isHovered = false
        activeScene = nil
        let token = presentationGeneration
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

    private func scheduleAutoDismiss(after seconds: TimeInterval, completion: (@MainActor () -> Void)? = nil) {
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
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens.first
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
        p.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.isMovable = false
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        panel = p
        return p
    }
}

@MainActor
private final class EdgeLightToastState: ObservableObject {
    @Published var scene: EdgeLightScene = .lookFar
    @Published var color: EdgeLightColorPreset = .emerald
    @Published var startedAt: Date = Date()
    @Published var duration: TimeInterval = 12
    @Published var runID: UUID = UUID()
}

private struct EdgeLightToastView: View {
    @ObservedObject var state: EdgeLightToastState
    let onAcknowledge: () -> Void
    let onDismiss: () -> Void
    let onHoverChange: (Bool) -> Void

    @State private var acknowledged = false
    @State private var hovering = false
    @State private var rippleScale: CGFloat = 0.72
    @State private var rippleOpacity: Double = 0

    private var headline: String {
        if acknowledged {
            switch state.scene {
            case .lookFar: return L("眼睛放松好了")
            case .standUp: return L("已起身活动")
            case .deepBreath: return L("已完成深呼吸")
            case .hydration: return L("已喝水")
            }
        }
        switch state.scene {
        case .lookFar: return L("抬头看远处")
        case .standUp: return L("起来活动一下")
        case .deepBreath: return L("跟着光环深呼吸")
        case .hydration: return L("该喝口水啦")
        }
    }

    private var staticDetail: String {
        switch state.scene {
        case .lookFar: return L("眺望远处 20 秒，放松眼睛")
        case .standUp: return L("站起来伸展一下肩颈")
        case .deepBreath: return L("放慢呼吸节拍，放松肩颈")
        case .hydration: return L("歇口气，喝一口水")
        }
    }

    private var doneDetail: String {
        switch state.scene {
        case .lookFar: return L("继续保持好状态")
        case .standUp: return L("身体重新充满活力")
        case .deepBreath: return L("心率平稳，继续专注")
        case .hydration: return L("水分已补充")
        }
    }

    private var actionTitle: String {
        switch state.scene {
        case .lookFar: return L("好了")
        case .standUp: return L("站起来了")
        case .deepBreath: return L("完成")
        case .hydration: return L("喝了")
        }
    }

    var body: some View {
        let primary = Color(hex: state.color.primaryHex)
        let secondary = Color(hex: state.color.secondaryHex)
        let highlight = Color(hex: state.color.highlightHex)

        HealthReminderToastShell(
            accent: primary,
            highlight: highlight,
            acknowledged: acknowledged,
            title: headline,
            autoDismissDuration: state.duration,
            rippleScale: rippleScale,
            rippleOpacity: rippleOpacity,
            onHoverChange: { over in
                withAnimation(.easeOut(duration: 0.16)) { hovering = over }
                onHoverChange(over)
            }
        ) {
            if acknowledged {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0x6EE7B7), Color(hex: 0x059669)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                }
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            } else {
                HealthToastAnimatedBadge(
                    scene: state.scene,
                    startedAt: state.startedAt,
                    primary: primary,
                    secondary: secondary,
                    highlight: highlight
                )
            }
        } subtitle: {
            if acknowledged {
                Text(doneDetail)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(HealthReminderToastShell<EmptyView, EmptyView, EmptyView>.warmIvory.opacity(0.72))
                    .lineLimit(1)
            } else if state.scene == .deepBreath {
                BreathPhaseSubtitle(startedAt: state.startedAt, accent: primary)
            } else {
                HealthToastSubtitleDotRow(accent: primary, text: staticDetail)
            }
        } actions: {
            if !acknowledged {
                HStack(spacing: 6) {
                    HealthToastPrimaryButton(title: actionTitle, accent: primary, highlight: highlight) {
                        triggerAcknowledge()
                    }
                    HealthToastCloseButton(hovering: hovering, accessibilityLabel: L("关闭"), action: onDismiss)
                }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .id(state.runID)
    }

    private func triggerAcknowledge() {
        guard !acknowledged else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
            acknowledged = true
        }
        rippleScale = 0.8
        rippleOpacity = 0.75
        withAnimation(.easeOut(duration: 0.65)) {
            rippleScale = 1.45
            rippleOpacity = 0
        }
        onAcknowledge()
    }
}

private struct BreathPhaseSubtitle: View {
    let startedAt: Date
    let accent: Color
    var body: some View {
        TimelineView(.periodic(from: startedAt, by: 0.5)) { ctx in
            let elapsed = max(0, ctx.date.timeIntervalSince(startedAt))
            HealthToastSubtitleDotRow(accent: accent, text: EdgeLightEnvelope.breathPhaseTitle(elapsed: elapsed))
        }
    }
}

/// Isolated 38x38 60fps Canvas badge — only this tiny 38x38 icon animates, never invalidating the Toast card.
private struct HealthToastAnimatedBadge: View {
    let scene: EdgeLightScene
    let startedAt: Date
    let primary: Color
    let secondary: Color
    let highlight: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
            let elapsed = max(0, context.date.timeIntervalSince(startedAt))
            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let bgRect = CGRect(origin: .zero, size: size)
                ctx.fill(
                    Path(ellipseIn: bgRect),
                    with: .radialGradient(
                        Gradient(colors: [primary.opacity(0.28), secondary.opacity(0.06)]),
                        center: center,
                        startRadius: 2,
                        endRadius: size.width / 2
                    )
                )
                ctx.stroke(
                    Path(ellipseIn: bgRect.insetBy(dx: 0.75, dy: 0.75)),
                    with: .color(primary.opacity(0.32)),
                    lineWidth: 1.0
                )

                switch scene {
                case .lookFar:
                    drawLookFarEye(in: &ctx, size: size, elapsed: elapsed)
                case .standUp:
                    drawSitToStandFigure(in: &ctx, size: size, elapsed: elapsed)
                case .deepBreath:
                    drawBreathLotus(in: &ctx, size: size, elapsed: elapsed)
                case .hydration:
                    break
                }
            }
        }
        .frame(width: 38, height: 38)
    }

    // MARK: 1. Look Far — Smooth almond eye with blinking lids, sweeping iris & expanding focus wave

    private func drawLookFarEye(in ctx: inout GraphicsContext, size: CGSize, elapsed: TimeInterval) {
        let cx = size.width / 2
        let cy = size.height / 2

        let ringT = elapsed.truncatingRemainder(dividingBy: 2.4) / 2.4
        let ringR = 11.5 + ringT * 6.5
        ctx.stroke(
            Path(ellipseIn: CGRect(x: cx - ringR, y: cy - ringR, width: ringR * 2, height: ringR * 2)),
            with: .color(primary.opacity((1 - ringT) * 0.55)),
            lineWidth: 1.0
        )

        let blinkCycle = elapsed.truncatingRemainder(dividingBy: 3.6)
        let openness: CGFloat
        if blinkCycle > 3.25 && blinkCycle < 3.42 {
            let t = (blinkCycle - 3.25) / 0.17
            openness = 1.0 - CGFloat(sin(t * .pi * 0.5)) * 0.92
        } else if blinkCycle >= 3.42 && blinkCycle < 3.58 {
            let t = (blinkCycle - 3.42) / 0.16
            openness = 0.08 + CGFloat(sin(t * .pi * 0.5)) * 0.92
        } else {
            openness = 1.0
        }

        let halfW: CGFloat = 11.2
        let curveH: CGFloat = 7.4 * openness

        var eyePath = Path()
        eyePath.move(to: CGPoint(x: cx - halfW, y: cy))
        eyePath.addQuadCurve(to: CGPoint(x: cx + halfW, y: cy), control: CGPoint(x: cx, y: cy - curveH * 1.45))
        eyePath.addQuadCurve(to: CGPoint(x: cx - halfW, y: cy), control: CGPoint(x: cx, y: cy + curveH * 1.45))
        eyePath.closeSubpath()

        ctx.drawLayer { layer in
            layer.clip(to: eyePath)
            layer.fill(eyePath, with: .color(primary.opacity(0.14)))

            let gazeX = CGFloat(sin(elapsed * 1.5)) * 4.2
            let gazeY = CGFloat(cos(elapsed * 0.75)) * 0.9
            let irisCenter = CGPoint(x: cx + gazeX, y: cy + gazeY)
            let irisR: CGFloat = 4.3
            layer.fill(
                Path(ellipseIn: CGRect(x: irisCenter.x - irisR, y: irisCenter.y - irisR, width: irisR * 2, height: irisR * 2)),
                with: .radialGradient(
                    Gradient(colors: [highlight, primary]),
                    center: CGPoint(x: irisCenter.x - 1, y: irisCenter.y - 1),
                    startRadius: 0.5,
                    endRadius: irisR
                )
            )
            let pupilR: CGFloat = 1.8
            layer.fill(
                Path(ellipseIn: CGRect(x: irisCenter.x - pupilR, y: irisCenter.y - pupilR, width: pupilR * 2, height: pupilR * 2)),
                with: .color(Color(hex: 0x0B1018))
            )
            layer.fill(
                Path(ellipseIn: CGRect(x: irisCenter.x - 2.0, y: irisCenter.y - 2.1, width: 1.7, height: 1.7)),
                with: .color(.white.opacity(0.95))
            )
        }

        ctx.stroke(eyePath, with: .color(highlight.opacity(0.92)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
    }

    // MARK: 2. Stand Up — Smooth articulated sit-to-stand figure rising from chair

    private func drawSitToStandFigure(in ctx: inout GraphicsContext, size: CGSize, elapsed: TimeInterval) {
        let cycle = elapsed.truncatingRemainder(dividingBy: 3.2)
        let standT: CGFloat
        if cycle < 0.55 {
            standT = 0
        } else if cycle < 1.55 {
            let p = CGFloat((cycle - 0.55) / 1.0)
            standT = p * p * (3 - 2 * p)
        } else if cycle < 2.45 {
            standT = 1
        } else {
            let p = CGFloat((cycle - 2.45) / 0.75)
            standT = 1 - p * p * (3 - 2 * p)
        }

        func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
        func lerpPt(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
            CGPoint(x: lerp(a.x, b.x, t), y: lerp(a.y, b.y, t))
        }

        var chair = Path()
        chair.move(to: CGPoint(x: 10.5, y: 16.5))
        chair.addLine(to: CGPoint(x: 11.2, y: 24.5))
        chair.addLine(to: CGPoint(x: 18.8, y: 24.5))
        chair.move(to: CGPoint(x: 12.2, y: 24.5))
        chair.addLine(to: CGPoint(x: 12.2, y: 31.2))
        chair.move(to: CGPoint(x: 17.6, y: 24.5))
        chair.addLine(to: CGPoint(x: 17.6, y: 31.2))
        ctx.stroke(
            chair,
            with: .color(.white.opacity(Double(lerp(0.38, 0.16, standT)))),
            style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round)
        )

        var floor = Path()
        floor.move(to: CGPoint(x: 9.5, y: 31.4))
        floor.addLine(to: CGPoint(x: 28.5, y: 31.4))
        ctx.stroke(floor, with: .color(primary.opacity(0.28)), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))

        let lean = sin(standT * .pi) * 2.2
        let foot = CGPoint(x: lerp(23.2, 20.5, standT), y: 30.8)
        let knee = lerpPt(CGPoint(x: 23.0, y: 23.6), CGPoint(x: 20.6, y: 25.0), standT)
        let hip = lerpPt(CGPoint(x: 15.2, y: 23.4), CGPoint(x: 20.4, y: 19.6), standT)
        let shoulder = CGPoint(x: lerp(14.8, 20.4, standT) + lean, y: lerp(15.6, 12.4, standT))
        let head = CGPoint(x: shoulder.x + lean * 0.25, y: shoulder.y - 3.6)

        let elbow = lerpPt(CGPoint(x: 18.5, y: 18.8), CGPoint(x: 24.2, y: 10.6), standT)
        let hand = lerpPt(CGPoint(x: 22.8, y: 18.6), CGPoint(x: 26.6, y: 7.4), standT)

        let bodyStroke = StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round)
        let limbColor = highlight.opacity(0.95)

        var leg = Path()
        leg.move(to: hip)
        leg.addLine(to: knee)
        leg.addLine(to: foot)
        ctx.stroke(leg, with: .color(primary), style: bodyStroke)

        var torso = Path()
        torso.move(to: hip)
        torso.addLine(to: shoulder)
        ctx.stroke(torso, with: .color(limbColor), style: bodyStroke)

        var arm = Path()
        arm.move(to: shoulder)
        arm.addLine(to: elbow)
        arm.addLine(to: hand)
        ctx.stroke(arm, with: .color(limbColor), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))

        let headR: CGFloat = 2.55
        ctx.fill(
            Path(ellipseIn: CGRect(x: head.x - headR, y: head.y - headR, width: headR * 2, height: headR * 2)),
            with: .color(limbColor)
        )
    }

    // MARK: 3. Deep Breath — Apple Watch Breathe style 6-petal luminous flower synced to 4-3-5 cycle

    private func drawBreathLotus(in ctx: inout GraphicsContext, size: CGSize, elapsed: TimeInterval) {
        let pulse = CGFloat(EdgeLightEnvelope.breathPulse(elapsed: elapsed))
        let cx = size.width / 2
        let cy = size.height / 2
        let petalCount = 6
        let petalR: CGFloat = 3.8 + 4.4 * pulse
        let orbit: CGFloat = 1.6 + 5.6 * pulse
        let spin = Double(pulse) * (.pi / 3.0) + elapsed * 0.14

        for i in 0..<petalCount {
            let theta = spin + Double(i) * (2.0 * .pi / Double(petalCount))
            let px = cx + CGFloat(cos(theta)) * orbit
            let py = cy + CGFloat(sin(theta)) * orbit
            let rect = CGRect(x: px - petalR, y: py - petalR, width: petalR * 2, height: petalR * 2)
            let petalColor = i.isMultiple(of: 2) ? primary : secondary
            ctx.fill(Path(ellipseIn: rect), with: .color(petalColor.opacity(Double(0.28 + 0.24 * pulse))))
            ctx.stroke(Path(ellipseIn: rect), with: .color(highlight.opacity(Double(0.32 + 0.35 * pulse))), lineWidth: 0.7)
        }

        let coreR: CGFloat = 2.0 + 1.8 * pulse
        ctx.fill(
            Path(ellipseIn: CGRect(x: cx - coreR, y: cy - coreR, width: coreR * 2, height: coreR * 2)),
            with: .color(highlight.opacity(0.92))
        )
    }
}
