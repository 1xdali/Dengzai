import AppKit
import SwiftUI

/// A tiny digital snake: the head is the current app, the tail is the previous
/// app and its duration. Clicking anywhere unfolds the detailed prototype.
struct HissoryDockView: View {
    @ObservedObject var model:ClockModel
    let previous:HissorySession
    let current:HissorySession
    let expand:() -> Void
    var resize:(Bool)->Void = { _ in }
    var move:(CGFloat,Bool)->Void = { _,_ in }
    @StateObject private var colors = HissoryAppColors()
    @State private var hovering = false
    private var accent:Color { Color(hex:model.theme.glow) }
    private var bodyColor:Color { colors.color(bundle:previous.bundle) }
    var body: some View {
        VStack(spacing:4) {
            if hovering {
            VStack(spacing:4) {
                HissoryDockAppIcon(bundle:previous.bundle).frame(width:13,height:13)
                Text(previous.app).font(.system(size:8,weight:.medium,design:.monospaced)).lineLimit(1).minimumScaleFactor(0.65)
                Text("\(Int(previous.duration/60))m").font(.system(size:9,weight:.semibold,design:.monospaced)).monospacedDigit()
                HissoryEatingSnake(color:bodyColor,accent:accent).frame(width:28,height:68).padding(.vertical,3)
                HissoryDockAppIcon(bundle:current.bundle).frame(width:17,height:17)
                Text(current.app).font(.system(size:8,weight:.semibold,design:.monospaced)).lineLimit(1).minimumScaleFactor(0.6)
                HStack(spacing:2) {
                    Circle().fill(accent).frame(width:3,height:3)
                    Text("记录中").font(.system(size:7,design:.monospaced))
                }.foregroundStyle(accent.opacity(0.75))
            }
            } else {
                HissoryEatingSnake(color:bodyColor,accent:.white.opacity(0.7)).frame(width:17,height:68)
            }
        }.padding(.vertical,8).padding(.horizontal,4)
            .frame(width:hovering ? 44 : 26,height:hovering ? 194 : 88)
            .foregroundStyle(accent).background(Color.black)
            .clipShape(HissoryDockOutline()).contentShape(Rectangle())
            .onHover { value in
                hovering = value
                resize(value)
            }
            .onTapGesture(perform:expand)
            .gesture(DragGesture(minimumDistance:4)
                .onChanged { move($0.translation.height,false) }
                .onEnded { move($0.translation.height,true) })
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Hissory 演示，点击展开看板")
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
                let stroke = StrokeStyle(lineWidth:3.6,lineCap:.round,lineJoin:.round)
                context.stroke(path.trimmedPath(from:CGFloat(max(0,tail)),to:CGFloat(phase)),with:.color(color),style:stroke)
                if tail < 0 { context.stroke(path.trimmedPath(from:CGFloat(1+tail),to:1),with:.color(color),style:stroke) }
                let head = HissorySnakeTrack.point(at:phase,points:points)
                let next = HissorySnakeTrack.point(at:min(1,phase+0.005),points:points)
                let angle = atan2(next.y-head.y,next.x-head.x)
                context.fill(Path(roundedRect:CGRect(x:head.x-3,y:head.y-3,width:6,height:6),cornerRadius:1.7),with:.color(color))
                let eye = CGPoint(x:head.x+cos(angle-1)*1.7,y:head.y+sin(angle-1)*1.7)
                context.fill(Path(ellipseIn:CGRect(x:eye.x-0.65,y:eye.y-0.65,width:1.3,height:1.3)),with:.color(.black))
                // A small jaw notch opens and closes as the snake approaches food.
                if Int(phase*64)%2 == 0 {
                    var mouth = Path()
                    mouth.move(to:head)
                    mouth.addLine(to:CGPoint(x:head.x+cos(angle-0.4)*4,y:head.y+sin(angle-0.4)*4))
                    mouth.addLine(to:CGPoint(x:head.x+cos(angle+0.4)*4,y:head.y+sin(angle+0.4)*4)); mouth.closeSubpath()
                    context.blendMode = .destinationOut
                    context.fill(mouth,with:.color(.black))
                }
            }
        }.background(WindowVisibilityReader(state:visibility)).accessibilityHidden(true)
    }
}
