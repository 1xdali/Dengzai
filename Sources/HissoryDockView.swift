import AppKit
import SwiftUI

/// A tiny digital snake: the head is the current app, the tail is the previous
/// app and its duration. Clicking anywhere unfolds the detailed prototype.
struct HissoryDockView: View {
    @ObservedObject var model:ClockModel
    let previous:HissorySession
    let current:HissorySession
    var summary = false
    var right = false
    let expand:() -> Void
    @StateObject private var colors = HissoryAppColors()
    private var accent:Color { Color(hex:model.theme.glow) }
    private var bodyColor:Color { colors.color(bundle:previous.bundle) }
    var body: some View {
        VStack(spacing:4) {
            if summary {
                HissoryDockAppIcon(bundle:previous.bundle).frame(width:13,height:13)
                Text(previous.app).font(.system(size:8,weight:.medium,design:.monospaced)).lineLimit(1).minimumScaleFactor(0.65)
                Text("\(Int(previous.duration/60))m").font(.system(size:9,weight:.semibold,design:.monospaced))
                HissoryEatingSnake(color:bodyColor,accent:accent).frame(width:28,height:56).padding(.vertical,3)
                    .overlay(HissoryPointerSurface(embedded:false))
                HissoryDockAppIcon(bundle:current.bundle).frame(width:17,height:17)
                Text(current.app).font(.system(size:8,weight:.semibold,design:.monospaced)).lineLimit(1).minimumScaleFactor(0.6)
                Text("记录中").font(.system(size:7,design:.monospaced)).foregroundStyle(accent.opacity(0.75))
                Button(action:expand) {
                    Image(systemName:right ? "arrow.turn.down.left" : "arrow.turn.down.right")
                        .font(.system(size:11)).frame(width:30,height:20)
                        .background(accent.opacity(0.12),in:RoundedRectangle(cornerRadius:3))
                }.buttonStyle(.plain).accessibilityLabel("循迹进入看板")
            } else {
                HissoryEatingSnake(color:bodyColor,accent:.white.opacity(0.7)).frame(width:17,height:56)
            }
        }.padding(.vertical,8).padding(.horizontal,4)
            .frame(width:summary ? 44 : 26,height:summary ? 198 : 72)
            .foregroundStyle(accent).background(Color.black)
            .mask { HissoryDockOutline().scale(x:right ? -1 : 1,y:1) }
            .contentShape(Rectangle())
            .overlay { if !summary { HissoryPointerSurface(embedded:false) } }
            .accessibilityLabel(summary ? "Hissory App 摘要" : "Hissory 小蛇，点击撑开")
            .task { await colors.load([previous.bundle,current.bundle]) }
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var visibility = WindowVisibilityState()
    var body: some View {
        TimelineView(.animation(minimumInterval:1.0/24,paused:reduceMotion || !visibility.visible)) { timeline in
            let phase = reduceMotion ? 0.4 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:8)/8
            Canvas { context,size in
                let points = HissorySnakeTrack.points(size:size,round:reduceMotion ? 0 : Int(timeline.date.timeIntervalSinceReferenceDate/8))
                var path = Path(); path.addLines(points)
                context.stroke(path,with:.color(accent.opacity(0.08)),lineWidth:1)
                // Pellets remain ahead; each vanishes when the head reaches it.
                for i in 1...16 {
                    let fraction = Double(i)/16
                    guard fraction > phase+0.018 else { continue }
                    let p = HissorySnakeTrack.point(at:fraction,points:points)
                    context.fill(Path(ellipseIn:CGRect(x:p.x-1,y:p.y-1,width:2,height:2)),with:.color(accent.opacity(0.7)))
                }
                let tail = phase-0.25
                let stroke = StrokeStyle(lineWidth:3.6*scale,lineCap:.round,lineJoin:.round)
                context.stroke(path.trimmedPath(from:CGFloat(max(0,tail)),to:CGFloat(phase)),with:.color(color),style:stroke)
                if tail < 0 { context.stroke(path.trimmedPath(from:CGFloat(1+tail),to:1),with:.color(color),style:stroke) }
                let head = HissorySnakeTrack.point(at:phase,points:points)
                let next = HissorySnakeTrack.point(at:min(1,phase+0.005),points:points)
                let angle = atan2(next.y-head.y,next.x-head.x)
                context.fill(Path(roundedRect:CGRect(x:head.x-3*scale,y:head.y-3*scale,width:6*scale,height:6*scale),cornerRadius:1.7*scale),with:.color(color))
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

/// Static pointer payload: a little snake coiled in a round nest.
struct HissoryNestBall:View {
    let color:Color
    var body:some View {
        Canvas { context,size in
            let k = size.width/42
            context.scaleBy(x:k,y:k)
            context.fill(Path(ellipseIn:CGRect(x:0,y:0,width:42,height:42)),with:.color(.black))
            var coil = Path()
            coil.move(to:CGPoint(x:30,y:30))
            coil.addCurve(to:CGPoint(x:11,y:30),control1:CGPoint(x:34,y:39),control2:CGPoint(x:7,y:39))
            coil.addCurve(to:CGPoint(x:29,y:27),control1:CGPoint(x:5,y:22),control2:CGPoint(x:35,y:21))
            coil.addCurve(to:CGPoint(x:15,y:27),control1:CGPoint(x:29,y:33),control2:CGPoint(x:11,y:33))
            coil.addCurve(to:CGPoint(x:21,y:21),control1:CGPoint(x:10,y:23),control2:CGPoint(x:21,y:27))
            coil.addLine(to:CGPoint(x:21,y:16))
            context.stroke(coil,with:.color(color),style:StrokeStyle(lineWidth:3.7,lineCap:.round,lineJoin:.round))
            let head = CGRect(x:15,y:9,width:12,height:12)
            context.fill(Path(roundedRect:head,cornerRadius:4),with:.color(color))
            for x:CGFloat in [18,24] {
                context.fill(Path(ellipseIn:CGRect(x:x-1,y:13,width:2,height:2.7)),with:.color(.black))
            }
            var tongue = Path()
            tongue.move(to:CGPoint(x:21,y:20)); tongue.addLine(to:CGPoint(x:21,y:23))
            tongue.addLine(to:CGPoint(x:19.5,y:24))
            context.stroke(tongue,with:.color(color),lineWidth:0.8)
            context.stroke(Path(ellipseIn:CGRect(x:0.6,y:0.6,width:40.8,height:40.8)),with:.color(color.opacity(0.25)),lineWidth:0.7)
        }.frame(width:42,height:42).clipShape(Circle()).accessibilityLabel("蛇窝拖拽形态")
    }
}
