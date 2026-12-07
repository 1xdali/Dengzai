import AppKit
import QuartzCore

@MainActor
final class EdgeLightOverlayController {
    static let shared = EdgeLightOverlayController()

    private var panel: NSPanel?
    private var canvasView: HealthLightCanvasView?
    private var hideTimer: Timer?
    private var activeScene: EdgeLightScene?

    func show(scene: EdgeLightScene, color: EdgeLightColorPreset, duration: TimeInterval, intensity: Double) {
        hideTimer?.invalidate()
        hideTimer = nil

        guard let screen = Self.activeScreen() else { return }
        let clampedDuration = max(2, duration)
        let clampedIntensity = EdgeLightPreferences.clampIntensity(intensity)
        let cornerRadius: CGFloat = screen.safeAreaInsets.top > 0 ? 14 : 4
        activeScene = scene

        let panel = ensurePanel(for: screen)
        panel.setFrame(screen.frame, display: false)

        let view = canvasView ?? {
            let v = HealthLightCanvasView(frame: NSRect(origin: .zero, size: screen.frame.size))
            v.autoresizingMask = [.width, .height]
            canvasView = v
            return v
        }()
        view.frame = NSRect(origin: .zero, size: screen.frame.size)
        if panel.contentView !== view {
            panel.contentView = view
        }

        view.start(
            scene: scene,
            color: color,
            duration: clampedDuration,
            intensity: clampedIntensity,
            cornerRadius: cornerRadius
        )
        panel.orderFrontRegardless()

        hideTimer = Timer.scheduledTimer(withTimeInterval: clampedDuration + 0.12, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.hide()
            }
        }
    }

    func updateIntensity(_ intensity: Double) {
        canvasView?.setIntensity(EdgeLightPreferences.clampIntensity(intensity))
    }

    func updateColor(_ color: EdgeLightColorPreset, for scene: EdgeLightScene) {
        guard activeScene == scene else { return }
        canvasView?.setColor(color, scene: scene)
    }

    func hide() {
        hideTimer?.invalidate()
        hideTimer = nil
        activeScene = nil
        canvasView?.stop()
        panel?.orderOut(nil)
    }

    private func ensurePanel(for screen: NSScreen) -> NSPanel {
        if let existing = panel { return existing }
        let p = NSPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue - 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        panel = p
        return p
    }

    private static func activeScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        if let hit = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) {
            return hit
        }
        return NSScreen.main ?? NSScreen.screens.first
    }
}

/// Pure CoreAnimation GPU-composited edge light view.
/// Zero full-screen Gaussian blur, zero SwiftUI per-frame layout, 0% main-thread CPU during playback.
@MainActor
private final class HealthLightCanvasView: NSView {
    private let intensityLayer = CALayer()
    private let envelopeLayer = CALayer()
    private let pulseLayer = CALayer()

    private let topEdge = CAGradientLayer()
    private let bottomEdge = CAGradientLayer()
    private let leftEdge = CAGradientLayer()
    private let rightEdge = CAGradientLayer()

    private let rimContainer = CALayer()
    private let conicLayer = CAGradientLayer()
    private let rimMask = CAShapeLayer()

    private let crispRimContainer = CALayer()
    private let crispConicLayer = CAGradientLayer()
    private let crispRimMask = CAShapeLayer()

    private var currentScene: EdgeLightScene = .lookFar
    private var currentCornerRadius: CGFloat = 14

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        setupLayers()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupLayers() {
        guard let root = layer else { return }
        root.masksToBounds = true

        root.addSublayer(intensityLayer)
        intensityLayer.addSublayer(envelopeLayer)
        envelopeLayer.addSublayer(pulseLayer)

        // 4 edge soft glow gradients (GPU linear interpolation, no full-screen blur)
        topEdge.startPoint = CGPoint(x: 0.5, y: 1.0)
        topEdge.endPoint = CGPoint(x: 0.5, y: 0.0)
        bottomEdge.startPoint = CGPoint(x: 0.5, y: 0.0)
        bottomEdge.endPoint = CGPoint(x: 0.5, y: 1.0)
        leftEdge.startPoint = CGPoint(x: 0.0, y: 0.5)
        leftEdge.endPoint = CGPoint(x: 1.0, y: 0.5)
        rightEdge.startPoint = CGPoint(x: 1.0, y: 0.5)
        rightEdge.endPoint = CGPoint(x: 0.0, y: 0.5)

        for edge in [topEdge, bottomEdge, leftEdge, rightEdge] {
            edge.locations = [0.0, 0.22, 0.52, 0.78, 1.0]
            pulseLayer.addSublayer(edge)
        }

        // Flowing wide inner rim (Siri-style rotating conic gradient masked to border)
        conicLayer.type = .conic
        conicLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        conicLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        rimMask.fillColor = NSColor.clear.cgColor
        rimMask.strokeColor = NSColor.white.cgColor
        rimMask.lineWidth = 7.0
        rimContainer.mask = rimMask
        rimContainer.addSublayer(conicLayer)
        rimContainer.opacity = 0.72
        pulseLayer.addSublayer(rimContainer)

        // Crisp 2pt specular edge highlight
        crispConicLayer.type = .conic
        crispConicLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        crispConicLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        crispRimMask.fillColor = NSColor.clear.cgColor
        crispRimMask.strokeColor = NSColor.white.cgColor
        crispRimMask.lineWidth = 2.2
        crispRimContainer.mask = crispRimMask
        crispRimContainer.addSublayer(crispConicLayer)
        crispRimContainer.opacity = 0.92
        envelopeLayer.addSublayer(crispRimContainer)
    }

    override func layout() {
        super.layout()
        layoutSublayers()
    }

    private func layoutSublayers() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let b = bounds
        intensityLayer.frame = b
        envelopeLayer.frame = b
        pulseLayer.frame = b
        rimContainer.frame = b
        crispRimContainer.frame = b

        let sideThickness: CGFloat = 76
        let bottomThickness: CGFloat = currentScene == .standUp ? 190 : 76
        topEdge.frame = CGRect(x: 0, y: b.height - sideThickness, width: b.width, height: sideThickness)
        bottomEdge.frame = CGRect(x: 0, y: 0, width: b.width, height: bottomThickness)
        leftEdge.frame = CGRect(x: 0, y: 0, width: sideThickness, height: b.height)
        rightEdge.frame = CGRect(x: b.width - sideThickness, y: 0, width: sideThickness, height: b.height)

        let diag = hypot(b.width, b.height)
        let conicFrame = CGRect(x: (b.width - diag) / 2, y: (b.height - diag) / 2, width: diag, height: diag)
        conicLayer.frame = conicFrame
        crispConicLayer.frame = conicFrame

        let outerPath = CGPath(roundedRect: b.insetBy(dx: 1.1, dy: 1.1), cornerWidth: currentCornerRadius, cornerHeight: currentCornerRadius, transform: nil)
        crispRimMask.frame = b
        crispRimMask.path = outerPath

        let innerPath = CGPath(roundedRect: b.insetBy(dx: 3.5, dy: 3.5), cornerWidth: currentCornerRadius, cornerHeight: currentCornerRadius, transform: nil)
        rimMask.frame = b
        rimMask.path = innerPath

        CATransaction.commit()
    }

    func start(
        scene: EdgeLightScene,
        color: EdgeLightColorPreset,
        duration: TimeInterval,
        intensity: Double,
        cornerRadius: CGFloat
    ) {
        stop()
        currentScene = scene
        currentCornerRadius = cornerRadius
        layoutSublayers()
        setColor(color, scene: scene)
        setIntensity(intensity)

        // 1. Master fade-in / hold / fade-out envelope (GPU)
        let fadeIn = min(1.1, duration * 0.25)
        let fadeOut = min(1.5, duration * 0.30)
        let inFrac = NSNumber(value: fadeIn / duration)
        let outFrac = NSNumber(value: max(fadeIn / duration, (duration - fadeOut) / duration))
        let envAnim = CAKeyframeAnimation(keyPath: "opacity")
        envAnim.values = [0.0, 1.0, 1.0, 0.0]
        envAnim.keyTimes = [0.0, inFrac, outFrac, 1.0]
        envAnim.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(name: .linear),
            CAMediaTimingFunction(name: .easeIn)
        ]
        envAnim.duration = duration
        envAnim.fillMode = .forwards
        envAnim.isRemovedOnCompletion = false
        envelopeLayer.add(envAnim, forKey: "envelope")

        // 2. Scene breathing / pulse rhythm (GPU)
        let pulseAnim = CAKeyframeAnimation(keyPath: "opacity")
        if scene == .deepBreath {
            // 4s inhale -> 3s hold -> 5s exhale = 12s
            pulseAnim.values = [0.24, 1.0, 0.94, 0.24]
            pulseAnim.keyTimes = [0.0, 0.333, 0.583, 1.0]
            pulseAnim.timingFunctions = [
                CAMediaTimingFunction(name: .easeInEaseOut),
                CAMediaTimingFunction(name: .linear),
                CAMediaTimingFunction(name: .easeInEaseOut)
            ]
            pulseAnim.duration = 12.0
        } else {
            let period: TimeInterval = switch scene {
            case .lookFar: 5.2
            case .standUp: 4.2
            case .hydration: 3.4
            case .deepBreath: 12.0
            }
            pulseAnim.values = [0.38, 1.0, 0.38]
            pulseAnim.keyTimes = [0.0, 0.5, 1.0]
            pulseAnim.timingFunctions = [
                CAMediaTimingFunction(name: .easeInEaseOut),
                CAMediaTimingFunction(name: .easeInEaseOut)
            ]
            pulseAnim.duration = period
        }
        pulseAnim.repeatCount = .infinity
        pulseLayer.add(pulseAnim, forKey: "pulse")

        // 3. Smooth Siri-like conic rim rotation (GPU)
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0.0
        spin.toValue = Double.pi * 2.0
        spin.duration = 11.0
        spin.repeatCount = .infinity
        conicLayer.add(spin, forKey: "spin")
        crispConicLayer.add(spin, forKey: "spin")
    }

    func setIntensity(_ intensity: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        intensityLayer.opacity = Float(intensity)
        CATransaction.commit()
    }

    func setColor(_ preset: EdgeLightColorPreset, scene: EdgeLightScene) {
        let primary = Self.cgColor(preset.primaryHex)
        let secondary = Self.cgColor(preset.secondaryHex)
        let highlight = Self.cgColor(preset.highlightHex)

        let standardColors: [CGColor] = [
            primary.copy(alpha: 0.72)!,
            secondary.copy(alpha: 0.34)!,
            primary.copy(alpha: 0.13)!,
            primary.copy(alpha: 0.03)!,
            primary.copy(alpha: 0.0)!
        ]
        let sunriseBottomColors: [CGColor] = [
            primary.copy(alpha: 0.88)!,
            secondary.copy(alpha: 0.52)!,
            highlight.copy(alpha: 0.22)!,
            primary.copy(alpha: 0.06)!,
            primary.copy(alpha: 0.0)!
        ]
        let conicColors: [CGColor] = [primary, secondary, highlight, secondary, primary]

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topEdge.colors = standardColors
        leftEdge.colors = standardColors
        rightEdge.colors = standardColors
        bottomEdge.colors = scene == .standUp ? sunriseBottomColors : standardColors
        conicLayer.colors = conicColors
        crispConicLayer.colors = conicColors
        CATransaction.commit()
    }

    func stop() {
        envelopeLayer.removeAllAnimations()
        pulseLayer.removeAllAnimations()
        conicLayer.removeAllAnimations()
        crispConicLayer.removeAllAnimations()
    }

    private static func cgColor(_ hex: UInt) -> CGColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0).cgColor
    }
}
