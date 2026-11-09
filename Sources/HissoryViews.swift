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
 var collapse: () -> Void = {}
 private func color(_ session:HissorySession) -> Color { colors.color(bundle:session.bundle) }
 private func color(name:String) -> Color { colors.color(bundle:tracker.visible.first { $0.app == name }?.bundle ?? name) }
 @AppStorage("hissory-view") private var mode = "时间轴"
 @State private var hovered: HissorySession?
 @State private var calendarOpen = false
 @StateObject private var visibility = WindowVisibilityState()
 @Environment(\.accessibilityReduceMotion) private var reduceMotion
 var body: some View {
  VStack(spacing:0) {
   HStack(spacing:0) {
    ForEach(["时间轴","数码宠物"],id:\.self) { item in
     Button { mode = item; hovered = nil } label: { Text(item) }
      .buttonStyle(HissoryButtonStyle(selected:mode == item || (item == "数码宠物" && mode == "蛇")))
    }
    Spacer(minLength:2)
    Button("收起",action:collapse).buttonStyle(HissoryButtonStyle())
   }.padding(10)
   HStack(spacing:6) {
    Button { calendarOpen.toggle() } label: { Image(systemName:"calendar") }
     .accessibilityLabel("选择日期")
     .popover(isPresented:$calendarOpen) {
      HissoryPetCalendar(selected:$tracker.day,choose:{
       mode = "数码宠物"; hovered = nil; calendarOpen = false
      })
     }
    Button("‹") { tracker.shift(-1) }
    Spacer(minLength:0)
    Text(tracker.day,format:.dateTime.month().day()).font(.system(size:11,design:.monospaced))
    Spacer(minLength:0)
    Button("›") { tracker.shift(1) }.disabled(Calendar.current.isDateInToday(tracker.day))
    Button { tracker.day = Calendar.current.startOfDay(for:Date()); hovered = nil } label: {
     HStack(spacing:3) { Image(systemName:"scope").font(.system(size:9)); Text("今天").font(.system(size:10,weight:.medium)) }
      .padding(.horizontal,6).padding(.vertical,4)
      .overlay(RoundedRectangle(cornerRadius:5).stroke(HissoryChrome.secondary.opacity(0.35),lineWidth:0.7))
    }
     .accessibilityLabel("回到今天")
   }.buttonStyle(.plain).foregroundStyle(HissoryChrome.secondary).padding(.horizontal,14).padding(.bottom,14)
    Rectangle().fill(HissoryChrome.line).frame(height:0.5)
    if tracker.visible.isEmpty { VStack(spacing:12) { Text("· · ·").font(.system(size:24,design:.monospaced)); Text(Calendar.current.isDateInToday(tracker.day) ? "时间正在留下轨迹" : "这一天还没有记录"); Text("只记录前台应用，不读取内容").font(.system(size:9,design:.monospaced)).foregroundColor(HissoryChrome.muted) }.font(.system(size:11,design:.monospaced)).frame(maxWidth:.infinity,maxHeight:.infinity) }
    else if mode == "时间轴" { timeline } else { snake }
    Rectangle().fill(HissoryChrome.line).frame(height:0.5)
    if let error = tracker.storageError { Text(error).font(.system(size:9)).foregroundColor(.orange).padding(.horizontal,12) }
    HStack(alignment:.firstTextBaseline) {
     VStack(alignment:.leading,spacing:3) {
      Text(hovered?.app ?? "活跃时间").font(.system(size:10,design:.monospaced)).foregroundStyle(HissoryChrome.muted)
      Text(hissoryDurationText(hovered?.duration ?? tracker.total))
       .font(.system(size:22,weight:.medium,design:.monospaced)).monospacedDigit()
     }
     Spacer()
     if let item = hovered { HissoryDockAppIcon(bundle:item.bundle).frame(width:24,height:24) }
    }.frame(height:48).padding(12)


  }
  .background(WindowVisibilityReader(state:visibility))
  .task(id:Set(tracker.visible.map(\.bundle))) { await colors.load(Set(tracker.visible.map(\.bundle))) }
  .foregroundColor(HissoryChrome.ink).background(HissoryChrome.paper).overlay { Canvas { ctx,size in var path = Path(); for y in stride(from:0.0,to:size.height,by:3) { path.move(to:CGPoint(x:0,y:y)); path.addLine(to:CGPoint(x:size.width,y:y)) }; ctx.stroke(path,with:.color(.black.opacity(0.18)),lineWidth:1) }.allowsHitTesting(false) }.overlay(RoundedRectangle(cornerRadius:16).stroke(HissoryChrome.line,lineWidth:1)).clipShape(RoundedRectangle(cornerRadius:16)).preferredColorScheme(.dark)
 }
 var timeline: some View {
  ScrollView { LazyVStack(alignment:.leading,spacing:0) {
   ForEach(tracker.visible.reversed()) { item in
    HStack(alignment:.top,spacing:10) { Text(item.start,format:.dateTime.hour().minute()).font(.system(size:9,design:.monospaced)).foregroundColor(HissoryChrome.muted).frame(width:43,alignment:.leading); VStack(spacing:4) { HissoryDockAppIcon(bundle:item.bundle).frame(width:20,height:20); Rectangle().fill(HissoryChrome.line).frame(width:1).frame(minHeight:25) }; VStack(alignment:.leading,spacing:4) { Text(item.app).font(.system(size:11,weight:.medium,design:.monospaced)).lineLimit(1); Text(hissoryDurationText(item.duration)).font(.system(size:10,design:.monospaced)).foregroundColor(HissoryChrome.muted); GeometryReader { g in Rectangle().fill(color(item).opacity(0.5)).frame(width:max(3,g.size.width*min(1,item.duration/1800)),height:2) }.frame(height:2) }.padding(.bottom,14) }.padding(.horizontal,12).padding(.top,8).background(hovered?.id == item.id ? HissoryChrome.line.opacity(0.3) : .clear).onHover { hovered = $0 ? item : nil }
   }
  }.padding(.vertical,6) }.scrollIndicators(.hidden)
 }
 var snake: some View {
  VStack(alignment:.leading,spacing:12) {
   GeometryReader { geometry in
    let points = hissorySnakePoints(size:geometry.size,day:tracker.day)
    TimelineView(.animation(minimumInterval:1.0/24,paused:reduceMotion || !visibility.visible || !Calendar.current.isDateInToday(tracker.day))) { timeline in
     Canvas { ctx,size in
      var track = Path(); track.addLines(points)
      let total = max(1,tracker.total)
      var accumulated = 0.0
      let sessions = tracker.visible
      for (index,session) in sessions.enumerated() {
       let start = accumulated/total; accumulated += session.duration; let end = accumulated/total
       let gap = 0.0
       let segment = track.trimmedPath(from:CGFloat(start+gap),to:CGFloat(end-gap))
       ctx.stroke(segment,with:.color(.black.opacity(0.3)),style:StrokeStyle(lineWidth:8,lineCap:.round,lineJoin:.round))
       ctx.stroke(segment,with:.color(color(session)),style:StrokeStyle(lineWidth:hovered?.id == session.id ? 8 : 6,lineCap:.round,lineJoin:.round))
       if index == sessions.count-1 && Calendar.current.isDateInToday(tracker.day) {
        let phase = reduceMotion ? 0.6 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:2.8)/2.8
        let head = start+(end-start)*phase
        let shine = track.trimmedPath(from:CGFloat(max(start+gap,head-(end-start)*0.18)),to:CGFloat(min(end-gap,head)))
        ctx.stroke(shine,with:.color(.white.opacity(0.9)),style:StrokeStyle(lineWidth:3,lineCap:.round,lineJoin:.round))
       }
      }
     }
    }.onContinuousHover { phase in
     switch phase {
     case .active(let p):
      let fraction = hissoryNearestFraction(p,points:points)
      var sum = 0.0
      hovered = tracker.visible.first { sum += $0.duration; return sum >= fraction*tracker.total }
     case .ended: hovered = nil
     }
    }
   }.padding(8)
    .background(Color(red:0.61,green:0.68,blue:0.48),in:RoundedRectangle(cornerRadius:9))
    .overlay(RoundedRectangle(cornerRadius:9).stroke(.black.opacity(0.4),lineWidth:2))
   VStack(spacing:7) {
    ForEach(Array(tracker.totals.prefix(4)),id:\.0) { item in
     HStack { Rectangle().fill(color(name:item.0)).frame(width:5,height:5); Text(item.0).lineLimit(1); Spacer(); Text(hissoryDurationText(item.1)).foregroundStyle(HissoryChrome.muted) }
    }
   }.font(.system(size:10,design:.monospaced))
  }.padding(16)
 }
}

/// Backbite shuffles preserve a non-crossing grid path through every cell.
/// A calendar-day seed makes the same day stable and different days distinct.
func hissorySnakePoints(size:CGSize,day:Date = Date()) -> [CGPoint] {
 let columns = 8, rows = 10
 var cells = (0..<(rows*columns)).map { i in (x:i/columns % 2 == 0 ? i%columns : columns-1-i%columns,y:i/columns) }
 var seed = UInt64(bitPattern:Int64(Calendar.current.startOfDay(for:day).timeIntervalSince1970))
 func random(_ n:Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 32)%UInt64(n)) }
 for _ in 0..<600 {
  if random(2) == 0 { cells.reverse() }
  let head = cells[0]
  let neighbors = cells.indices.dropFirst(2).filter { abs(cells[$0].x-head.x)+abs(cells[$0].y-head.y) == 1 }
  if !neighbors.isEmpty {
   let index = neighbors[random(neighbors.count)]
   cells = Array(cells[..<index].reversed())+Array(cells[index...])
  }
 }
 return cells.map { CGPoint(x:8+CGFloat($0.x)*max(0,size.width-16)/CGFloat(columns-1),y:8+CGFloat($0.y)*max(0,size.height-16)/CGFloat(rows-1)) }
}
func hissoryNearestFraction(_ point:CGPoint,points:[CGPoint]) -> Double {
 let lengths = zip(points,points.dropFirst()).map { hypot($1.x-$0.x,$1.y-$0.y) }
 let total = max(1,lengths.reduce(0,+))
 var best = CGFloat.infinity, fraction:CGFloat = 0, accumulated:CGFloat = 0
 for i in lengths.indices {
  let a = points[i],b = points[i+1],dx = b.x-a.x,dy = b.y-a.y
  let t = max(0,min(1,((point.x-a.x)*dx+(point.y-a.y)*dy)/max(0.001,dx*dx+dy*dy)))
  let d = hypot(point.x-a.x-t*dx,point.y-a.y-t*dy)
  if d < best { best = d; fraction = (accumulated+t*lengths[i])/total }
  accumulated += lengths[i]
 }
 return Double(fraction)
}

struct HissoryPetCalendar:View {
 @Binding var selected:Date
 let choose:()->Void
 @State private var month:Date = Calendar.current.startOfDay(for:Date())
 private var calendar:Calendar { .current }
 private var first:Date { calendar.dateInterval(of:.month,for:month)!.start }
 private var count:Int { calendar.range(of:.day,in:.month,for:month)!.count }
 private var offset:Int { (calendar.component(.weekday,from:first)-calendar.firstWeekday+7)%7 }
 var body:some View {
  VStack(spacing:12) {
   HStack {
    Button("‹") { month = calendar.date(byAdding:.month,value:-1,to:month)! }
    Spacer(); Text(month,format:.dateTime.year().month()).font(.system(size:12,weight:.semibold)); Spacer()
    Button("›") { month = calendar.date(byAdding:.month,value:1,to:month)! }
     .disabled(calendar.isDate(month,equalTo:Date(),toGranularity:.month))
   }.buttonStyle(.plain)
   LazyVGrid(columns:Array(repeating:GridItem(.fixed(40)),count:7),spacing:7) {
    ForEach(0..<(offset+count),id:\.self) { index in
     if index < offset { Color.clear.frame(height:54) }
     else {
      let day = calendar.date(byAdding:.day,value:index-offset,to:first)!
      Button {
       selected = day; choose()
      } label: {
       VStack(spacing:2) {
        Text("\(index-offset+1)").font(.system(size:9,design:.monospaced))
        Canvas { context,size in
         var path = Path(); path.addLines(hissorySnakePoints(size:size,day:day))
         context.stroke(path,with:.color(Color(red:0.13,green:0.20,blue:0.12)),style:StrokeStyle(lineWidth:1.1,lineCap:.round,lineJoin:.round))
        }.frame(width:34,height:34).background(Color(red:0.61,green:0.68,blue:0.48),in:RoundedRectangle(cornerRadius:3))
       }.padding(2).background(calendar.isDate(day,inSameDayAs:selected) ? Color.white.opacity(0.15) : .clear,in:RoundedRectangle(cornerRadius:5))
      }.buttonStyle(.plain).disabled(day > Date()).opacity(day > Date() ? 0.25 : 1)
       .accessibilityLabel(day.formatted(date:.complete,time:.omitted)+" 数码宠物")
     }
    }
   }
  }.padding(14).foregroundStyle(HissoryChrome.ink).background(HissoryChrome.paper)
   .onAppear { month = selected }
 }
}
