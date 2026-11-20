import SwiftUI

struct SettingsSidebarArtwork:View {
    let page:PreferencesPage
    private let tile = RoundedRectangle(cornerRadius:7,style:.continuous)

    var body:some View {
        ZStack {
            tile.fill(gradient(surface))
            artwork
        }
        .frame(width:28,height:28)
        .clipShape(tile)
        .overlay(tile.strokeBorder(LinearGradient(colors:[.white.opacity(0.66),.black.opacity(0.16)],startPoint:.top,endPoint:.bottom),lineWidth:0.65))
        .shadow(color:.black.opacity(0.16),radius:1,y:0.8)
        .scaleEffect(SettingsMetrics.sidebarIcon/28)
        .frame(width:SettingsMetrics.sidebarIcon,height:SettingsMetrics.sidebarIcon)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var artwork:some View {
        switch page {
        case .general, .about:
            VStack(spacing:3) {
                slider(at:3,color:0x6082A1)
                slider(at:-4,color:0x6A8DA8)
                slider(at:2,color:0x6082A1)
            }
        case .creation:
            ZStack(alignment:.topLeading) {
                RoundedRectangle(cornerRadius:2.5).fill(gradient([0xFFFFFF,0xFFF2D8])).frame(width:15,height:19)
                    .shadow(color:Color(hex:0x9A5421).opacity(0.35),radius:1,y:1)
                VStack(alignment:.leading,spacing:2.3) {
                    line(7,0xC48550); line(8,0xD8BA95); line(5,0xD8BA95)
                }.padding(.leading,3).padding(.top,5)
                symbol("pencil",size:12.5,colors:[0x80503D,0x663821]).offset(x:8,y:7)
            }.offset(x:-1,y:-1)
        case .companion:
            RoundedRectangle(cornerRadius:3.2).fill(gradient([0xF4F0FF,0xBFC9FF])).frame(width:20,height:15)
                .overlay(alignment:.top) {
                    RoundedRectangle(cornerRadius:2.5).fill(Color(hex:0x30365C)).frame(width:12,height:7).padding(.top,-2)
                        .overlay { HStack(spacing:2.5) { Circle().frame(width:1.5); line(3,0xFFFFFF) }.foregroundStyle(Color(hex:0x9AE9F0)) }
                }
                .overlay(alignment:.bottom) { line(7,0x6267AE).padding(.bottom,2.5) }
                .shadow(color:Color(hex:0x373674).opacity(0.5),radius:1,y:1)
        case .clock:
            RoundedRectangle(cornerRadius:3.5).fill(gradient([0xFAFEFF,0x99BCCB])).frame(width:21,height:14)
                .overlay(alignment:.top) {
                    RoundedRectangle(cornerRadius:1.8).fill(gradient([0x304751,0x172C34])).frame(width:17,height:8)
                        .overlay { Text("12:30").font(.system(size:5,weight:.semibold,design:.monospaced)).fixedSize().foregroundStyle(Color(hex:0xD6FBFF)) }
                        .padding(.top,2)
                }
                .overlay(alignment:.bottomLeading) { line(5,0x5F8597).padding(.leading,3).padding(.bottom,2) }
                .shadow(color:Color(hex:0x213D50).opacity(0.45),radius:1,y:1)
        case .exchange:
            coin("$",diameter:13,colors:[0xFFFAE0,0xF5BE4C]).offset(x:-3.5,y:-3)
            coin("¥",diameter:13,colors:[0xFFF2CC,0xFFCB6C]).offset(x:3.5,y:3)
        case .flight:
            Path { path in
                path.move(to:CGPoint(x:4,y:22))
                path.addQuadCurve(to:CGPoint(x:23,y:17),control:CGPoint(x:14,y:23))
            }.stroke(.white.opacity(0.48),style:StrokeStyle(lineWidth:0.8,lineCap:.round,dash:[1.6,2.2]))
            symbol("airplane",size:17,colors:[0xFFFFFF,0xC7EBFF]).rotationEffect(.degrees(-29)).offset(x:0.5,y:-1)
        case .hissory:
            Path { path in
                path.move(to:CGPoint(x:7,y:20))
                path.addQuadCurve(to:CGPoint(x:17,y:20),control:CGPoint(x:12,y:23))
                path.addCurve(to:CGPoint(x:13,y:13),control1:CGPoint(x:21,y:17),control2:CGPoint(x:17,y:14))
                path.addCurve(to:CGPoint(x:19,y:8),control1:CGPoint(x:8,y:11),control2:CGPoint(x:12,y:6))
            }.stroke(gradient([0xF7FFD6,0xBAF69B]),style:StrokeStyle(lineWidth:4.5,lineCap:.round))
                .shadow(color:Color(hex:0x1A5B4B).opacity(0.55),radius:0.7,y:1)
            Circle().fill(Color(hex:0x22614B)).frame(width:1.3,height:1.3).offset(x:5.1,y:-6.5)
        case .dispatch:
            HStack(spacing:1.5) {
                Capsule().fill(gradient([0xFFFFFF,0xE7D7FF])).frame(width:11,height:6)
                    .overlay(alignment:.leading) { line(4,0x8A63CE).padding(.leading,2) }
                Circle().fill(gradient([0xFFFFFF,0xE7D7FF])).frame(width:7.5,height:7.5)
                    .overlay { Image(systemName:"arrow.up").font(.system(size:4.5,weight:.black)).foregroundStyle(Color(hex:0x6945B8)) }
            }.shadow(color:Color(hex:0x49258F).opacity(0.5),radius:1,y:1)
        case .answerBook:
            symbol("book.closed.fill",size:16,colors:[0xFFF2CA,0xD8AD69])
        case .waterDrop:
            WaterDropEmblem(size: 17)
        case .plugins:
            symbol("puzzlepiece.extension.fill",size:17,colors:[0xFFFFFF,0xFFDCEB])
        }
    }

    private var surface:[UInt] {
        switch page {
        case .general, .about:return [0xF6FAFD,0xD2DEE8]
        case .creation:return [0xFAD291,0xDA934E]
        case .companion:return [0x9D9FF1,0x666DC1]
        case .clock:return [0x9BC3D7,0x527D96]
        case .exchange:return [0xFFCB64,0xD9812D]
        case .flight:return [0x78C9F8,0x3D7BC2]
        case .hissory:return [0x72CA9A,0x32856E]
        case .dispatch:return [0xBD9DF5,0x8252CF]
        case .answerBook:return [0xA86353,0x65362E]
        case .waterDrop:return [0x6BE0FF,0x1F7AC0]
        case .plugins:return [0xEEA4C5,0xB65391]
        }
    }

    private func gradient(_ colors:[UInt])->LinearGradient {
        LinearGradient(colors:colors.map { Color(hex:$0) },startPoint:.topLeading,endPoint:.bottomTrailing)
    }
    private func line(_ width:CGFloat,_ color:UInt)->some View {
        Capsule().fill(Color(hex:color)).frame(width:width,height:1)
    }
    private func slider(at offset:CGFloat,color:UInt)->some View {
        Capsule().fill(Color(hex:0xA4B7C6)).frame(width:17,height:2)
            .overlay { Circle().fill(gradient([0xFFFFFF,0xE3EDF5])).frame(width:5,height:5)
                .overlay(Circle().strokeBorder(Color(hex:color),lineWidth:0.55)).offset(x:offset)
            }
    }
    private func symbol(_ name:String,size:CGFloat,colors:[UInt])->some View {
        Image(systemName:name).font(.system(size:size,weight:.semibold)).foregroundStyle(gradient(colors))
            .shadow(color:.black.opacity(0.24),radius:0.65,y:0.8)
    }
    private func coin(_ mark:String,diameter:CGFloat,colors:[UInt])->some View {
        Circle().fill(gradient(colors)).frame(width:diameter,height:diameter)
            .overlay(Circle().strokeBorder(.white.opacity(0.65),lineWidth:0.6))
            .overlay { Text(mark).font(.system(size:7,weight:.bold,design:.rounded)).foregroundStyle(Color(hex:0x8C4B1A)) }
            .shadow(color:Color(hex:0xA34E12).opacity(0.45),radius:0.75,y:1)
    }
}
