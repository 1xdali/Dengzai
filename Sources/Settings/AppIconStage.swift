import AppKit
import SwiftUI

/// SwiftUI owns the chosen item; pointer movement stays inside one native layer tree.
struct AppIconStage:NSViewRepresentable {
    let images:[NSImage]
    let focusedIndex:Int
    let reducedMotion:Bool
    let reducedTransparency:Bool
    let browse:(Int)->Void
    let use:(Int)->Void
    func makeNSView(context:Context)->AppIconStageView { AppIconStageView() }
    func updateNSView(_ view:AppIconStageView,context:Context) {
        view.configure(images:images,focused:focusedIndex,reducedMotion:reducedMotion,reducedTransparency:reducedTransparency,browse:browse,use:use)
    }
    static func dismantleNSView(_ view:AppIconStageView,coordinator:()) { view.stop() }
}

/// Critically damped settling, sampled only during a short transition. A new grab can
/// evaluate the same curve between ticks, preserving the displayed position and velocity.
struct AppIconStageSpring {
    let origin:CGFloat
    let target:CGFloat
    let velocity:CGFloat
    let started:TimeInterval
    func sample(at time:TimeInterval)->(position:CGFloat,velocity:CGFloat) {
        let t=CGFloat(max(0,time-started)),rate:CGFloat=22
        let offset=origin-target,b=velocity+rate*offset,e=exp(-rate*t)
        return (target+(offset+b*t)*e,(velocity-rate*b*t)*e)
    }
}

final class AppIconStageView:NSView {
    override var isFlipped:Bool { true }
    override var acceptsFirstResponder:Bool { true }
    private let scene=CALayer(),shelf=CALayer(),edgeMask=CAGradientLayer()
    private var images:[NSImage]=[]
    private var tiles:[CALayer]=[],reflections:[CALayer]=[]
    private(set) var page:CGFloat=0
    private var focused=0
    private var initialized=false,reducedMotion=false,reducedTransparency=false
    private var browse:((Int)->Void)?,use:((Int)->Void)?
    private var spring:AppIconStageSpring?,timer:Timer?,wheelEnd:DispatchWorkItem?
    private var down:NSPoint?,grabPage:CGFloat=0,dragged=false
    private var lastTime:TimeInterval=0,lastPage:CGFloat=0,velocity:CGFloat=0
    private var tracking:NSTrackingArea?
    var isAnimating:Bool { timer != nil }
    private var step:CGFloat { AppIconStageLayout(width:bounds.width).step }
    private var now:TimeInterval { ProcessInfo.processInfo.systemUptime }

    init() {
        super.init(frame:.zero)
        wantsLayer=true;focusRingType = .none
        layer=CALayer();layer?.masksToBounds=true
        layer?.addSublayer(scene)
        scene.addSublayer(shelf)
        edgeMask.colors=[NSColor.clear.cgColor,NSColor.white.cgColor,NSColor.white.cgColor,NSColor.clear.cgColor]
        edgeMask.locations=[0,0.035,0.965,1]
        edgeMask.startPoint=CGPoint(x:0,y:0.5);edgeMask.endPoint=CGPoint(x:1,y:0.5)
        scene.mask=edgeMask
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(L("应用图标展示台"))
    }
    required init?(coder:NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(images:[NSImage],focused:Int,reducedMotion:Bool,reducedTransparency:Bool,browse:@escaping (Int)->Void,use:@escaping (Int)->Void) {
        self.browse=browse;self.use=use
        self.reducedMotion=reducedMotion;self.reducedTransparency=reducedTransparency
        let changed=self.images.count != images.count || zip(self.images,images).contains { $0 !== $1 }
        if changed { self.images=images;installImages() }
        if !initialized {
            initialized=true;self.focused=focused;page=CGFloat(focused)
        } else if self.focused != focused {
            self.focused=focused
            if down == nil { settle(to:focused) }
        }
        if reducedMotion, spring != nil { stop();page=CGFloat(focused) }
        render()
    }

    private func installImages() {
        tiles.forEach { $0.removeFromSuperlayer() };reflections.forEach { $0.removeFromSuperlayer() }
        tiles=[];reflections=[]
        for image in images {
            let contents=image.cgImage(forProposedRect:nil,context:nil,hints:nil)
            let reflection=CALayer();reflection.bounds=CGRect(x:0,y:0,width:128,height:30)
            reflection.anchorPoint=CGPoint(x:0.5,y:0);reflection.masksToBounds=true
            let mirrored=CALayer();mirrored.contents=contents;mirrored.contentsScale=4
            mirrored.bounds=CGRect(x:0,y:0,width:128,height:128);mirrored.position=CGPoint(x:64,y:64)
            mirrored.setAffineTransform(CGAffineTransform(scaleX:1,y:-1));reflection.addSublayer(mirrored)
            let fade=CAGradientLayer();fade.frame=reflection.bounds
            fade.colors=[NSColor.white.withAlphaComponent(0.18).cgColor,NSColor.clear.cgColor]
            fade.startPoint=CGPoint(x:0.5,y:0);fade.endPoint=CGPoint(x:0.5,y:1)
            reflection.mask=fade
            scene.addSublayer(reflection);reflections.append(reflection)
            let tile=CALayer();tile.contents=contents;tile.contentsScale=4
            tile.bounds=CGRect(x:0,y:0,width:128,height:128);tile.anchorPoint=CGPoint(x:0.5,y:1)
            tile.shadowColor=NSColor.black.cgColor;tile.shadowOpacity=0.1;tile.shadowRadius=3;tile.shadowOffset=CGSize(width:0,height:2)
            tile.shadowPath=CGPath(roundedRect:CGRect(x:8,y:8,width:112,height:112),cornerWidth:24,cornerHeight:24,transform:nil)
            scene.addSublayer(tile);tiles.append(tile)
        }
    }

    override func layout() {
        super.layout()
        CATransaction.begin();CATransaction.setDisableActions(true)
        scene.frame=bounds;edgeMask.frame=scene.bounds
        shelf.sublayers?.forEach { $0.removeFromSuperlayer() }
        let shadow=CAShapeLayer();shadow.path=CGPath(ellipseIn:CGRect(x:14,y:161,width:max(0,bounds.width-28),height:8),transform:nil)
        shadow.fillColor=NSColor.black.withAlphaComponent(0.035).cgColor
        shelf.addSublayer(shadow)
        let surface=CAGradientLayer();surface.frame=CGRect(x:0,y:144,width:bounds.width,height:15)
        surface.colors=[NSColor(white:0.92,alpha:1).cgColor,NSColor.white.cgColor]
        let mask=CAShapeLayer(),path=CGMutablePath()
        path.move(to:CGPoint(x:18,y:0));path.addLine(to:CGPoint(x:bounds.width-18,y:0))
        path.addLine(to:CGPoint(x:bounds.width-2,y:15));path.addLine(to:CGPoint(x:2,y:15));path.closeSubpath()
        mask.path=path;surface.mask=mask;shelf.addSublayer(surface)
        let rim=CALayer();rim.frame=CGRect(x:2,y:158,width:max(0,bounds.width-4),height:1)
        rim.backgroundColor=NSColor.white.cgColor;shelf.addSublayer(rim)
        CATransaction.commit();render()
    }

    private func render() {
        CATransaction.begin();CATransaction.setDisableActions(true)
        for i in tiles.indices {
            let distance=CGFloat(i)-page,scale=AppIconStageLayout.scale(at:distance)
            let opacity=Float(AppIconStageLayout.opacity(at:distance))
            let x=bounds.width/2+distance*step
            tiles[i].position=CGPoint(x:x,y:150-8*(1-scale))
            tiles[i].setAffineTransform(CGAffineTransform(scaleX:scale,y:scale))
            tiles[i].opacity=opacity;tiles[i].zPosition=10-abs(distance)
            reflections[i].position=CGPoint(x:x,y:136)
            reflections[i].setAffineTransform(CGAffineTransform(scaleX:scale,y:scale))
            reflections[i].opacity=reducedTransparency ? 0 : opacity
        }
        CATransaction.commit()
    }

    private func freeze() {
        if let spring { page=spring.sample(at:now).position }
        timer?.invalidate();timer=nil;spring=nil
        wheelEnd?.cancel();wheelEnd=nil
        render()
    }
    func stop() { freeze();down=nil;dragged=false;page=CGFloat(focused);render() }
    private func settle(to index:Int,velocity:CGFloat?=nil) {
        let inheritedVelocity=spring?.sample(at:now).velocity ?? 0
        freeze()
        let target=AppIconStageLayout.clamped(index,count:images.count)
        guard !reducedMotion,abs(page-CGFloat(target)) > 0.0001 else { page=CGFloat(target);render();return }
        spring=AppIconStageSpring(origin:page,target:CGFloat(target),velocity:velocity ?? inheritedVelocity,started:now)
        let fps=min(120,max(60,window?.screen?.maximumFramesPerSecond ?? 60))
        let tick=Timer(timeInterval:1.0/Double(fps),repeats:true) { [weak self] _ in
            MainActor.assumeIsolated { self?.animate() }
        }
        tick.tolerance=0.001;timer=tick;RunLoop.main.add(tick,forMode:.common)
    }
    private func animate() {
        guard let spring else { return }
        let sample=spring.sample(at:now)
        if window?.isVisible != true || isHiddenOrHasHiddenAncestor || now-spring.started > 0.65 || (abs(sample.position-spring.target)<0.0004 && abs(sample.velocity)<0.008) {
            page=spring.target;timer?.invalidate();timer=nil;self.spring=nil
        } else { page=sample.position }
        render()
    }
    private func request(_ index:Int,velocity:CGFloat?=nil) {
        let target=AppIconStageLayout.clamped(index,count:images.count)
        focused=target;settle(to:target,velocity:velocity);browse?(target)
    }

    override func mouseDown(with event:NSEvent) {
        window?.makeFirstResponder(self)
        freeze();down=convert(event.locationInWindow,from:nil);grabPage=page
        dragged=false;velocity=0;lastPage=page;lastTime=event.timestamp
    }
    override func mouseDragged(with event:NSEvent) {
        guard let down else { return }
        let location=convert(event.locationInWindow,from:nil),dx=location.x-down.x
        guard dragged || abs(dx)>2 else { return }
        dragged=true;NSCursor.closedHand.set()
        let proposed=grabPage-dx/step,upper=CGFloat(max(0,images.count-1))
        if proposed < 0 { page=proposed/(1+abs(proposed)*3) }
        else if proposed > upper { let extra=proposed-upper;page=upper+extra/(1+extra*3) }
        else { page=proposed }
        let dt=event.timestamp-lastTime
        if dt>0.001 { velocity=velocity*0.55+min(10,max(-10,(page-lastPage)/CGFloat(dt)))*0.45 }
        lastTime=event.timestamp;lastPage=page;render()
    }
    override func mouseUp(with event:NSEvent) {
        guard down != nil else { return }
        down=nil;NSCursor.openHand.set()
        if dragged {
            if event.timestamp-lastTime>0.1 { velocity=0 }
            request(Int((page+velocity*0.12).rounded()),velocity:velocity)
        } else {
            let point=convert(event.locationInWindow,from:nil)
            let index=Int((page+(point.x-bounds.width/2)/step).rounded())
            if images.indices.contains(index) {
                let scale=AppIconStageLayout.scale(at:CGFloat(index)-page)
                let center=bounds.width/2+(CGFloat(index)-page)*step
                let hit=CGRect(x:center-64*scale,y:150-128*scale,width:128*scale,height:128*scale)
                if hit.contains(point) {
                    if index == focused && abs(page-CGFloat(index))<0.02 { use?(index) }
                    else { request(index) }
                } else { request(Int(page.rounded())) }
            } else { request(Int(page.rounded())) }
        }
        dragged=false
    }
    override func scrollWheel(with event:NSEvent) {
        guard abs(event.scrollingDeltaX)>abs(event.scrollingDeltaY),abs(event.scrollingDeltaX)>0 else { super.scrollWheel(with:event);return }
        freeze()
        page=min(CGFloat(max(0,images.count-1))+0.15,max(-0.15,page-event.scrollingDeltaX/step))
        render()
        let work=DispatchWorkItem { [weak self] in guard let self else { return };self.request(Int(self.page.rounded())) }
        wheelEnd=work;DispatchQueue.main.asyncAfter(deadline:.now()+0.1,execute:work)
    }
    override func keyDown(with event:NSEvent) {
        switch event.keyCode {
        case 123:request(focused-1)
        case 124:request(focused+1)
        case 36,49:use?(focused)
        default:super.keyDown(with:event)
        }
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area=NSTrackingArea(rect:.zero,options:[.activeInActiveApp,.inVisibleRect,.cursorUpdate],owner:self,userInfo:nil)
        addTrackingArea(area);tracking=area
    }
    override func cursorUpdate(with event:NSEvent) { NSCursor.openHand.set() }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow();if window == nil { stop() } }
    override func viewDidHide() { super.viewDidHide();stop() }
}
