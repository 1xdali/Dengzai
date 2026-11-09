import AppKit
import SwiftUI

/// A tiny digital snake: the head is the current app, the tail is the previous
/// app and its duration. Clicking anywhere unfolds the detailed prototype.
struct HissoryDockView: View {
    @ObservedObject var model:ClockModel
    let previous:HissorySession?
    let current:HissorySession?
    var summary = false
    var right = false
    let expand:() -> Void
    @StateObject private var colors = HissoryAppColors()
    private var accent:Color { Color(hex:model.theme.glow) }
    private var bodyColor:Color {
        guard let bundle = previous?.bundle ?? current?.bundle, !bundle.isEmpty else { return accent }
        return colors.color(bundle:bundle)
    }
    var body: some View {
        VStack(spacing:4) {
            if summary {
                if let previous {
                    HissoryDockAppIcon(bundle:previous.bundle).frame(width:13,height:13)
                    Text("\(Int(previous.duration/60))m").font(.system(size:9,weight:.semibold,design:.monospaced))
                }
                HissoryEatingSnake(color:bodyColor,accent:accent).frame(width:28,height:56).padding(.vertical,3)
                    .overlay(HissoryPointerSurface(embedded:false))
                Group {
                    if let current {
                        HissoryDockAppIcon(bundle:current.bundle).frame(width:17,height:17)
                            .padding(4).overlay(HissoryOrbitHighlight(color:accent))
                            .accessibilityLabel("正在记录："+current.app)
                    } else { Image(systemName:"pause").frame(width:25,height:25).accessibilityLabel("暂停记录") }
                }
                Button(action:expand) {
                    HissoryPocketDeviceIcon(color:accent).frame(width:20,height:20)
                        .frame(width:30,height:24)
                        .background(accent.opacity(0.12),in:RoundedRectangle(cornerRadius:3))
                }.buttonStyle(.plain).accessibilityLabel("循迹进入看板")
            } else {
                HissoryEatingSnake(color:bodyColor,accent:.white.opacity(0.7)).frame(width:17,height:56)
            }
        }.padding(.vertical,8).padding(.horizontal,4)
            .frame(width:summary ? 44 : 26,height:summary ? 166 : 72)
            .foregroundStyle(accent).background(Color.black)
            .mask { HissoryDockOutline().scale(x:right ? -1 : 1,y:1) }
            .contentShape(Rectangle())
            .overlay { if !summary { HissoryPointerSurface(embedded:false) } }
            .accessibilityLabel(summary ? "Hissory App 摘要" : "Hissory 小蛇，点击撑开")
            .task(id:Set([previous?.bundle,current?.bundle].compactMap { $0 })) { await colors.load(Set([previous?.bundle,current?.bundle].compactMap { $0 })) }
    }
}
struct HissoryDockAppIcon: View {
    let bundle:String
    @State private var image:NSImage?
    var body: some View {
        Group {
            if let image { Image(nsImage:image).resizable().interpolation(.high) }
            else { Image(systemName:"app").resizable().scaledToFit().foregroundStyle(.secondary) }
        }.accessibilityHidden(true).task(id:bundle) {
            image = NSWorkspace.shared.runningApplications.first(where:{ $0.bundleIdentifier == bundle })?.icon ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier:bundle).map { NSWorkspace.shared.icon(forFile:$0.path) }
        }
    }
}

/// Flat against the physical screen edge, rounded on the two exposed corners.
struct HissoryDockOutline: Shape {
    func path(in rect:CGRect) -> Path {
        let r:CGFloat = 11
        return Path { path in
            path.move(to:CGPoint(x:rect.minX,y:rect.minY))
            path.addQuadCurve(to:CGPoint(x:rect.minX+5,y:rect.minY+5),control:CGPoint(x:rect.minX,y:rect.minY+5))
            path.addLine(to:CGPoint(x:rect.maxX-r,y:rect.minY))
            path.addQuadCurve(to:CGPoint(x:rect.maxX,y:rect.minY+r),control:CGPoint(x:rect.maxX,y:rect.minY))
            path.addLine(to:CGPoint(x:rect.maxX,y:rect.maxY-r))
            path.addQuadCurve(to:CGPoint(x:rect.maxX-r,y:rect.maxY),control:CGPoint(x:rect.maxX,y:rect.maxY))
            path.addLine(to:CGPoint(x:rect.minX+5,y:rect.maxY-5))
            path.addQuadCurve(to:CGPoint(x:rect.minX,y:rect.maxY),control:CGPoint(x:rect.minX,y:rect.maxY-5))
            path.closeSubpath()
        }
    }
}

enum HissorySnakeTrack {
    static func pellet(after phase:Double,round:Int,farther:Bool = false) -> Double? {
        var seed = UInt64(bitPattern:Int64(round)) &+ 73
        let targets = farther ? [0.43,0.88] : [0.18,0.46,0.78]
        for index in targets.indices {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let fraction = targets[index] + Double((seed >> 32)%(farther ? 80 : 140))/1000
            if fraction > phase+0.012 { return fraction }
        }
        return nil
    }
    static func widePoints(size:CGSize,round:Int = 0) -> [CGPoint] {
        var seed = UInt64(bitPattern:Int64(round)) &* 6364136223846793005 &+ 73
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        let bend = 0.42 + Double((seed >> 32)%160)/1000
        let variants:[[(Double,Double)]] = [
            [(0.22,0.16),(0.86,0.16),(0.86,0.36),(bend,0.36),(bend,0.66),(0.86,0.66),(0.86,0.86),(0.14,0.86),(0.14,0.16)],
            [(0.22,0.16),(0.86,0.16),(0.86,0.86),(0.14,0.86),(0.14,0.66),(bend,0.66),(bend,0.36),(0.14,0.36),(0.14,0.16)],
            [(0.22,0.16),(0.86,0.16),(0.86,0.48),(0.66,0.48),(0.66,0.86),(0.14,0.86),(0.14,bend),(0.32,bend),(0.32,0.16)]
        ]
        var points = variants[Int((seed >> 24)%3)].map { CGPoint(x:$0.0*size.width,y:$0.1*size.height) }
        // Every route meets at the same point; the next lap never teleports.
        points.append(points[0]); return points
    }
    static func points(size:CGSize,round:Int = 0) -> [CGPoint] {
        if round != 0 {
            // Each lap uses a fresh deterministic shuffle of vertical turns.
            var seed = UInt64(bitPattern:Int64(round)) &* 6364136223846793005 &+ 1
            var result = [CGPoint(x:size.width*0.15,y:size.height*0.06)]
            for row in 0..<7 {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let x = size.width*(0.35+Double((seed >> 32)%50)/100)
                let y = size.height*(0.06+Double(row)*0.14)
                result.append(CGPoint(x:x,y:result.last!.y))
                result.append(CGPoint(x:x,y:y))
            }
            result.append(CGPoint(x:size.width*0.15,y:result.last!.y))
            result.append(result[0]); return result
        }
        return basePoints(size:size)
    }
    private static func basePoints(size:CGSize) -> [CGPoint] {
        [(0.22,0.08),(0.76,0.08),(0.76,0.30),(0.32,0.30),(0.32,0.54),
         (0.76,0.54),(0.76,0.90),(0.10,0.90),(0.10,0.08),(0.22,0.08)]
            .map { CGPoint(x:$0.0*size.width,y:$0.1*size.height) }
    }
    static func point(at fraction:Double,points:[CGPoint]) -> CGPoint {
        let lengths = zip(points,points.dropFirst()).map { hypot($1.x-$0.x,$1.y-$0.y) }
        let total = lengths.reduce(0,+)
        var remaining = CGFloat(max(0,min(1,fraction)))*total
        for (i,length) in lengths.enumerated() {
            if remaining <= length && length > 0 {
                let t = remaining/length
                return CGPoint(x:points[i].x+(points[i+1].x-points[i].x)*t,y:points[i].y+(points[i+1].y-points[i].y)*t)
            }
            remaining -= length
        }
        return points.last ?? .zero
    }
}
struct HissoryEatingSnake: View {
    let color:Color
    let accent:Color
    var scale:CGFloat = 1
    var wideLoop = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var visibility = WindowVisibilityState()
    var body: some View {
        TimelineView(.animation(minimumInterval:1.0/24,paused:reduceMotion || !visibility.visible)) { timeline in
            let phase = reduceMotion ? 0.4 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:8)/8
            Canvas { context,size in
                let lap = reduceMotion ? 0 : Int(timeline.date.timeIntervalSinceReferenceDate/8)
                // Keep the full head and round stroke caps inside the narrow side canvas.
                let inset:CGFloat = wideLoop ? 0 : 3 * scale
                let trackSize = CGSize(width:max(1,size.width-2*inset),height:max(1,size.height-2*inset))
                let points = (wideLoop ? HissorySnakeTrack.widePoints(size:trackSize,round:lap) : HissorySnakeTrack.points(size:trackSize,round:lap))
                    .map { CGPoint(x:$0.x+inset,y:$0.y+inset) }
                var path = Path(); path.addLines(points)
                var wrappedPath = path
                if wideLoop {
                    wrappedPath = Path()
                    wrappedPath.addLines(HissorySnakeTrack.widePoints(size:trackSize,round:lap-1))
                }
                context.stroke(path,with:.color(accent.opacity(0.08)),lineWidth:1)
                // One bean at a time. Targets are stable until eaten, then
                // jump to the next pseudo-random position ahead on this lap.
                if let fraction = HissorySnakeTrack.pellet(after:phase,round:lap,farther:wideLoop) {
                    let p = HissorySnakeTrack.point(at:fraction,points:points)
                    let radius = 1.8*scale
                    context.fill(Path(ellipseIn:CGRect(x:p.x-radius,y:p.y-radius,width:radius*2,height:radius*2)),with:.color(.white))
                }
                let tail = phase-0.25
                let stroke = StrokeStyle(lineWidth:3.6*scale,lineCap:.round,lineJoin:.round)
                if !wideLoop {
                    let outline = StrokeStyle(lineWidth:stroke.lineWidth+1,lineCap:.round,lineJoin:.round)
                    context.stroke(path.trimmedPath(from:CGFloat(max(0,tail)),to:CGFloat(phase)),with:.color(.white.opacity(0.5)),style:outline)
                    if tail < 0 { context.stroke(wrappedPath.trimmedPath(from:CGFloat(1+tail),to:1),with:.color(.white.opacity(0.5)),style:outline) }
                }
                context.stroke(path.trimmedPath(from:CGFloat(max(0,tail)),to:CGFloat(phase)),with:.color(color),style:stroke)
                if tail < 0 { context.stroke(wrappedPath.trimmedPath(from:CGFloat(1+tail),to:1),with:.color(color),style:stroke) }
                let head = HissorySnakeTrack.point(at:phase,points:points)
                let next = HissorySnakeTrack.point(at:min(1,phase+0.005),points:points)
                let angle = atan2(next.y-head.y,next.x-head.x)
                context.fill(Path(roundedRect:CGRect(x:head.x-3*scale,y:head.y-3*scale,width:6*scale,height:6*scale),cornerRadius:1.7*scale),with:.color(color))
                if !wideLoop {
                    context.stroke(Path(roundedRect:CGRect(x:head.x-3*scale,y:head.y-3*scale,width:6*scale,height:6*scale),cornerRadius:1.7*scale),with:.color(.white.opacity(0.5)),lineWidth:1)
                }
                let eye = CGPoint(x:head.x+cos(angle-1)*1.7*scale,y:head.y+sin(angle-1)*1.7*scale)
                context.fill(Path(ellipseIn:CGRect(x:eye.x-0.65*scale,y:eye.y-0.65*scale,width:1.3*scale,height:1.3*scale)),with:.color(.black))
                // A small jaw notch opens and closes as the snake approaches food.
                if Int(phase*64)%2 == 0 {
                    var mouth = Path()
                    mouth.move(to:head)
                    mouth.addLine(to:CGPoint(x:head.x+cos(angle-0.4)*4*scale,y:head.y+sin(angle-0.4)*4*scale))
                    mouth.addLine(to:CGPoint(x:head.x+cos(angle+0.4)*4*scale,y:head.y+sin(angle+0.4)*4*scale)); mouth.closeSubpath()
                    context.blendMode = .destinationOut
                    context.fill(mouth,with:.color(.black))
                }
            }
        }.background(WindowVisibilityReader(state:visibility)).accessibilityHidden(true)
    }
}

struct HissoryOrbitHighlight:View {
    let color:Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var visibility = WindowVisibilityState()
    var body:some View {
        TimelineView(.animation(minimumInterval:1.0/24,paused:reduceMotion || !visibility.visible)) { context in
            let angle = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:2)/2*360
            RoundedRectangle(cornerRadius:6).inset(by:0.7)
                .stroke(AngularGradient(colors:[color.opacity(0.08),color.opacity(0.12),color.opacity(0.3),color,color.opacity(0.08)],center:.center,angle:.degrees(angle)),lineWidth:1.3)
                .shadow(color:color.opacity(0.3),radius:2)
        }.background(WindowVisibilityReader(state:visibility)).allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct HissoryPocketDeviceIcon:View {
    let color:Color
    var body:some View {
        ZStack {
            RoundedRectangle(cornerRadius:4).stroke(color,lineWidth:1)
            VStack(spacing:2) {
                ZStack {
                    RoundedRectangle(cornerRadius:1).stroke(color.opacity(0.8),lineWidth:0.7)
                    Path { path in
                        path.move(to:CGPoint(x:3,y:7)); path.addLine(to:CGPoint(x:7,y:7))
                        path.addLine(to:CGPoint(x:7,y:4)); path.addLine(to:CGPoint(x:5,y:4))
                        path.addLine(to:CGPoint(x:5,y:2))
                    }.stroke(color,style:StrokeStyle(lineWidth:1.5,lineCap:.square))
                }.frame(height:10)
                HStack(spacing:2) { ForEach(0..<3) { _ in Circle().fill(color).frame(width:2,height:2) } }
            }.padding(3)
        }.accessibilityHidden(true)
    }
}

struct HissoryLiveDockView:View {
    @ObservedObject var model:ClockModel
    @ObservedObject var tracker:HissoryTracker
    var summary = false
    var right = false
    let expand:()->Void
    var body:some View {
        HissoryDockView(model:model,previous:tracker.previousSession,current:tracker.currentSession,summary:summary,right:right,expand:expand)
    }
}
