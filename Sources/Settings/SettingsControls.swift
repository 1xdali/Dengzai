import SwiftUI
enum SettingsActionRole { case normal, prominent, destructive }
struct SettingsMenuPicker<Selection:Hashable,Content:View>:View { let title:String
    @Binding var selection:Selection
    @ViewBuilder let content:Content
    var body:some View { Picker(L(title),selection:$selection) { content }.labelsHidden().pickerStyle(.menu).fixedSize() } }
struct SettingsActionStyle:ButtonStyle { var role:SettingsActionRole = .normal
    var horizontalPadding:CGFloat=13
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false
    func makeBody(configuration:Configuration)->some View { configuration.label.font(.system(size:12.5,weight:role == .prominent ? .semibold : .medium)).foregroundStyle(foreground.opacity(enabled ? 1 : 0.42))
            .padding(.horizontal,horizontalPadding).frame(minHeight:28)
            .background(background(hovered: hovered && enabled, pressed: configuration.isPressed).opacity(enabled ? 1 : 0.6),in:Capsule())
            .overlay(Capsule().strokeBorder(borderColor, lineWidth: role == .prominent ? 0 : 0.5))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .onHover { hovered = $0 }
            .animation(.easeOut(duration: 0.12), value: hovered)
            .animation(.easeOut(duration: 0.09), value: configuration.isPressed)
            .contentShape(Capsule()) }
    private var foreground:Color { switch role { case .normal:return SettingsMetrics.ink;case .prominent:return .white;case .destructive:return Color(hex: 0xD9383A) } }
    private var borderColor:Color { switch role { case .normal:return SettingsMetrics.border;case .prominent:return .clear;case .destructive:return Color.red.opacity(0.22) } }
    private func background(hovered: Bool, pressed: Bool) -> Color {
        switch role {
        case .normal: return SettingsMetrics.ink.opacity(pressed ? 0.12 : hovered ? 0.08 : 0.048)
        case .prominent: return SettingsMetrics.accent.opacity(pressed ? 0.84 : hovered ? 0.92 : 1)
        case .destructive: return Color.red.opacity(pressed ? 0.2 : hovered ? 0.14 : 0.09)
        }
    } }
enum SettingsMetrics { static let body=Font.system(size:13.5)
    static let caption=Font.system(size:12)
    static let sectionTitle=Font.system(size:13,weight:.semibold)
    static let rowHeight:CGFloat=32
    static let rowPadding:CGFloat=9
    static let pageInset:CGFloat=22
    static let cardInset:CGFloat=16
    static let cardRadius:CGFloat=12
    static let sectionGap:CGFloat=24
    static let sidebarIcon:CGFloat=20
    static let sidebarWidth:CGFloat=184
    static func adaptive(_ light: UInt, _ dark: UInt) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light)
        })
    }
    static let ink = adaptive(0x161718, 0xF3F3F1)
    static let muted = adaptive(0x6D7073, 0x999C9F)
    static let page = adaptive(0xF6F6F5, 0x161718)
    static let sidebar = adaptive(0xEFEFED, 0x1B1D1F)
    static let card = adaptive(0xFFFFFF, 0x1F2123)
    static let raised = adaptive(0xF2F2F0, 0x2A2D30)
    static let divider = ink.opacity(0.075)
    static let border = ink.opacity(0.07)
    static let selection = adaptive(0xFFFFFF, 0x2C2F33)
    static let accent = adaptive(0x2F6B57, 0x4C917A)
    static let link = adaptive(0x2F6B57, 0x8ED6BC)
    static let accessoryWidth:CGFloat=220 }
struct SettingsDividedStack<Content:View>:View { var divider:Color = SettingsMetrics.divider
    var showsDividers=true
    @ViewBuilder let content:Content
    var body:some View { _VariadicView.Tree(SettingsDividedLayout(divider:divider,showsDividers:showsDividers)) { content } } }
private struct SettingsDividedLayout:_VariadicView_UnaryViewRoot { let divider:Color
    let showsDividers:Bool
    @ViewBuilder func body(children:_VariadicView.Children)->some View { let last=children.last?.id
        VStack(alignment:.leading,spacing:0) { ForEach(children) { child in
                child.padding(.vertical,showsDividers ? SettingsMetrics.rowPadding : 3).frame(maxWidth:.infinity,alignment:.leading)
                if showsDividers && child.id != last { Rectangle().fill(divider).frame(height:0.5) } } } } }
struct SettingsRow<Accessory:View>:View { let title:String
    var detail:String? = nil
    @ViewBuilder let accessory:Accessory
    var body:some View { HStack(spacing:16) { VStack(alignment:.leading,spacing:3) { Text(L(title)).font(SettingsMetrics.body).foregroundStyle(SettingsMetrics.ink)
                if let detail { Text(L(detail)).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).fixedSize(horizontal:false,vertical:true) } }
            Spacer(minLength:16)
            accessory
        }.frame(maxWidth:.infinity,minHeight:SettingsMetrics.rowHeight) } }
struct SettingsIdentityRow<Icon:View,Badge:View,Accessory:View>:View { let title:String
    let subtitle:String
    var subtitleColor:Color = SettingsMetrics.muted
    @ViewBuilder let icon:Icon
    @ViewBuilder let badge:Badge
    @ViewBuilder let accessory:Accessory
    var body:some View { HStack(spacing:12) { icon.frame(width:40,height:40)
            VStack(alignment:.leading,spacing:3) { HStack(spacing:6) { Text(L(title)).font(.system(size:15,weight:.semibold)).foregroundStyle(SettingsMetrics.ink)
                    badge }
                Text(L(subtitle)).font(.system(size:13)).foregroundStyle(subtitleColor).lineLimit(2) }
            Spacer(minLength:16)
            accessory
        }.frame(maxWidth:.infinity,minHeight:44) } }
extension SettingsIdentityRow where Badge == EmptyView { init(title:String,subtitle:String,subtitleColor:Color = SettingsMetrics.muted,@ViewBuilder icon:()->Icon,@ViewBuilder accessory:()->Accessory) { self.title=title
        self.subtitle=subtitle
        self.subtitleColor=subtitleColor
        self.icon=icon()
        self.badge=EmptyView()
        self.accessory=accessory() } }
struct SettingsCard<Content:View>:View {
    @ViewBuilder let content:Content
    var body:some View { SettingsDividedStack { content }.font(SettingsMetrics.body).padding(.horizontal,SettingsMetrics.cardInset).padding(.vertical,4).frame(maxWidth:.infinity,alignment:.leading)
            .background(SettingsMetrics.card,in:RoundedRectangle(cornerRadius:SettingsMetrics.cardRadius,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:SettingsMetrics.cardRadius,style:.continuous).strokeBorder(SettingsMetrics.border,lineWidth:0.5))
            .shadow(color:.black.opacity(0.03),radius:2,y:1) } }
struct SettingsSection<Content:View>:View { let title:String
    var detail:String? = nil
    var footer:String? = nil
    var divided=true
    let palette:ThemePalette
    @ViewBuilder let content:()->Content
    var body:some View { VStack(alignment:.leading,spacing:8) { VStack(alignment:.leading,spacing:3) { Text(L(title)).font(SettingsMetrics.sectionTitle).foregroundStyle(SettingsMetrics.ink.opacity(0.86))
                if let detail { Text(L(detail)).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).fixedSize(horizontal:false,vertical:true) }
            }.padding(.horizontal,4)
            SettingsDividedStack(divider:SettingsMetrics.divider,showsDividers:divided,content:content)
                .font(SettingsMetrics.body).controlSize(.regular).padding(.horizontal,SettingsMetrics.cardInset).padding(.vertical,4).frame(maxWidth:.infinity,alignment:.leading)
                .background(SettingsMetrics.card,in:RoundedRectangle(cornerRadius:SettingsMetrics.cardRadius,style:.continuous))
                .overlay(RoundedRectangle(cornerRadius:SettingsMetrics.cardRadius,style:.continuous).strokeBorder(SettingsMetrics.border,lineWidth:0.5))
                .shadow(color:.black.opacity(palette.isDark ? 0 : 0.03),radius:2,y:1)
            if let footer { Text(L(footer)).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).fixedSize(horizontal:false,vertical:true).padding(.horizontal,4) } } } }
struct SettingsToggleRow:View { let title:String
    var detail:String? = nil
    @Binding var value:Bool
    var body:some View { SettingsRow(title:title,detail:detail) { Toggle(L(title),isOn:$value).labelsHidden().toggleStyle(.switch).controlSize(.regular).fixedSize() } } }
struct SettingsAppIconArtwork: View { let image: NSImage?
    var size: CGFloat = SettingsAppIconChoice.iconSize
    var body: some View { Group { if let image { let plate = size * 13 / 16
                Image(nsImage: image).resizable().renderingMode(.original).scaledToFit().frame(width: size, height: size).frame(width: plate, height: plate)
                    .clipShape(RoundedRectangle(cornerRadius: size * 17 / 96)).shadow(color: .black.opacity(0.28), radius: size / 24, y: size / 24)
            } else { Image(systemName: "app").resizable().scaledToFit() }
        }.frame(width: size, height: size).accessibilityHidden(true) } }
struct SettingsAppIconChoice: ButtonStyle { static let iconSize: CGFloat = 24
    static let spacing: CGFloat = 4
    let selected: Bool
    let accent: Color
    func makeBody(configuration: Configuration) -> some View { let shape = RoundedRectangle(cornerRadius: 7)
        configuration.label.frame(width: 34, height: 32).background(accent.opacity(selected ? 0.18 : 0), in: shape)
            .overlay(shape.strokeBorder(accent.opacity(selected ? 0.8 : 0), lineWidth: 1)).contentShape(Rectangle()).opacity(configuration.isPressed ? 0.75 : 1) } }
