import SwiftUI

struct FlightControl: View {
    @ObservedObject private var flights = FlightStore.shared
    let open: () -> Void
    var body: some View {
        Button(action:open) {
            HStack(spacing:4) {
                FlightPlaneIcon(active:flights.flying).frame(width:22,height:22)
                Text(flights.elapsedText).font(.system(size:10,design:.monospaced))
            }.padding(.horizontal,4).frame(minHeight:28).contentShape(Rectangle())
        }.buttonStyle(ClockToolButtonStyle()).accessibilityLabel("专注航程").accessibilityValue(flights.title + " " + flights.elapsedText)
    }
}
struct FlightPanel: View {
    @ObservedObject var model: ClockModel
    @ObservedObject private var flights = FlightStore.shared
    let close: () -> Void
    @State private var history = false
    private var palette: ThemePalette { .glint(model.theme) }
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:8) {
                Text("专注航程").font(.system(size:13,weight:.semibold,design:.monospaced))
                Spacer(minLength:4)
                HStack(spacing:2) {
                    headerTab("航程",icon:"airplane",selected:!history) { history = false }
                    headerTab("机票",icon:"ticket",count:flights.ledger.tickets.count,selected:history) { history = true }
                }.padding(3).background(palette.ink.opacity(0.055),in:RoundedRectangle(cornerRadius:9))
                    .overlay(RoundedRectangle(cornerRadius:9).stroke(palette.ink.opacity(0.08),lineWidth:0.5))
            }
            ZStack(alignment:.top) {
                // Keep the map mounted at full size while the ticket tab is open:
                // collapsing it to zero height would tear down the MKMapView and
                // reload tiles when switching back, which reads as a flash.
                currentFlight.opacity(history ? 0 : 1)
                    .allowsHitTesting(!history).accessibilityHidden(history)
                if history { ticketHistory }
            }
            if let error = flights.storageError { Text(error).font(.system(size:10)).foregroundStyle(palette.danger) }
            Text("虚拟航线按约 750km/h 匹配邻近城市，非真实航班。")
                .font(.system(size:9,design:.monospaced)).foregroundStyle(palette.muted).fixedSize(horizontal:false,vertical:true)
        }.padding(12).frame(width:300).foregroundStyle(palette.ink).background(palette.paper)
            .overlay { if model.theme.isPhosphor { PhosphorScreenTexture().allowsHitTesting(false) } }
            .preferredColorScheme(.dark)
            .onExitCommand(perform:close)
    }
    private var currentFlight: some View {
        VStack(alignment:.leading,spacing:9) {
            HStack { Text(flights.title.uppercased()).font(.system(size:10,weight:.medium,design:.monospaced)); Spacer(); Circle().fill(palette.accent).frame(width:5,height:5) }.foregroundStyle(palette.accent)
            HStack {
                VStack(alignment:.leading,spacing:3) { Text(flights.departure.id); Text(flights.departure.name).font(.system(size:11)).foregroundStyle(palette.muted) }
                Spacer()
                Image(systemName:"airplane").font(.system(size:17))
                Spacer()
                VStack(alignment:.trailing,spacing:3) { Text(flights.destination.id); Text(flights.destination.name).font(.system(size:11)).foregroundStyle(palette.muted) }
            }.font(.system(size:27,weight:.medium,design:.monospaced))
            FlightMapSurface(origin:flights.departure,
                destination:flights.ledger.cycle.map { $0.origin.destination(seconds:$0.workGoal) } ?? flights.destination,
                elapsed:flights.elapsed,duration:flights.ledger.cycle?.workGoal,tint:palette.accent,
                moving:flights.flying && !flights.waiting, active:!history, time:flights.ledger.mode == .scheduled ? flights.countdown : flights.elapsedText,
                timeLabel:flights.resting ? "休息剩余" : flights.ledger.mode == .scheduled ? "专注剩余" : "本段已投入")
            if let ticket = flights.ledger.tickets.last {
                Rectangle().fill(palette.accent.opacity(0.2)).frame(height:1)
                Text("上一趟已抵达 \(ticket.destination.name) · \(Int(ticket.duration/60)) 分钟")
                    .font(.system(size:10,design:.monospaced)).foregroundStyle(palette.muted)
            }
        }
    }
    private var ticketHistory: some View {
        Group {
            if flights.ledger.tickets.isEmpty {
                VStack(spacing:12) {
                    Image(systemName:"ticket").font(.system(size:26)).foregroundStyle(palette.accent)
                    Text("第一张机票正在路上").font(.system(size:12,design:.monospaced))
                }.frame(maxWidth:.infinity).padding(.vertical,24)
            } else {
                ScrollView {
                    LazyVStack(spacing:12) {
                        ForEach(flights.ledger.tickets.reversed()) { ticket in
                            VStack(alignment:.leading,spacing:9) {
                                HStack { Text("BOARDING PASS"); Spacer(); Text("已抵达") }.font(.system(size:9,design:.monospaced)).foregroundStyle(palette.accent)
                                route(from:ticket.origin,to:ticket.destination)
                                Rectangle().fill(palette.accent.opacity(0.25)).frame(height:1)
                                HStack { Text(ticket.startedAt,format:.dateTime.month().day().hour().minute()); Spacer(); Text("\(Int(ticket.duration/60)) 分 · \(ticket.kilometers) km") }
                                    .font(.system(size:9,design:.monospaced)).foregroundStyle(palette.muted)
                                Text("DZ-" + ticket.id.uuidString.prefix(6)).font(.system(size:8,design:.monospaced)).foregroundStyle(palette.muted)
                            }.padding(12).background(palette.panel).overlay(Rectangle().stroke(palette.accent.opacity(0.25),lineWidth:0.5))
                        }
                    }
                }.frame(height:280)
            }
        }
    }
    private func route(from:FlightCity,to:FlightCity) -> some View {
        VStack(spacing:6) {
            HStack { Text(from.id); Spacer(); Image(systemName:"airplane").font(.system(size:15)); Spacer(); Text(to.id) }.font(.system(size:24,weight:.medium,design:.monospaced)).foregroundStyle(palette.ink)
            HStack { Text(from.name); Spacer(); Text(to.name) }.font(.system(size:11)).foregroundStyle(palette.muted)
            AnimatedFlightRoute(tint:palette.accent).frame(height:40)

        }
    }
    private func headerTab(_ title:String,icon:String,count:Int? = nil,selected:Bool,action:@escaping ()->Void) -> some View {
        Button(action:action) {
            HStack(spacing:4) {
                Image(systemName:icon).font(.system(size:10,weight:.medium))
                Text(title).font(.system(size:10,weight:selected ? .semibold : .regular))
                if let count { Text(String(count)).font(.system(size:9,design:.monospaced)).opacity(0.7) }
            }.foregroundStyle(selected ? palette.accent : palette.muted)
                .padding(.horizontal,7).frame(height:24)
                .background(selected ? palette.accent.opacity(0.13) : .clear,in:RoundedRectangle(cornerRadius:6))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title == "航程" ? "当前行程" : "机票历史")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

}
struct FlightPreferences: View {
    @ObservedObject private var flights = FlightStore.shared
    let palette: ThemePalette
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                Text("起始城市").font(.system(size:12))
                Spacer()
                Picker("起始城市",selection:Binding(get:{ flights.ledger.startingCityID },set:{ flights.chooseCity($0) })) {
                    ForEach(FlightCity.all) { city in Text(city.name + " · " + city.id).tag(city.id) }
                }.labelsHidden().fixedSize().frame(width:150,alignment:.trailing)
            }
            HStack(spacing:8) {
                Text("航程模式").font(.system(size:12))
                Spacer(minLength:4)
                HStack(spacing:2) {
                    ForEach(FocusFlightMode.allCases,id:\.self) { mode in
                        Button { flights.setMode(mode) } label: {
                            Text(mode.title)
                                .font(.system(size:11,weight:flights.ledger.mode == mode ? .semibold : .regular))
                                .foregroundStyle(flights.ledger.mode == mode ? palette.ink : palette.muted)
                                .padding(.horizontal,8).frame(height:25)
                                .background(flights.ledger.mode == mode ? palette.cardStrong : .clear,in:RoundedRectangle(cornerRadius:6))
                        }.buttonStyle(.plain).accessibilityAddTraits(flights.ledger.mode == mode ? .isSelected : [])
                    }
                }.padding(2).background(palette.ink.opacity(0.06),in:RoundedRectangle(cornerRadius:8)).fixedSize()
            }

            if flights.ledger.mode == .scheduled {
                VStack(spacing:8) {
                    HStack {
                        Text("专注时长").font(.system(size:10.5)).foregroundStyle(palette.muted)
                        Spacer(minLength:8)
                        FlightMinuteInput(title:"专注时长",value:Binding(get:{ flights.ledger.configuredFocus },set:{ flights.setFocusMinutes($0) }),range:1...240,palette:palette)
                    }
                    HStack {
                        Text("休息时长").font(.system(size:10.5)).foregroundStyle(palette.muted)
                        Spacer(minLength:8)
                        FlightMinuteInput(title:"休息时长",value:Binding(get:{ flights.ledger.configuredBreak },set:{ flights.setBreakMinutes($0) }),range:1...60,palette:palette)
                    }
                }.padding(.leading,12).padding(.top,3)
                    .overlay(alignment:.leading) { Rectangle().fill(palette.ink.opacity(0.12)).frame(width:1).padding(.vertical,2) }
            }

        }.frame(maxWidth:.infinity,alignment:.leading)
    }

}

struct FlightMinuteInput: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let palette: ThemePalette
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
                .font(.system(size:11,weight:.regular,design:.monospaced))
                .foregroundStyle(palette.ink.opacity(0.8)).padding(.horizontal,8).frame(width:58,height:25)
                .background(palette.card,in:RoundedRectangle(cornerRadius:6))
                .overlay(RoundedRectangle(cornerRadius:6).stroke(focused ? palette.accent : palette.ink.opacity(0.16),lineWidth:focused ? 1 : 0.5))
                .focused($focused).onSubmit { commit(); focused = false }
                .onChange(of:focused) { if !$0 { commit() } }
                .onChange(of:value) { if !focused { draft = String($0) } }
                .onAppear { draft = String(value) }
                .accessibilityLabel(title + "分钟数").help("输入 \(range.lowerBound)–\(range.upperBound) 分钟，下一班生效")
            Text("分钟").font(.system(size:10)).foregroundStyle(palette.muted)
        }.fixedSize()
    }
}

struct FlightPlaneIcon: View {
    var active = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(minimumInterval:1/30,paused:reduceMotion)) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:3.6)/3.6
            let exiting = min(1,max(0,(phase-0.16)/0.34))
            let entering = min(1,max(0,(phase-0.80)/0.20))
            let offset: Double = phase < 0.50 ? 34*exiting*exiting : phase < 0.80 ? 34 : -30*(1-entering)
            let opacity: Double = phase < 0.50 ? 1 : phase < 0.80 ? 0 : entering
            ZStack {
                if !reduceMotion {
                    Canvas { context,size in
                        let strength = phase < 0.16 ? 0 : phase < 0.5 ? exiting : phase < 0.8 ? 1 : 1-entering
                        for index in 0..<3 {
                            let shift = (phase*58+Double(index)*7).truncatingRemainder(dividingBy:40)-18
                            let length = [11.0,17.0,8.0][index]
                            var path = Path()
                            path.move(to:CGPoint(x:shift,y:6+Double(index)*5))
                            path.addLine(to:CGPoint(x:shift+length,y:6+Double(index)*5))
                            context.opacity = strength*(index == 1 ? 0.65 : 0.35)
                            context.stroke(path,with:.foreground,style:StrokeStyle(lineWidth:1,lineCap:.round))
                        }
                    }
                }
                Image(systemName:"airplane").font(.system(size:16,weight:.medium))
                    .offset(x:reduceMotion ? 0 : offset).opacity(reduceMotion ? 1 : opacity)
            }.frame(width:22,height:22).clipped()
        }.accessibilityHidden(true)
    }
}
struct AnimatedFlightRoute: View {
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(minimumInterval:1/24,paused:reduceMotion)) { timeline in
            GeometryReader { geometry in
                let progress = reduceMotion ? 0.5 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:8)/8
                let width = max(1,geometry.size.width-16)
                let x = 8+width*progress
                let y = 30-60*progress*(1-progress)
                ZStack(alignment:.topLeading) {
                    Path { p in p.move(to:CGPoint(x:8,y:30)); p.addQuadCurve(to:CGPoint(x:width+8,y:30),control:CGPoint(x:width/2+8,y:0)) }
                        .stroke(tint.opacity(0.5),style:StrokeStyle(lineWidth:1,dash:[3,4],dashPhase:reduceMotion ? 0 : -progress*24))
                    Image(systemName:"airplane").font(.system(size:13)).foregroundStyle(tint)
                        .rotationEffect(.radians(atan((60*progress-30)/width)))
                        .position(x:x,y:y)
                }
            }
        }.accessibilityLabel("动态飞行航线")
    }
}
