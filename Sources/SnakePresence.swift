import SwiftUI
import Combine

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
                    SouvenirEmblemView(cityID:souvenir.id).frame(width:182,height:130)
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
    var prepared:[FlightSouvenir]? = nil
    var body:some View {
        let items = prepared ?? FlightSouvenir.earned(tickets:tickets)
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
