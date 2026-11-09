import SwiftUI

/// A static, code-drawn pocket pet device used only while dragging.
struct HissoryPocketDevice:View {
    static let size = CGSize(width:76*2/3,height:88*2/3)
    let accent:Color
    var body:some View {
        shell.scaleEffect(2.0/3).frame(width:Self.size.width,height:Self.size.height)
    }
    private var shell:some View {
        VStack(spacing:4) {
            HStack(spacing:3) {
                Capsule().fill(accent.opacity(0.65)).frame(width:9,height:2)
                HStack(spacing:2) {
                    ForEach(0..<5) { index in
                        Rectangle().fill(.white.opacity(0.35)).frame(width:index%2 == 0 ? 2 : 4,height:2)
                    }
                }
                Spacer(minLength:0)
                Circle().fill(Color.black.opacity(0.6)).frame(width:3,height:3)
            }.foregroundStyle(.white.opacity(0.65))
            Canvas { context,size in
                // Monochrome LCD: no TimelineView, no animated snake or glow.
                let rows = [
                    "................",
                    ".......####.....",
                    "......######....",
                    "......#.#.##....",
                    "......######....",
                    ".......####.....",
                    "........##......",
                    "...##########...",
                    "..##........##..",
                    "..############..",
                    "...##......##...",
                    "....########....",
                    "................"
                ]
                let cell = min((size.width-8)/16,(size.height-6)/13)
                let origin = CGPoint(x:(size.width-cell*16)/2,y:(size.height-cell*13)/2)
                for (y,row) in rows.enumerated() {
                    for (x,pixel) in row.enumerated() {
                        let rect = CGRect(x:origin.x+CGFloat(x)*cell,y:origin.y+CGFloat(y)*cell,width:cell-0.35,height:cell-0.35)
                        context.fill(Path(rect),with:.color(Color(red:0.13,green:0.20,blue:0.12).opacity(pixel == "#" ? 0.95 : 0.055)))
                    }
                }
            }.frame(height:44)
                .background(Color(red:0.61,green:0.68,blue:0.48))
                .overlay(RoundedRectangle(cornerRadius:3).stroke(.black.opacity(0.75),lineWidth:3))
                .clipShape(RoundedRectangle(cornerRadius:3))
                .padding(3).background(.black.opacity(0.5),in:RoundedRectangle(cornerRadius:5))
            HStack(spacing:7) {
                ForEach(0..<3) { index in
                    Circle().fill(index == 1 ? accent.opacity(0.8) : Color(white:0.28))
                        .overlay(Circle().stroke(.black.opacity(0.7),lineWidth:1))
                        .overlay(Circle().fill(.white.opacity(0.18)).frame(width:2,height:2).offset(x:-1,y:-1))
                        .frame(width:7,height:7)
                }
            }
        }.padding(8)
            .frame(width:76,height:88)
            .background(LinearGradient(colors:[Color(white:0.24),Color(white:0.10)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:15))
            .overlay(RoundedRectangle(cornerRadius:15).stroke(.white.opacity(0.3),lineWidth:1))
            .overlay(RoundedRectangle(cornerRadius:12).inset(by:3).stroke(.black.opacity(0.5),lineWidth:1))
            .accessibilityLabel("Hissory 数码宠物机，静态像素蛇")
    }
}
