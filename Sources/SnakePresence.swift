import Foundation
import Combine
import SwiftUI

enum SnakeMood: String { case roaming, peeking, settled, sleeping }
struct SnakePresence {
    private(set) var bundle: String?
    private(set) var changedAt: Date?
    mutating func sample(at now:Date,bundle:String?,idle:Double,available:Bool,resting:Bool) -> SnakeMood {
        if self.bundle != bundle { self.bundle = bundle; changedAt = now }
        if changedAt == nil { changedAt = now }
        if !available || idle >= 120 || resting { return .sleeping }
        let elapsed = now.timeIntervalSince(changedAt!)
        if elapsed < 4 { return .peeking }
        return elapsed >= 600 ? .settled : .roaming
    }
}
@MainActor final class SnakePresenceState: ObservableObject {
    static let shared = SnakePresenceState()
    @Published var mood = SnakeMood.roaming
}
enum SouvenirMotif: Int, CaseIterable {
    case harbor, mountain, skyline, heritage, tropical, dome, nordic, bridge

    static func motif(for city: FlightCity) -> SouvenirMotif {
        switch city.id {
        case "DLC", "TAO", "YNT", "WEH", "XMN", "HKG", "PUS", "SYD", "AKL", "PER", "BNE", "SEA", "YVR", "CUN", "GIG":
            return .harbor
        case "NRT", "CTS", "LXA", "URC", "KTM", "ZRH", "SCL", "BOG", "KMG", "CGQ", "HRB":
            return .mountain
        case "PVG", "SZX", "ICN", "KIX", "NGO", "SIN", "DXB", "DOH", "JFK", "ORD", "YYZ", "LAX", "GRU", "MEX":
            return .skyline
        case "PEK", "CTU", "HGH", "NKG", "XIY", "CSX", "TPE", "HAN", "ULN", "PRG", "VIE", "FCO", "ATH":
            return .heritage
        case "HAK", "OKA", "CJU", "BKK", "SGN", "KUL", "DPS", "MNL", "CGK", "PNH", "CMB", "MLE", "NAN", "HNL":
            return .tropical
        case "DEL", "BOM", "MCT", "IST", "CAI", "CMN", "NBO", "JNB", "CPT", "MAD", "BCN", "LIS", "MXP":
            return .dome
        case "KEF", "HEL", "ARN", "OSL", "CPH", "DUB", "LHR", "AMS", "FRA", "MUC", "BOS":
            return abs(city.latitude) >= 55 ? .nordic : .bridge
        default:
            let hash = city.id.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
            return SouvenirMotif.allCases[abs(hash) % SouvenirMotif.allCases.count]
        }
    }

    var pixels: [String] {
        switch self {
        case .harbor:   return ["0001000","0011000","0111000","1111111","0111110"]
        case .mountain: return ["0001000","0011100","0010100","0111110","1111111"]
        case .skyline:  return ["0001000","0011100","0101010","0111110","1111111"]
        case .heritage: return ["0001000","0011100","1111111","0101010","1111111"]
        case .tropical: return ["0101010","1111111","0001000","0001000","0111110"]
        case .dome:     return ["0001000","0011100","0111110","0101010","1111111"]
        case .nordic:   return ["0011100","0100010","0001000","0111110","1111111"]
        case .bridge:   return ["0100010","1110111","0101010","1111111","0100010"]
        }
    }
}

struct FlightSouvenir: Equatable, Identifiable {
    let id:String
    let name:String
    let pixels:[String]

    private enum Glyph {
        static let boat     = ["0001000","0011000","0111000","1111111","0111110"]
        static let gate     = ["0001000","0011100","1111111","0101010","1111111"]
        static let panda    = ["1100011","1111111","1010101","1001001","0111110"]
        static let mountain = ["0001000","0011100","0010100","0111110","1111111"]
        static let tower    = ["0001000","0011100","0001000","0011100","0011100"]
        static let teacup   = ["0010100","0111110","0111111","0111110","0011100"]
        static let bowl     = ["0101010","1111111","0111110","0011100","0000000"]
        static let lantern  = ["0011100","0111110","0110110","0111110","0011100"]
        static let fan      = ["0111110","1111111","0111110","0011100","0001000"]
        static let scroll   = ["0111111","1111110","0111110","0111111","1111110"]
        static let bell     = ["0001000","0011100","0111110","0111110","0001000"]
        static let bridge   = ["0100010","1110111","0101010","1111111","0100010"]
        static let music    = ["0001110","0001001","0001000","0111000","0111000"]
        static let flower   = ["0101010","1110111","0101010","0001000","0011100"]
        static let leaf     = ["0001000","0011100","0111110","0011100","0001000"]
        static let palm     = ["0101010","1111111","0001000","0001000","0111110"]
        static let gem      = ["0011100","0111110","1111111","0111110","0011100"]
        static let windmill = ["1001001","0101010","0011100","0101010","1001001"]
        static let pyramid  = ["0001000","0011100","0111110","1111111","0000000"]
        static let balloon  = ["0011100","0111110","0111110","0011100","0001000"]
        static let clock    = ["0011100","0101010","0101110","0100010","0011100"]
        static let cup      = ["0111100","0111110","0111100","0011000","0111110"]
        static let train    = ["0111110","1101011","1111111","1111111","0100010"]
        static let snow     = ["1001001","0101010","1111111","0101010","1001001"]
        static let shell    = ["0011100","0111110","1111111","0101010","0011100"]
        static let film     = ["1111111","1011101","1111111","1011101","1111111"]
        static let flame    = ["0001000","0011100","0011100","0001000","0011100"]
        static let aurora   = ["0011100","0100010","0001000","0111110","1111111"]
    }

    static let featured: [String: (name: String, pixels: [String])] = [
        "DLC": ("大连小帆船", Glyph.boat),
        "PVG": ("上海明珠塔", Glyph.tower),
        "HGH": ("杭州龙井茶", Glyph.teacup),
        "NKG": ("南京云锦",   Glyph.scroll),
        "HFE": ("合肥徽墨",   Glyph.scroll),
        "WUH": ("武汉热干面", Glyph.bowl),
        "TAO": ("青岛贝雕",   Glyph.shell),
        "PEK": ("北京城楼",   Glyph.gate),
        "CAN": ("广州早茶笼", Glyph.bowl),
        "SZX": ("深圳灯塔",   Glyph.tower),
        "XMN": ("厦门钢琴",   Glyph.music),
        "TPE": ("台北天灯",   Glyph.lantern),
        "ICN": ("首尔韩屋扇", Glyph.fan),
        "KIX": ("大阪章鱼烧", Glyph.bowl),
        "NRT": ("东京富士山", Glyph.mountain),
        "CTU": ("成都熊猫",   Glyph.panda),
        "BKK": ("曼谷金佛塔", Glyph.gate),
        "SIN": ("新加坡鱼尾狮", Glyph.tower),
        "DEL": ("新德里红堡", Glyph.gate),
        "DXB": ("迪拜哈利法塔", Glyph.tower),
        "LHR": ("伦敦大本钟", Glyph.clock),
        "SFO": ("旧金山金门桥", Glyph.bridge),
        "SHE": ("沈阳大政殿", Glyph.gate),
        "DDG": ("丹东断桥",   Glyph.bridge),
        "JNZ": ("锦州烧烤",   Glyph.flame),
        "YNT": ("烟台剪纸",   Glyph.flower),
        "WEH": ("威海海草房", Glyph.gate),
        "TSN": ("天津麻花",   Glyph.cup),
        "TNA": ("济南趵突泉", Glyph.shell),
        "SJW": ("石家庄赵州桥", Glyph.bridge),
        "CGQ": ("长春电车",   Glyph.train),
        "HRB": ("哈尔滨冰雕", Glyph.snow),
        "HET": ("呼和浩特马头琴", Glyph.music),
        "XIY": ("西安兵马俑", Glyph.gate),
        "CGO": ("郑州少林禅钟", Glyph.bell),
        "CKG": ("重庆火锅",   Glyph.bowl),
        "KMG": ("昆明山茶花", Glyph.flower),
        "CSX": ("长沙湘绣",   Glyph.fan),
        "NNG": ("南宁绣球",   Glyph.flower),
        "HAK": ("海口椰雕",   Glyph.palm),
        "URC": ("乌鲁木齐冬不拉", Glyph.music),
        "LXA": ("拉萨转经筒", Glyph.lantern),
        "HKG": ("香港天星小轮", Glyph.boat),
        "PUS": ("釜山海云贝", Glyph.shell),
        "CJU": ("济州石头爷爷", Glyph.mountain),
        "FUK": ("福冈豚骨拉面", Glyph.bowl),
        "HIJ": ("广岛纸鹤",   Glyph.fan),
        "NGO": ("名古屋金鯱", Glyph.boat),
        "CTS": ("札幌雪灯",   Glyph.snow),
        "OKA": ("冲绳风狮爷", Glyph.panda),
        "ULN": ("乌兰巴托毡房", Glyph.pyramid),
        "HAN": ("河内斗笠",   Glyph.pyramid),
        "SGN": ("胡志明滴漏咖啡", Glyph.cup),
        "KUL": ("吉隆坡双子塔", Glyph.tower),
        "DPS": ("巴厘岛木雕", Glyph.flower),
        "MNL": ("马尼拉吉普尼", Glyph.train),
        "CGK": ("雅加达蜡染", Glyph.scroll),
        "PNH": ("金边莲花塔", Glyph.tower),
        "KTM": ("加德满都唐卡", Glyph.scroll),
        "BOM": ("孟买印度门", Glyph.gate),
        "CMB": ("科伦坡锡兰茶", Glyph.teacup),
        "MLE": ("马累珊瑚贝", Glyph.shell),
        "DOH": ("多哈珍珠贝", Glyph.gem),
        "MCT": ("马斯喀特乳香炉", Glyph.lantern),
        "IST": ("伊斯坦布尔热气球", Glyph.balloon),
        "ATH": ("雅典神庙柱", Glyph.gate),
        "FCO": ("罗马斗兽场", Glyph.bridge),
        "MXP": ("米兰玫瑰窗", Glyph.flower),
        "CDG": ("巴黎铁塔",   Glyph.tower),
        "AMS": ("阿姆斯特丹风车", Glyph.windmill),
        "FRA": ("法兰克福苹果酒", Glyph.cup),
        "MUC": ("慕尼黑碱水结", Glyph.cup),
        "ZRH": ("苏黎世怀表", Glyph.clock),
        "VIE": ("维也纳音符", Glyph.music),
        "PRG": ("布拉格天文钟", Glyph.clock),
        "BCN": ("巴塞罗那圣家堂", Glyph.tower),
        "MAD": ("马德里折扇", Glyph.fan),
        "LIS": ("里斯本葡式蛋挞", Glyph.cup),
        "CPH": ("哥本哈根美人鱼", Glyph.shell),
        "ARN": ("斯德哥尔摩达拉木马", Glyph.panda),
        "HEL": ("赫尔辛基桑拿勺", Glyph.teacup),
        "OSL": ("奥斯陆维京船", Glyph.boat),
        "KEF": ("雷克雅未克极光", Glyph.aurora),
        "DUB": ("都柏林三叶草", Glyph.leaf),
        "CAI": ("开罗金字塔", Glyph.pyramid),
        "CMN": ("卡萨布兰卡提灯", Glyph.lantern),
        "NBO": ("内罗毕金合欢", Glyph.palm),
        "JNB": ("约翰内斯堡串珠", Glyph.gem),
        "CPT": ("开普敦桌山", Glyph.mountain),
        "SYD": ("悉尼歌剧院", Glyph.boat),
        "MEL": ("墨尔本手冲咖啡", Glyph.cup),
        "BNE": ("布里斯班考拉", Glyph.panda),
        "PER": ("珀斯黑天鹅", Glyph.boat),
        "AKL": ("奥克兰银蕨", Glyph.leaf),
        "CHC": ("基督城雪峰", Glyph.mountain),
        "NAN": ("楠迪卡瓦碗", Glyph.bowl),
        "HNL": ("檀香山尤克里里", Glyph.music),
        "LAX": ("洛杉矶电影胶片", Glyph.film),
        "SEA": ("西雅图太空针", Glyph.tower),
        "YVR": ("温哥华枫叶", Glyph.leaf),
        "YYZ": ("多伦多电视塔", Glyph.tower),
        "JFK": ("纽约自由火炬", Glyph.flame),
        "BOS": ("波士顿龙虾", Glyph.shell),
        "ORD": ("芝加哥云门", Glyph.gem),
        "MEX": ("墨西哥城玉米饼", Glyph.bowl),
        "CUN": ("坎昆玛雅阶梯", Glyph.pyramid),
        "LIM": ("利马安第斯羊驼", Glyph.panda),
        "BOG": ("波哥大祖母绿", Glyph.gem),
        "SCL": ("圣地亚哥雪岭", Glyph.mountain),
        "EZE": ("布宜诺斯艾利斯探戈", Glyph.music),
        "GRU": ("圣保罗桑巴鼓", Glyph.bell),
        "GIG": ("里约面包山", Glyph.mountain)
    ]
    static let catalog:[FlightSouvenir] = FlightCity.all.map { city in
        if let special = featured[city.id] {
            return FlightSouvenir(id: city.id, name: special.name, pixels: special.pixels)
        }
        let motif = SouvenirMotif.motif(for: city)
        return FlightSouvenir(id: city.id, name: "\(city.name)纪念章", pixels: motif.pixels)
    }
    static func souvenir(for cityID: String) -> FlightSouvenir? {
        catalogByID[cityID]
    }
    private static let catalogByID: [String: FlightSouvenir] = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
    static func earned(tickets:[FocusFlight]) -> [FlightSouvenir] {
        var first:[String:FocusFlight] = [:]
        func before(_ a:FocusFlight,_ b:FocusFlight)->Bool {
            a.endedAt == b.endedAt ? a.id.uuidString < b.id.uuidString : a.endedAt < b.endedAt
        }
        for ticket in tickets where ticket.duration >= FlightLedger.minimumTicketDuration && catalogByID[ticket.destination.id] != nil {
            if let old = first[ticket.destination.id], !before(ticket,old) { continue }
            first[ticket.destination.id] = ticket
        }
        return first.values.sorted(by:before).compactMap { catalogByID[$0.destination.id] }
    }
}
struct SouvenirPixels: View {
    let souvenir:FlightSouvenir
    var size = CGSize(width:14,height:10)
    var tint:Color = Color(hex:0x74DC8F)
    var body:some View {
            Canvas { context,size in
                let unit = min(size.width/7,size.height/5)
                for (y,row) in souvenir.pixels.enumerated() {
                    for (x,pixel) in row.enumerated() where pixel == "1" {
                        context.fill(Path(CGRect(x:(size.width-7*unit)/2+CGFloat(x)*unit,y:(size.height-5*unit)/2+CGFloat(y)*unit,width:unit,height:unit)),with:.color(tint))
                    }
                }
            }.frame(width:size.width,height:size.height)
    }
}

// Keep both faces in the same layout; switch visibility at the edge of the turn.
// Animatable opacity avoids exposing mirrored text halfway through a flip.
private struct SouvenirTurn: AnimatableModifier {
    var degrees: Double
    var animatableData: Double {
        get { degrees }
        set { degrees = newValue }
    }
    func body(content: Content) -> some View {
        content
            .opacity(abs(degrees) < 90 ? 1 : 0)
            .rotation3DEffect(.degrees(degrees), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
    }
}

struct FlightSouvenirCard: View {
    let souvenir: FlightSouvenir
    var palette: ThemePalette? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SouvenirFlipCard(souvenir: souvenir, reduceMotion: reduceMotion, palette: palette)
    }
}

struct SouvenirFlipCard: View {
    let souvenir: FlightSouvenir
    let reduceMotion: Bool
    var palette: ThemePalette? = nil
    @State private var isBack = false

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.42)) {
                isBack.toggle()
            }
        } label: {
            ZStack {
                front
                    .modifier(SouvenirTurn(degrees: reduceMotion ? 0 : (isBack ? 180 : 0)))
                    .opacity(reduceMotion && isBack ? 0 : 1)
                back
                    .modifier(SouvenirTurn(degrees: reduceMotion ? 0 : (isBack ? 0 : -180)))
                    .opacity(reduceMotion && !isBack ? 0 : 1)
            }
            .frame(maxWidth: .infinity).frame(height: 202)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(souvenir.name)
        .accessibilityValue(isBack ? "背面，城市像素画" : "正面，像素纪念品")
        .accessibilityHint(isBack ? "点击返回像素纪念品" : "点击翻面查看城市像素画")
    }

    private var front: some View { face(scene: false) }
    private var back: some View { face(scene: true) }

    private func face(scene: Bool) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Color(hex: 0xb5c9a1)
                if scene {
                    SouvenirSceneView(cityID: souvenir.id)
                } else {
                    SouvenirPixels(souvenir: souvenir, size: CGSize(width: 182, height: 130), tint: Color(hex: 0x365340))
                }
            }
            .frame(maxWidth: .infinity).frame(height: 162)
            .clipped()
            Text(souvenir.name)
                .font(.system(size: 12, weight: .medium)).lineLimit(1)
                .foregroundStyle(palette?.ink ?? Color.primary)
                .frame(height: 18)
        }
        .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background((palette?.card ?? HissoryChrome.line.opacity(0.35)), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke((palette?.ink ?? HissoryChrome.line).opacity(0.14), lineWidth: 0.5))
        .multilineTextAlignment(.center)
    }
}

struct FlightSouvenirCollection:View {
    let tickets:[FocusFlight]
    var palette: ThemePalette? = nil
    var body:some View {
        let items = FlightSouvenir.earned(tickets:tickets)
        if items.isEmpty {
            VStack(spacing:12) {
                Image(systemName:"ticket").font(.system(size:26)).foregroundStyle(palette?.accent ?? HissoryChrome.ink)
                Text("还没有旅途纪念").font(.system(size:12,weight:.medium,design:.monospaced))
                    .foregroundStyle(palette?.ink ?? HissoryChrome.ink)
                Text("每次专注满 25 分钟出票后，\n抵达的城市会留下像素纪念品。")
                    .font(.system(size:10.5)).multilineTextAlignment(.center)
                    .foregroundStyle(palette?.muted ?? HissoryChrome.secondary)
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(items) { item in
                        FlightSouvenirCard(souvenir: item, palette: palette)
                    }
                }.padding(.vertical, 4)
            }.scrollIndicators(.hidden)
        }
    }
}
