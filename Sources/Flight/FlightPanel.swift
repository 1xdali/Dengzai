import SwiftUI
import AppKit

struct FlightControl: View {
    @ObservedObject private var flights = FlightStore.shared
    @ObservedObject private var plugins=PluginManager.shared
    var showsBackground = true
    var iconTint:Color = .white.opacity(0.65)
    let open: () -> Void
    var body: some View {
        if plugins.installed.contains("flight") { Button(action:open) {
            FlightControlLabel(elapsed: flights.elapsedText, active: flights.flying && !flights.waiting, tint: iconTint)
        }.buttonStyle(ClockToolButtonStyle(filled:showsBackground)).accessibilityLabel("专注航程").accessibilityValue(flights.title + " " + flights.elapsedText)
        }
    }
}

struct FlightControlLabel: View {
    let elapsed: String
    let active: Bool
    var tint: Color = .white.opacity(0.65)

    var body: some View {
        HStack(spacing: 4) {
            FlightPlaneIcon(active: active, tint: tint)
            Text(elapsed).font(.system(size: 10, design: .monospaced))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }.padding(.horizontal, 4).frame(minHeight: 28).contentShape(Rectangle())
    }
}
enum FlightPanelTab { case flight, tickets, souvenirs }

@MainActor final class FlightPanelPresentation:ObservableObject {
    @Published var tab:FlightPanelTab = .flight {
        didSet { if presented && tab == .flight { keepsMap = true } }
    }
    @Published var presented = false {
        didSet { keepsMap = presented && tab == .flight }
    }
    private(set) var keepsMap = false
}

struct FlightPanel: View {
    @ObservedObject var flights: FlightStore = .shared
    @ObservedObject var presentation:FlightPanelPresentation
    var mapEnabled = true
    let close: () -> Void
    private var tab:FlightPanelTab { presentation.tab }
    @State private var expandedTicketID: UUID?
    @State private var ticketLimit = 10
    @AppStorage("flightPanel.night") private var night = false
    private var palette: ThemePalette { night ? .flightDraftingNight : .flightDrafting }
    private var earnedSouvenirsCount: Int { flights.earnedSouvenirs.count }
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            HStack(alignment:.firstTextBaseline) {
                Text("FLIGHT / 航程记录").font(.system(size:9,weight:.medium,design:.monospaced))
                Spacer()
                dayNightSwitch
            }.padding(.bottom,3)
            HStack {
                HStack(spacing:2) {
                    headerTab("航程",icon:"airplane",selected:tab == .flight) { presentation.tab = .flight }
                    headerTab("机票",icon:"ticket",count:flights.ledger.tickets.count,selected:tab == .tickets) { presentation.tab = .tickets }
                    headerTab("纪念品",icon:"star",count:earnedSouvenirsCount,selected:tab == .souvenirs) { presentation.tab = .souvenirs }
                }.padding(3).background(palette.ink.opacity(0.025),in:RoundedRectangle(cornerRadius:3))
                    .overlay(RoundedRectangle(cornerRadius:3).stroke(palette.ink.opacity(0.3),lineWidth:0.5))
                Spacer(minLength:4)
                Button(action:close) { Text("收起").font(.system(size:10)).padding(.horizontal,8).frame(height:26).background(palette.ink.opacity(0.07),in:RoundedRectangle(cornerRadius:8)) }.buttonStyle(.plain)
            }
            ZStack(alignment:.top) {
                // Keep the map mounted at full size while other tabs are open:
                // collapsing it to zero height would tear down the MKMapView and
                // reload tiles when switching back, which reads as a flash.
                if flights.isLoading {
                    ProgressView("正在读取航程…").frame(maxWidth:.infinity,minHeight:172,maxHeight:.infinity)
                } else {
                    currentFlight.opacity(tab == .flight ? 1 : 0)
                        .allowsHitTesting(tab == .flight).accessibilityHidden(tab != .flight)
                    if tab == .tickets { ticketHistory }
                    if tab == .souvenirs {
                        FlightSouvenirCollection(tickets: flights.ledger.tickets, palette: palette, prepared:flights.earnedSouvenirs)
                            .frame(minHeight: 306, maxHeight: .infinity)
                    }
                }
            }.frame(minHeight:306,maxHeight:.infinity,alignment:.top).clipped()
            if let error = flights.storageError { Text(error).font(.system(size:10)).foregroundStyle(palette.danger) }
            VStack(alignment:.leading,spacing:5) {
                HStack {
                    Text("ROUTE  /  " + flights.departure.id + " → " + flights.destination.id)
                    Spacer()
                    Text("灯仔 · 专注航程")
                }.font(.system(size:8,design:.monospaced))
                Text("虚拟航线按约 750km/h 匹配邻近城市，非真实航班。")
                    .font(.system(size:9)).foregroundStyle(palette.muted).fixedSize(horizontal:false,vertical:true)
            }.padding(7).overlay(Rectangle().stroke(palette.ink.opacity(0.28),lineWidth:0.5))
        }.padding(16).frame(minWidth:300,maxWidth:.infinity,minHeight:460,maxHeight:.infinity,alignment:.topLeading).foregroundStyle(palette.ink).background(palette.paper)
            .overlay(FlightDraftingSheet(ink:palette.ink))
            .overlay(EditorResizeEdges())
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(palette.ink.opacity(0.1), lineWidth: 0.5).allowsHitTesting(false))
            .preferredColorScheme(palette.isDark ? .dark : .light)
            .onExitCommand(perform:close)
    }
    private var currentFlight: some View {
        VStack(alignment:.leading,spacing:9) {
            HStack { Text(flights.title.uppercased()).font(.system(size:10,weight:.medium,design:.monospaced)); Spacer(); Circle().fill(palette.accent).frame(width:5,height:5) }.foregroundStyle(palette.accent)
            VStack(spacing:3) {
                HStack {
                    Text(flights.departure.id)
                    Spacer()
                    FlyingRouteIcon(active:flights.flying && tab == .flight).frame(width:34,height:27)
                    Spacer()
                    Text(flights.destination.id)
                }.font(.system(size:27,weight:.medium,design:.monospaced))
                HStack { Text(flights.departure.name); Spacer(); Text(flights.destination.name) }
                    .font(.system(size:11)).foregroundStyle(palette.muted)
            }
            Rectangle().fill(palette.ink.opacity(0.25)).frame(height:0.5)
            if mapEnabled && presentation.keepsMap {
            FlightMapSurface(origin:flights.departure,
                destination:flights.destination,
                elapsed:flights.elapsed,sampledAt:flights.now,duration:flights.ledger.cycle.map { max($0.workGoal,$0.workSeconds) },tint:palette.accent,
                moving:flights.flying && !flights.waiting && flights.phase != .awaitingActivity, active:tab == .flight && presentation.presented, time:flights.actionText ?? (flights.ledger.mode == .scheduled ? flights.countdown : flights.elapsedText),
                timeLabel:flights.resting ? "休息剩余" : flights.ledger.mode == .scheduled ? "专注剩余" : "本段已投入",palette:palette)
            } else { FlightDraftingRouteDiagram(origin:flights.departure.id,destination:flights.destination.id,palette:palette).frame(minHeight:172,maxHeight:.infinity) }
            HStack {
                Text(flights.resting ? "休息阶段 · 下一步继续工作" : flights.waiting ? "等待下一步" : "已到访 \(flights.visitedCityCount) 城")
                Spacer(minLength:0)
                if let action = flights.actionText { Button(action) { flights.advance() }.buttonStyle(.plain).foregroundStyle(palette.accent) }
            }.font(.system(size:10,design:.monospaced)).foregroundStyle(palette.muted)
            if let ticket = flights.ledger.tickets.last {
                Rectangle().fill(palette.accent.opacity(0.2)).frame(height:1)
                Text("上一趟已抵达 \(ticket.destination.name) · \(Int(ticket.duration/60)) 分钟")
                    .font(.system(size:10,design:.monospaced)).foregroundStyle(palette.muted)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
    }
    private var ticketHistory: some View {
        Group {
            if flights.ledger.tickets.isEmpty {
                VStack(spacing:12) {
                    Image(systemName:"ticket").font(.system(size:26)).foregroundStyle(palette.accent)
                    Text("第一张机票正在路上").font(.system(size:12,design:.monospaced))
                }.frame(maxWidth:.infinity,maxHeight:.infinity).padding(.vertical,24)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical,showsIndicators:false) {
                        FlightTicketRows(tickets:Array(flights.ledger.tickets.reversed().prefix(ticketLimit)),expandedID:expandedTicketID,
                            hasMore:ticketLimit < flights.ledger.tickets.count,
                            select:{ expandedTicketID = $0 },loadMore:{ ticketLimit += 10 }).equatable()
                            // Room for the cast shadow; the scroll view clips at its bounds.
                            .padding(.horizontal,6).padding(.top,4).padding(.bottom,10)
                    }.frame(maxWidth:.infinity,minHeight:290,maxHeight:.infinity)
                    .task(id:expandedTicketID) {
                        guard let id = expandedTicketID else { return }
                        // Let the fixed-hinge spring finish its height change;
                        // scrolling against the folded bounds clips the stub.
                        do { try await Task.sleep(nanoseconds:600_000_000) } catch { return }
                        guard expandedTicketID == id else { return }
                        withAnimation(.easeOut(duration:0.2)) { proxy.scrollTo(id,anchor:.bottom) }
                    }
                }
            }
        }
    }
    /// Two drawn states in one ruled box, like a title-block field.
    private var dayNightSwitch: some View {
        Button { withAnimation(.easeInOut(duration:0.2)) { night.toggle() } } label: {
            HStack(spacing:0) {
                ForEach([false,true],id:\.self) { isNight in
                    Image(systemName:isNight ? "moon" : "sun.max")
                        .font(.system(size:9,weight:.medium))
                        .foregroundStyle(night == isNight ? palette.onAccent : palette.muted)
                        .frame(width:22,height:16)
                        .background(night == isNight ? palette.accent : .clear)
                }
            }
            .overlay(Rectangle().stroke(palette.ink.opacity(0.35),lineWidth:0.5))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("日间与夜间模式").accessibilityValue(night ? "夜间" : "日间")
            .accessibilityLabel(night ? "切换到日间模式" : "切换到夜间模式")
    }
    private func headerTab(_ title:String,icon:String,count:Int? = nil,selected:Bool,action:@escaping ()->Void) -> some View {
        Button(action:action) {
            HStack(spacing:3) {
                Image(systemName:icon).font(.system(size:9.5,weight:.medium))
                Text(title).font(.system(size:10,weight:selected ? .semibold : .regular)).lineLimit(1)
                if let count { Text(String(count)).font(.system(size:9,design:.monospaced)).opacity(0.7) }
            }.foregroundStyle(selected ? palette.accent : palette.muted)
                .padding(.horizontal,6).frame(height:24)
                .background(selected ? palette.accent.opacity(0.09) : .clear,in:RoundedRectangle(cornerRadius:2))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title == "航程" ? "当前行程" : title == "机票" ? "机票历史" : "旅途纪念品")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

}
private struct FlightTicketRows:View,Equatable {
    let tickets:[FocusFlight]
    let expandedID:UUID?
    let hasMore:Bool
    let select:(UUID?)->Void
    let loadMore:()->Void
    static func == (a:Self,b:Self)->Bool { a.tickets == b.tickets && a.expandedID == b.expandedID && a.hasMore == b.hasMore }
    var body:some View {
        LazyVStack(spacing:10) {
            ForEach(tickets) { ticket in
                BoardingPassCard(ticket:ticket,expanded:Binding(get:{ expandedID == ticket.id },set:{ select($0 ? ticket.id : nil) }))
                    .id(ticket.id)
            }
            if hasMore {
                Button("加载更多",action:loadMore)
                    .font(.system(size:11)).buttonStyle(.plain)
                    .padding(.vertical,10).frame(maxWidth:.infinity)
                    .accessibilityHint("再显示十张机票")
            }
        }
    }
}

struct FlightPreferences: View {
    @ObservedObject private var flights = FlightStore.shared
    let palette: ThemePalette
    /// Expanded rows are flattened so a settings section can divide them.
    var expanded = false
    var body: some View {
        if expanded { Group { rows } }
        else { VStack(alignment:.leading,spacing:9) { rows }.frame(maxWidth:.infinity,alignment:.leading) }
    }
    @ViewBuilder private var rows: some View {
        HStack {
            label("起始城市",detail:"下一程从这里出发")
            Spacer()
            SettingsMenuPicker(title:"起始城市",selection:Binding(
                get:{ flights.ledger.startingCityID },
                set:{ flights.chooseCity($0) }
            )) {
                ForEach(FlightCity.all) { city in
                    Text(city.name + " · " + city.id).tag(city.id)
                }
            }
        }.frame(minHeight:expanded ? SettingsMetrics.rowHeight : nil)
        HStack(spacing:8) {
            label("航程模式",detail:flights.ledger.mode == .automatic ? "Mac 可用时自动累计，离开后结算" : "按设定的专注与休息时长交替")
            Spacer(minLength:4)
            HStack(spacing:2) {
                ForEach(FocusFlightMode.allCases,id:\.self) { mode in
                    Button { flights.setMode(mode) } label: {
                        Text(mode.title).font(.system(size:expanded ? 13 : 11,weight:flights.ledger.mode == mode ? .semibold : .regular))
                            .foregroundStyle(flights.ledger.mode == mode ? palette.ink : palette.muted)
                            .padding(.horizontal,8).frame(height:expanded ? 28 : 25)
                            .background(flights.ledger.mode == mode ? palette.cardStrong : .clear,in:RoundedRectangle(cornerRadius:6))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(flights.ledger.mode == mode ? .isSelected : [])
                }
            }.padding(2).background(palette.ink.opacity(0.06),in:RoundedRectangle(cornerRadius:8)).fixedSize()
        }.frame(minHeight:expanded ? SettingsMetrics.rowHeight : nil)

        if flights.ledger.mode == .scheduled {
            if expanded {
                minuteRow("专注时长",value:Binding(get:{ flights.ledger.configuredFocus },set:{ flights.setFocusMinutes($0) }),range:1...240)
                minuteRow("休息时长",value:Binding(get:{ flights.ledger.configuredBreak },set:{ flights.setBreakMinutes($0) }),range:1...60)
            } else {
                VStack(spacing:8) {
                    minuteRow("专注时长",value:Binding(get:{ flights.ledger.configuredFocus },set:{ flights.setFocusMinutes($0) }),range:1...240)
                    minuteRow("休息时长",value:Binding(get:{ flights.ledger.configuredBreak },set:{ flights.setBreakMinutes($0) }),range:1...60)
                }.padding(.leading,12).padding(.top,3)
                    .overlay(alignment:.leading) { Rectangle().fill(palette.ink.opacity(0.12)).frame(width:1).padding(.vertical,2) }
            }
        }

        if !expanded {
            Text(flights.ledger.mode == .automatic ? "自动记录专注，离开后结算。" : "定时专注与休息，点击时间继续。")
                .font(.system(size:10)).foregroundStyle(palette.muted)
                .fixedSize(horizontal:false,vertical:true).padding(.top,3)
        }
    }
    @ViewBuilder private func label(_ title:String,detail:String)->some View {
        if expanded {
            VStack(alignment:.leading,spacing:3) {
                Text(title).font(SettingsMetrics.body)
                Text(detail).font(SettingsMetrics.caption).foregroundStyle(palette.muted)
            }
        } else { Text(title).font(.system(size:12)) }
    }
    private func minuteRow(_ title:String,value:Binding<Int>,range:ClosedRange<Int>)->some View {
        HStack {
            Text(title).font(expanded ? SettingsMetrics.body : .system(size:10.5)).foregroundStyle(expanded ? palette.ink : palette.muted)
            Spacer(minLength:8)
            FlightMinuteInput(title:title,value:value,range:range,palette:palette,expanded:expanded)
        }.frame(minHeight:expanded ? SettingsMetrics.rowHeight : nil)
    }
}

struct FlightMinuteInput: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let palette: ThemePalette
    var expanded = false
    @State private var draft = ""
    @FocusState private var focused: Bool
    private func commit() {
        if let number = Int(draft), range.contains(number) { value = number }
        draft = String(value)
    }
    var body: some View {
        HStack(spacing:8) {
            TextField(title,text:$draft)
                .textFieldStyle(.plain).multilineTextAlignment(.trailing)
                .font(.system(size:expanded ? 13 : 11,weight:.regular,design:.monospaced))
                .foregroundStyle(palette.ink.opacity(0.8)).padding(.horizontal,8).frame(width:expanded ? 60 : 58,height:expanded ? 26 : 25)
                .background(expanded ? Color.white : palette.card,in:RoundedRectangle(cornerRadius:6))
                .overlay(RoundedRectangle(cornerRadius:6).stroke(focused ? palette.accent : palette.ink.opacity(0.16),lineWidth:focused ? 1 : 0.5))
                .focused($focused).onSubmit { commit(); focused = false }
                .onChange(of:focused) { if !$0 { commit() } }
                .onChange(of:value) { if !focused { draft = String($0) } }
                .onAppear { draft = String(value) }
                .accessibilityLabel(title + "分钟数").accessibilityHint("输入 \(range.lowerBound)–\(range.upperBound) 分钟，下一班生效")
            Text("分钟").font(.system(size:expanded ? 13 : 10)).foregroundStyle(palette.muted).frame(width:expanded ? 30 : nil,alignment:.trailing)
        }.fixedSize()
    }
}

struct FlightPlaneIcon: View {
    var active = true
    var tint:Color = .white.opacity(0.65)
    @StateObject private var visibility = WindowVisibilityState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body:some View {
        EfficientFlightIcon(active:active && visibility.visible && !reduceMotion,tint:tint)
            .frame(width:22,height:22)
            .background(WindowVisibilityReader(state:visibility)).accessibilityHidden(true)
    }
}
// MARK: - Boarding pass helpers

/// Fine, evenly spaced land dots sampled from Natural Earth's public-domain
/// 1:110m land polygons. Stored locally; drawing needs no network or map view.
struct WorldMapWatermark: View {
    private static let rows: [String] = [
        "",
        "....................................##########.#######.#########.##",
        "..................................#########...###################............###.##...........................###",
        ".........................#...........####....####################.............#..................................##",
        "...........................###..#.#######........###############...............................##..........###########..........##.##",
        "......................########..###..###...........############..............................##.....###..###################",
        "........#####..............####...##.########......###########....................###..............#####################################",
        "#.....#####################..##..#.##.##...###.....##########..................#########..#..#.#################################################",
        "#####.################################.....##.##...#######.....#.##...........########...#######################################################",
        "........############################..##....###.....####........##..........####################################################################",
        "......#############################......###.........##....................####..######################################################.#.####",
        "........###......##################......####.#............................#.###..################################################.#.#...#",
        ".........#.........##################.....######......................##....###..###############################################.......###",
        "....................####################.########....................#.#.......################################################........##",
        ".....................###################.#########...................#.##.########################################################.....#",
        ".....................#########################.#.#....................#..#########################################################",
        "........................######################...##....................#########################################################.#",
        ".......................#########################........................#############.#.####..##################################",
        ".......................#####################.........................##.###..#.#####....####.#################################...##",
        ".......................####################..........................####.....#.####.##..###..##############################",
        ".......................###################...........................###.........#.#########..##########################...#....#",
        "........................##################............................##..###.#..#..#########.###########################..#...##",
        "........................##################............................#######..........#################################.....#",
        "..........................##############.............................##########..#....###################################",
        "..........................###########.##.............................#######################.############################",
        "..........................#.######.....#...........................###################.#####.############################",
        ".............................#####.................................###################.######...########################",
        "............................#.###.................................#####################.########....###################",
        "..............................####..##...#........................#####################.########......#####..######.#",
        "...............................###..#.......#.....................#####################..######.......####....#####.#",
        ".................................####.............................######################..####........###.....######",
        "....................................###...........................#######################.##..........###.......####.....#",
        "......................................#.....#.....................########################.............#..........##......#",
        "......................................#...######...................##########################..........#.................#",
        ".........................................########..................#########################............#.......#........##",
        "..........................................#########..................###...#################.....................#.....#",
        ".........................................###########........................###############....................#.#...##",
        "........................................############........................##############......................##..####.#.#",
        "........................................##############......................#############........................#..###.#....#",
        "........................................#################....................###########.........................##...#.#.....####...#",
        "........................................##################...................###########........................................###.#.#",
        ".........................................##################...................##########.............................##.........##.#",
        ".........................................#################....................###########...........................................#",
        "..........................................###############.....................###########....................................##..#",
        "..........................................###############....................############..##.............................#####..##",
        "............................................#############....................###########..##.............................#######.##",
        "............................................#############.....................#########...##.............................##########",
        "............................................############......................#########...##..........................##############",
        "............................................##########........................#########...#...........................###############",
        "............................................#########..........................#######................................################",
        "............................................#########..........................######.................................################",
        "............................................########............................#####..................................###############",
        "............................................#######.............................####...................................###....#######",
        "............................................######..............................................................................#####",
        "...........................................#######...............................................................................###..........#",
        "...........................................#####..............................................................................................#",
        "...........................................####....................................................................................#.........#",
        "...........................................###..............................................................................................#",
        "..........................................####",
        "..........................................####",
        "..........................................###",
        "...........................................##",
        "",
        "",
        "",
    ]
    private static let dots: [CGPoint] = rows.enumerated().flatMap { row, cells in
        cells.enumerated().compactMap { column, cell in
            cell == "#" ? CGPoint(x: CGFloat(column) / 144, y: CGFloat(row) / 64) : nil
        }
    }
    private static let bitmap:CGImage = {
        let width = 552, height = 396
        let context = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.translateBy(x:0,y:CGFloat(height)); context.scaleBy(x:2,y:-2)
        let radius:CGFloat = 266 / 144 * 0.32
        for point in dots {
            context.addEllipse(in:CGRect(x:5+point.x*266-radius,y:5+point.y*188-radius,width:radius*2,height:radius*2))
        }
        context.setFillColor(CGColor(gray:0,alpha:0.085)); context.fillPath()
        return context.makeImage()!
    }()
    var body:some View {
        Image(decorative:Self.bitmap,scale:2).resizable().interpolation(.high)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Deterministic 1-D barcode synthesized from a seed string using Code-39-like bar widths.
struct TicketBarcode: View {
    let seed: String
    var body: some View {
        Canvas { context, size in
            // Derive a stable sequence of bar widths from the seed
            var bars: [CGFloat] = [2] // leading quiet bar
            for (i,c) in seed.unicodeScalars.enumerated().prefix(32) {
                let v = Int(c.value) &+ i*31
                bars.append(v%2==0 ? 1 : 2)   // narrow or wide bar
                bars.append(v%3==0 ? 2 : 1)   // narrow or wide space
            }
            bars.append(2) // trailing quiet bar
            let total = bars.reduce(0,+)
            let unit = size.width/max(1,total)
            var x: CGFloat = 0
            for (i,bar) in bars.enumerated() {
                let w = bar*unit
                if i%2==0 { // odd indices are spaces; even are bars
                    context.fill(Path(CGRect(x:x,y:0,width:max(0.5,w-0.4),height:size.height)),with:.foreground)
                }
                x += w
            }
        }
        .foregroundStyle(Color.black)
    }
}

struct AnimatedFlightRoute: View {
    let tint: Color
    var active = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(minimumInterval:1/12,paused:!active || reduceMotion)) { timeline in
            GeometryReader { geometry in
                let progress = reduceMotion ? 0.5 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:8)/8
                let width = max(1,geometry.size.width-16)
                let x = 8+width*progress
                let y = 30-60*progress*(1-progress)
                let slope: Double = (60 * progress - 30) / Double(width)
                ZStack(alignment:.topLeading) {
                    Path { p in p.move(to:CGPoint(x:8,y:30)); p.addQuadCurve(to:CGPoint(x:width+8,y:30),control:CGPoint(x:width/2+8,y:0)) }
                        .stroke(tint.opacity(0.5),style:StrokeStyle(lineWidth:1,dash:[3,4],dashPhase:reduceMotion ? 0 : -progress*24))
                    Image(systemName:"airplane").font(.system(size:13)).foregroundStyle(tint)
                        .rotationEffect(.radians(Darwin.atan(slope)))
                        .position(x:x,y:y)
                }
            }
        }.accessibilityLabel("动态飞行航线")
    }
}

struct BoardingPassCard: View {
    let ticket: FocusFlight
    @Binding var expanded: Bool
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    private let foldY: CGFloat = 112
    private let lowerHeight: CGFloat = 86
    var body: some View {
        ZStack(alignment:.top) {
            // The lower leaf keeps its full paper size throughout the turn.
            // Rotating 180 degrees around this fixed hinge folds it behind the top.
            VStack(spacing:0) {
                HStack(alignment:.top,spacing:0) {
                    boardingField("VIP 座位", value: ticket.vipSeat)
                    Spacer()
                    boardingField("距离", value: "\(ticket.kilometers) km", alignment:.trailing)
                }.padding(.horizontal,14)
                HStack(alignment:.top,spacing:0) {
                    boardingField("登机时间", value: ticket.startedAt.formatted(.dateTime.hour(.twoDigits(amPM:.omitted)).minute(.twoDigits)))
                    Spacer()
                    boardingField("日期", value: ticket.startedAt.formatted(.dateTime.year().month().day()), alignment:.trailing)
                }.padding(.horizontal,14).padding(.top,8)
                Spacer().frame(height:14)

            }
            .padding(.top,10)
            .frame(height:lowerHeight,alignment:.top)
            .background { paperSlice(offset:foldY) }
            .mask { FoldLineLowerShape().fill() }
            .modifier(ReversePaperFold(angle:reducedMotion ? 0 : (expanded ? 0 : -180)))
            .opacity(reducedMotion && !expanded ? 0 : 1)
            .offset(y:foldY)
            .zIndex(0)

            VStack(alignment:.leading,spacing:0) {
                // Header row
                HStack(alignment:.firstTextBaseline) {
                    Text("BOARDING PASS")
                        .font(.system(size:7.5,weight:.semibold,design:.monospaced))
                        .foregroundStyle(Color.black.opacity(0.35))
                    Spacer()
                    Text("已抵达")
                        .font(.system(size:7.5,weight:.medium,design:.monospaced))
                        .foregroundStyle(Color.black.opacity(0.35))
                }.padding(.horizontal,14).padding(.top,12).padding(.bottom,8)
                // Large IATA route
                HStack(alignment:.center,spacing:0) {
                    VStack(alignment:.leading,spacing:2) {
                        Text(ticket.origin.id)
                            .font(.system(size:32,weight:.bold,design:.monospaced))
                            .foregroundStyle(Color.black)
                        Text(ticket.origin.name)
                            .font(.system(size:10))
                            .foregroundStyle(Color.black.opacity(0.5))
                    }
                    Spacer()
                    VStack(spacing:2) {
                        Image(systemName:"airplane")
                            .font(.system(size:13,weight:.medium))
                            .foregroundStyle(Color.black.opacity(0.55))
                        Text(ticket.durationText)
                            .font(.system(size:9,design:.monospaced))
                            .foregroundStyle(Color.black.opacity(0.4))
                    }
                    Spacer()
                    VStack(alignment:.trailing,spacing:2) {
                        Text(ticket.destination.id)
                            .font(.system(size:32,weight:.bold,design:.monospaced))
                            .foregroundStyle(Color.black)
                        Text(ticket.destination.name)
                            .font(.system(size:10))
                            .foregroundStyle(Color.black.opacity(0.5))
                    }
                }.padding(.horizontal,14)

                Spacer(minLength:0)
                FoldPerforation().stroke(Color.black.opacity(0.18),style:StrokeStyle(lineWidth:0.6,dash:[2,3]))
                    .frame(height:1).padding(.horizontal,12)
            }
            .frame(height:foldY)
            .background { paperSlice(offset:0) }
            .mask { PunchedTicketShape().fill() }
            .zIndex(1)
        }
        // Paper lifted off the sheet: a tight contact edge plus a soft cast shadow,
        // both following the punched outline rather than a rectangle.
        .compositingGroup()
        .shadow(color:.black.opacity(0.16),radius:0.6,y:0.5)
        .shadow(color:.black.opacity(0.13),radius:5,y:3)
        // Only reserve visible paper; the lower leaf still rotates at its fixed
        // size, while the list closes the unused gap behind a folded ticket.
        .frame(height:expanded ? foldY+lowerHeight : foldY,alignment:.top)
        .zIndex(expanded ? 1 : 0)
        .contentShape(Rectangle())
        .onTapGesture(perform:toggle)
        .accessibilityElement(children:.combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(ticket.origin.id) 到 \(ticket.destination.id) 机票")
        .accessibilityValue(expanded ? "已展开" : "已折叠")
        .accessibilityAction { toggle() }
    }
    private func toggle() {
        withAnimation(reducedMotion ? .easeOut(duration:0.15) : .spring(response:0.55,dampingFraction:1)) {
            expanded.toggle()
        }
    }
    private func paperSlice(offset:CGFloat) -> some View {
        GeometryReader { geometry in
            WorldMapWatermark()
                .frame(width:geometry.size.width,height:foldY+lowerHeight)
                .background(Color.white)
                .offset(y:-offset)
        }.clipped()
    }
    private func boardingField(_ label: String, value: String, alignment: HorizontalAlignment = .leading) -> some View {
        VStack(alignment:alignment,spacing:2) {
            Text(label)
                .font(.system(size:8,weight:.regular))
                .foregroundStyle(Color.black.opacity(0.38))
            Text(value)
                .font(.system(size:12,weight:.semibold,design:.monospaced))
                .foregroundStyle(Color.black.opacity(0.82))
        }
    }
}

/// The back is plain paper: printed fields never show through in reverse.
struct ReversePaperFold: AnimatableModifier {
    var angle: Double
    var animatableData: Double { get { angle } set { angle = newValue } }
    func body(content:Content) -> some View {
        content
            .opacity(angle > -90 ? 1 : 0)
            .background(Color(white:0.94).opacity(angle > -90 ? 0 : 1))
            .mask { FoldLineLowerShape().fill() }
            .rotation3DEffect(.degrees(angle),axis:(x:1,y:0,z:0),anchor:.top,perspective:0.22)
    }
}

/// Completes the same two circular cutouts below the stationary fold line.
struct FoldLineLowerShape: Shape {
    func path(in rect:CGRect) -> Path {
        var path = Path()
        let r:CGFloat = 8
        path.move(to:CGPoint(x:rect.minX+r,y:rect.minY))
        path.addLine(to:CGPoint(x:rect.maxX-r,y:rect.minY))
        path.addArc(center:CGPoint(x:rect.maxX,y:rect.minY),radius:r,
                    startAngle:.degrees(180),endAngle:.degrees(90),clockwise:true)
        path.addLine(to:CGPoint(x:rect.maxX,y:rect.maxY))
        path.addLine(to:CGPoint(x:rect.minX,y:rect.maxY))
        path.addLine(to:CGPoint(x:rect.minX,y:rect.minY+r))
        path.addArc(center:CGPoint(x:rect.minX,y:rect.minY),radius:r,
                    startAngle:.degrees(90),endAngle:.degrees(0),clockwise:true)
        path.closeSubpath()
        return path
    }
}

struct FoldPerforation: Shape {
    func path(in rect:CGRect) -> Path {
        Path { $0.move(to:CGPoint(x:0,y:rect.midY)); $0.addLine(to:CGPoint(x:rect.maxX,y:rect.midY)) }
    }
}

/// Concave quarter-circle cutouts remove paper, revealing any background beneath it.
struct PunchedTicketShape: Shape {
    var roundedTop = true
    func path(in rect:CGRect) -> Path {
        let top:CGFloat = roundedTop ? 10 : 0, hole:CGFloat = 8
        var path = Path()
        path.move(to:CGPoint(x:rect.minX+top,y:rect.minY))
        path.addLine(to:CGPoint(x:rect.maxX-top,y:rect.minY))
        path.addQuadCurve(to:CGPoint(x:rect.maxX,y:rect.minY+top),control:CGPoint(x:rect.maxX,y:rect.minY))
        path.addLine(to:CGPoint(x:rect.maxX,y:rect.maxY-hole))
        path.addArc(center:CGPoint(x:rect.maxX,y:rect.maxY),radius:hole,
                    startAngle:.degrees(-90),endAngle:.degrees(-180),clockwise:true)
        path.addLine(to:CGPoint(x:rect.minX+hole,y:rect.maxY))
        path.addArc(center:CGPoint(x:rect.minX,y:rect.maxY),radius:hole,
                    startAngle:.degrees(0),endAngle:.degrees(-90),clockwise:true)
        path.addLine(to:CGPoint(x:rect.minX,y:rect.minY+top))
        path.addQuadCurve(to:CGPoint(x:rect.minX+top,y:rect.minY),control:CGPoint(x:rect.minX,y:rect.minY))
        path.closeSubpath()
        return path
    }
}

struct FlyingRouteIcon: View {
    let active: Bool
    @StateObject private var visibility = WindowVisibilityState()
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    var body: some View {
        TimelineView(.animation(minimumInterval:1/12,paused:!active || !visibility.visible || reducedMotion)) { timeline in
            let phase = active && !reducedMotion ? timeline.date.timeIntervalSinceReferenceDate : 0
            ZStack {
                ForEach(0..<3) { index in
                    Capsule().frame(width:5,height:1)
                        .offset(x:-12-Double(index)*3,y:Double(index-1)*4)
                        .opacity(active ? 0.2+0.35*(sin(phase*5-Double(index))+1)/2 : 0)
                }
                Image(systemName:"airplane").font(.system(size:17))
                    .offset(y:sin(phase*2.5)*1.4)
                    .rotationEffect(.degrees(sin(phase*1.8)*3))
            }
        }.background(WindowVisibilityReader(state:visibility)).accessibilityHidden(true)
    }
}
