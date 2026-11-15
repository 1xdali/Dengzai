import SwiftUI

struct SettingsSidebarRowStyle:ButtonStyle {
    @State private var hovering=false
    func makeBody(configuration:Configuration)->some View {
        configuration.label.background(Color.black.opacity(configuration.isPressed ? 0.045 : hovering ? 0.018 : 0),in:RoundedRectangle(cornerRadius:12)).onHover { hovering=$0 }
    }
}
struct SettingsSidebarArtwork:View {
    let page:PreferencesPage
    var body:some View {
        Group {
            if page == .exchange || page == .flight || page == .hissory || page == .dispatch {
                PluginArtwork(id:page == .exchange ? "exchange" : page == .flight ? "flight" : page == .dispatch ? "agent-dispatch" : "hissory",size:27)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius:7,style:.continuous).fill(LinearGradient(colors:surface,startPoint:.topLeading,endPoint:.bottomTrailing))
                    switch page {
                    case .creation:
                        RoundedRectangle(cornerRadius:3).fill(Color.white.opacity(0.94)).frame(width:16,height:19).rotationEffect(.degrees(-7))
                        VStack(spacing:3) { ForEach(0..<3) { _ in Capsule().fill(Color(hex:0xD8BC89)).frame(width:9,height:1) } }.offset(x:-1,y:1)
                        Image(systemName:"pencil").font(.system(size:17,weight:.medium)).foregroundStyle(Color(hex:0xA56E30)).rotationEffect(.degrees(-8)).offset(x:5,y:2)
                    case .companion:
                        RoundedRectangle(cornerRadius:5).fill(Color(hex:0x343A58)).frame(width:21,height:12)
                        HStack(spacing:4) { Capsule().fill(Color(hex:0xCFD9FF));Capsule().fill(Color(hex:0xCFD9FF)) }.frame(width:10,height:3)
                        Capsule().fill(.white.opacity(0.65)).frame(width:12,height:1).offset(y:9)
                    case .clock:
                        Circle().fill(Color(hex:0xF9FCFF)).frame(width:20,height:20).overlay(Circle().stroke(Color(hex:0xCAD8E5),lineWidth:0.6))
                        Path { p in p.move(to:CGPoint(x:13.5,y:6.5));p.addLine(to:CGPoint(x:13.5,y:13.5));p.addLine(to:CGPoint(x:18,y:16)) }.stroke(Color(hex:0x45627F),style:StrokeStyle(lineWidth:1.5,lineCap:.round,lineJoin:.round))
                        Circle().fill(Color(hex:0xD48A77)).frame(width:2.8,height:2.8)
                    case .plugins:
                        Image(systemName:"puzzlepiece.extension.fill").font(.system(size:19)).foregroundStyle(LinearGradient(colors:[Color(hex:0xF7B0CF),Color(hex:0xBDA2EC)],startPoint:.topLeading,endPoint:.bottomTrailing)).shadow(color:.purple.opacity(0.15),radius:0.5,y:1)
                    case .general:
                        Image(systemName:"gearshape.fill").font(.system(size:20)).foregroundStyle(LinearGradient(colors:[.white,Color(hex:0x9CA8B5)],startPoint:.topLeading,endPoint:.bottomTrailing)).shadow(color:.black.opacity(0.2),radius:0.5,y:1)
                    case .credits:
                        Image(systemName:"heart.fill").font(.system(size:16,weight:.medium)).foregroundStyle(LinearGradient(colors:[Color(hex:0xFF8A8A),Color(hex:0xE5484D)],startPoint:.top,endPoint:.bottom)).shadow(color:.red.opacity(0.15),radius:0.5,y:1)
                    case .about:
                        Image(systemName:"info.circle.fill").font(.system(size:19,weight:.medium)).foregroundStyle(Color(hex:0xB68A36))
                    default:EmptyView()
                    }
                }.overlay(RoundedRectangle(cornerRadius:7,style:.continuous).stroke(LinearGradient(colors:[.white.opacity(0.9),.black.opacity(0.12)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.6))
                    .shadow(color:.black.opacity(0.07),radius:1,y:1)
            }
        }.accessibilityHidden(true)
    }
    private var surface:[Color] {
        switch page {
        case .creation:return [Color(hex:0xFFF7DF),Color(hex:0xE9D4A7)]
        case .companion:return [Color(hex:0xEEEFFF),Color(hex:0xBBC5EA)]
        case .clock:return [Color(hex:0xEDF7FF),Color(hex:0xB7D4E9)]
        case .plugins:return [Color(hex:0xFFF5EE),Color(hex:0xF2DFEE)]
        case .general:return [Color(hex:0xD8DFE5),Color(hex:0x8695A2)]
        case .credits:return [Color(hex:0xFFF1F1),Color(hex:0xF4CFCF)]
        default:return [Color(hex:0xFFF8DC),Color(hex:0xE8D9AA)]
        }
    }
}
