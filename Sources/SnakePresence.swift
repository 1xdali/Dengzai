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
struct FlightSouvenir: Equatable, Identifiable {
    let id:String
    let name:String
    let pixels:[String]
    static let catalog:[FlightSouvenir] = [
        .init(id:"DLC",name:"大连小帆船",pixels:["0001000","0011000","0111000","1111111","0111110"]),
        .init(id:"PEK",name:"北京城楼",pixels:["0001000","0011100","1111111","0101010","1111111"]),
        .init(id:"CTU",name:"成都熊猫",pixels:["1100011","1111111","1010101","1001001","0111110"]),
        .init(id:"NRT",name:"东京富士山",pixels:["0001000","0011100","0010100","0111110","1111111"]),
        .init(id:"PVG",name:"上海明珠塔",pixels:["0001000","0011100","0001000","0011100","0011100"])
    ]
    static func earned(tickets:[FocusFlight]) -> [FlightSouvenir] {
        // Bound sorting to the five supported cities, even for a long archive.
        var first:[String:FocusFlight] = [:]
        func before(_ a:FocusFlight,_ b:FocusFlight)->Bool {
            a.endedAt == b.endedAt ? a.id.uuidString < b.id.uuidString : a.endedAt < b.endedAt
        }
        for ticket in tickets where ticket.duration >= FlightLedger.minimumTicketDuration && catalog.contains(where: { $0.id == ticket.destination.id }) {
            if let old = first[ticket.destination.id], !before(ticket,old) { continue }
            first[ticket.destination.id] = ticket
        }
        return first.values.sorted(by:before).compactMap { ticket in catalog.first { $0.id == ticket.destination.id } }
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SouvenirFlipCard(souvenir: souvenir, reduceMotion: reduceMotion)
    }
}

struct SouvenirFlipCard: View {
    let souvenir: FlightSouvenir
    let reduceMotion: Bool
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
                .frame(height: 18)
        }
        .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HissoryChrome.line.opacity(0.35), in: RoundedRectangle(cornerRadius: 9))
        .multilineTextAlignment(.center)
    }
}

struct FlightSouvenirCollection:View {
    let tickets:[FocusFlight]
    var body:some View {
        let items = FlightSouvenir.earned(tickets:tickets)
        if items.isEmpty {
            VStack(spacing:14) {
                Image(systemName:"ticket").font(.system(size:28))
                Text("还没有旅途纪念").font(.system(size:13,weight:.medium))
                Text("完成航程后，五座城市的机票\n会留下像素藏品。")
                    .font(.system(size:11)).multilineTextAlignment(.center).foregroundStyle(HissoryChrome.secondary)
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(items) { item in
                        FlightSouvenirCard(souvenir: item)
                    }
                }.padding(10)
            }.scrollIndicators(.hidden)
        }
    }
}
