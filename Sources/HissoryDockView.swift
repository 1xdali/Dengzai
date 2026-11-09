import AppKit
import SwiftUI

/// A tiny digital snake: the head is the current app, the tail is the previous
/// app and its duration. Clicking anywhere unfolds the detailed prototype.
struct HissoryDockView: View {
    @ObservedObject var model:ClockModel
    let previous:HissorySession
    let current:HissorySession
    let expand:() -> Void
    @StateObject private var colors = HissoryAppColors()
    @State private var hovering = false
    private var accent:Color { Color(hex:model.theme.glow) }
    private var bodyColor:Color { colors.color(bundle:previous.bundle) }
    var body: some View {
        Button(action:expand) {
            VStack(spacing:6) {
                HissoryDockAppIcon(bundle:current.bundle).frame(width:21,height:21)
                Text(current.app).font(.system(size:9,weight:.semibold,design:.monospaced)).lineLimit(1).minimumScaleFactor(0.6)
                Text("正在记录").font(.system(size:8,design:.monospaced)).foregroundStyle(accent.opacity(0.65))
                Canvas { context,size in
                    // Square pixels form an S-shaped body, with a two-pixel head.
                    let points = (0..<20).map { index in
                        CGPoint(x: size.width/2 + (index < 6 ? -8 : index < 13 ? 8 : -8),y:8+CGFloat(index)*5)
                    }
                    var path = Path(); path.addLines(points)
                    context.stroke(path,with:.color(bodyColor),style:StrokeStyle(lineWidth:5,lineCap:.square,lineJoin:.miter))
                    for x in [-2.0,2.0] {
                        context.fill(Path(CGRect(x:size.width/2-8+x-0.7,y:3,width:1.4,height:1.4)),with:.color(accent))
                    }
                }.frame(height:110)
                HStack(spacing:3) {
                    HissoryDockAppIcon(bundle:previous.bundle).frame(width:12,height:12)
                    Text(previous.app).lineLimit(1).minimumScaleFactor(0.6)
                }.font(.system(size:9,weight:.medium,design:.monospaced))
                Text(hissoryDurationText(previous.duration)).font(.system(size:11,weight:.semibold,design:.monospaced)).monospacedDigit()
                Text("上一段").font(.system(size:8,design:.monospaced)).foregroundStyle(accent.opacity(0.65))
            }.padding(.vertical,12).padding(.horizontal,5)
                .frame(width:HissoryDockGeometry.size.width,height:HissoryDockGeometry.size.height)
                .foregroundStyle(accent)
                .background(LinearGradient(colors:[Color(hex:model.theme.baseTop),Color(hex:model.theme.baseBottom)],startPoint:.top,endPoint:.bottom))
                .overlay(PhosphorScreenTexture().allowsHitTesting(false))
                .overlay(RoundedRectangle(cornerRadius:model.theme.isPhosphor ? 0 : 9).stroke(accent.opacity(hovering ? 0.8 : 0.3),lineWidth:1))
                .clipShape(RoundedRectangle(cornerRadius:model.theme.isPhosphor ? 0 : 9))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovering = $0 }
            .help("演示数据 · 点击展开 Hissory")
            .accessibilityLabel("Hissory 演示；上一款应用 "+previous.app+"，"+hissoryDurationText(previous.duration)+"；当前应用 "+current.app)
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
