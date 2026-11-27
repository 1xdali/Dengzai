import SwiftUI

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
    @ObservedObject private var languageStore = AppLanguageStore.shared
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
        .accessibilityLabel(souvenir.localizedName)
        .accessibilityValue(isBack ? L("背面，城市像素画") : L("正面，像素纪念品"))
        .accessibilityHint(isBack ? L("点击返回像素纪念品") : L("点击翻面查看城市像素画"))
    }

    private var front: some View { face(scene: false) }
    private var back: some View { face(scene: true) }

    private var ink: Color { palette?.ink ?? Color.primary }
    private var dark: Bool { palette?.isDark ?? false }
    /// Emblem tones follow the sheet: graphite on paper by day, chalk on board at night.
    private var tones: (UInt32, UInt32, UInt32) { dark ? (0xF0F4EF, 0xB5BDB6, 0x5E6761) : (0x303530, 0x6A716B, 0xC4C9C2) }

    private func face(scene: Bool) -> some View {
        VStack(spacing: 6) {
            GeometryReader { geometry in
                let size = geometry.size
                // Whole-pixel scale; the drawing sits on the sheet, not on a tinted plate.
                let unit = scene ? max(1, floor(min(size.width / 72, size.height / 54)))
                                 : max(1, floor(min((size.width - 48) / 40, (size.height - 44) / 32)))
                let art = CGSize(width: (scene ? 72 : 40) * unit, height: (scene ? 54 : 32) * unit)
                let rect = CGRect(x: ((size.width - art.width) / 2).rounded(), y: scene ? ((size.height - art.height) / 2).rounded() : ((size.height - art.height) / 2 + 6).rounded(), width: art.width, height: art.height)
                ZStack(alignment: .topLeading) {
                    SouvenirDraftingGrid(ink: ink)
                    Group {
                        if scene, let image = SouvenirRasterCache.scene(souvenir.id) {
                            Image(decorative: image, scale: 1).resizable().interpolation(.none)
                        } else if !scene, let image = SouvenirRasterCache.emblem(souvenir.id, tones: tones) {
                            Image(decorative: image, scale: 1).resizable().interpolation(.none)
                        }
                    }
                    .frame(width: rect.width, height: rect.height)
                    .overlay { if scene { Rectangle().stroke(ink.opacity(0.55), lineWidth: 0.5) } }
                    .offset(x: rect.minX, y: rect.minY)
                    SouvenirDimensions(rect: rect, scene: scene, ink: ink)
                    Text(scene ? "VIEW · " + souvenir.id : "DETAIL · " + souvenir.id)
                        .font(.system(size: 7.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(ink.opacity(0.55))
                        .padding(.leading, 6).padding(.top, 5)
                        .opacity(scene ? 0 : 1)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 162)
            .clipped()
            .overlay(Rectangle().stroke(ink.opacity(0.22), lineWidth: 0.5))
            Text(souvenir.localizedName)
                .font(.system(size: 12, weight: .medium)).lineLimit(1)
                .foregroundStyle(ink)
                .frame(height: 18)
        }
        .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background((palette?.paper ?? Color(hex:0x6EFF96).opacity(0.07)), in: RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(ink.opacity(0.28), lineWidth: 0.5))
        .multilineTextAlignment(.center)
    }
}

/// Fine drawing-sheet grid behind both faces.
private struct SouvenirDraftingGrid: View {
    let ink: Color
    var body: some View {
        Canvas { context, size in
            var grid = Path()
            for x in stride(from: CGFloat(8), to: size.width, by: 8) { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)) }
            for y in stride(from: CGFloat(8), to: size.height, by: 8) { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y)) }
            context.stroke(grid, with: .color(ink.opacity(0.05)), lineWidth: 0.5)
        }.allowsHitTesting(false)
    }
}

/// Dimension and extension lines that describe the drawing itself (its pixel
/// size), never invented measurements of the object.
private struct SouvenirDimensions: View {
    let rect: CGRect
    let scene: Bool
    let ink: Color
    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { p in
                if scene {
                    // Extension lines running out from each corner of the plate.
                    for y in [rect.minY, rect.maxY] {
                        p.move(to: CGPoint(x: rect.minX - 10, y: y)); p.addLine(to: CGPoint(x: rect.minX - 2, y: y))
                        p.move(to: CGPoint(x: rect.maxX + 2, y: y)); p.addLine(to: CGPoint(x: rect.maxX + 10, y: y))
                    }
                } else {
                    let top = rect.minY - 8, left = rect.minX - 10
                    for x in [rect.minX, rect.maxX] { p.move(to: CGPoint(x: x, y: rect.minY - 2)); p.addLine(to: CGPoint(x: x, y: top - 3)) }
                    p.move(to: CGPoint(x: rect.minX, y: top)); p.addLine(to: CGPoint(x: rect.maxX, y: top))
                    for y in [rect.minY, rect.maxY] { p.move(to: CGPoint(x: rect.minX - 2, y: y)); p.addLine(to: CGPoint(x: left - 3, y: y)) }
                    p.move(to: CGPoint(x: left, y: rect.minY)); p.addLine(to: CGPoint(x: left, y: rect.maxY))
                    // Arrowheads.
                    for (a, d) in [(CGPoint(x: rect.minX, y: top), CGFloat(1)), (CGPoint(x: rect.maxX, y: top), -1)] {
                        p.move(to: CGPoint(x: a.x + 4 * d, y: a.y - 1.6)); p.addLine(to: a); p.addLine(to: CGPoint(x: a.x + 4 * d, y: a.y + 1.6))
                    }
                    for (a, d) in [(CGPoint(x: left, y: rect.minY), CGFloat(1)), (CGPoint(x: left, y: rect.maxY), -1)] {
                        p.move(to: CGPoint(x: a.x - 1.6, y: a.y + 4 * d)); p.addLine(to: a); p.addLine(to: CGPoint(x: a.x + 1.6, y: a.y + 4 * d))
                    }
                }
            }.stroke(ink.opacity(0.45), lineWidth: 0.5)
            if !scene {
                Text("40").font(.system(size: 7, design: .monospaced)).foregroundStyle(ink.opacity(0.6))
                    .padding(.horizontal, 2).background(Color.clear)
                    .position(x: rect.midX, y: rect.minY - 13)
                Text("32").font(.system(size: 7, design: .monospaced)).foregroundStyle(ink.opacity(0.6))
                    .rotationEffect(.degrees(-90))
                    .position(x: rect.minX - 16, y: rect.midY)
            }
        }.allowsHitTesting(false)
    }
}

struct FlightSouvenirCollection:View {
    let tickets:[FocusFlight]
    var palette: ThemePalette? = nil
    var prepared:[FlightSouvenir]? = nil
    @ObservedObject private var languageStore = AppLanguageStore.shared
    var body:some View {
        let items = prepared ?? FlightSouvenir.earned(tickets:tickets)
        if items.isEmpty {
            VStack(spacing:12) {
                Image(systemName:"ticket").font(.system(size:26)).foregroundStyle(palette?.accent ?? Color(hex:0xA6FFBC))
                Text(L("还没有旅途纪念")).font(.system(size:12,weight:.medium,design:.monospaced))
                    .foregroundStyle(palette?.ink ?? Color(hex:0xA6FFBC))
                Text(L("每次专注满 25 分钟出票后，\n抵达的城市会留下像素纪念品。"))
                    .font(.system(size:10.5)).multilineTextAlignment(.center)
                    .foregroundStyle(palette?.muted ?? Color(hex:0x74DC8F))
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
