import SwiftUI
import AppKit
enum HissoryChrome {
 static let paper = Color(hex:0x050b07), ink = Color(hex:0xa6ffbc), secondary = Color(hex:0x74dc8f), muted = Color(hex:0x3f8f55), line = Color(hex:0x6eff96).opacity(0.2)

}
struct HissoryButtonStyle: ButtonStyle {
 var selected = false
 var theme: HissoryRecordTheme = .crt
 func makeBody(configuration: Configuration) -> some View {
  let palette = theme.palette
  configuration.label.font(.system(size:11,weight:.medium,design:.monospaced)).padding(.horizontal,6).padding(.vertical,6)
   .foregroundColor(selected ? palette.paper : palette.secondary).background(selected ? palette.ink : configuration.isPressed ? palette.line : .clear)
   .overlay(Rectangle().stroke(palette.line,lineWidth:0.5))
 }
}
struct HissoryContentView: View {
 @ObservedObject var tracker: HissoryTracker
 @ObservedObject private var languageStore = AppLanguageStore.shared
 @StateObject private var colors = HissoryAppColors()
 @StateObject private var boardCache = HissoryBoardCache()
 var collapse: () -> Void = {}
 @AppStorage("hissory-view") private var mode = "时间轴"
 @AppStorage("hissory-record-theme") private var theme = HissoryRecordTheme.crt
 private var palette: HissoryRecordPalette { theme.palette }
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
    ForEach(["时间轴","数码宠物"],id:\.self) { item in
     Button { mode = item; hovered = nil; calendarOpen = false } label: { Text(item == "数码宠物" ? L("时间块") : L("时间轴")) }
      .buttonStyle(HissoryButtonStyle(selected:mode == item || (item == "数码宠物" && mode == "蛇"),theme:theme))
    }
    Spacer(minLength:2)
    appFilter
    HissoryThemeToggle(theme:$theme)
    Button(L("收起"),action:collapse).buttonStyle(HissoryButtonStyle(theme:theme))
   }.padding(8)
   HStack(spacing:6) {
    Button { calendarOpen.toggle() } label: { Image(systemName:"calendar") }
     .accessibilityLabel(L("选择日期"))
    Button { tracker.shift(-1) } label: {
     Image(systemName:"chevron.left").font(.system(size:9)).frame(width:23,height:22)
      .overlay(RoundedRectangle(cornerRadius:5).stroke(palette.secondary.opacity(0.35),lineWidth:0.7))
      .contentShape(Rectangle())
    }.accessibilityLabel(L("前一天"))
    Spacer(minLength:0)
    Text(tracker.day.formatted(Date.FormatStyle(locale: languageStore.locale).month().day())).font(.system(size:11,design:.monospaced))
    Spacer(minLength:0)
    Button { tracker.shift(1) } label: {
     Image(systemName:"chevron.right").font(.system(size:9)).frame(width:23,height:22)
      .overlay(RoundedRectangle(cornerRadius:5).stroke(palette.secondary.opacity(0.35),lineWidth:0.7))
      .contentShape(Rectangle())
    }.disabled(Calendar.current.isDateInToday(tracker.day)).accessibilityLabel(L("后一天"))
    Button { tracker.day = Calendar.current.startOfDay(for:Date()); hovered = nil; calendarOpen = false } label: {
     Image(systemName:"scope").font(.system(size:11))
      .padding(.horizontal,6).padding(.vertical,4)
    }
     .accessibilityLabel(L("回到今天"))
   }.buttonStyle(.plain).foregroundStyle(palette.secondary).padding(.horizontal,12).padding(.bottom,10)
    Rectangle().fill(palette.line).frame(height:0.5)
    if tracker.isLoading {
     ProgressView(L("正在读取使用记录…")).frame(maxWidth:.infinity,maxHeight:.infinity)
    } else if calendarOpen {
     HissoryPetCalendar(tracker:tracker,colors:colors,selected:$tracker.day,choose:{ mode = "数码宠物"; hovered = nil; calendarOpen = false },theme:theme)
      .frame(maxHeight:.infinity,alignment:.top)
    } else if tracker.visible.isEmpty { VStack(spacing:12) { Text("· · ·").font(.system(size:24,design:.monospaced)); Text(Calendar.current.isDateInToday(tracker.day) ? L("时间正在留下轨迹") : L("这一天还没有记录")); Text(L("只记录前台应用，不读取内容")).font(.system(size:9,design:.monospaced)).foregroundColor(palette.muted) }.font(.system(size:11,design:.monospaced)).frame(maxWidth:.infinity,maxHeight:.infinity) }
    else if mode == "时间轴" {
     if dayFilter.isSelectionEmpty { Text(L("所选 App 当日无记录")).font(.system(size:11,design:.monospaced)).foregroundStyle(palette.muted).frame(maxWidth:.infinity,maxHeight:.infinity) }
     else { timeline }
    } else { snake }
    Rectangle().fill(palette.line).frame(height:0.5)
    if let error = tracker.storageError { Text(error).font(.system(size:9)).foregroundColor(.orange).padding(.horizontal,12) }
    summary
  }
  .onAppear { if mode == "纪念品" { mode = "时间轴" } }
  .onChange(of:tracker.day) { _ in hovered = nil; hoveredCell = nil }
  .onChange(of:mode) { _ in hovered = nil; hoveredCell = nil }
  .onChange(of:calendarOpen) { _ in hovered = nil; hoveredCell = nil }
  .background(WindowVisibilityReader(state:visibility))
  .task(id:Set(tracker.visible.map(\.bundle))) { await colors.load(Set(tracker.visible.map(\.bundle))) }
  .foregroundColor(palette.ink).background(palette.paper)
  .overlay {
   if theme == .crt {
    Canvas { context,size in
     var lines = Path()
     for row in stride(from:0.0,to:size.height,by:3) {
      lines.move(to:CGPoint(x:0,y:row)); lines.addLine(to:CGPoint(x:size.width,y:row))
     }
     context.stroke(lines,with:.color(.black.opacity(0.18)),lineWidth:1)
    }.allowsHitTesting(false).accessibilityHidden(true)
   }
  }
  .overlay(RoundedRectangle(cornerRadius:16).stroke(palette.line,lineWidth:1).allowsHitTesting(false))
  .clipShape(RoundedRectangle(cornerRadius:16)).preferredColorScheme(.dark)
 }
 private var summary: some View {
  VStack(spacing:0) {
   HStack(alignment:.bottom) {
    VStack(alignment:.leading,spacing:3) {
     Text(selectedName.map { LF("%@ · 当日总用时", $0) } ?? hoveredCell.map { LF("%@ · 格内占时", $0.session.app) } ?? (hovered?.app ?? L("活跃时间"))).font(.system(size:10,design:.monospaced)).foregroundStyle(palette.muted).lineLimit(1)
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
    .font(.system(size:9,design:.monospaced)).foregroundStyle(palette.muted)
    .frame(maxWidth:.infinity,alignment:.leading).frame(height:12).padding(.horizontal,10).padding(.bottom,8)
  }.background(alignment:.bottomTrailing) {
   if theme == .interstellar && selectedApp == nil && hovered == nil && hoveredCell == nil {
    HissoryHorizonMark().frame(width:111,height:69).padding(.trailing,3).padding(.bottom,1)
   }
  }
 }
 private var hoverDetail:String {
  if let cell = hoveredCell {
   return LF("格内 %@ · %@ — %@", hissoryDurationText(cell.duration), cell.start.formatted(date:.omitted,time:.shortened), cell.end.formatted(date:.omitted,time:.shortened))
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
     Text(app?.name ?? L("全部 App")).lineLimit(1)
     if let app,dayFilter.apps.filter({ $0.name == app.name }).count > 1 {
      Text(app.bundle).font(.system(size:9,design:.monospaced)).foregroundStyle(palette.muted).lineLimit(1)
     }
    }
    Spacer(minLength:4)
    Text(hissoryDurationText(app?.duration ?? tracker.total)).monospacedDigit()
    Image(systemName:"checkmark").frame(width:10).opacity(selected ? 1 : 0)
   }.font(.system(size:11,design:.monospaced)).padding(8).contentShape(Rectangle())
    .background(selected ? palette.line : .clear)
  }.buttonStyle(.plain)
 }
 private var appFilter:some View {
   Button { filterOpen.toggle() } label: {
    Image(systemName:"line.3.horizontal.decrease")
     .font(.system(size:12,weight:.medium)).frame(width:30,height:28)
     .contentShape(Rectangle())
     .overlay(Rectangle().stroke(palette.line,lineWidth:0.7))
   }.buttonStyle(.plain).foregroundStyle(selectedApp == nil ? palette.secondary : palette.ink)
    .accessibilityLabel(LF("筛选 App：%@", selectedName ?? L("全部 App")))
    .accessibilityIdentifier("hissory-app-filter")
    .popover(isPresented:$filterOpen,arrowEdge:.bottom) {
     VStack(spacing:0) {
      filterRow(nil)
      Rectangle().fill(palette.line).frame(height:0.5)
      ScrollView { VStack(spacing:0) { ForEach(dayFilter.apps) { app in filterRow(app) } } }.frame(maxHeight:260)
     }.frame(width:280).padding(4).foregroundStyle(palette.ink).background(palette.paper)
    }
 }

 var timeline: some View {
  let sessions = dayFilter.visible
  let resolved = colors.resolved(sessions)
  let inset:CGFloat = 12, gap:CGFloat = 10, stampWidth:CGFloat = 43, iconSize:CGFloat = 20
  return ScrollView { LazyVStack(alignment:.leading,spacing:0) {
   ForEach(sessions.reversed()) { item in
    let highlighted = hovered?.id == item.id
    let emphasized = theme == .interstellar && (highlighted || tracker.currentSession?.id == item.id)
    HStack(alignment:.top,spacing:gap) {
     Text(item.start,format:.dateTime.hour().minute()).font(.system(size:9,design:.monospaced))
      .foregroundStyle(emphasized ? palette.ink : palette.muted).frame(width:stampWidth,alignment:.leading)
     VStack(spacing:4) {
      HissoryDockAppIcon(bundle:item.bundle).frame(width:iconSize,height:iconSize)
      Rectangle().fill(theme == .crt ? palette.line : .clear).frame(width:1).frame(minHeight:25)
     }
     VStack(alignment:.leading,spacing:4) {
      Text(item.app).font(.system(size:11,weight:.medium,design:.monospaced)).lineLimit(1)
      Text(hissoryDurationText(item.duration)).font(.system(size:10,design:.monospaced)).foregroundStyle(palette.muted)
      GeometryReader { geometry in
       let width = max(3,geometry.size.width*min(1,item.duration/1800))
       let tint = Color(hex:resolved[item.id] ?? 0x888888)
       if theme == .crt {
        Rectangle().fill(tint.opacity(0.5)).frame(width:width,height:2)
       } else {
        ZStack(alignment:.trailing) {
         Capsule().fill(tint.opacity(emphasized ? 0.85 : 0.6))
         if emphasized { Circle().fill(palette.secondary).frame(width:3,height:3) }
        }.frame(width:width,height:2)
       }
      }.frame(height:2)
     }.padding(.bottom,14)
    }.padding(.horizontal,inset).padding(.top,8)
     .background {
      ZStack {
       if highlighted { palette.line.opacity(0.3) }
       if theme == .interstellar { HissoryLensTrack(axis:inset+stampWidth+gap+iconSize/2,emphasized:emphasized) }
      }
     }
     .onHover { hovered = $0 ? item : nil; hoveringDayStart = false }
   }
  }.padding(.vertical,6) }.scrollIndicators(.hidden)
 }
 var snake: some View {
  let sessions = tracker.visible
  let resolved = theme == .crt && selectedApp == nil ? colors.resolved(sessions) : [:]
  let bookColors = theme == .interstellar && selectedApp == nil ? colors.bookSpineColors(sessions) : [:]
  func tint(_ session:HissorySession) -> Color { Color(hex:bookColors[session.bundle] ?? resolved[session.id] ?? 0x888888) }
  return VStack(alignment:.leading,spacing:12) {
   GeometryReader { geometry in
    let turnGutter:CGFloat = 12
    let boardSize = CGSize(width:max(0,geometry.size.width-2*turnGutter),height:geometry.size.height)
    let points = hissoryBoardPoints(size:boardSize,day:tracker.day).map { CGPoint(x:$0.x+turnGutter,y:$0.y) }
    let board = boardCache.projection(sessions: sessions, count: points.count, bundle: selectedApp?.bundle)
    let owners = board.owners, matches = board.matches, filled = owners.count
    let cellSize = max(2,min(boardSize.width/8,boardSize.height/10)-3)
    ZStack(alignment:.topLeading) {
     Canvas { context,size in
      if theme == .interstellar {
       HissoryShelves.draw(in:context,size:size,points:points,filled:filled,cellSize:cellSize)
      } else {
       for point in points {
        let rect = CGRect(x:point.x-cellSize/2,y:point.y-cellSize/2,width:cellSize,height:cellSize)
        context.fill(Path(roundedRect:rect,cornerRadius:min(4,cellSize*0.2)),with:.color(Color(red:0.47,green:0.65,blue:0.49).opacity(0.28)))
       }
      }
      // Only connect a row once the first cell of the next row is filled.
      for nextRow in stride(from:8,to:filled,by:8) {
       let from = points[nextRow-1], to = points[nextRow]
       let side:CGFloat = (nextRow/8) % 2 == 1 ? 1 : -1
       let edge = from.x+side*(cellSize/2+3)
       let bend = edge+side*8
       if theme == .interstellar {
        HissoryShelves.drawSandDrift(in:context,from:CGPoint(x:edge,y:from.y),to:CGPoint(x:edge,y:to.y),side:side,row:nextRow/8)
        continue
       }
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
       context.stroke(arrow,with:.color(Color(hex:0x365340)),style:StrokeStyle(lineWidth:4,lineCap:.butt,lineJoin:.miter))
       context.stroke(arrow,with:.color(Color(hex:0x71916a)),style:StrokeStyle(lineWidth:2.5,lineCap:.butt,lineJoin:.miter))
       context.stroke(arrow,with:.color(Color(hex:0xa5b695)),style:StrokeStyle(lineWidth:1,lineCap:.butt,lineJoin:.miter))
      }
     }
     ForEach(0..<min(filled,owners.count),id:\.self) { cell in
      if let owner = matches[cell] ?? owners[cell] {
       Group {
        if theme == .interstellar {
         HissoryShelfBook(bundle:owner.session.bundle,highlighted:hoveredCell?.index == cell)
          .frame(width:cellSize,height:cellSize+2.3)
        } else {
         HissoryDockAppIcon(bundle:owner.session.bundle).frame(width:cellSize,height:cellSize)
          .overlay(RoundedRectangle(cornerRadius:4).stroke(hoveredCell?.index == cell ? palette.secondary : .clear,lineWidth:1))
        }
       }
        .opacity(matches[cell] == nil ? 0.18 : 1)
        .position(points[cell])
      }
     }
    }
    .onContinuousHover { phase in
     switch phase {
     case .active(let p):
      let cell = points.indices.first { abs(points[$0].x-p.x) <= cellSize/2 && abs(points[$0].y-p.y) <= cellSize/2 }
      let next = cell.flatMap { $0 < matches.count ? matches[$0] : nil }
      guard hoveredCell != next || hovered != next?.session || hoveringDayStart else { return }
      hoveredCell = next
      hovered = next?.session
      hoveringDayStart = false
     case .ended:
      guard hovered != nil || hoveredCell != nil || hoveringDayStart else { return }
      hovered = nil; hoveredCell = nil; hoveringDayStart = false
     }
    }
   }.padding(8)
    .background {
     let shape = RoundedRectangle(cornerRadius:9)
     if theme == .crt { shape.fill(Color(red:0.86,green:0.91,blue:0.82)) }
     else { shape.fill(LinearGradient(colors:[Color(hex:0x231B16),palette.paper],startPoint:.top,endPoint:.bottom)) }
    }
    .overlay(RoundedRectangle(cornerRadius:9).stroke(theme == .crt ? .black.opacity(0.4) : palette.line,lineWidth:2).allowsHitTesting(false))
   VStack(spacing:7) {
    if selectedApp != nil {
     Text(dayFilter.isSelectionEmpty ? L("所选 App 当日无记录 · 保留全日时间格") : L("亮格含所选 App · 淡格为其他 App"))
      .foregroundStyle(palette.muted).frame(maxWidth:.infinity,alignment:.leading)
    } else {
     ForEach(Array(dayFilter.apps.prefix(3))) { item in
      HStack { Circle().fill(sessions.first { $0.bundle == item.bundle }.map(tint) ?? .gray).frame(width:6,height:6); Text(item.name).lineLimit(1); Spacer(); Text(hissoryDurationText(item.duration)).foregroundStyle(palette.muted) }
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
 var theme: HissoryRecordTheme = .crt
 private var palette: HissoryRecordPalette { theme.palette }
 @State private var month:Date = Calendar.current.startOfDay(for:Date())
 private var calendar:Calendar { .current }
 private var days:[Date] {
  let today = calendar.startOfDay(for:Date())
  guard let interval=calendar.dateInterval(of:.month,for:month) else { return [] }
  let range=interval.start..<interval.end
  let recorded=tracker.recordedDays(in:range).filter { $0 < today }
  return ((range.contains(today) ? [today] : []) + recorded).sorted(by:>)
 }
 var body:some View {
  let monthDays=days
  let bundles=Set(monthDays.flatMap { tracker.sessions(on:$0).map(\.bundle) })
  return VStack(spacing:14) {
   HStack {
    Text(month,format:.dateTime.year().month()).font(.system(size:12,weight:.semibold))
    Spacer()
   }.buttonStyle(.plain)
   ScrollView {
   LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:4),spacing:8) {
    ForEach(monthDays,id:\.self) { day in
     let sessions=tracker.sessions(on:day)
     Group {
      Button {
       selected = day; choose()
      } label: {
       VStack(spacing:6) {
        Text("\(calendar.component(.day,from:day))").font(.system(size:9,design:.monospaced))
        HissoryCalendarThumbnail(day:day,sessions:sessions,resolved:colors.resolved(sessions)).frame(height:42).padding(4)
         .background(theme == .crt ? Color(red:0.86,green:0.91,blue:0.82) : Color(hex:0x483628),in:RoundedRectangle(cornerRadius:5))
       }.padding(6).background(calendar.isDate(day,inSameDayAs:selected) ? Color.white.opacity(0.13) : Color.white.opacity(0.035),in:RoundedRectangle(cornerRadius:8))
        .overlay(RoundedRectangle(cornerRadius:8).stroke(palette.secondary.opacity(calendar.isDate(day,inSameDayAs:selected) ? 0.6 : 0.10),lineWidth:0.7))
      }.buttonStyle(.plain).disabled(day > Date()).opacity(day > Date() ? 0.25 : 1)
       .accessibilityLabel(LF("%@ 时间块", day.formatted(Date.FormatStyle(date:.complete,time:.omitted,locale:AppLocalization.shared.currentLocale))))
     }
    }
   }
   }
  }.padding(14).foregroundStyle(palette.ink).background(palette.paper)
   .onAppear { month = Date() }
   .task(id:bundles) { await colors.load(bundles) }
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
struct HissoryCellOwner: Equatable {
 let index:Int
 let session:HissorySession
 let duration:TimeInterval
 let start:Date
 let end:Date
}

/// Keep one day's projection. Pointer motion and window resizing can reuse it;
/// comparing the records also invalidates the projection when the live tail changes.
@MainActor final class HissoryBoardCache: ObservableObject {
 struct Projection {
  let owners: [HissoryCellOwner?]
  let matches: [HissoryCellOwner?]
 }
 private var sessions: [HissorySession] = []
 private var count = 0
 private var bundle: String?
 private var capacity: TimeInterval = 0
 private var cached = Projection(owners: [], matches: [])

 func projection(sessions: [HissorySession], count: Int, bundle: String?) -> Projection {
  let changed = self.count != count || self.sessions != sessions
  guard changed || self.bundle != bundle else { return cached }
  let owners: [HissoryCellOwner?]
  if changed {
   self.sessions = sessions
   self.count = count
   let total = sessions.reduce(0) { $0 + $1.duration }
   capacity = max(8 * 3600, total * 1.15)
   owners = hissoryDominantCellOwners(sessions: sessions, capacity: capacity, boardCount: count)
  } else { owners = cached.owners }
  self.bundle = bundle
  let matches = bundle.map { hissoryDominantCellOwners(sessions: sessions, capacity: capacity, boardCount: count, bundle: $0) } ?? owners
  cached = Projection(owners: owners, matches: matches)
  return cached
 }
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
