import SwiftUI
import AppKit
enum HissoryChrome {
 static let paper = Color(hex:0x050b07), ink = Color(hex:0xa6ffbc), secondary = Color(hex:0x74dc8f), muted = Color(hex:0x3f8f55), line = Color(hex:0x6eff96).opacity(0.2)

}
struct HissoryButtonStyle: ButtonStyle {
 var selected = false
 func makeBody(configuration: Configuration) -> some View { configuration.label.font(.system(size:11,weight:.medium,design:.monospaced)).padding(.horizontal,9).padding(.vertical,6).foregroundColor(selected ? HissoryChrome.paper : HissoryChrome.secondary).background(selected ? HissoryChrome.ink : configuration.isPressed ? HissoryChrome.line : .clear).overlay(Rectangle().stroke(HissoryChrome.line,lineWidth:0.5)) }
}
struct HissoryContentView: View {
 @ObservedObject var tracker: HissoryTracker
 @StateObject private var colors = HissoryAppColors()
 var close: () -> Void = {}
 var resize: (Bool) -> Void = { _ in }
 private func color(_ session:HissorySession) -> Color { colors.color(bundle:session.bundle) }
 private func color(name:String) -> Color { colors.color(bundle:tracker.visible.first { $0.app == name }?.bundle ?? name) }
 @AppStorage("hissory-view") private var mode = "时间轴"
 @State private var hovered: HissorySession?
 @State private var compact = false
 var body: some View {
  VStack(spacing:0) {
   HStack { Text("HISSORY").font(.system(size:12,weight:.bold,design:.monospaced)).tracking(2).shadow(color:HissoryChrome.ink.opacity(0.4),radius:5); Spacer(); Button(compact ? "展开" : "收起") { withAnimation(.easeInOut(duration:0.2)) { compact.toggle() } }.buttonStyle(HissoryButtonStyle()); Button("×") { close() }.buttonStyle(HissoryButtonStyle()) }.padding(12)
   if !compact {
    HStack { Button(tracker.demo ? "演示数据 · 退出" : "查看演示") { tracker.demo.toggle(); hovered = nil }.buttonStyle(HissoryButtonStyle(selected:tracker.demo)); Spacer(); Text(tracker.demo ? "非真实记录" : "实时记录").font(.system(size:9,design:.monospaced)).foregroundColor(HissoryChrome.muted) }.padding(.horizontal,12).padding(.bottom,8)
    HStack(spacing:0) { ForEach(["时间轴","蛇"],id:\.self) { item in Button { withAnimation(.easeInOut(duration:0.2)) { mode = item; hovered = nil } } label: { Text(item).frame(maxWidth:.infinity) }.buttonStyle(HissoryButtonStyle(selected:mode == item)) } }.padding(.horizontal,12)
    HStack { Button("‹") { tracker.shift(-1) }; Spacer(); Text(tracker.day,format:.dateTime.month().day()); Spacer(); Button("›") { tracker.shift(1) }.disabled(Calendar.current.isDateInToday(tracker.day)) }.buttonStyle(HissoryButtonStyle()).font(.system(size:11,design:.monospaced)).padding(12)
    HStack(alignment:.firstTextBaseline) { Text(hissoryDurationText(tracker.total)).font(.system(size:28,weight:.medium,design:.monospaced)).contentTransition(.numericText()); Spacer(); Text("活跃时间").font(.system(size:10,design:.monospaced)).foregroundColor(HissoryChrome.muted) }.padding(.horizontal,14).padding(.bottom,12)
    Rectangle().fill(HissoryChrome.line).frame(height:0.5)
    if tracker.visible.isEmpty { VStack(spacing:12) { Text("· · ·").font(.system(size:24,design:.monospaced)); Text(Calendar.current.isDateInToday(tracker.day) ? "时间正在留下轨迹" : "这一天还没有记录"); Text("只记录前台应用，不读取内容").font(.system(size:9,design:.monospaced)).foregroundColor(HissoryChrome.muted) }.font(.system(size:11,design:.monospaced)).frame(maxWidth:.infinity,maxHeight:.infinity) }
    else if mode == "时间轴" { timeline } else { snake }
    Rectangle().fill(HissoryChrome.line).frame(height:0.5)
    if let error = tracker.storageError { Text(error).font(.system(size:9)).foregroundColor(.orange).padding(.horizontal,12) }
    VStack(alignment:.leading,spacing:5) { if let item = hovered { Text(item.app).foregroundColor(HissoryChrome.ink); Text("\(item.start.formatted(date:.omitted,time:.shortened)) — \(item.end.formatted(date:.omitted,time:.shortened)) · \(hissoryDurationText(item.duration))").foregroundColor(HissoryChrome.muted) } else { HStack { Circle().fill(tracker.idle ? HissoryChrome.muted : HissoryChrome.ink).frame(width:5,height:5); Text(tracker.idle ? "离开中 · 暂停计时" : tracker.current).lineLimit(1) }; Text("本地记录 · 闲置 2 分钟暂停").foregroundColor(HissoryChrome.muted) } }.font(.system(size:10,design:.monospaced)).frame(maxWidth:.infinity,alignment:.leading).frame(height:34).padding(12)
   }
  }
  .task(id:Set(tracker.visible.map(\.bundle))) { await colors.load(Set(tracker.visible.map(\.bundle))) }
  .onChange(of:compact) { resize($0) }
  .foregroundColor(HissoryChrome.ink).background(HissoryChrome.paper).overlay { Canvas { ctx,size in var path = Path(); for y in stride(from:0.0,to:size.height,by:3) { path.move(to:CGPoint(x:0,y:y)); path.addLine(to:CGPoint(x:size.width,y:y)) }; ctx.stroke(path,with:.color(.black.opacity(0.18)),lineWidth:1) }.allowsHitTesting(false) }.overlay(Rectangle().stroke(HissoryChrome.line,lineWidth:1)).preferredColorScheme(.dark)
 }
 var timeline: some View {
  ScrollView { LazyVStack(alignment:.leading,spacing:0) {
   ForEach(tracker.visible.reversed()) { item in
    HStack(alignment:.top,spacing:10) { Text(item.start,format:.dateTime.hour().minute()).font(.system(size:9,design:.monospaced)).foregroundColor(HissoryChrome.muted).frame(width:43,alignment:.leading); VStack(spacing:0) { Circle().fill(color(item)).frame(width:5,height:5); Rectangle().fill(HissoryChrome.line).frame(width:1).frame(minHeight:25) }; VStack(alignment:.leading,spacing:4) { Text(item.app).font(.system(size:11,weight:.medium,design:.monospaced)).lineLimit(1); Text(hissoryDurationText(item.duration)).font(.system(size:10,design:.monospaced)).foregroundColor(HissoryChrome.muted); GeometryReader { g in Rectangle().fill(color(item).opacity(0.5)).frame(width:max(3,g.size.width*min(1,item.duration/1800)),height:2) }.frame(height:2) }.padding(.bottom,14) }.padding(.horizontal,12).padding(.top,8).background(hovered?.id == item.id ? HissoryChrome.line.opacity(0.3) : .clear).onHover { hovered = $0 ? item : nil }
   }
  }.padding(.vertical,6) }.scrollIndicators(.hidden)
 }
 var snake: some View {
  VStack(alignment:.leading,spacing:12) {
   Text("时间沿着轨迹生长").font(.system(size:10,design:.monospaced)).foregroundColor(HissoryChrome.muted)
   GeometryReader { geometry in
    let rows = 12, columns = 8, count = rows*columns
    let points: [CGPoint] = hissorySnakePoints(size: geometry.size)

    Canvas { ctx,size in
     var track = Path(); track.addLines(points); ctx.stroke(track,with:.color(HissoryChrome.line),style:StrokeStyle(lineWidth:7,lineCap:.round,lineJoin:.round))
     let sessions = tracker.visible, total = max(1,tracker.total); var accumulated = 0.0
     for session in sessions {
      let start = accumulated/total; accumulated += session.duration; let end = accumulated/total
      let segment = track.trimmedPath(from:CGFloat(start),to:CGFloat(end))
      ctx.stroke(segment,with:.color(color(session)),style:StrokeStyle(lineWidth:hovered?.id == session.id ? 9 : 5,lineCap:.butt,lineJoin:.round))
     }
     if let end = points.last { ctx.fill(Path(ellipseIn:CGRect(x:end.x-4,y:end.y-4,width:8,height:8)),with:.color(tracker.visible.last.map { color($0) } ?? .gray)) }
    }.onContinuousHover { phase in
     switch phase { case .active(let p):
      let i = points.indices.min { hypot(points[$0].x-p.x,points[$0].y-p.y)<hypot(points[$1].x-p.x,points[$1].y-p.y) } ?? 0
      let target = Double(i)/Double(count-1)*tracker.total; var sum = 0.0
      hovered = tracker.visible.first { sum += $0.duration; return sum >= target }
     case .ended: hovered = nil }
    }
   }
   VStack(spacing:7) { ForEach(Array(tracker.totals.prefix(4)),id:\.0) { item in HStack { Rectangle().fill(color(name:item.0)).frame(width:5,height:5); Text(item.0).lineLimit(1); Spacer(); Text(hissoryDurationText(item.1)).foregroundColor(HissoryChrome.muted) } } }.font(.system(size:10,design:.monospaced))
  }.padding(14)
 }
}

func hissorySnakePoints(size: CGSize) -> [CGPoint] {
 let columns = 8, rows = 12
 let dx = (size.width - 20) / CGFloat(columns - 1)
 let dy = (size.height - 24) / CGFloat(rows - 1)
 return (0..<(rows * columns)).map { i in
  let row = i / columns
  let column = row % 2 == 0 ? i % columns : columns - 1 - i % columns
  return CGPoint(x: 10 + CGFloat(column) * dx, y: 12 + CGFloat(row) * dy)
 }
}
