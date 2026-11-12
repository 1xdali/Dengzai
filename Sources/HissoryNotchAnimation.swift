import AppKit
import SwiftUI
import QuartzCore

/// A tiny bitmap sequence is played by Core Animation. SwiftUI no longer
/// invalidates/layouts the entire notch for every decorative snake frame.
struct HissoryEfficientSnake:View {
    @ObservedObject private var presence = SnakePresenceState.shared
    let color:Color
    var accent:Color? = nil
    var scale:CGFloat = 0.65
    var wideLoop = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var visibility = WindowVisibilityState()
    var body:some View {
        Native(color:color,accent:accent ?? color.opacity(0.7),scale:scale,wideLoop:wideLoop,active:visibility.visible,reduced:reduceMotion,mood:presence.mood)
            .background(WindowVisibilityReader(state:visibility)).accessibilityHidden(true)
    }
    private struct Native:NSViewRepresentable {
        let color:Color
        let accent:Color
        let scale:CGFloat
        let wideLoop:Bool
        let active:Bool
        let reduced:Bool
        let mood:SnakeMood
        func makeNSView(context:Context)->HissoryNotchAnimationView { HissoryNotchAnimationView() }
        func updateNSView(_ view:HissoryNotchAnimationView,context:Context) { view.configure(color:NSColor(color),accent:NSColor(accent),scale:scale,wideLoop:wideLoop,active:active,reduced:reduced,mood:mood) }
        static func dismantleNSView(_ view:HissoryNotchAnimationView,coordinator:()) { view.stop() }
    }
}

final class HissoryNotchAnimationView:NSView {
    private var ink = NSColor.white
    private var accent = NSColor.white
    private var scale:CGFloat = 0.65
    private var wideLoop = true
    private var mood = SnakeMood.roaming
    private var active = false
    private var reduced = false
    private var renderedSize = CGSize.zero
    private var lapTimer:Timer?
    override var isFlipped:Bool { true }
    override func hitTest(_ point:NSPoint)->NSView? { nil }
    override init(frame:NSRect) {
        super.init(frame:frame)
        wantsLayer = true
        layer?.contentsGravity = .resize
    }
    required init?(coder:NSCoder) { nil }
    func configure(color:NSColor,accent:NSColor,scale:CGFloat,wideLoop:Bool,active:Bool,reduced:Bool,mood:SnakeMood = .roaming) {
        let resolved = color.usingColorSpace(.sRGB) ?? color
        let resolvedAccent = accent.usingColorSpace(.sRGB) ?? accent
        guard !ink.isEqual(resolved) || !self.accent.isEqual(resolvedAccent) || self.scale != scale || self.wideLoop != wideLoop || self.active != active || self.reduced != reduced || self.mood != mood || layer?.contents == nil else { return }
        ink = resolved; self.accent = resolvedAccent; self.scale = scale; self.wideLoop = wideLoop
        self.mood = mood
        self.active = active; self.reduced = reduced
        refresh()
    }
    override func layout() {
        super.layout()
        if renderedSize != bounds.size { refresh() }
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stop() } else { refresh() }
    }
    func stop() {
        lapTimer?.invalidate(); lapTimer = nil
        layer?.removeAnimation(forKey:"snakeFrames")
        layer?.removeAnimation(forKey:"presence")
    }
    private func refresh() {
        stop()
        guard bounds.width > 0,bounds.height > 0,let layer else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        renderedSize = bounds.size
        if mood != .roaming {
            layer.contentsScale = window?.backingScaleFactor ?? 2
            layer.contents = Self.presenceFrame(size:bounds.size,density:layer.contentsScale,color:ink,mood:mood)
            if active && !reduced && window != nil && mood == .peeking {
                let peek = CABasicAnimation(keyPath:"transform.translation.y")
                peek.fromValue = 1; peek.toValue = -1; peek.duration = 0.8; peek.autoreverses = true; peek.repeatCount = .infinity
                layer.add(peek,forKey:"presence")
            }
            return
        }
        let now = Date().timeIntervalSinceReferenceDate
        let lap = reduced ? 0 : Int(now/8)
        let phase = reduced ? 0.4 : now.truncatingRemainder(dividingBy:8)/8
        let density = window?.backingScaleFactor ?? 2
        layer.contentsScale = density
        guard active && !reduced && window != nil else {
            layer.contents = Self.frame(size:bounds.size,density:density,color:ink,phase:phase,lap:lap,scale:scale,wideLoop:wideLoop,accent:accent)
            return
        }
        let frames = (0..<96).compactMap { Self.frame(size:bounds.size,density:density,color:ink,phase:Double($0)/96,lap:lap,scale:scale,wideLoop:wideLoop,accent:accent) }
        guard frames.count == 96 else { return }
        layer.contents = frames.last
        let animation = CAKeyframeAnimation(keyPath:"contents")
        animation.values = frames
        animation.keyTimes = (0..<96).map { NSNumber(value:Double($0)/96) }
        animation.calculationMode = .discrete
        animation.duration = 8
        animation.beginTime = CACurrentMediaTime()-phase*8
        animation.isRemovedOnCompletion = false
        animation.fillMode = .forwards
        animation.preferredFrameRateRange = CAFrameRateRange(minimum:8,maximum:12,preferred:12)
        layer.add(animation,forKey:"snakeFrames")
        // One app wakeup per lap instead of a SwiftUI update on every frame.
        lapTimer = Timer.scheduledTimer(withTimeInterval:max(0.03,8-phase*8),repeats:false) { [weak self] _ in self?.refresh() }
        lapTimer?.tolerance = 0.03
    }
    static func frame(size:CGSize,density:CGFloat,color:NSColor,phase:Double,lap:Int,scale:CGFloat = 0.65,wideLoop:Bool = true,accent:NSColor? = nil)->CGImage? {
        let width = max(1,Int(ceil(size.width*density))),height = max(1,Int(ceil(size.height*density)))
        guard let ctx = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.translateBy(x:0,y:CGFloat(height)); ctx.scaleBy(x:density,y:-density)
        let inset:CGFloat = wideLoop ? 0 : 3*scale
        let trackSize = CGSize(width:max(1,size.width-2*inset),height:max(1,size.height-2*inset))
        func route(_ round:Int)->[CGPoint] {
            (wideLoop ? HissorySnakeTrack.widePoints(size:trackSize,round:round) : HissorySnakeTrack.points(size:trackSize,round:round)).map { CGPoint(x:$0.x+inset,y:$0.y+inset) }
        }
        let points = route(lap)
        var path = Path(); path.addLines(points)
        ctx.setStrokeColor((accent ?? color.withAlphaComponent(0.7)).withAlphaComponent((accent?.alphaComponent ?? 0.7)*0.08).cgColor)
        ctx.setLineWidth(1); ctx.addPath(path.cgPath); ctx.strokePath()
        if let target = HissorySnakeTrack.pellet(after:phase,round:lap,farther:wideLoop) {
            let p = HissorySnakeTrack.point(at:target,points:points),r = 1.8*scale
            ctx.setFillColor(NSColor.white.cgColor); ctx.fillEllipse(in:CGRect(x:p.x-r,y:p.y-r,width:r*2,height:r*2))
        }
        let tail = phase-0.25
        var previous = Path(); previous.addLines(wideLoop ? route(lap-1) : points)
        func strokeBody(width:CGFloat,color:CGColor) {
            ctx.setStrokeColor(color); ctx.setLineWidth(width); ctx.setLineCap(.round); ctx.setLineJoin(.round)
            ctx.addPath(path.trimmedPath(from:CGFloat(max(0,tail)),to:CGFloat(phase)).cgPath); ctx.strokePath()
            if tail < 0 { ctx.addPath(previous.trimmedPath(from:CGFloat(1+tail),to:1).cgPath); ctx.strokePath() }
        }
        if !wideLoop { strokeBody(width:3.6*scale+1,color:NSColor.white.withAlphaComponent(0.5).cgColor) }
        strokeBody(width:3.6*scale,color:color.cgColor)
        let head = HissorySnakeTrack.point(at:phase,points:points),next = HissorySnakeTrack.point(at:min(1,phase+0.005),points:points)
        let angle = atan2(next.y-head.y,next.x-head.x)
        ctx.setFillColor(color.cgColor)
        ctx.addPath(Path(roundedRect:CGRect(x:head.x-3*scale,y:head.y-3*scale,width:6*scale,height:6*scale),cornerRadius:1.7*scale).cgPath); ctx.fillPath()
        if !wideLoop {
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.5).cgColor); ctx.setLineWidth(1)
            ctx.addPath(Path(roundedRect:CGRect(x:head.x-3*scale,y:head.y-3*scale,width:6*scale,height:6*scale),cornerRadius:1.7*scale).cgPath); ctx.strokePath()
        }
        let eye = CGPoint(x:head.x+cos(angle-1)*1.7*scale,y:head.y+sin(angle-1)*1.7*scale),r = 0.65*scale
        ctx.setFillColor(NSColor.black.cgColor); ctx.fillEllipse(in:CGRect(x:eye.x-r,y:eye.y-r,width:r*2,height:r*2))
        if Int(phase*64)%2 == 0 {
            ctx.setBlendMode(.clear); ctx.move(to:head)
            ctx.addLine(to:CGPoint(x:head.x+cos(angle-0.4)*4*scale,y:head.y+sin(angle-0.4)*4*scale))
            ctx.addLine(to:CGPoint(x:head.x+cos(angle+0.4)*4*scale,y:head.y+sin(angle+0.4)*4*scale)); ctx.closePath(); ctx.fillPath()
        }
        return ctx.makeImage()
    }
    static func presenceFrame(size:CGSize,density:CGFloat,color:NSColor,mood:SnakeMood)->CGImage? {
        let w = max(1,Int(size.width*density)),h = max(1,Int(size.height*density))
        guard let ctx = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.scaleBy(x:density,y:density)
        let x = size.width/2,y = size.height/2
        ctx.setStrokeColor(color.cgColor); ctx.setLineWidth(3); ctx.setLineCap(.round)
        ctx.move(to:CGPoint(x:x-5,y:y-2)); ctx.addLine(to:CGPoint(x:x+3,y:y-2))
        ctx.addLine(to:CGPoint(x:x+4,y:y+(mood == .peeking ? 4 : 0))); ctx.strokePath()
        ctx.setFillColor(color.cgColor); ctx.fillEllipse(in:CGRect(x:x,y:y-3,width:7,height:6))
        ctx.setStrokeColor(NSColor.black.cgColor); ctx.setLineWidth(0.8)
        ctx.move(to:CGPoint(x:x+3,y:y)); ctx.addLine(to:CGPoint(x:x+5,y:y)); ctx.strokePath()
        if mood == .sleeping {
            ctx.setStrokeColor(color.withAlphaComponent(0.7).cgColor)
            ctx.move(to:CGPoint(x:x-2,y:y+5)); ctx.addLine(to:CGPoint(x:x+1,y:y+5)); ctx.addLine(to:CGPoint(x:x-2,y:y+8)); ctx.addLine(to:CGPoint(x:x+1,y:y+8)); ctx.strokePath()
        } else if mood == .peeking { ctx.setFillColor(NSColor.black.cgColor); ctx.fillEllipse(in:CGRect(x:x+3,y:y,width:1.5,height:1.5)) }
        return ctx.makeImage()
    }
    deinit { lapTimer?.invalidate() }
}
