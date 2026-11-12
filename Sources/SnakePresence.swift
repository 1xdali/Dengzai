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

    func title(for city: FlightCity) -> String {
        switch self {
        case .harbor:   return "\(city.name)帆影"
        case .mountain: return "\(city.name)雪峰"
        case .skyline:  return "\(city.name)天际"
        case .heritage: return "\(city.name)古城"
        case .tropical: return "\(city.name)椰湾"
        case .dome:     return "\(city.name)穹顶"
        case .nordic:   return "\(city.name)极光"
        case .bridge:   return "\(city.name)长桥"
        }
    }
}

struct FlightSouvenir: Equatable, Identifiable {
    let id:String
    let name:String
    let pixels:[String]
    static let featured: [String: (name: String, pixels: [String])] = [
        "DLC": ("大连小帆船", ["0001000","0011000","0111000","1111111","0111110"]),
        "PEK": ("北京城楼",   ["0001000","0011100","1111111","0101010","1111111"]),
        "CTU": ("成都熊猫",   ["1100011","1111111","1010101","1001001","0111110"]),
        "NRT": ("东京富士山", ["0001000","0011100","0010100","0111110","1111111"]),
        "PVG": ("上海明珠塔", ["0001000","0011100","0001000","0011100","0011100"])
    ]
    static let catalog:[FlightSouvenir] = FlightCity.all.map { city in
        if let special = featured[city.id] {
            return FlightSouvenir(id: city.id, name: special.name, pixels: special.pixels)
        }
        let motif = SouvenirMotif.motif(for: city)
        return FlightSouvenir(id: city.id, name: motif.title(for: city), pixels: motif.pixels)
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
