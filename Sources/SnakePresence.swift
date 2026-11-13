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
enum SouvenirKind: String, CaseIterable {
    case boat, gate, panda, mountain, tower, teacup, bowl, lantern, fan, scroll
    case bell, bridge, music, flower, leaf, palm, gem, windmill, pyramid, balloon
    case clock, cup, train, snow, shell, film, flame, aurora

    var pixels: [String] {
        switch self {
        case .boat:     return ["0001000","0011000","0111000","1111111","0111110"]
        case .gate:     return ["0001000","0011100","1111111","0101010","1111111"]
        case .panda:    return ["1100011","1111111","1010101","1001001","0111110"]
        case .mountain: return ["0001000","0011100","0010100","0111110","1111111"]
        case .tower:    return ["0001000","0011100","0001000","0011100","0011100"]
        case .teacup:   return ["0010100","0111110","0111111","0111110","0011100"]
        case .bowl:     return ["0101010","1111111","0111110","0011100","0000000"]
        case .lantern:  return ["0011100","0111110","0110110","0111110","0011100"]
        case .fan:      return ["0111110","1111111","0111110","0011100","0001000"]
        case .scroll:   return ["0111111","1111110","0111110","0111111","1111110"]
        case .bell:     return ["0001000","0011100","0111110","0111110","0001000"]
        case .bridge:   return ["0100010","1110111","0101010","1111111","0100010"]
        case .music:    return ["0001110","0001001","0001000","0111000","0111000"]
        case .flower:   return ["0101010","1110111","0101010","0001000","0011100"]
        case .leaf:     return ["0001000","0011100","0111110","0011100","0001000"]
        case .palm:     return ["0101010","1111111","0001000","0001000","0111110"]
        case .gem:      return ["0011100","0111110","1111111","0111110","0011100"]
        case .windmill: return ["1001001","0101010","0011100","0101010","1001001"]
        case .pyramid:  return ["0001000","0011100","0111110","1111111","0000000"]
        case .balloon:  return ["0011100","0111110","0111110","0011100","0001000"]
        case .clock:    return ["0011100","0101010","0101110","0100010","0011100"]
        case .cup:      return ["0111100","0111110","0111100","0011000","0111110"]
        case .train:    return ["0111110","1101011","1111111","1111111","0100010"]
        case .snow:     return ["1001001","0101010","1111111","0101010","1001001"]
        case .shell:    return ["0011100","0111110","1111111","0101010","0011100"]
        case .film:     return ["1111111","1011101","1111111","1011101","1111111"]
        case .flame:    return ["0001000","0011100","0011100","0001000","0011100"]
        case .aurora:   return ["0011100","0100010","0001000","0111110","1111111"]
        }
    }
}

struct FlightSouvenir: Equatable, Identifiable {
    let id:String
    let name:String
    let pixels:[String]

    static let entries: [String: (item: String, kind: SouvenirKind)] = [
        "DLC": ("小帆船",   .boat),
        "PVG": ("明珠塔",   .tower),
        "HGH": ("龙井茶",   .teacup),
        "NKG": ("云锦",     .scroll),
        "HFE": ("徽墨",     .scroll),
        "WUH": ("热干面",   .bowl),
        "TAO": ("贝雕",     .shell),
        "PEK": ("城楼",     .gate),
        "CAN": ("早茶笼",   .bowl),
        "SZX": ("灯塔",     .tower),
        "XMN": ("钢琴",     .music),
        "TPE": ("天灯",     .lantern),
        "ICN": ("韩屋扇",   .fan),
        "KIX": ("章鱼烧",   .bowl),
        "NRT": ("富士山",   .mountain),
        "CTU": ("熊猫",     .panda),
        "BKK": ("金佛塔",   .gate),
        "SIN": ("鱼尾狮",   .tower),
        "DEL": ("红堡",     .gate),
        "DXB": ("哈利法塔", .tower),
        "LHR": ("大本钟",   .clock),
        "SFO": ("金门桥",   .bridge),
        "SHE": ("大政殿",   .gate),
        "DDG": ("断桥",     .bridge),
        "JNZ": ("烧烤",     .flame),
        "YNT": ("剪纸",     .flower),
        "WEH": ("海草房",   .gate),
        "TSN": ("麻花",     .cup),
        "TNA": ("趵突泉",   .shell),
        "SJW": ("赵州桥",   .bridge),
        "CGQ": ("电车",     .train),
        "HRB": ("冰雕",     .snow),
        "HET": ("马头琴",   .music),
        "XIY": ("兵马俑",   .gate),
        "CGO": ("少林禅钟", .bell),
        "CKG": ("火锅",     .bowl),
        "KMG": ("山茶花",   .flower),
        "CSX": ("湘绣",     .fan),
        "NNG": ("绣球",     .flower),
        "HAK": ("椰雕",     .palm),
        "URC": ("冬不拉",   .music),
        "LXA": ("转经筒",   .lantern),
        "HKG": ("天星小轮", .boat),
        "PUS": ("海云贝",   .shell),
        "CJU": ("石头爷爷", .mountain),
        "FUK": ("豚骨拉面", .bowl),
        "HIJ": ("纸鹤",     .fan),
        "NGO": ("金鯱",     .boat),
        "CTS": ("雪灯",     .snow),
        "OKA": ("风狮爷",   .panda),
        "ULN": ("毡房",     .pyramid),
        "HAN": ("斗笠",     .pyramid),
        "SGN": ("滴漏咖啡", .cup),
        "KUL": ("双子塔",   .tower),
        "DPS": ("木雕",     .flower),
        "MNL": ("吉普尼",   .train),
        "CGK": ("蜡染",     .scroll),
        "PNH": ("莲花塔",   .tower),
        "KTM": ("唐卡",     .scroll),
        "BOM": ("印度门",   .gate),
        "CMB": ("锡兰茶",   .teacup),
        "MLE": ("珊瑚贝",   .shell),
        "DOH": ("珍珠贝",   .gem),
        "MCT": ("乳香炉",   .lantern),
        "IST": ("热气球",   .balloon),
        "ATH": ("神庙柱",   .gate),
        "FCO": ("斗兽场",   .bridge),
        "MXP": ("玫瑰窗",   .flower),
        "CDG": ("铁塔",     .tower),
        "AMS": ("风车",     .windmill),
        "FRA": ("苹果酒",   .cup),
        "MUC": ("碱水结",   .cup),
        "ZRH": ("怀表",     .clock),
        "VIE": ("音符",     .music),
        "PRG": ("天文钟",   .clock),
        "BCN": ("圣家堂",   .tower),
        "MAD": ("折扇",     .fan),
        "LIS": ("葡式蛋挞", .cup),
        "CPH": ("美人鱼",   .shell),
        "ARN": ("达拉木马", .panda),
        "HEL": ("桑拿勺",   .teacup),
        "OSL": ("维京船",   .boat),
        "KEF": ("极光",     .aurora),
        "DUB": ("三叶草",   .leaf),
        "CAI": ("金字塔",   .pyramid),
        "CMN": ("提灯",     .lantern),
        "NBO": ("金合欢",   .palm),
        "JNB": ("串珠",     .gem),
        "CPT": ("桌山",     .mountain),
        "SYD": ("歌剧院",   .boat),
        "MEL": ("手冲咖啡", .cup),
        "BNE": ("考拉",     .panda),
        "PER": ("黑天鹅",   .boat),
        "AKL": ("银蕨",     .leaf),
        "CHC": ("雪峰",     .mountain),
        "NAN": ("卡瓦碗",   .bowl),
        "HNL": ("尤克里里", .music),
        "LAX": ("电影胶片", .film),
        "SEA": ("太空针",   .tower),
        "YVR": ("枫叶",     .leaf),
        "YYZ": ("电视塔",   .tower),
        "JFK": ("自由火炬", .flame),
        "BOS": ("龙虾",     .shell),
        "ORD": ("云门",     .gem),
        "MEX": ("玉米饼",   .bowl),
        "CUN": ("玛雅阶梯", .pyramid),
        "LIM": ("羊驼",     .panda),
        "BOG": ("祖母绿",   .gem),
        "SCL": ("雪岭",     .mountain),
        "EZE": ("探戈",     .music),
        "GRU": ("桑巴鼓",   .bell),
        "GIG": ("面包山",   .mountain)
    ]

    static let catalog:[FlightSouvenir] = FlightCity.all.map { city in
        let entry = entries[city.id] ?? ("纪念章", .gem)
        return FlightSouvenir(id: city.id, name: "\(city.name) · \(entry.item)", pixels: entry.kind.pixels)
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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 10)], spacing: 10) {
                    ForEach(items) { item in
                        FlightSouvenirCard(souvenir: item, palette: palette)
                    }
                }.padding(.vertical, 4)
            }.scrollIndicators(.hidden)
        }
    }
}
