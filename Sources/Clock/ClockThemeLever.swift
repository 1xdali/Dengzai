import AppKit
import Combine
import QuartzCore

final class ClockThemeLeverView: NSView {
    static let pullDistance: CGFloat = 12
    static let leadingInset: CGFloat = 27 + pullDistance
    static let width = leadingInset + 10
    static let height: CGFloat = 80
    static let centerOffset: CGFloat = 33
    static let pivot = CGPoint(x: 15 + pullDistance, y: 26)
    private static let armLength: CGFloat = 33
    static let restingGrip = CGPoint(x: pivot.x, y: pivot.y + armLength)
    static let gripHitRect = CGRect(x: restingGrip.x - 12, y: restingGrip.y - 12, width: 24, height: 24)
    static let shaftHitRect = CGRect(x: pivot.x - 6, y: pivot.y - 7, width: 15, height: armLength + 7)
    private let model: ClockModel
    private let mount = CALayer()
    private let hinge = CALayer()
    private let stem = CALayer()
    private let grip = CALayer()
    private let bearing = CALayer()
    private var themeSubscription: AnyCancellable?
    private var languageSubscription: AnyCancellable?

    init(model: ClockModel) {
        self.model = model
        super.init(frame: .zero)
        wantsLayer = true
        [mount, hinge, bearing].forEach { layer?.addSublayer($0) }
        [stem, grip].forEach { hinge.addSublayer($0) }
        mount.frame = CGRect(x: 0, y: 0, width: Self.width, height: Self.height)
        bearing.frame = mount.frame
        hinge.bounds = CGRect(x: -10, y: 0, width: 20, height: Self.armLength + 10)
        hinge.anchorPoint = CGPoint(x: 0.5, y: 0)
        hinge.position = Self.pivot
        stem.bounds = CGRect(x: 0, y: 0, width: 8, height: Self.armLength)
        stem.anchorPoint = CGPoint(x: 0.5, y: 0)
        grip.bounds = CGRect(x: 0, y: 0, width: 20, height: 20)
        grip.position = CGPoint(x: 0, y: Self.armLength)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityEnabled(true)
        setAccessibilityLabel(L("随机切换时钟主题"))
        setAccessibilityHelp(L("按住圆头向左轻拉换肤，松手回位"))
        themeSubscription = model.$themeIndex.removeDuplicates().sink { [weak self] index in
            let theme = clockThemes[min(max(0, index), clockThemes.count - 1)]
            self?.applyMaterial(theme.instrument)
            self?.setAccessibilityValue(L(theme.name))
        }
        languageSubscription = NotificationCenter.default.publisher(for: .appLanguageDidChange).sink { [weak self] _ in
            guard let self else { return }
            self.setAccessibilityLabel(L("随机切换时钟主题"))
            self.setAccessibilityHelp(L("按住圆头向左轻拉换肤，松手回位"))
            self.setAccessibilityValue(L(self.model.theme.name))
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    var gripPosition: CGPoint { hinge.convert(grip.position, to: layer) }

    func containsControl(windowPoint: CGPoint) -> Bool {
        let point = convert(windowPoint, from: nil)
        let shownGrip = (hinge.presentation() ?? hinge).convert(grip.position, to: layer?.presentation() ?? layer)
        let gripBounds = Self.gripHitRect.offsetBy(dx: shownGrip.x - Self.restingGrip.x, dy: shownGrip.y - Self.restingGrip.y)
        return gripBounds.union(Self.gripHitRect).contains(point) || Self.shaftHitRect.contains(point)
    }

    func pull(leftBy distance: CGFloat) -> Bool {
        let travel = min(Self.pullDistance, max(0, distance))
        setAngle(asin(travel / Self.armLength))
        return travel == Self.pullDistance
    }

    private func setAngle(_ angle: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hinge.removeAnimation(forKey: "return")
        hinge.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        CATransaction.commit()
    }

    func returnToRest() {
        let transform = hinge.affineTransform()
        let angle = atan2(transform.b, transform.a)
        guard angle != 0 else { return }
        setAngle(0)
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let animation = CASpringAnimation(keyPath: "transform.rotation.z")
        animation.fromValue = angle
        animation.toValue = 0
        animation.mass = 0.7
        animation.stiffness = 460
        animation.damping = 32
        animation.duration = animation.settlingDuration
        hinge.add(animation, forKey: "return")
    }

    func shuffleTheme() {
        model.advanceLeverTheme()
    }

    override func accessibilityPerformPress() -> Bool {
        guard isAccessibilityEnabled() else { return false }
        shuffleTheme()
        return true
    }

    private func applyMaterial(_ style: ClockInstrumentStyle) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        [mount, stem, grip, bearing].forEach { $0.sublayers = nil }
        let flat = style.isPaper || style.isPixel || style.isBlueprint || style.isMonochrome
        let rim = style.isBlueprint ? style.screenHighlight : style.isPaper ? style.ink : style.isSilicone ? style.keySide : style.isMonochrome ? (style.isPureBlack ? 0x3D3D3D : 0xCCCCCC) : style.bevel[0]
        let pivot = Self.pivot
        if style.isMetal {
            applyMetal(style)
            CATransaction.commit()
            return
        }
        if style.isTrading {
            applyTrading(style)
            CATransaction.commit()
            return
        }
        let mountRect = CGRect(x: pivot.x - 5, y: pivot.y - 7, width: 27, height: 14)
        face(in: mount, rect: mountRect, path: rounded(mountRect.size, radius: style.isPixel ? 1 : 5),
             colors: flat ? [style.shell[2]] : [style.shell[3], style.shell[2], style.shell[0]], rim: rim, rimAlpha: 0.65)

        let shaftRect = stem.bounds.insetBy(dx: 1, dy: 0)
        let shaftColors = flat ? [style.keyFace[1]] : style.isSilicone ? style.keyFace + [style.keySide] : [style.bevel[0], style.keyFace[0], style.bevel[1]]
        face(in: stem, rect: shaftRect, path: rounded(shaftRect.size, radius: style.isSilicone ? 3 : 2),
             colors: shaftColors, rim: rim, across: true)

        let knobPath = style.isPixel ? pixelGrip() : CGPath(ellipseIn: grip.bounds, transform: nil)
        let knobColors = flat ? [style.primaryKeyFace[0]] : style.primaryKeyFace
        face(in: grip, rect: grip.bounds, path: knobPath, colors: knobColors, rim: rim, radial: !flat)
        if style.isBlueprint || style.isPaper {
            let ring = CAShapeLayer()
            ring.path = CGPath(ellipseIn: grip.bounds.insetBy(dx: 2.5, dy: 2.5), transform: nil)
            ring.fillColor = nil
            ring.strokeColor = color(style.isBlueprint ? style.shell[1] : style.ink).copy(alpha: 0.55)
            ring.lineWidth = 0.65
            grip.addSublayer(ring)
        }

        let hub = CGRect(x: pivot.x - 5, y: pivot.y - 6, width: 10, height: 12)
        let hubColors = flat ? [style.shell[1]] : style.isSilicone ? [style.shell[0], style.shell[2], style.keySide] : [style.bevel[0], style.bevel[1], style.keySide]
        face(in: bearing, rect: hub, path: rounded(hub.size, radius: style.isPixel ? 1 : style.isSilicone ? 5 : 4),
             colors: hubColors, rim: rim, across: true)
        CATransaction.commit()
    }

    private func applyMetal(_ style: ClockInstrumentStyle) {
        let pivot = Self.pivot
        let socket = CGRect(x: pivot.x - 4, y: pivot.y - 6.5, width: 26, height: 13)
        let socketShape = rounded(socket.size, radius: 4.5)
        face(in: mount, rect: socket, path: socketShape,
             colors: [style.bevel[1], style.shell[1], style.shell[0], style.shell[2]], rim: style.keySide, rimAlpha: 0.55)
        let grain = CALayer()
        grain.frame = socket
        grain.contents = ClockMetalGrain.image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        grain.contentsRect = CGRect(x: 0, y: 0.45, width: 0.1, height: 0.09)
        grain.opacity = Float(style.grainOpacity * 0.48)
        let grainMask = CAShapeLayer()
        grainMask.frame = grain.bounds
        grainMask.path = socketShape
        grain.mask = grainMask
        mount.addSublayer(grain)
        let highlight = CGRect(x: pivot.x, y: pivot.y + 4.8, width: 21, height: 0.6)
        face(in: mount, rect: highlight, path: rounded(highlight.size, radius: 0.3),
             colors: [style.bevel[2]], rim: style.bevel[2], rimAlpha: 0)

        let shaft = stem.bounds.insetBy(dx: 1.5, dy: 0)
        face(in: stem, rect: shaft, path: rounded(shaft.size, radius: 2.5),
             colors: [0x7D857E, 0xAEB6AF, 0xEDF1E9, 0xBAC1B7, 0x838A82], rim: 0x707A72, across: true, rimAlpha: 0.44)
        let bushing = CGRect(x: pivot.x - 4.5, y: pivot.y - 5, width: 9, height: 10)
        face(in: bearing, rect: bushing, path: rounded(bushing.size, radius: 3),
             colors: [0x797F77, 0xB5BDB3, 0xD3D9CF, 0x8C9288], rim: 0x777E74, across: true, rimAlpha: 0.6)

        let sphere = CGPath(ellipseIn: grip.bounds, transform: nil)
        face(in: grip, rect: grip.bounds, path: sphere,
             colors: [0xFFF1CC, style.primaryKeyFace[0], style.primaryKeyFace[1], 0xA28A56, 0x7F6E49],
             rim: 0x796848, radial: true, rimAlpha: 0.65)
    }

    private func applyTrading(_ style: ClockInstrumentStyle) {
        let pivot = Self.pivot
        let socket = CGRect(x: pivot.x - 4, y: pivot.y - 6.5, width: 26, height: 13)
        face(in: mount, rect: socket, path: rounded(socket.size, radius: 4.0),
             colors: [0x26303E, 0x161C25, 0x0C1016], rim: 0x354357, rimAlpha: 0.75)

        let shaft = stem.bounds.insetBy(dx: 1.5, dy: 0)
        face(in: stem, rect: shaft, path: rounded(shaft.size, radius: 2.5),
             colors: [0x242C38, 0x526074, 0x7F8FA6, 0x3D4859, 0x1B222C], rim: 0x354357, across: true, rimAlpha: 0.65)
        let bushing = CGRect(x: pivot.x - 4.5, y: pivot.y - 5, width: 9, height: 10)
        face(in: bearing, rect: bushing, path: rounded(bushing.size, radius: 3),
             colors: [0x1D2530, 0x3A475A, 0x151B24], rim: 0x38465A, across: true, rimAlpha: 0.75)

        // Amber-gold trading turret ball with bull-green collar ring.
        let sphere = CGPath(ellipseIn: grip.bounds, transform: nil)
        face(in: grip, rect: grip.bounds, path: sphere,
             colors: [0xFFE8B0, 0xF5B041, 0xC9821E, 0x7D4D0C],
             rim: 0x6B4109, radial: true, rimAlpha: 0.85)
        let collar = CAShapeLayer()
        collar.path = CGPath(ellipseIn: grip.bounds.insetBy(dx: 3.2, dy: 3.2), transform: nil)
        collar.fillColor = nil
        collar.strokeColor = color(0x26D98B).copy(alpha: 0.45)
        collar.lineWidth = 0.7
        grip.addSublayer(collar)
    }

    private func face(in parent: CALayer, rect: CGRect, path: CGPath, colors: [UInt], rim: UInt, across: Bool = false, radial: Bool = false, rimAlpha: CGFloat = 1) {
        let shape = CAShapeLayer()
        shape.frame = rect
        shape.path = path
        shape.fillColor = colors.count == 1 ? color(colors[0]) : nil
        shape.strokeColor = color(rim).copy(alpha: rimAlpha)
        shape.lineWidth = 0.65
        if colors.count > 1 {
            let fill = CAGradientLayer()
            fill.frame = rect
            fill.colors = colors.map { color($0) }
            fill.type = radial ? .radial : .axial
            fill.startPoint = radial ? CGPoint(x: 0.34, y: 0.72) : across ? CGPoint(x: 0, y: 0.5) : CGPoint(x: 0.5, y: 0)
            fill.endPoint = radial ? CGPoint(x: 1, y: 0.18) : across ? CGPoint(x: 1, y: 0.5) : CGPoint(x: 0.5, y: 1)
            let mask = CAShapeLayer()
            mask.frame = fill.bounds
            mask.path = path
            fill.mask = mask
            parent.addSublayer(fill)
        }
        parent.addSublayer(shape)
    }

    private func rounded(_ size: CGSize, radius: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(origin: .zero, size: size), cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    private func pixelGrip() -> CGPath {
        let path = CGMutablePath()
        let corners = [(6, 0), (14, 0), (14, 2), (18, 2), (18, 6), (20, 6), (20, 14), (18, 14), (18, 18), (14, 18), (14, 20), (6, 20), (6, 18), (2, 18), (2, 14), (0, 14), (0, 6), (2, 6), (2, 2), (6, 2)]
        path.addLines(between: corners.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }

    private func color(_ hex: UInt) -> CGColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1).cgColor
    }
}
