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
                HissoryEfficientSnake(color:bodyColor,accent:accent,scale:1,wideLoop:false).frame(width:28,height:56).padding(.vertical,3)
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
                HissoryEfficientSnake(color:bodyColor,accent:.white.opacity(0.7),scale:1,wideLoop:false).frame(width:17,height:56)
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
struct HissoryOrbitHighlight:View {
    let color:Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var visibility = WindowVisibilityState()
    var body:some View {
        EfficientOrbit(active:visibility.visible && !reduceMotion,tint:color)
            .background(WindowVisibilityReader(state:visibility)).allowsHitTesting(false).accessibilityHidden(true)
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
