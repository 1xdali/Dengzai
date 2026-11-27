import AppKit
import SwiftUI

/// Edge companion and App summary. The time-window entry has its own panel.
struct HissoryDockView: View {
    @ObservedObject var model:ClockModel
    @ObservedObject private var languageStore = AppLanguageStore.shared
    let previous:HissorySession?
    let current:HissorySession?
    var summary = false
    var right = false
    @StateObject private var colors = HissoryAppColors()
    private var accent:Color { Color(hex:model.theme.glow) }
    private var bodyColor:Color {
        guard let bundle = previous?.bundle ?? current?.bundle, !bundle.isEmpty else { return accent }
        return colors.color(bundle:bundle)
    }
    var body: some View {
        VStack(spacing:summary ? HissoryDockGeometry.summarySectionGap : 4) {
            if summary {
                VStack(spacing:3) {
                    if let previous {
                        HissoryDockAppIcon(bundle:previous.bundle).frame(width:13,height:13)
                        Text("\(Int(previous.duration/60))m").font(.system(size:9,weight:.semibold,design:.monospaced))
                            .lineLimit(1).minimumScaleFactor(0.75)
                            .frame(width:HissoryDockGeometry.summarySize.width-8,height:11)
                    }
                }.frame(height:27)
                HissoryEfficientSnake(color:bodyColor,accent:accent,scale:1,wideLoop:false).frame(width:26,height:HissoryDockGeometry.summarySnakeHeight)
                    .overlay(HissoryPointerSurface(embedded:false))
                Group {
                    if let current {
                        HissoryDockAppIcon(bundle:current.bundle).frame(width:17,height:17)
                            .padding(.horizontal,3).padding(.vertical,4).overlay(HissoryOrbitHighlight(color:accent))
                            .accessibilityLabel(LF("正在记录：%@", current.app))
                    } else { Image(systemName:"pause").frame(width:25,height:25).accessibilityLabel(L("暂停记录")) }
                }
            } else {
                HissoryEfficientSnake(color:bodyColor,accent:.white.opacity(0.7),scale:1,wideLoop:false).frame(width:16,height:56)
            }
        }.padding(.vertical,summary ? HissoryDockGeometry.summaryContentInset : 8).padding(.horizontal,summary ? 4 : 1)
            .frame(width:summary ? HissoryDockGeometry.summarySize.width : HissoryDockGeometry.size.width,height:summary ? HissoryDockGeometry.summarySize.height : HissoryDockGeometry.size.height)
            .foregroundStyle(accent).background(Color.black)
            .mask { HissoryDockOutline().scale(x:right ? -1 : 1,y:1) }
            .contentShape(Rectangle())
            .overlay { if !summary { HissoryPointerSurface(embedded:false) } }
            .accessibilityLabel(summary ? L("时间小蛇的应用摘要") : L("时间小蛇，点击展开应用摘要"))
            .task(id:Set([previous?.bundle,current?.bundle].compactMap { $0 })) { await colors.load(Set([previous?.bundle,current?.bundle].compactMap { $0 })) }
    }
}

/// Concave shoulders flow out of the screen edge into the rounded outer body.
/// The right dock mirrors this same contour, including both shoulder tangents.
struct HissoryDockOutline: Shape {
    func path(in rect:CGRect) -> Path {
        let shoulder = min(HissoryDockGeometry.shoulderDepth,rect.width / 3)
        let radius = min(16,rect.width * 0.42)
        let neck = rect.minX + shoulder
        let top = rect.minY + shoulder
        let bottom = rect.maxY - shoulder
        return Path { path in
            path.move(to:CGPoint(x:rect.minX,y:rect.minY))
            path.addCurve(to:CGPoint(x:neck,y:top),
                          control1:CGPoint(x:rect.minX,y:top),
                          control2:CGPoint(x:neck-shoulder*0.55,y:top))
            path.addLine(to:CGPoint(x:rect.maxX-radius,y:top))
            path.addCurve(to:CGPoint(x:rect.maxX,y:top+radius),
                          control1:CGPoint(x:rect.maxX-radius*0.45,y:top),
                          control2:CGPoint(x:rect.maxX,y:top+radius*0.45))
            path.addLine(to:CGPoint(x:rect.maxX,y:bottom-radius))
            path.addCurve(to:CGPoint(x:rect.maxX-radius,y:bottom),
                          control1:CGPoint(x:rect.maxX,y:bottom-radius*0.45),
                          control2:CGPoint(x:rect.maxX-radius*0.45,y:bottom))
            path.addLine(to:CGPoint(x:neck,y:bottom))
            path.addCurve(to:CGPoint(x:rect.minX,y:rect.maxY),
                          control1:CGPoint(x:neck-shoulder*0.55,y:bottom),
                          control2:CGPoint(x:rect.minX,y:bottom))
            path.closeSubpath()
        }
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
    var body:some View {
        HissoryDockView(model:model,previous:tracker.previousSession,current:tracker.currentSession,summary:summary,right:right)
    }
}

/// Independent control: no snake pointer surface, so a click cannot begin a dock drag.
struct HissoryDockEntry:View {
    @ObservedObject var model:ClockModel
    @ObservedObject private var languageStore = AppLanguageStore.shared
    let expand:()->Void
    var body:some View {
        Button(action:expand) {
            HissoryPocketDeviceIcon(color:Color(hex:model.theme.glow))
                .frame(width:18,height:18)
                .frame(width:HissoryDockGeometry.entryDiameter,height:HissoryDockGeometry.entryDiameter)
                .background(.black,in:Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.14),lineWidth:0.5))
                .contentShape(Circle())
        }.buttonStyle(.plain).help(L("查看使用记录"))
            .accessibilityLabel(L("查看使用记录"))
    }
}
