import SwiftUI
struct PluginArtwork:View { let id:String
    var size:CGFloat=48
    init(id:String,size:CGFloat=48) { self.id=id; self.size=size }
    init(_ plugin:FeaturePluginID,size:CGFloat=48) { self.id=plugin.rawValue; self.size=size }
    private var plugin:FeaturePluginID? { FeaturePluginID(rawValue:id) }
    private var colors:[Color] { switch plugin {
        case .exchange:return [Color(hex:0xFFDF89),Color(hex:0xF19738),Color(hex:0xBE582C)]
        case .dispatch:return [Color(hex:0xD9B8FF),Color(hex:0x9061F0),Color(hex:0x5530B8)]
        case .flight:return [Color(hex:0x9CEAF5),Color(hex:0x4D9FD9),Color(hex:0x4659B6)]
        case .answerBook:return [Color(hex:0xB2554A),Color(hex:0x6E2220),Color(hex:0x3A1110)]
        case .waterDrop:return [Color(hex:0x6CE6FF),Color(hex:0x2489C8),Color(hex:0x103B6B)]
        case .calcPad:return [Color(hex:0x5EEAD4),Color(hex:0x14B8A6),Color(hex:0x0F3D3E)]
        case .fitnessCollection:return [Color(hex:0x2C2E29),Color(hex:0x161714),Color(hex:0x0A0B09)]
        case .ambientLight:return [Color(hex:0x2B221D),Color(hex:0x1B1411),Color(hex:0x110C0A)]
        case .notionForm:return [Color(hex:0x6E8BFF),Color(hex:0x3B5BFF),Color(hex:0x1E2F8A)]
        case .hissory, .none:return [Color(hex:0xC4F2B2),Color(hex:0x60AE79),Color(hex:0x285E57)] } }
    var body:some View { ZStack { RoundedRectangle(cornerRadius:size*0.235,style:.continuous).fill(LinearGradient(colors:colors,startPoint:.topLeading,endPoint:.bottomTrailing))
            Circle().fill(.white.opacity(0.18)).frame(width:size*0.85).offset(x:-size*0.18,y:-size*0.24)
            switch plugin {
            case .dispatch: HStack(spacing:size*0.045) { Capsule().fill(LinearGradient(colors:[.white.opacity(0.95),Color(hex:0xEDE3FF).opacity(0.85)],startPoint:.top,endPoint:.bottom))
                        .overlay(alignment:.leading) {Capsule().fill(Color(hex:0x7B4FE0).opacity(0.55)).frame(width:size*0.2,height:size*0.05).padding(.leading,size*0.08)}.frame(width:size*0.44,height:size*0.25)
                    Circle().fill(LinearGradient(colors:[.white,Color(hex:0xEDE3FF)],startPoint:.top,endPoint:.bottom)).frame(width:size*0.25,height:size*0.25)
                        .overlay(Image(systemName:"arrow.up").font(.system(size:size*0.14,weight:.heavy)).foregroundStyle(Color(hex:0x6A3FD6)))
                }.shadow(color:Color(hex:0x3A1690).opacity(0.3),radius:size*0.03,y:size*0.02)
            case .exchange: ZStack { coin("¥",diameter:size*0.46,face:[Color(hex:0xFFE9C2),Color(hex:0xE3A45A)],ink:Color(hex:0xA0581F)).offset(x:size*0.15,y:size*0.13)
                    coin("$",diameter:size*0.54,face:[Color(hex:0xFFF3C9),Color(hex:0xEDBC61)],ink:Color(hex:0xAF6C28)).offset(x:-size*0.09,y:-size*0.07) }
            case .answerBook: ZStack { RoundedRectangle(cornerRadius:size*0.05).fill(Color(hex:0xF1E2C2)).frame(width:size*0.5,height:size*0.6).offset(x:size*0.035,y:size*0.04)
                    RoundedRectangle(cornerRadius:size*0.06).fill(LinearGradient(colors:[Color(hex:0x7A2A22),Color(hex:0x4A1512)],startPoint:.topLeading,endPoint:.bottomTrailing)).frame(width:size*0.5,height:size*0.6)
                        .overlay(RoundedRectangle(cornerRadius:size*0.03).stroke(Color(hex:0xE0BC7C).opacity(0.85),lineWidth:size*0.016).padding(size*0.05))
                        .overlay(alignment:.leading) { Rectangle().fill(.black.opacity(0.28)).frame(width:size*0.06) }
                    Image(systemName:"sparkle").font(.system(size:size*0.2,weight:.semibold)).foregroundStyle(Color(hex:0xF3D48F)).offset(x:size*0.015)
                }.shadow(color:.black.opacity(0.3),radius:size*0.03,y:size*0.02)
            case .waterDrop: WaterDropEmblem(size: size * 0.58).offset(y: -size * 0.01)
            case .fitnessCollection: FitnessEmblem(size: size * 0.62)
            case .calcPad: ZStack { RoundedRectangle(cornerRadius: size * 0.1, style: .continuous).fill(Color(hex: 0x0B1E22).opacity(0.42)).frame(width: size * 0.62, height: size * 0.62).overlay(HStack(spacing: 0) {
                                VStack(alignment: .leading, spacing: size * 0.06) { Capsule().fill(.white.opacity(0.85)).frame(width: size * 0.22, height: size * 0.055)
                                    Capsule().fill(.white.opacity(0.6)).frame(width: size * 0.16, height: size * 0.055)
                                    Capsule().fill(.white.opacity(0.85)).frame(width: size * 0.2, height: size * 0.055)
                                }.padding(.leading, size * 0.07)
                                Spacer()
                                Rectangle().fill(.white.opacity(0.18)).frame(width: max(0.8, size * 0.018))
                                VStack(alignment: .trailing, spacing: size * 0.06) { Capsule().fill(Color(hex: 0x99F6E4)).frame(width: size * 0.12, height: size * 0.055)
                                    Capsule().fill(Color(hex: 0x7DD3FC)).frame(width: size * 0.10, height: size * 0.055)
                                    Capsule().fill(Color(hex: 0xFCD34D)).frame(width: size * 0.12, height: size * 0.055)
                                }.padding(.trailing, size * 0.06)
                            }.padding(.vertical, size * 0.1))
                }.shadow(color: .black.opacity(0.22), radius: size * 0.03, y: size * 0.02)
            case .ambientLight: ZStack { Circle().fill(RadialGradient(colors: [Color(hex: 0xFFE6B0).opacity(0.92), Color(hex: 0xF29F4B).opacity(0.45), Color(hex: 0xC45B24).opacity(0.0)],
                            center: .center, startRadius: size * 0.04, endRadius: size * 0.40
                        )).frame(width: size * 0.78, height: size * 0.78)
                    Circle().fill(RadialGradient(colors: [Color(hex: 0xFFFBF0), Color(hex: 0xFFD082).opacity(0.85), Color.clear], center: .center, startRadius: 0, endRadius: size * 0.18
                        )).frame(width: size * 0.36, height: size * 0.36).offset(x: -size * 0.02, y: -size * 0.02) }
            case .notionForm: ZStack {
                    RoundedRectangle(cornerRadius: size * 0.11, style: .continuous)
                        .fill(LinearGradient(colors: [.white, Color(hex: 0xEEF2FF)], startPoint: .top, endPoint: .bottom))
                        .frame(width: size * 0.58, height: size * 0.64)
                        .overlay(VStack(alignment: .leading, spacing: size * 0.07) {
                            HStack(spacing: size * 0.04) {
                                Capsule().fill(Color(hex: 0x2563EB)).frame(width: size * 0.22, height: size * 0.06)
                                Spacer()
                                Circle().fill(Color(hex: 0xF97316)).frame(width: size * 0.065, height: size * 0.065)
                            }
                            Rectangle().fill(Color(hex: 0x1E293B).opacity(0.14)).frame(height: max(0.75, size * 0.018))
                            HStack(spacing: size * 0.055) {
                                Circle().fill(Color(hex: 0x6366F1)).frame(width: size * 0.075, height: size * 0.075)
                                Capsule().fill(Color(hex: 0x1E293B).opacity(0.68)).frame(width: size * 0.28, height: size * 0.05)
                            }
                            HStack(spacing: size * 0.055) {
                                Circle().fill(Color(hex: 0x10B981)).frame(width: size * 0.075, height: size * 0.075)
                                Capsule().fill(Color(hex: 0x1E293B).opacity(0.45)).frame(width: size * 0.22, height: size * 0.05)
                            }
                            HStack(spacing: size * 0.055) {
                                Circle().fill(Color(hex: 0x0EA5E9)).frame(width: size * 0.075, height: size * 0.075)
                                Capsule().fill(Color(hex: 0x1E293B).opacity(0.45)).frame(width: size * 0.26, height: size * 0.05)
                            }
                        }.padding(size * 0.085))
                }.shadow(color: Color(hex: 0x101C54).opacity(0.32), radius: size * 0.04, y: size * 0.025)
            case .flight: ZStack { Capsule().fill(.white.opacity(0.19)).frame(width:size*0.75,height:size*0.17).rotationEffect(.degrees(-25)).offset(x:-size*0.12,y:size*0.15)
                    Image(systemName:"airplane").font(.system(size:size*0.54,weight:.medium)).rotationEffect(.degrees(-28)).foregroundStyle(Color(hex:0x253E79).opacity(0.2)).offset(y:size*0.045)
                    Image(systemName:"airplane").font(.system(size:size*0.54,weight:.medium)).rotationEffect(.degrees(-28)).foregroundStyle(LinearGradient(colors:[.white,Color(hex:0xD9F0FF)],startPoint:.topLeading,endPoint:.bottomTrailing))
                }
            case .hissory, .none: SnakeEmblem().stroke(Color(hex:0x204C42).opacity(0.25),style:StrokeStyle(lineWidth:size*0.145,lineCap:.round,lineJoin:.round)).padding(size*0.21).offset(y:size*0.03)
                SnakeEmblem().stroke(LinearGradient(colors:[Color(hex:0xF1FFD8),Color(hex:0xC5E989)],startPoint:.topLeading,endPoint:.bottomTrailing),style:StrokeStyle(lineWidth:size*0.145,lineCap:.round,lineJoin:.round)).padding(size*0.21)
                HStack(spacing:size*0.04) { Circle().fill(Color(hex:0x244E43));Circle().fill(Color(hex:0x244E43)) }.frame(width:size*0.12,height:size*0.045).offset(x:size*0.19,y:-size*0.21) }
        }.frame(width:size,height:size).clipShape(RoundedRectangle(cornerRadius:size*0.235,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:size*0.235,style:.continuous).stroke(LinearGradient(colors:[.white.opacity(0.7),.white.opacity(0.05),.black.opacity(0.13)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.7))
        .shadow(color:.black.opacity(0.10),radius:size*0.045,x:0,y:size*0.025).accessibilityHidden(true) }
    private func coin(_ mark:String,diameter:CGFloat,face:[Color],ink:Color)->some View { ZStack { Circle().fill(Color(hex:0xA74923).opacity(0.24)).offset(y:size*0.035)
            Circle().fill(LinearGradient(colors:face,startPoint:.topLeading,endPoint:.bottomTrailing)).overlay(Circle().stroke(.white.opacity(0.8),lineWidth:size*0.018))
            Text(mark).font(.system(size:diameter*0.66,weight:.bold,design:.rounded)).foregroundStyle(ink)
        }.frame(width:diameter,height:diameter) } }
struct SnakeEmblem:Shape { func path(in rect:CGRect)->Path { var p=Path();p.move(to:CGPoint(x:rect.minX+rect.width*0.12,y:rect.maxY*0.87))
        p.addCurve(to:CGPoint(x:rect.width*0.72,y:rect.height*0.5),control1:CGPoint(x:rect.width*0.9,y:rect.height*1.05),control2:CGPoint(x:rect.width*0.98,y:rect.height*0.56))
        p.addCurve(to:CGPoint(x:rect.width*0.28,y:rect.height*0.43),control1:CGPoint(x:rect.width*0.58,y:rect.height*0.43),control2:CGPoint(x:rect.width*0.04,y:rect.height*0.68))
        p.addCurve(to:CGPoint(x:rect.width*0.84,y:rect.height*0.15),control1:CGPoint(x:rect.width*0.47,y:rect.height*0.17),control2:CGPoint(x:rect.width*0.65,y:rect.height*0.1));return p } }
