import SwiftUI

struct FlightControl: View {
    @ObservedObject private var flights = FlightStore.shared
    let open: () -> Void
    var body: some View {
        Button(action:open) {
            HStack(spacing:4) {
                Image(systemName: flights.ledger.active == nil ? "airplane.arrival" : "airplane").font(.system(size:17,weight:.medium))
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
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Image(systemName:"airplane").foregroundStyle(palette.accent)
                Text("专注航程").font(.system(size:13,weight:.semibold,design:.monospaced))
                Spacer()
                Button(action:close) { Image(systemName:"xmark").frame(width:20,height:20) }.buttonStyle(.plain).accessibilityLabel("关闭专注航程").keyboardShortcut(.cancelAction)
            }
            HStack(spacing:0) {
                tab("当前行程",selected:!history) { history = false }
                tab("机票 · \(flights.ledger.tickets.count)",selected:history) { history = true }
            }
            if history { ticketHistory } else { currentFlight }
            if let error = flights.storageError { Text(error).font(.system(size:10)).foregroundStyle(palette.danger) }
            Text("自动记录 · 无操作或锁屏离开 5 分钟后落地\n短暂离开后返回继续同一趟；等待落地的时间不计入机票。")
                .font(.system(size:9,design:.monospaced)).foregroundStyle(palette.muted).fixedSize(horizontal:false,vertical:true)
        }.padding(16).frame(width:300).foregroundStyle(palette.ink).background(palette.paper)
            .overlay { if model.theme.isPhosphor { PhosphorScreenTexture().allowsHitTesting(false) } }
            .preferredColorScheme(.dark)
    }
    private var currentFlight: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack { Text(flights.title.uppercased()).font(.system(size:10,weight:.medium,design:.monospaced)); Spacer(); Circle().fill(palette.accent).frame(width:5,height:5) }.foregroundStyle(palette.accent)
            route(from:flights.departure,to:flights.destination)
            HStack(alignment:.firstTextBaseline) {
                Text(flights.elapsedText).font(.system(size:32,weight:.medium,design:.monospaced)).foregroundStyle(palette.accent)
                Spacer()
                Text(flights.ledger.active == nil ? "等待下一次出发" : flights.waiting ? "短暂停留中" : "本段已投入").font(.system(size:10)).foregroundStyle(palette.muted)
            }
            Text("目的地随本次时长匹配，落地时确定。\n虚拟航线按约 750 km/h 匹配邻近城市，非真实航班。")
                .font(.system(size:9)).foregroundStyle(palette.muted).fixedSize(horizontal:false,vertical:true)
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
                    Text("离开后自动结算，无需手动结束。\n短途也会留下自己的机票。")
                        .font(.system(size:10)).foregroundStyle(palette.muted).multilineTextAlignment(.center)
                }.frame(maxWidth:.infinity).padding(.vertical,24)
            } else {
                ScrollView {
                    LazyVStack(spacing:12) {
                        ForEach(flights.ledger.tickets.reversed()) { ticket in
                            VStack(alignment:.leading,spacing:10) {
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
            GeometryReader { g in
                Path { p in p.move(to:CGPoint(x:2,y:24)); p.addQuadCurve(to:CGPoint(x:g.size.width-2,y:24),control:CGPoint(x:g.size.width/2,y:-12)) }
                    .stroke(palette.accent.opacity(0.55),style:StrokeStyle(lineWidth:1,dash:[3,4]))
            }.frame(height:29)
        }
    }
    private func tab(_ text:String,selected:Bool,action:@escaping ()->Void) -> some View {
        Button(action:action) { Text(text).font(.system(size:11,design:.monospaced)).frame(maxWidth:.infinity).padding(.vertical,7).foregroundStyle(selected ? palette.onAccent : palette.muted).background(selected ? palette.accent : palette.panel) }.buttonStyle(.plain)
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
                }.labelsHidden().frame(width:150)
            }
            Text("首次默认上海。修改后用于下一趟出发；之后从上一站接着飞，已有机票保留。")
                .font(.system(size:10)).foregroundStyle(palette.muted)
            Text("离开 5 分钟自动落地，实际结束时间回溯至离开时刻。短暂离开不拆分行程。")
                .font(.system(size:10)).foregroundStyle(palette.muted)
        }
    }
}
