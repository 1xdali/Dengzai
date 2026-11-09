import AppKit
import SwiftUI
import QuartzCore

struct EfficientFlightIcon:NSViewRepresentable {
    let active:Bool
    let tint:Color
    func makeNSView(context:Context)->EfficientFlightIconView { EfficientFlightIconView() }
    func updateNSView(_ view:EfficientFlightIconView,context:Context) { view.configure(active:active,tint:NSColor(tint)) }
    static func dismantleNSView(_ view:EfficientFlightIconView,coordinator:()) { view.stop() }
}

/// The toolbar aircraft uses compositor transforms, without a SwiftUI frame timer.
final class EfficientFlightIconView:NSView {
    private let plane = CALayer()
    private let symbolMask = CALayer()
    private let streaks = (0..<3).map { _ in CAShapeLayer() }
    private var renderedSize = CGSize.zero
    private var active = false
    private var tint = NSColor.white
    override var isFlipped:Bool { true }
    override func hitTest(_ point:NSPoint)->NSView? { nil }
    override init(frame:NSRect) {
        super.init(frame:frame)
        wantsLayer = true; layer?.masksToBounds = true
        plane.mask = symbolMask
        if let symbol = NSImage(systemSymbolName:"airplane",accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:13,weight:.medium)) {
            var rect = NSRect(origin:.zero,size:symbol.size)
            symbolMask.contents = symbol.cgImage(forProposedRect:&rect,context:nil,hints:nil)
            symbolMask.contentsGravity = .resizeAspect
        }
        for streak in streaks { layer?.addSublayer(streak); streak.fillColor = nil; streak.lineWidth = 1; streak.lineCap = .round }
        layer?.addSublayer(plane)
    }
    required init?(coder:NSCoder) { nil }
    func configure(active:Bool,tint:NSColor) {
        // Resolve SwiftUI's appearance-dependent color before passing it to Core Animation.
        let color = tint.usingColorSpace(.sRGB) ?? tint
        guard self.active != active || !self.tint.isEqual(color) || plane.backgroundColor == nil else { return }
        self.active = active; self.tint = color
        refresh()
    }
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
        plane.backgroundColor = tint.cgColor; plane.opacity = 1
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
