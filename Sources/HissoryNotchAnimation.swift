import AppKit
import SwiftUI
import QuartzCore

/// Only semantic changes reach SwiftUI. Tiny pre-rendered poses play on one CA layer.
struct HissoryEfficientSnake:View {
    @ObservedObject private var presence = SnakePresenceState.shared
    let color:Color
    var accent:Color? = nil
    var scale:CGFloat = 0.65
    var wideLoop = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var visibility = WindowVisibilityState()
    var body:some View {
        Native(color:color,accent:accent ?? color.opacity(0.7),scale:scale,wideLoop:wideLoop,active:visibility.visible,reduced:reduceMotion,mood:presence.mood,bands:[],lap:presence.lapSeconds)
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
        let bands:[SnakeBand]
        let lap:Double
        func makeNSView(context:Context)->HissoryNotchAnimationView { HissoryNotchAnimationView() }
        func updateNSView(_ view:HissoryNotchAnimationView,context:Context) { view.configure(color:NSColor(color),accent:NSColor(accent),scale:scale,wideLoop:wideLoop,active:active,reduced:reduced,mood:mood,bands:bands,lap:lap) }
        static func dismantleNSView(_ view:HissoryNotchAnimationView,coordinator:()) { view.stop() }
    }
}

/// Tail → head, with identical topology for travel, folding and unfolding.
/// Kept pure so the probe can inspect exactly the frames played by the app.
struct SnakePose {
    var body:[CGPoint]
    var eyes:CGFloat = 1
    var look:CGFloat = 0
    var track:[CGPoint] = []
    var pellet:CGPoint? = nil
    var trailOpacity:CGFloat = 1
    /// 0…1 forked-tongue extension; flicks when the snake notices a new app.
    var tongue:CGFloat = 0
    /// Sleeping "z" rise, 0…1; negative hides it.
    var doze:CGFloat = -1
    static func blend(_ a:Self,_ b:Self,_ fraction:Double)->Self {
        let t = CGFloat(max(0,min(1,fraction)))
        return Self(body:zip(a.body,b.body).map { CGPoint(x:$0.x+($1.x-$0.x)*t,y:$0.y+($1.y-$0.y)*t) },eyes:a.eyes+(b.eyes-a.eyes)*t,look:a.look+(b.look-a.look)*t,track:t < 0.5 ? a.track : b.track,pellet:t < 0.5 ? a.pellet : b.pellet,trailOpacity:t < 0.5 ? a.trailOpacity*(1-t*2) : b.trailOpacity*(t*2-1),tongue:a.tongue+(b.tongue-a.tongue)*t)
    }
}

struct SnakeMotion {
    let size:CGSize
    let scale:CGFloat
    let wide:Bool
    var radius:CGFloat { wide ? 2.1 : 2.8 }
    var margin:CGFloat { radius+0.8 }
    static func ease(_ t:Double)->Double { let x = max(0,min(1,t)); return x*x*(3-2*x) }
    static func flick(_ t:Double,at start:Double,length:Double)->CGFloat {
        let u = (t-start)/length
        return u <= 0 || u >= 1 ? 0 : CGFloat(sin(u * .pi))
    }
    /// Idle loop: a slow breath (body swells about its centre) plus a rising "z" when asleep.
    func breathe(_ source:SnakePose,mood:SnakeMood,time t:Double)->SnakePose {
        var pose = source
        let swell = CGFloat(sin(t * .pi * 2))*(mood == .sleeping ? 0.07 : 0.04)
        let xs = source.body.map(\.x), ys = source.body.map(\.y)
        let c = CGPoint(x:((xs.min() ?? 0)+(xs.max() ?? 0))/2,y:((ys.min() ?? 0)+(ys.max() ?? 0))/2)
        pose.body = source.body.map { CGPoint(x:c.x+($0.x-c.x)*(1+swell),y:c.y+($0.y-c.y)*(1+swell*1.4)) }
        if mood == .sleeping { pose.doze = CGFloat(t); pose.eyes = 0 }
        // Settled snakes blink once per breath and glance at the work.
        else { pose.eyes = t > 0.82 && t < 0.9 ? 0.15 : 1; pose.look = source.look+CGFloat(sin(t * .pi * 2))*0.3 }
        return pose
    }
    func route(_ lap:Int)->[CGPoint] {
        // Head and outline stay inside even at the extreme corners of a 16pt canvas.
        let inset = margin
        let area = CGSize(width:max(1,size.width-inset*2),height:max(1,size.height-inset*2))
        return (wide ? HissorySnakeTrack.widePoints(size:area,round:lap) : HissorySnakeTrack.points(size:area,round:lap)).map { CGPoint(x:$0.x+inset,y:$0.y+inset) }
    }
    func point(_ distance:Double)->CGPoint {
        HissorySnakeTrack.point(at:distance-floor(distance),points:route(Int(floor(distance))))
    }
    func roam(_ distance:Double)->SnakePose {
        let lap = Int(floor(distance)), phase = distance-floor(distance)
        return SnakePose(body:(0...32).map { i in
            let d = distance-0.25+Double(i)/32*0.25
            // Side routes now share the same seam as well as the notch routes.
            return point(d)
        },look:CGFloat(sin(phase * .pi * 2 + Double(lap))) * 0.15,track:route(lap),pellet:HissorySnakeTrack.pellet(after:phase,round:lap,farther:wide).map { HissorySnakeTrack.point(at:$0,points:route(lap)) },tongue:Self.flick(phase,at:0.5,length:0.06))
    }
    func rest(_ mood:SnakeMood,near source:SnakePose,look:CGFloat = 0)->SnakePose {
        let head = source.body.last ?? CGPoint(x:size.width/2,y:size.height/2)
        let width = min(size.width-2*margin,wide ? 9 : 15)
        let height = min(size.height-2*margin,wide ? 8 : 15)
        let cx = min(max(head.x,margin+width/2),size.width-margin-width/2)
        let cy = min(max(head.y,margin+height/2),size.height-margin-height/2)
        let points = (0...32).map { i -> CGPoint in
            let t = CGFloat(i)/32
            if mood == .peeking {
                // Lower half plants an S-shaped base; the entire front half rises.
                let x = cx + sin(t * .pi * 2) * width*0.42 + look*width*0.16*max(0,(t-0.5)*2)
                let y = cy+height*0.48-t*height*0.96
                return CGPoint(x:x,y:y)
            }
            if mood == .settled {
                return CGPoint(x:cx-width/2+t*width,y:cy+height*0.27+sin(t * .pi * 2)*height*0.10)
            }
            // An open spiral leaves a readable black centre, rather than a solid blob.
            let angle = CGFloat.pi*0.65+t*CGFloat.pi*2.15
            let r = 1-t*0.58
            return CGPoint(x:cx+cos(angle)*width*0.5*r,y:cy+sin(angle)*height*0.40*r)
        }
        return SnakePose(body:points,eyes:mood == .sleeping ? 0 : 1,look:look)
    }
    /// The first 0.55s follows the current track with continuously falling speed.
    func enter(_ mood:SnakeMood,from source:SnakePose,distance:Double,traveling:Bool,time:Double)->SnakePose {
        let brake = 0.55
        let u = min(1,max(0,time/brake))
        let stoppedDistance = distance + (traveling ? brake/16 : 0)
        let stopped = traveling ? roam(stoppedDistance) : source
        if time < brake && traveling { return roam(distance + brake/8*(u-u*u/2)) }
        let fold = Self.ease((time-brake)/0.85)
        var target = rest(mood,near:stopped)
        target.eyes = 1
        var pose = SnakePose.blend(stopped,target,fold)
        if mood == .peeking { pose.body = follow(from:stopped,to:target,shift:fold*64) }
        if mood == .sleeping { pose.eyes = stopped.eyes*(1-CGFloat(Self.ease((time-1.4)/0.4))) }
        return pose
    }
    func looking(from source:SnakePose,look:CGFloat)->SnakePose {
        var pose = source
        pose.look = look
        let reach = min(15,size.width-2*margin)*0.16
        pose.body = source.body.enumerated().map { index,p in
            let front = max(0,(CGFloat(index)/32-0.45)/0.55)
            return CGPoint(x:min(size.width-margin,max(margin,p.x+(look-source.look)*reach*front)),y:p.y)
        }
        return pose
    }
    /// Feed the existing body behind its head. Opposing head/tail poses must
    /// not be cross-morphed: that collapses an upright snake into a dot.
    func follow(from source:SnakePose,to destination:SnakePose,shift:Double)->[CGPoint] {
        let head = source.body.last!, target = destination.body.first!
        let outside = head.x < size.width/2 ? size.width-margin : margin
        let middleY = (head.y+target.y)/2
        let bow = min(6,(size.height-2*margin)*0.3)
        let bendY = min(size.height-margin,max(margin,middleY+(middleY < size.height/2 ? bow : -bow)))
        let c1 = CGPoint(x:outside,y:bendY), c2 = CGPoint(x:outside,y:bendY)
        var trail = source.body
        for i in 1...32 {
            let t = CGFloat(i)/32, v = 1-t
            trail.append(CGPoint(x:v*v*v*head.x+3*v*v*t*c1.x+3*v*t*t*c2.x+t*t*t*target.x,
                                 y:v*v*v*head.y+3*v*v*t*c1.y+3*v*t*t*c2.y+t*t*t*target.y))
        }
        trail += destination.body.dropFirst()
        return (0...32).map { i in
            let index = min(96,max(0,Double(i)+shift)), lower = Int(index)
            let a = trail[lower], b = trail[min(96,lower+1)], t = CGFloat(index-Double(lower))
            return CGPoint(x:a.x+(b.x-a.x)*t,y:a.y+(b.y-a.y)*t)
        }
    }
    func wake(from source:SnakePose,distance:Double,time:Double)->SnakePose {
        let u = min(1,max(0,(time-0.8)/1.4))
        // At the final seam the head already has the ordinary 1/8-lap velocity.
        let shift = time <= 0.8 ? 32*Self.ease(time/0.8) : 32+32*u*u*(2.3-1.3*u)
        var pose = roam(distance+0.25)
        pose.body = follow(from:source,to:pose,shift:shift)
        pose.eyes = source.eyes+(1-source.eyes)*CGFloat(Self.ease(time/0.35))
        pose.look = source.look*(1-CGFloat(Self.ease(time/0.8)))
        pose.trailOpacity = CGFloat(Self.ease(time/2.2))
        return pose
    }
    func image(_ pose:SnakePose,density:CGFloat,color:NSColor,accent:NSColor? = nil,bands:[SnakeBand] = [])->CGImage? {
        let width = max(1,Int(ceil(size.width*density))),height = max(1,Int(ceil(size.height*density)))
        guard let ctx = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),let head = pose.body.last else { return nil }
        ctx.translateBy(x:0,y:CGFloat(height)); ctx.scaleBy(x:density,y:-density)
        ctx.setLineCap(.round); ctx.setLineJoin(.round)
        if !pose.track.isEmpty {
            ctx.setStrokeColor((accent ?? color).withAlphaComponent(0.06*pose.trailOpacity).cgColor); ctx.setLineWidth(0.6)
            ctx.addLines(between:pose.track); ctx.strokePath()
        }
        if let pellet = pose.pellet {
            let r:CGFloat = wide ? 1.1 : 1.5
            ctx.setFillColor(NSColor.white.withAlphaComponent(pose.trailOpacity).cgColor)
            ctx.fillEllipse(in:CGRect(x:pellet.x-r,y:pellet.y-r,width:r*2,height:r*2))
        }
        func body(_ ink:NSColor,_ width:CGFloat) {
            ctx.setStrokeColor(ink.cgColor); ctx.setLineWidth(width)
            ctx.beginPath(); ctx.addLines(between:pose.body); ctx.strokePath()
        }
        let line:CGFloat = wide ? 2.15 : 2.8
        body(NSColor.white.withAlphaComponent(0.55),line+0.7)
        if bands.isEmpty { body(color,line) }
        else {
            // Each app owns a body segment sized by today's use; the frontmost app sits behind the head.
            let last = pose.body.count-1, total = bands.reduce(0) { $0+$1.share }
            var start = 0
            ctx.setLineWidth(line)
            for (index,band) in bands.enumerated() where start < last {
                let end = index == bands.count-1 ? last : min(last-3,start+max(3,Int((Double(last)*band.share/total).rounded())))
                guard end > start else { continue }
                let rgb = band.rgb
                ctx.setStrokeColor(CGColor(srgbRed:CGFloat(rgb >> 16 & 0xFF)/255,green:CGFloat(rgb >> 8 & 0xFF)/255,blue:CGFloat(rgb & 0xFF)/255,alpha:1))
                ctx.beginPath(); ctx.addLines(between:Array(pose.body[start...end])); ctx.strokePath()
                start = end
            }
        }
        if pose.tongue > 0.05,pose.body.count > 2 {
            let neck = pose.body[pose.body.count-3]
            let dx = head.x-neck.x, dy = head.y-neck.y, len = max(0.01,hypot(dx,dy))
            let ux = dx/len, uy = dy/len, reach = radius+(wide ? 2.2 : 3)*pose.tongue
            let tip = CGPoint(x:head.x+ux*reach,y:head.y+uy*reach)
            ctx.setStrokeColor(NSColor(srgbRed:1,green:0.35,blue:0.42,alpha:1).cgColor); ctx.setLineWidth(wide ? 0.55 : 0.7)
            ctx.move(to:head); ctx.addLine(to:tip)
            for side:CGFloat in [-1,1] { ctx.move(to:tip); ctx.addLine(to:CGPoint(x:tip.x+(ux-uy*side)*0.8,y:tip.y+(uy+ux*side)*0.8)) }
            ctx.strokePath()
        }
        let rect = CGRect(x:head.x-radius,y:head.y-radius*0.88,width:radius*2,height:radius*1.76)
        ctx.setFillColor(color.cgColor); ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.65).cgColor); ctx.setLineWidth(0.5)
        ctx.addEllipse(in:rect); ctx.drawPath(using:.fillStroke)
        // Two high-contrast eyes, visible at native 16pt; lids close only after folding.
        for side:CGFloat in [-1,1] {
            let x = head.x+side*radius*0.43+pose.look*0.38
            let y = head.y-radius*0.12
            if pose.eyes > 0.08 {
                let r = wide ? 0.72 : 0.95
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.fillEllipse(in:CGRect(x:x-r,y:y-r*pose.eyes,width:r*2,height:r*2*pose.eyes))
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.fillEllipse(in:CGRect(x:x-0.33+pose.look*0.18,y:y-0.45*pose.eyes,width:0.66,height:0.9*pose.eyes))
            } else {
                ctx.setStrokeColor(NSColor.white.cgColor); ctx.setLineWidth(wide ? 0.65 : 0.8)
                ctx.move(to:CGPoint(x:x-0.65,y:y)); ctx.addLine(to:CGPoint(x:x+0.55,y:y+0.28)); ctx.strokePath()
            }
        }
        if pose.doze >= 0 {
            // Two pixel "z" glyphs drift up-right from the head and fade.
            for (offset,unit) in [(0.0,wide ? 0.55 : 0.7),(0.5,wide ? 0.45 : 0.55)] as [(Double,CGFloat)] {
                let p = CGFloat((Double(pose.doze)+offset).truncatingRemainder(dividingBy:1))
                let o = CGPoint(x:min(size.width-unit*3,head.x+radius+p*3),y:max(0,head.y-radius-1-p*5))
                ctx.setFillColor(NSColor.white.withAlphaComponent(0.85*(1-p)).cgColor)
                for (x,y) in [(0,0),(1,0),(2,0),(1,1),(0,2),(1,2),(2,2)] { ctx.fill(CGRect(x:o.x+CGFloat(x)*unit,y:o.y+CGFloat(y)*unit,width:unit,height:unit)) }
            }
        }
        return ctx.makeImage()
    }
}

final class HissoryNotchAnimationView:NSView {
    private var ink = NSColor.white
    private var accent = NSColor.white
    private var scale:CGFloat = 0.65
    private var wideLoop = true
    private var mood = SnakeMood.roaming
    private var bands:[SnakeBand] = []
    /// Applied from the next lap so pace changes never jerk the current one.
    private var lapSeconds:Double = 8
    private var sequenceLap:Double = 8
    private var active = false
    private var reduced = false
    private var renderedSize = CGSize.zero
    private var lapTimer:Timer?
    private var poses:[SnakePose] = []
    private var started:CFTimeInterval = 0
    private var duration:Double = 0
    private var distance:Double = 0.4
    private var traveling = false
    private var frozen:SnakePose?
    private var hiddenMood:SnakeMood?
    private var hiddenPose:SnakePose?
    var displayedPose:SnakePose { current() }
    private(set) var sequenceGeneration = 0
    var hasScheduledWork:Bool { lapTimer != nil || layer?.animation(forKey:"snakeFrames") != nil }
    private var motion:SnakeMotion { SnakeMotion(size:bounds.size,scale:scale,wide:wideLoop) }
    override var isFlipped:Bool { true }
    override func hitTest(_ point:NSPoint)->NSView? { nil }
    override init(frame:NSRect) { super.init(frame:frame); wantsLayer = true; layer?.contentsGravity = .resize }
    required init?(coder:NSCoder) { nil }
    private func current()->SnakePose {
        guard !poses.isEmpty else { return frozen ?? motion.roam(distance) }
        let elapsed = max(0,CACurrentMediaTime()-started)
        let index = min(poses.count-1,Int(elapsed/duration*Double(poses.count-1)))
        return poses[index]
    }
    func configure(color:NSColor,accent:NSColor,scale:CGFloat,wideLoop:Bool,active:Bool,reduced:Bool,mood:SnakeMood = .roaming,bands:[SnakeBand] = [],lap:Double = 8) {
        let color = color.usingColorSpace(.sRGB) ?? color
        let accent = accent.usingColorSpace(.sRGB) ?? accent
        lapSeconds = max(4,lap)
        let changedMood = self.mood != mood
        let style = !ink.isEqual(color) || !self.accent.isEqual(accent) || self.scale != scale || self.wideLoop != wideLoop || self.bands != bands
        guard changedMood || style || self.active != active || self.reduced != reduced || layer?.contents == nil else { return }
        // App-colour changes during the four-second peek must not cancel its rise.
        // Recolour the existing sequence at the same clock time; retain its timer.
        if style && !changedMood && self.active == active && self.reduced == reduced && active && window != nil && layer?.contents != nil && self.scale == scale && self.wideLoop == wideLoop {
            ink = color; self.accent = accent; self.bands = bands
            if !poses.isEmpty,let animation = layer?.animation(forKey:"snakeFrames")?.copy() as? CAKeyframeAnimation {
                let density = window?.backingScaleFactor ?? 2
                let images = poses.compactMap { motion.image($0,density:density,color:ink,accent:accent,bands:bands) }
                animation.values = images
                animation.beginTime = layer?.convertTime(started,from:nil) ?? started
                CATransaction.begin(); CATransaction.setDisableActions(true)
                layer?.contents = images.last
                layer?.add(animation,forKey:"snakeFrames")
                CATransaction.commit()
            } else { showStatic(current()) }
            return
        }
        let source = current()
        let terminal = poses.last ?? source
        let wasActive = self.active
        let wasTraveling = traveling
        let restBase = frozenRest
        captureDistance()
        cancel()
        ink = color; self.accent = accent; self.bands = bands; self.scale = scale; self.wideLoop = wideLoop
        self.mood = mood; self.active = active; self.reduced = reduced
        frozen = source
        guard active,window != nil,bounds.width > 0,bounds.height > 0 else {
            // Hidden updates only remember the latest semantic state; no bitmap work.
            if changedMood || wasActive {
                hiddenMood = mood
                hiddenPose = changedMood ? nil : terminal
            }
            return
        }
        if reduced || hiddenMood != nil {
            let target = hiddenMood == mood ? hiddenPose : nil
            hiddenMood = nil; hiddenPose = nil
            showStatic(mood == .roaming ? motion.roam(distance) : (target ?? motion.rest(mood,near:source)))
            if !reduced && mood == .roaming { roam() }
            else if !reduced && mood == .peeking { peek(from:current()) }
            else if !reduced { rest(from:current()) }
        } else if changedMood {
            transition(from:source,traveling:wasTraveling)
        } else if mood == .roaming { roam() }
        else if mood == .peeking { peek(from:source) }
        else { rest(from:restBase ?? source) }
    }
    override func layout() {
        super.layout()
        guard bounds.width > 0,bounds.height > 0,renderedSize != bounds.size else { return }
        let old = renderedSize
        var source = current()
        captureDistance(); cancel()
        if old.width > 0,old.height > 0 {
            source.body = source.body.map { CGPoint(x:$0.x*bounds.width/old.width,y:$0.y*bounds.height/old.height) }
        } else { source = motion.roam(distance) }
        renderedSize = bounds.size; frozen = source
        guard active,window != nil else { return }
        if reduced { showStatic(mood == .roaming ? motion.roam(distance) : motion.rest(mood,near:source)) }
        else if mood == .roaming { roam() }
        else { transition(from:source,traveling:false) }
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stop() }
        else if active {
            // A fast detach/reattach can coalesce the SwiftUI visibility signal.
            // Resume explicitly even if the representable's inputs did not change.
            active = false
            configure(color:ink,accent:accent,scale:scale,wideLoop:wideLoop,active:true,reduced:reduced,mood:mood)
        }
    }
    private func captureDistance() {
        if traveling && poses.count > 1 {
            let index = min(poses.count-1,Int(max(0,CACurrentMediaTime()-started)/duration*Double(poses.count-1)))
            distance += Double(index)/Double(poses.count-1)*duration/sequenceLap
        }
        traveling = false
    }
    private func cancel() {
        lapTimer?.invalidate(); lapTimer = nil
        layer?.removeAnimation(forKey:"snakeFrames")
        poses = []; sequenceGeneration += 1; frozenRest = nil
    }
    func stop() {
        let source = current()
        hiddenPose = poses.last ?? source; hiddenMood = mood
        frozen = source; captureDistance(); cancel()
    }
    /// Base (un-breathed) rest pose of the running idle loop.
    private var frozenRest:SnakePose?
    /// Sleep/settle breathing repeats on the layer itself: no timer, stops with the layer.
    private func rest(from source:SnakePose) {
        var base = source; base.doze = -1; base.tongue = 0
        let restingMood = mood
        cancel()
        guard active,!reduced,window != nil else { showStatic(base); return }
        let density = window?.backingScaleFactor ?? 2
        let sequence = (0..<24).map { motion.breathe(base,mood:restingMood,time:Double($0)/24) }
        let images = sequence.compactMap { motion.image($0,density:density,color:ink,accent:accent,bands:bands) }
        guard images.count == sequence.count else { return }
        let seconds = restingMood == .sleeping ? 4.0 : 3.2
        poses = sequence; started = CACurrentMediaTime(); duration = seconds; frozenRest = base
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer?.contentsScale = density; layer?.contents = images.first
        let animation = CAKeyframeAnimation(keyPath:"contents")
        animation.values = images; animation.calculationMode = .discrete
        animation.duration = seconds; animation.repeatCount = .infinity
        layer?.add(animation,forKey:"snakeFrames")
        CATransaction.commit()
    }
    private func showStatic(_ pose:SnakePose) {
        frozen = pose
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer?.contentsScale = window?.backingScaleFactor ?? 2
        layer?.contents = motion.image(pose,density:layer?.contentsScale ?? 2,color:ink,accent:accent,bands:bands)
        CATransaction.commit()
    }
    private func play(_ sequence:[SnakePose],seconds:Double,completion:(()->Void)? = nil) {
        cancel()
        guard active,!reduced,window != nil,!sequence.isEmpty else { return }
        let density = window?.backingScaleFactor ?? 2
        let images = sequence.compactMap { motion.image($0,density:density,color:ink,accent:accent,bands:bands) }
        guard images.count == sequence.count else { return }
        poses = sequence; started = CACurrentMediaTime(); duration = seconds
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer?.contentsScale = density; layer?.contents = images.last
        let animation = CAKeyframeAnimation(keyPath:"contents")
        animation.values = images
        animation.keyTimes = images.indices.map { NSNumber(value:Double($0)/Double(images.count-1)) }
        animation.calculationMode = .discrete; animation.duration = seconds
        animation.isRemovedOnCompletion = false; animation.fillMode = .forwards
        layer?.add(animation,forKey:"snakeFrames")
        CATransaction.commit()
        let generation = sequenceGeneration
        // At most one cancellable wakeup per sequence, never a per-frame app timer.
        lapTimer = Timer.scheduledTimer(withTimeInterval:seconds,repeats:false) { [weak self] _ in
            guard let self,self.sequenceGeneration == generation else { return }
            let last = self.current()
            self.captureDistance(); self.cancel(); self.showStatic(last)
            completion?()
        }
        lapTimer?.tolerance = 0.02
    }
    private func roam() {
        let start = distance
        // End at the lap seam to regenerate only the next small batch.
        let lap = lapSeconds
        let seconds = max(0.1,(floor(start)+1-start)*lap)
        let count = max(2,Int(ceil(seconds*12)))
        play((0...count).map { motion.roam(start+Double($0)/Double(count)*seconds/lap) },seconds:seconds) { [weak self] in self?.roam() }
        traveling = true; sequenceLap = lap
    }
    private func transition(from source:SnakePose,traveling wasTraveling:Bool) {
        if mood == .roaming {
            // Open eyes and unfurl before accelerating along the saved route.
            let start = distance
            let frames = (0...33).map { motion.wake(from:source,distance:start,time:Double($0)/15) }
            play(frames,seconds:2.2) { [weak self] in self?.distance = start+0.25; self?.roam() }
        } else {
            let targetMood = mood, start = distance
            let frames = (0...27).map { motion.enter(targetMood,from:source,distance:start,traveling:wasTraveling,time:Double($0)/15) }
            if wasTraveling { distance += 0.55/16 }
            play(frames,seconds:1.8) { [weak self] in
                guard let self,self.mood == targetMood else { return }
                if targetMood == .peeking { self.peek(from:self.current()) }
                else { self.rest(from:self.current()) }
            }
        }
    }
    private func peek(from source:SnakePose) {
        // A planted base and an 8–15pt raised front, with visible left/right head turns.
        let frames = (0...36).map { i -> SnakePose in
            let t = Double(i)/36
            let look = CGFloat(sin(t * .pi * 2))
            var pose = motion.looking(from:source,look:look)
            pose.tongue = max(SnakeMotion.flick(t,at:0.12,length:0.14),SnakeMotion.flick(t,at:0.58,length:0.14))
            return pose
        }
        play(frames,seconds:2.4) { [weak self] in
            guard let self,self.mood == .peeking else { return }
            self.peek(from:self.current())
        }
    }
    // Compatibility for synthetic probes; all poses use the production renderer.
    static func frame(size:CGSize,density:CGFloat,color:NSColor,phase:Double,lap:Int,scale:CGFloat = 0.65,wideLoop:Bool = true,accent:NSColor? = nil)->CGImage? {
        let m = SnakeMotion(size:size,scale:scale,wide:wideLoop)
        return m.image(m.roam(Double(lap)+phase),density:density,color:color,accent:accent)
    }
    static func presenceFrame(size:CGSize,density:CGFloat,color:NSColor,mood:SnakeMood)->CGImage? {
        let m = SnakeMotion(size:size,scale:1,wide:size.height <= 20)
        return m.image(m.rest(mood,near:m.roam(0.4)),density:density,color:color)
    }
    deinit { lapTimer?.invalidate() }
}
