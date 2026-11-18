import AppKit
import SwiftUI
import QuartzCore

struct EfficientFlightIcon:NSViewRepresentable {
    let active:Bool
    let tint:Color
    var dotMatrix = false
    var handDrawn = false
    var drafted = false
    var silicone = false
    func makeNSView(context:Context)->EfficientFlightIconView { EfficientFlightIconView() }
    func updateNSView(_ view:EfficientFlightIconView,context:Context) { view.configure(active:active,tint:NSColor(tint),dotMatrix:dotMatrix,handDrawn:handDrawn,drafted:drafted,silicone:silicone) }
    static func dismantleNSView(_ view:EfficientFlightIconView,coordinator:()) { view.stop() }
}

/// The toolbar aircraft uses compositor transforms, without a SwiftUI frame timer.
final class EfficientFlightIconView:NSView {
    private let plane = CALayer()
    private let symbolMask = CALayer()
    private let streaks = (0..<3).map { _ in CAShapeLayer() }
    private var renderedSize = CGSize.zero
    private var active = false
    private var dotMatrix = false
    private var handDrawn = false
    private var drafted = false
    private var silicone = false
    private var tint = NSColor.white
    override var isFlipped:Bool { true }
    override func hitTest(_ point:NSPoint)->NSView? { nil }
    override init(frame:NSRect) {
        super.init(frame:frame)
        wantsLayer = true; layer?.masksToBounds = true
        plane.mask = symbolMask
        plane.contentsGravity = .resizeAspect
        symbolMask.contents = Self.solidMask
        symbolMask.contentsGravity = .resizeAspect
        for streak in streaks { layer?.addSublayer(streak); streak.fillColor = nil; streak.lineWidth = 1; streak.lineCap = .round }
        layer?.addSublayer(plane)
    }
    required init?(coder:NSCoder) { nil }
    func configure(active:Bool,tint:NSColor,dotMatrix:Bool = false,handDrawn:Bool = false,drafted:Bool = false,silicone:Bool = false) {
        let color = tint.usingColorSpace(.sRGB) ?? tint
        guard self.active != active || self.dotMatrix != dotMatrix || self.handDrawn != handDrawn || self.drafted != drafted || self.silicone != silicone || !self.tint.isEqual(color) || (plane.backgroundColor == nil && plane.contents == nil) else { return }
        let activityChanged = self.active != active
        self.active = active; self.tint = color; self.dotMatrix = dotMatrix; self.handDrawn = handDrawn; self.drafted = drafted; self.silicone = silicone
        CATransaction.begin(); CATransaction.setDisableActions(true)
        symbolMask.contents = Self.artwork(dotMatrix: dotMatrix, handDrawn: handDrawn, drafted: drafted)
        symbolMask.magnificationFilter = handDrawn ? .linear : .nearest
        symbolMask.minificationFilter = .linear
        let molded = silicone ? Self.siliconeArtwork : nil
        plane.mask = molded == nil ? symbolMask : nil
        plane.contents = molded
        plane.backgroundColor = molded == nil ? color.cgColor : nil
        for streak in streaks {
            streak.lineDashPattern = dotMatrix ? [0.2, 3] : nil
            streak.strokeColor = color.cgColor
        }
        CATransaction.commit()
        if activityChanged || renderedSize != bounds.size { refresh() }
    }
    static func artwork(dotMatrix: Bool, handDrawn: Bool, drafted: Bool) -> CGImage? {
        handDrawn ? sketchMask : drafted ? draftMask : dotMatrix ? dotMask : solidMask
    }
    private static let sketchMask: CGImage? = {
        // Draw at 4× and let Core Animation filter it down. A one-pixel stroke
        // rendered straight into a 16-pt layer aliases into a hard, digital edge.
        let side = 288
        let image = NSImage(size: NSSize(width:side,height:side))
        image.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        NSColor.white.setStroke()
        let p = NSBezierPath()
        func pt(_ x:CGFloat,_ y:CGFloat)->NSPoint { NSPoint(x:x*2,y:y*2) }
        p.move(to:pt(15,77)); p.line(to:pt(130,113))
        p.line(to:pt(95,27)); p.line(to:pt(68,66)); p.close()
        p.move(to:pt(68,66)); p.line(to:pt(130,113))
        p.move(to:pt(68,66)); p.line(to:pt(67,40)); p.line(to:pt(81,49))
        // Slightly soft graphite rather than a razor-sharp vector outline.
        p.lineWidth = 4.6; p.lineJoinStyle = .round; p.lineCapStyle = .round
        NSColor.white.withAlphaComponent(0.92).setStroke(); p.stroke()
        image.unlockFocus()
        var rect = NSRect(origin:.zero,size:image.size)
        return image.cgImage(forProposedRect:&rect,context:nil,hints:nil)
    }()
    /// Upper half of the aircraft; reflected about the fuselage centreline.
    private static let halfPlane: CGPath = {
        let half = CGMutablePath()
        half.move(to:CGPoint(x:132,y:72))
        half.addCurve(to:CGPoint(x:109,y:81),control1:CGPoint(x:130,y:78),control2:CGPoint(x:118,y:81))
        half.addLine(to:CGPoint(x:88,y:81))
        half.addLine(to:CGPoint(x:57,y:127))
        half.addQuadCurve(to:CGPoint(x:53,y:129),control:CGPoint(x:55,y:129))
        half.addLine(to:CGPoint(x:44,y:129))
        half.addLine(to:CGPoint(x:58,y:81))
        half.addLine(to:CGPoint(x:30,y:78))
        half.addLine(to:CGPoint(x:18,y:97))
        half.addLine(to:CGPoint(x:10,y:97))
        half.addLine(to:CGPoint(x:16,y:72))
        half.closeSubpath()
        return half
    }()
    static let siliconeArtwork: CGImage? = {
        let side = 144
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let bitmap = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                     space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        var reflection = CGAffineTransform(translationX: 0, y: 144).scaledBy(x: 1, y: -1)
        guard let mirrored = halfPlane.copy(using: &reflection) else { return nil }
        let contour = halfPlane.union(mirrored).copy(strokingWithWidth: 8, lineCap: .round, lineJoin: .round, miterLimit: 1)
            .union(halfPlane.union(mirrored))
        func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CGColor {
            NSColor(srgbRed: red, green: green, blue: blue, alpha: 1).cgColor
        }
        bitmap.saveGState()
        bitmap.translateBy(x: 0, y: -5)
        bitmap.setFillColor(color(0.55, 0.29, 0.22))
        bitmap.addPath(contour); bitmap.fillPath()
        bitmap.restoreGState()
        bitmap.addPath(contour); bitmap.clip()
        let colors = [color(1, 0.80, 0.68), color(0.84, 0.51, 0.40), color(0.70, 0.36, 0.28)]
        if let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 0.58, 1]) {
            bitmap.drawLinearGradient(gradient, start: CGPoint(x: 36, y: 126), end: CGPoint(x: 110, y: 20),
                                      options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        return bitmap.makeImage()
    }()
    /// Drafting outline: the same silhouette as a single stroked contour, with a
    /// dash-dot centreline running past nose and tail.
    private static let draftMask: CGImage? = {
        let side = 144
        guard let output = CGContext(data:nil,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        var reflection = CGAffineTransform(translationX:0,y:144).scaledBy(x:1,y:-1)
        guard let mirrored = halfPlane.copy(using:&reflection) else { return nil }
        // Union the halves so the shared centre edge does not draw.
        let contour = halfPlane.union(mirrored)
        output.setStrokeColor(NSColor.white.cgColor)
        output.setLineWidth(6); output.setLineJoin(.round)
        output.addPath(contour); output.strokePath()
        output.setLineWidth(3); output.setLineDash(phase:0,lengths:[14,5,3,5])
        output.move(to:CGPoint(x:2,y:72)); output.addLine(to:CGPoint(x:142,y:72)); output.strokePath()
        return output.makeImage()
    }()
    private static let solidMask: CGImage? = {
        // Construct one half and reflect it about the fuselage centerline.
        // This keeps wings, tail and nose exactly paired at every display scale.
        let side = 144
        guard let output = CGContext(data:nil,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let half = halfPlane
        output.setFillColor(NSColor.white.cgColor)
        output.addPath(half); output.fillPath()
        var reflection = CGAffineTransform(translationX:0,y:144).scaledBy(x:1,y:-1)
        if let mirrored = half.copy(using:&reflection) { output.addPath(mirrored); output.fillPath() }
        // Match antialiased edge coverage too, avoiding a one-pixel imbalance.
        if let pixels = output.data {
            for row in 0..<(side/2) {
                memcpy(pixels.advanced(by:(side-1-row)*side*4),pixels.advanced(by:row*side*4),side*4)
            }
        }
        return output.makeImage()
    }()
    private static let originalSymbolMask: CGImage? = {
        guard let image = NSImage(systemSymbolName: "airplane", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 128, weight: .medium)) else { return nil }
        var rect = NSRect(origin: .zero, size: image.size)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }()
    private static let dotMask: CGImage? = {
        // Preserve the original dotted silhouette for the future dot-matrix series.
        guard let source = originalSymbolMask else { return nil }
        let side = 144
        guard let sample = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let output = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        sample.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = sample.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        output.setFillColor(NSColor.white.cgColor)
        for y in stride(from: 4, to: side, by: 8) {
            for x in stride(from: 4, to: side, by: 8) where data[y * side * 4 + x * 4 + 3] > 110 {
                output.fillEllipse(in: CGRect(x: Double(x) - 2.6, y: Double(y) - 2.6, width: 5.2, height: 5.2))
            }
        }
        return output.makeImage()
    }()
    override func layout() { super.layout(); if renderedSize != bounds.size { refresh() } }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); refresh() }
    func stop() {
        plane.removeAllAnimations()
        for streak in streaks { streak.removeAllAnimations() }
    }
    private func refresh() {
        stop()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        renderedSize = bounds.size
        plane.frame = CGRect(x:3,y:3,width:16,height:16)
        plane.opacity = 1
        symbolMask.frame = plane.bounds
        for (i,streak) in streaks.enumerated() {
            let path = CGMutablePath(); path.move(to:CGPoint(x:0,y:6+i*5)); path.addLine(to:CGPoint(x:[11,17,8][i],y:6+i*5))
            streak.path = path; streak.strokeColor = tint.cgColor; streak.opacity = 0
        }
        guard active,window != nil else { return }
        let phases = (0...44).map { Double($0)/44 }
        func animate(_ layer:CALayer,_ key:String,_ values:[Double]) {
            let animation = CAKeyframeAnimation(keyPath:key)
            animation.values = values; animation.keyTimes = phases.map { NSNumber(value:$0) }
            animation.duration = 3.6; animation.repeatCount = .infinity
            animation.preferredFrameRateRange = CAFrameRateRange(minimum:8,maximum:12,preferred:12)
            layer.add(animation,forKey:key)
        }
        animate(plane,"transform.translation.x",phases.map { phase in
            let exiting = min(1,max(0,(phase-0.16)/0.34)),entering = min(1,max(0,(phase-0.80)/0.20))
            return phase < 0.50 ? 34*exiting*exiting : phase < 0.80 ? 34 : -30*(1-entering)
        })
        animate(plane,"opacity",phases.map { $0 < 0.5 ? 1 : $0 < 0.8 ? 0 : min(1,max(0,($0-0.8)/0.2)) })
        for (i,streak) in streaks.enumerated() {
            animate(streak,"transform.translation.x",phases.map { ($0*58+Double(i)*7).truncatingRemainder(dividingBy:40)-18 })
            animate(streak,"opacity",phases.map { phase in
                let strength = phase < 0.16 ? 0 : phase < 0.5 ? min(1,max(0,(phase-0.16)/0.34)) : phase < 0.8 ? 1 : 1-min(1,max(0,(phase-0.8)/0.2))
                return strength*(i == 1 ? 0.65 : 0.35)
            })
        }
    }
}

struct EfficientOrbit:NSViewRepresentable {
    let active:Bool
    let tint:Color
    func makeNSView(context:Context)->EfficientOrbitView { EfficientOrbitView() }
    func updateNSView(_ view:EfficientOrbitView,context:Context) { view.configure(active:active,tint:NSColor(tint)) }
    static func dismantleNSView(_ view:EfficientOrbitView,coordinator:()) { view.stop() }
}
final class EfficientOrbitView:NSView {
    private let gradient = CAGradientLayer()
    private let outline = CAShapeLayer()
    private var active = false
    private var tint = NSColor.white
    private var renderedSize = CGSize.zero
    override func hitTest(_ point:NSPoint)->NSView? { nil }
    override init(frame:NSRect) {
        super.init(frame:frame); wantsLayer = true
        gradient.type = .conic; gradient.startPoint = CGPoint(x:0.5,y:0.5); gradient.endPoint = CGPoint(x:1,y:0.5)
        layer?.addSublayer(gradient); layer?.mask = outline
        outline.fillColor = nil; outline.strokeColor = NSColor.white.cgColor; outline.lineWidth = 1.3
    }
    required init?(coder:NSCoder) { nil }
    func configure(active:Bool,tint:NSColor) {
        let color = tint.usingColorSpace(.sRGB) ?? tint
        guard self.active != active || !self.tint.isEqual(color) || gradient.colors == nil else { return }
        self.active = active; self.tint = color; refresh()
    }
    override func layout() { super.layout(); if bounds.size != renderedSize { refresh() } }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); refresh() }
    func stop() { gradient.removeAllAnimations() }
    private func refresh() {
        stop(); renderedSize = bounds.size
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        outline.frame = bounds; outline.path = CGPath(roundedRect:bounds.insetBy(dx:0.7,dy:0.7),cornerWidth:6,cornerHeight:6,transform:nil)
        gradient.frame = bounds.insetBy(dx:-bounds.width/2,dy:-bounds.height/2)
        gradient.colors = [0.08,0.12,0.3,1.0,0.08].map { tint.withAlphaComponent($0).cgColor }
        guard active,window != nil else { return }
        let spin = CABasicAnimation(keyPath:"transform.rotation.z"); spin.fromValue = 0; spin.toValue = 2*Double.pi
        spin.duration = 2; spin.repeatCount = .infinity
        spin.preferredFrameRateRange = CAFrameRateRange(minimum:8,maximum:12,preferred:12)
        gradient.add(spin,forKey:"orbit")
    }
}
