import SwiftUI
import AppKit
enum HissoryChrome {
 static let paper = Color(hex:0x050b07), ink = Color(hex:0xa6ffbc), secondary = Color(hex:0x74dc8f), muted = Color(hex:0x3f8f55), line = Color(hex:0x6eff96).opacity(0.2)

}
struct HissoryButtonStyle: ButtonStyle {
 var selected = false
 func makeBody(configuration: Configuration) -> some View { configuration.label.font(.system(size:11,weight:.medium,design:.monospaced)).padding(.horizontal,6).padding(.vertical,6).foregroundColor(selected ? HissoryChrome.paper : HissoryChrome.secondary).background(selected ? HissoryChrome.ink : configuration.isPressed ? HissoryChrome.line : .clear).overlay(Rectangle().stroke(HissoryChrome.line,lineWidth:0.5)) }
}
struct HissoryContentView: View {
 @ObservedObject var tracker: HissoryTracker
 @ObservedObject var flights:FlightStore = .shared
 @StateObject private var colors = HissoryAppColors()
 var collapse: () -> Void = {}
 @AppStorage("hissory-view") private var mode = "时间轴"
 @State private var hovered: HissorySession?
 @State private var hoveredCell: HissoryCellOwner?
 @State private var hoveringDayStart = false
 @State private var calendarOpen = false
 @State private var selectedApp:HissoryAppUsage?
 @State private var filterOpen = false
 private var dayFilter:HissoryDayFilter { HissoryDayFilter(sessions:tracker.visible,bundle:selectedApp?.bundle) }
 private var selectedName:String? { selectedApp.map { app in dayFilter.apps.first { $0.bundle == app.bundle }?.name ?? app.name } }
 @StateObject private var visibility = WindowVisibilityState()
 @Environment(\.accessibilityReduceMotion) private var reduceMotion
 var body: some View {
  VStack(spacing:0) {
   HStack(spacing:4) {
    ForEach(["时间轴","数码宠物","纪念品"],id:\.self) { item in
     Button { mode = item; hovered = nil; calendarOpen = false } label: { Text(item == "数码宠物" ? "时间块" : item) }
      .buttonStyle(HissoryButtonStyle(selected:mode == item || (item == "数码宠物" && mode == "蛇")))
    }
    Spacer(minLength:2)
    Button("收起",action:collapse).buttonStyle(HissoryButtonStyle())
   }.padding(8)
   if mode != "纪念品" {
   HStack(spacing:6) {
    appFilter
    Button { calendarOpen.toggle() } label: { Image(systemName:"calendar") }
     .accessibilityLabel("选择日期")
    Button { tracker.shift(-1) } label: {
     Image(systemName:"chevron.left").font(.system(size:9)).frame(width:23,height:22)
      .overlay(RoundedRectangle(cornerRadius:5).stroke(HissoryChrome.secondary.opacity(0.35),lineWidth:0.7))
      .contentShape(Rectangle())
    }.accessibilityLabel("前一天")
    Spacer(minLength:0)
    Text(tracker.day,format:.dateTime.month().day()).font(.system(size:11,design:.monospaced))
    Spacer(minLength:0)
    Button { tracker.shift(1) } label: {
     Image(systemName:"chevron.right").font(.system(size:9)).frame(width:23,height:22)
      .overlay(RoundedRectangle(cornerRadius:5).stroke(HissoryChrome.secondary.opacity(0.35),lineWidth:0.7))
      .contentShape(Rectangle())
    }.disabled(Calendar.current.isDateInToday(tracker.day)).accessibilityLabel("后一天")
    Button { tracker.day = Calendar.current.startOfDay(for:Date()); hovered = nil; calendarOpen = false } label: {
     Image(systemName:"scope").font(.system(size:11))
      .padding(.horizontal,6).padding(.vertical,4)
    }
     .accessibilityLabel("回到今天")
   }.buttonStyle(.plain).foregroundStyle(HissoryChrome.secondary).padding(.horizontal,12).padding(.bottom,10)
    Rectangle().fill(HissoryChrome.line).frame(height:0.5)
   }
    if mode == "纪念品" {
     FlightSouvenirCollection(tickets:flights.ledger.tickets)
    } else if tracker.isLoading {
     ProgressView("正在读取使用记录…").frame(maxWidth:.infinity,maxHeight:.infinity)
    } else if calendarOpen {
     HissoryPetCalendar(tracker:tracker,colors:colors,selected:$tracker.day,choose:{ mode = "数码宠物"; hovered = nil; calendarOpen = false })
      .frame(maxHeight:.infinity,alignment:.top)
    } else if tracker.visible.isEmpty { VStack(spacing:12) { Text("· · ·").font(.system(size:24,design:.monospaced)); Text(Calendar.current.isDateInToday(tracker.day) ? "时间正在留下轨迹" : "这一天还没有记录"); Text("只记录前台应用，不读取内容").font(.system(size:9,design:.monospaced)).foregroundColor(HissoryChrome.muted) }.font(.system(size:11,design:.monospaced)).frame(maxWidth:.infinity,maxHeight:.infinity) }
    else if mode == "时间轴" {
     if dayFilter.isSelectionEmpty { Text("所选 App 当日无记录").font(.system(size:11,design:.monospaced)).foregroundStyle(HissoryChrome.muted).frame(maxWidth:.infinity,maxHeight:.infinity) }
     else { timeline }
    } else { snake }
    if mode != "纪念品" {
    Rectangle().fill(HissoryChrome.line).frame(height:0.5)
    if let error = tracker.storageError { Text(error).font(.system(size:9)).foregroundColor(.orange).padding(.horizontal,12) }
    HStack(alignment:.bottom) {
     VStack(alignment:.leading,spacing:3) {
      Text(selectedName.map { $0 + " · 当日总用时" } ?? hoveredCell.map { $0.session.app + " · 格内占时" } ?? (hovered?.app ?? "活跃时间")).font(.system(size:10,design:.monospaced)).foregroundStyle(HissoryChrome.muted).lineLimit(1)
       .frame(height:12,alignment:.leading)
      Text(hissoryDurationText(selectedApp != nil ? dayFilter.total : (hoveredCell?.duration ?? hovered?.duration ?? tracker.total)))
       .font(.system(size:22,weight:.medium,design:.monospaced)).monospacedDigit()
     }
     Spacer()
     HissoryDockAppIcon(bundle:selectedApp?.bundle ?? hovered?.bundle ?? "")
      .frame(width:26,height:26).opacity(selectedApp == nil && hovered == nil ? 0 : 1)
      .frame(width:28,height:28,alignment:.bottomTrailing)
    }.frame(height:44).padding(.horizontal,10).padding(.top,8)
    Text(hoverDetail)
      .font(.system(size:9,design:.monospaced)).foregroundStyle(HissoryChrome.muted)
      .frame(maxWidth:.infinity,alignment:.leading).frame(height:12).padding(.horizontal,10).padding(.bottom,8)
    }
  }
  .onChange(of:tracker.day) { _ in hovered = nil; hoveredCell = nil }
  .onChange(of:mode) { _ in hovered = nil; hoveredCell = nil }
  .onChange(of:calendarOpen) { _ in hovered = nil; hoveredCell = nil }
  .background(WindowVisibilityReader(state:visibility))
  .task(id:Set(tracker.visible.map(\.bundle))) { await colors.load(Set(tracker.visible.map(\.bundle))) }
  .foregroundColor(HissoryChrome.ink).background(HissoryChrome.paper).overlay { Canvas { ctx,size in var path = Path(); for y in stride(from:0.0,to:size.height,by:3) { path.move(to:CGPoint(x:0,y:y)); path.addLine(to:CGPoint(x:size.width,y:y)) }; ctx.stroke(path,with:.color(.black.opacity(0.18)),lineWidth:1) }.allowsHitTesting(false) }.overlay(RoundedRectangle(cornerRadius:16).stroke(HissoryChrome.line,lineWidth:1)).clipShape(RoundedRectangle(cornerRadius:16)).preferredColorScheme(.dark)
 }
 private var hoverDetail:String {
  if let cell = hoveredCell {
   return "格内 " + hissoryDurationText(cell.duration) + " · " + cell.start.formatted(date:.omitted,time:.shortened) + " — " + cell.end.formatted(date:.omitted,time:.shortened)
  }
  if let session = hovered {
   return hissoryDurationText(session.duration) + " · " + session.start.formatted(date:.omitted,time:.shortened) + " — " + session.end.formatted(date:.omitted,time:.shortened)
  }
  return " "
 }
 private func selectApp(_ app:HissoryAppUsage?) {
  selectedApp = app; hovered = nil; hoveredCell = nil; filterOpen = false
 }
 private func filterRow(_ app:HissoryAppUsage?) -> some View {
  let selected = app?.bundle == selectedApp?.bundle
  return Button { selectApp(app) } label: {
   HStack(spacing:8) {
    if let app { HissoryDockAppIcon(bundle:app.bundle).frame(width:18,height:18) }
    else { Image(systemName:"square.grid.2x2").frame(width:18,height:18) }
    VStack(alignment:.leading,spacing:2) {
     Text(app?.name ?? "全部 App").lineLimit(1)
     if let app,dayFilter.apps.filter({ $0.name == app.name }).count > 1 {
      Text(app.bundle).font(.system(size:9,design:.monospaced)).foregroundStyle(HissoryChrome.muted).lineLimit(1)
     }
    }
    Spacer(minLength:4)
    Text(hissoryDurationText(app?.duration ?? tracker.total)).monospacedDigit()
    Image(systemName:"checkmark").frame(width:10).opacity(selected ? 1 : 0)
   }.font(.system(size:11,design:.monospaced)).padding(8).contentShape(Rectangle())
    .background(selected ? HissoryChrome.line : .clear)
  }.buttonStyle(.plain)
 }
 private var appFilter:some View {
   Button { filterOpen.toggle() } label: {
    Image(systemName:"line.3.horizontal.decrease")
     .font(.system(size:12,weight:.medium)).frame(width:30,height:28)
     .contentShape(Rectangle())
     .overlay(Rectangle().stroke(HissoryChrome.line,lineWidth:0.7))
   }.buttonStyle(.plain).foregroundStyle(selectedApp == nil ? HissoryChrome.secondary : HissoryChrome.ink)
    .accessibilityLabel("筛选 App：" + (selectedName ?? "全部 App"))
    .help("筛选 App：" + (selectedName ?? "全部 App"))
    .popover(isPresented:$filterOpen,arrowEdge:.bottom) {
     VStack(spacing:0) {
      filterRow(nil)
      Rectangle().fill(HissoryChrome.line).frame(height:0.5)
      ScrollView { VStack(spacing:0) { ForEach(dayFilter.apps) { app in filterRow(app) } } }.frame(maxHeight:260)
     }.frame(width:280).padding(4).foregroundStyle(HissoryChrome.ink).background(HissoryChrome.paper)
    }
 }

 var timeline: some View {
  let sessions = dayFilter.visible
  let resolved = colors.resolved(sessions)
  return ScrollView { LazyVStack(alignment:.leading,spacing:0) {
   ForEach(sessions.reversed()) { item in
    HStack(alignment:.top,spacing:10) { Text(item.start,format:.dateTime.hour().minute()).font(.system(size:9,design:.monospaced)).foregroundColor(HissoryChrome.muted).frame(width:43,alignment:.leading); VStack(spacing:4) { HissoryDockAppIcon(bundle:item.bundle).frame(width:20,height:20); Rectangle().fill(HissoryChrome.line).frame(width:1).frame(minHeight:25) }; VStack(alignment:.leading,spacing:4) { Text(item.app).font(.system(size:11,weight:.medium,design:.monospaced)).lineLimit(1); Text(hissoryDurationText(item.duration)).font(.system(size:10,design:.monospaced)).foregroundColor(HissoryChrome.muted); GeometryReader { g in Rectangle().fill(Color(hex:resolved[item.id] ?? 0x888888).opacity(0.5)).frame(width:max(3,g.size.width*min(1,item.duration/1800)),height:2) }.frame(height:2) }.padding(.bottom,14) }.padding(.horizontal,12).padding(.top,8).background(hovered?.id == item.id ? HissoryChrome.line.opacity(0.3) : .clear).onHover { hovered = $0 ? item : nil; hoveringDayStart = false }
   }
  }.padding(.vertical,6) }.scrollIndicators(.hidden)
 }
 var snake: some View {
  let sessions = tracker.visible
  let recordedTotal = sessions.reduce(0) { $0+$1.duration }
  let capacity = max(8*3600,recordedTotal*1.15)
  let resolved = colors.resolved(sessions)
  func tint(_ session:HissorySession) -> Color { Color(hex:resolved[session.id] ?? 0x888888) }
  return VStack(alignment:.leading,spacing:12) {
   GeometryReader { geometry in
    let turnGutter:CGFloat = 12
    let boardSize = CGSize(width:max(0,geometry.size.width-2*turnGutter),height:geometry.size.height)
    let points = hissoryBoardPoints(size:boardSize,day:tracker.day).map { CGPoint(x:$0.x+turnGutter,y:$0.y) }
    let filled = min(points.count,Int(ceil(recordedTotal/capacity*Double(points.count))))
    let owners = hissoryDominantCellOwners(sessions:sessions,capacity:capacity,boardCount:points.count)
    let matches = selectedApp.map { hissoryDominantCellOwners(sessions:sessions,capacity:capacity,boardCount:points.count,bundle:$0.bundle) } ?? owners
    let cellSize = max(2,min(boardSize.width/8,boardSize.height/10)-3)
    ZStack(alignment:.topLeading) {
     Canvas { ctx,_ in
      for point in points {
       let rect = CGRect(x:point.x-cellSize/2,y:point.y-cellSize/2,width:cellSize,height:cellSize)
       ctx.fill(Path(roundedRect:rect,cornerRadius:min(4,cellSize*0.2)),with:.color(Color(red:0.47,green:0.65,blue:0.49).opacity(0.28)))
      }
      // Only connect a row once the first cell of the next row is filled.
      for nextRow in stride(from:8,to:filled,by:8) {
       let from = points[nextRow-1], to = points[nextRow]
       let side:CGFloat = (nextRow/8) % 2 == 1 ? 1 : -1
       let edge = from.x+side*(cellSize/2+3)
       let bend = edge+side*8
       var arrow = Path()
       arrow.move(to:CGPoint(x:edge,y:from.y))
       arrow.addLine(to:CGPoint(x:bend,y:from.y))
       arrow.addLine(to:CGPoint(x:bend,y:to.y))
       arrow.addLine(to:CGPoint(x:edge,y:to.y))
       arrow.move(to:CGPoint(x:edge+side*4,y:to.y-3.5))
       arrow.addLine(to:CGPoint(x:edge+side*2,y:to.y-3.5))
       arrow.addLine(to:CGPoint(x:edge+side*2,y:to.y))
       arrow.addLine(to:CGPoint(x:edge,y:to.y))
       arrow.addLine(to:CGPoint(x:edge+side*2,y:to.y))
       arrow.addLine(to:CGPoint(x:edge+side*2,y:to.y+3.5))
       arrow.addLine(to:CGPoint(x:edge+side*4,y:to.y+3.5))
       ctx.stroke(arrow,with:.color(Color(hex:0x365340)),style:StrokeStyle(lineWidth:4,lineCap:.butt,lineJoin:.miter))
       ctx.stroke(arrow,with:.color(Color(hex:0x71916a)),style:StrokeStyle(lineWidth:2.5,lineCap:.butt,lineJoin:.miter))
       ctx.stroke(arrow,with:.color(Color(hex:0xa5b695)),style:StrokeStyle(lineWidth:1,lineCap:.butt,lineJoin:.miter))
      }
     }
     ForEach(0..<min(filled,owners.count),id:\.self) { cell in
      if let owner = matches[cell] ?? owners[cell] {
       HissoryDockAppIcon(bundle:owner.session.bundle)
        .frame(width:cellSize,height:cellSize)
        .opacity(matches[cell] == nil ? 0.18 : 1)
        .overlay(RoundedRectangle(cornerRadius:4).stroke(hoveredCell?.index == cell ? HissoryChrome.secondary : .clear,lineWidth:1))
        .position(points[cell])
      }
     }
    }.help(hoveredCell.map { $0.session.app + " · 格内累计 " + hissoryDurationText($0.duration) + " · 范围 " + $0.start.formatted(date:.omitted,time:.shortened) + " — " + $0.end.formatted(date:.omitted,time:.shortened) } ?? (selectedApp == nil ? "悬停时间格查看格内占时最多的应用" : "亮格显示所选 App 的格内实际累计用时；淡格为其他 App"))
    .onContinuousHover { phase in
     switch phase {
     case .active(let p):
      let cell = points.indices.first { abs(points[$0].x-p.x) <= cellSize/2 && abs(points[$0].y-p.y) <= cellSize/2 }
      let next = cell.flatMap { $0 < matches.count ? matches[$0] : nil }
      hoveredCell = next
      hovered = next?.session
      hoveringDayStart = false
     case .ended: hovered = nil; hoveredCell = nil; hoveringDayStart = false
     }
    }
   }.padding(8)
    .background(Color(red:0.86,green:0.91,blue:0.82),in:RoundedRectangle(cornerRadius:9))
    .overlay(RoundedRectangle(cornerRadius:9).stroke(.black.opacity(0.4),lineWidth:2))
   VStack(spacing:7) {
    if selectedApp != nil {
     Text(dayFilter.isSelectionEmpty ? "所选 App 当日无记录 · 保留全日时间格" : "亮格含所选 App · 淡格为其他 App")
      .foregroundStyle(HissoryChrome.muted).frame(maxWidth:.infinity,alignment:.leading)
    } else {
     ForEach(Array(dayFilter.apps.prefix(3))) { item in
      HStack { Circle().fill(sessions.first { $0.bundle == item.bundle }.map(tint) ?? .gray).frame(width:6,height:6); Text(item.name).lineLimit(1); Spacer(); Text(hissoryDurationText(item.duration)).foregroundStyle(HissoryChrome.muted) }
     }
    }
   }.font(.system(size:10,design:.monospaced))
  }.padding(12)
 }
}

/// Backbite shuffles preserve a non-crossing grid path through every cell.
/// A calendar-day seed makes the same day stable and different days distinct.
func hissorySnakePoints(size:CGSize,day:Date = Date()) -> [CGPoint] {
 let columns = 8, rows = 10
 let cells = (0..<(rows*columns)).map { i in (x:i/columns % 2 == 0 ? i%columns : columns-1-i%columns,y:i/columns) }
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
 @ObservedObject var tracker:HissoryTracker
 @ObservedObject var colors:HissoryAppColors
 @Binding var selected:Date
 let choose:()->Void
 @State private var month:Date = Calendar.current.startOfDay(for:Date())
 private var calendar:Calendar { .current }
 private var days:[Date] {
  let today = calendar.startOfDay(for:Date())
  let recorded = tracker.sessions.filter {
   $0.duration > 0 && $0.start <= today.addingTimeInterval(86400) && calendar.isDate($0.start,equalTo:month,toGranularity:.month)
  }.map { calendar.startOfDay(for:$0.start) }.filter { $0 <= today }
  return Set(recorded + (calendar.isDate(today,equalTo:month,toGranularity:.month) ? [today] : [])).sorted(by:>)
 }
 var body:some View {
  VStack(spacing:14) {
   HStack {
    Text(month,format:.dateTime.year().month()).font(.system(size:12,weight:.semibold))
    Spacer()
   }.buttonStyle(.plain)
   ScrollView {
   LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:4),spacing:8) {
    ForEach(days,id:\.self) { day in
     Group {
      Button {
       selected = day; choose()
      } label: {
       VStack(spacing:6) {
        Text("\(calendar.component(.day,from:day))").font(.system(size:9,design:.monospaced))
        HissoryCalendarThumbnail(day:day,sessions:tracker.sessions(on:day),resolved:colors.resolved(tracker.sessions(on:day))).frame(height:42).padding(4).background(Color(red:0.86,green:0.91,blue:0.82),in:RoundedRectangle(cornerRadius:5))
       }.padding(6).background(calendar.isDate(day,inSameDayAs:selected) ? Color.white.opacity(0.13) : Color.white.opacity(0.035),in:RoundedRectangle(cornerRadius:8))
        .overlay(RoundedRectangle(cornerRadius:8).stroke(HissoryChrome.secondary.opacity(calendar.isDate(day,inSameDayAs:selected) ? 0.6 : 0.10),lineWidth:0.7))
      }.buttonStyle(.plain).disabled(day > Date()).opacity(day > Date() ? 0.25 : 1)
       .accessibilityLabel(day.formatted(date:.complete,time:.omitted)+" 数码宠物")
     }
    }
   }
   }
  }.padding(14).foregroundStyle(HissoryChrome.ink).background(HissoryChrome.paper)
   .onAppear { month = Date() }
   .task(id:Set(tracker.sessions.filter { calendar.isDate($0.start,equalTo:month,toGranularity:.month) }.map(\.bundle))) {
    await colors.load(Set(tracker.sessions.filter { calendar.isDate($0.start,equalTo:month,toGranularity:.month) }.map(\.bundle)))
   }
 }
}

/// Bright, stable colors chosen for legibility on the dark board and LCD.
enum HissoryBrightColors {
 static let palette:[UInt] = [0xFFB65C,0x68DEFF,0xFF7FA7,0xD4A1FF,0xFFF078,0x67E8BD,0xFF8E73,0xA9C7FF]
 static func rgb(_ bundle:String) -> UInt {
  if let installed = HissoryInstalledAppPalette.colors[bundle] { return installed }
  let hash = bundle.utf8.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1)) &* 1099511628211 }
  // Unregistered apps retain a stable hue until next catalog refresh.
  return palette[Int(hash % UInt64(palette.count))]
 }
 static func color(_ bundle:String) -> Color { Color(hex:rgb(bundle)) }
}

/// Equal square cells, centered in the available board. Ordered by daily growth.
func hissoryBoardPoints(size:CGSize,day:Date) -> [CGPoint] {
 let pitch = min(size.width/8,size.height/10)
 let pathSize = CGSize(width:7*pitch+16,height:9*pitch+16)
 let origin = CGPoint(x:(size.width-pathSize.width)/2,y:(size.height-pathSize.height)/2)
 return hissorySnakePoints(size:pathSize,day:day).map { CGPoint(x:$0.x+origin.x,y:$0.y+origin.y) }
}

struct HissoryCalendarThumbnail:View {
 let day:Date
 let sessions:[HissorySession]
 let resolved:[UUID:UInt]
 var body:some View {
        Canvas { context,size in
         let points = hissoryBoardPoints(size:size,day:day)
         let total = sessions.reduce(0) { $0+$1.duration }
         let capacity = max(8*3600,total*1.15)
         let filled = Int(ceil(total/capacity*Double(points.count)))
         let edge = max(1,min(size.width/8,size.height/10)-0.6)
         for (index,point) in points.enumerated() {
          let tile = Path(roundedRect:CGRect(x:point.x-edge/2,y:point.y-edge/2,width:edge,height:edge),cornerRadius:0.5)
          var accumulated = 0.0
          let seconds = min(total,(Double(index)+0.5)/Double(points.count)*capacity)
          let session = sessions.first { accumulated += $0.duration; return accumulated >= seconds }
          let rgb:UInt = session.flatMap { resolved[$0.id] } ?? 0x888888
          let tint:Color = index < filled ? Color(hex:rgb) : Color(red:0.47,green:0.65,blue:0.49).opacity(0.3)
          context.fill(tile,with:.color(tint))
         }
        }
 }
}

/// Resolve ordered board cells in one forward pass rather than rescanning the day per cell.
func hissoryCellOwners(sessions:[HissorySession],total:TimeInterval,capacity:TimeInterval,count:Int,boardCount:Int) -> [HissorySession?] {
 guard boardCount > 0 else { return [] }
 var index = 0, elapsed = 0.0
 return (0..<count).map { cell in
  let target = min(total,(Double(cell)+0.5)/Double(boardCount)*capacity)
  while index < sessions.count && elapsed+sessions[index].duration < target {
   elapsed += sessions[index].duration
   index += 1
  }
  return index < sessions.count ? sessions[index] : nil
 }
}

/// A cell spans cumulative active time; wall-clock gaps are excluded from voting.
struct HissoryCellOwner {
 let index:Int
 let session:HissorySession
 let duration:TimeInterval
 let start:Date
 let end:Date
}
func hissoryDominantCellOwners(sessions:[HissorySession],capacity:TimeInterval,boardCount:Int,bundle:String? = nil) -> [HissoryCellOwner?] {
 guard boardCount > 0, capacity.isFinite, capacity > 0 else { return [] }
 let sessions = sessions.filter { $0.duration > 0 }
 let total = sessions.reduce(0) { $0+$1.duration }
 guard total > 0 else { return [] }
 let width = capacity/Double(boardCount)
 let count = min(boardCount,Int(ceil(min(total,capacity)/width)))
 var cursor = 0, elapsed = 0.0
 return (0..<count).map { cell in
  let lower = Double(cell)*width, upper = min(total,Double(cell+1)*width)
  while cursor < sessions.count && elapsed+sessions[cursor].duration <= lower {
   elapsed += sessions[cursor].duration; cursor += 1
  }
  var index = cursor, offset = elapsed
  var totals:[String:TimeInterval] = [:], representatives:[String:HissorySession] = [:], order:[String] = []
  var start:Date?, end:Date?
  while index < sessions.count && offset < upper {
   let session = sessions[index]
   let from = max(lower,offset), to = min(upper,offset+session.duration)
   if to > from && (bundle == nil || session.bundle == bundle) {
    if representatives[session.bundle] == nil { representatives[session.bundle] = session; order.append(session.bundle) }
    totals[session.bundle,default:0] += to-from
    if start == nil { start = session.start.addingTimeInterval(from-offset) }
    end = session.start.addingTimeInterval(to-offset)
   }
   offset += session.duration; index += 1
  }
  guard var winner = order.first, let start, let end else { return nil }
  for bundle in order.dropFirst() where totals[bundle,default:0] > totals[winner,default:0] { winner = bundle }
  return HissoryCellOwner(index:cell,session:representatives[winner]!,duration:totals[winner]!,start:start,end:end)
 }
}
