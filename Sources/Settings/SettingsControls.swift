import SwiftUI

enum SettingsActionRole { case normal, prominent, destructive }

/// Native menu selection shared by destination and city settings.
struct SettingsMenuPicker<Selection:Hashable,Content:View>:View {
    let title:String
    @Binding var selection:Selection
    @ViewBuilder let content:Content
    var body:some View {
        Picker(L(title),selection:$selection) { content }
            .labelsHidden().pickerStyle(.menu).fixedSize()
    }
}

/// Capsule buttons matching native macOS settings: neutral grey, blue primary, pink destructive.
struct SettingsActionStyle:ButtonStyle {
    var role:SettingsActionRole = .normal
    var horizontalPadding:CGFloat=14
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.system(size:13,weight:role == .prominent ? .semibold : .regular))
            .foregroundStyle(foreground.opacity(enabled ? 1 : 0.45))
            .padding(.horizontal,horizontalPadding).frame(minHeight:28)
            .background(background.opacity(enabled ? 1 : 0.6),in:Capsule())
            .opacity(configuration.isPressed ? 0.72 : 1)
            .contentShape(Capsule())
    }
    private var foreground:Color {
        switch role { case .normal:return SettingsMetrics.ink;case .prominent:return .white;case .destructive:return Color(hex:0xD70015) }
    }
    private var background:Color {
        switch role { case .normal:return Color.black.opacity(0.07);case .prominent:return Color(hex:0x0A72F5);case .destructive:return Color(hex:0xFF3B30).opacity(0.14) }
    }
}

/// One scale for all independent settings pages; system controls keep native sizing.
enum SettingsMetrics {
    static let body=Font.system(size:14)
    static let caption=Font.system(size:12)
    static let sectionTitle=Font.system(size:15,weight:.semibold)
    static let rowHeight:CGFloat=30
    static let rowPadding:CGFloat=7
    static let pageInset:CGFloat=20
    static let cardInset:CGFloat=14
    static let cardRadius:CGFloat=14
    static let sectionGap:CGFloat=22
    static let sidebarIcon:CGFloat=20
    static let sidebarWidth:CGFloat=206
    static let ink=Color(hex:0x1D1D1F)
    static let muted=Color(hex:0x66676D)
    static let page=Color(hex:0xFAFAFA)
    static let card=Color(hex:0xF1F1F2)
    static let divider=Color.black.opacity(0.075)
    static let selection=Color(hex:0xEFF0F1)
    static let accessoryWidth:CGFloat=220
}

/// Lays out each child as a row and draws hairlines between them, like grouped native forms.
/// Custom views whose body is a `Group` contribute their rows individually.
struct SettingsDividedStack<Content:View>:View {
    var divider:Color = SettingsMetrics.divider
    var showsDividers=true
    @ViewBuilder let content:Content
    var body:some View { _VariadicView.Tree(SettingsDividedLayout(divider:divider,showsDividers:showsDividers)) { content } }
}
private struct SettingsDividedLayout:_VariadicView_UnaryViewRoot {
    let divider:Color
    let showsDividers:Bool
    @ViewBuilder func body(children:_VariadicView.Children)->some View {
        let last=children.last?.id
        VStack(alignment:.leading,spacing:0) {
            ForEach(children) { child in
                child.padding(.vertical,showsDividers ? SettingsMetrics.rowPadding : 3).frame(maxWidth:.infinity,alignment:.leading)
                if showsDividers && child.id != last { Rectangle().fill(divider).frame(height:0.5) }
            }
        }
    }
}

/// Title with optional explanation on the left, control on the right.
struct SettingsRow<Accessory:View>:View {
    let title:String
    var detail:String? = nil
    @ViewBuilder let accessory:Accessory
    var body:some View {
        HStack(spacing:16) {
            VStack(alignment:.leading,spacing:3) {
                Text(L(title)).font(SettingsMetrics.body).foregroundStyle(SettingsMetrics.ink)
                if let detail { Text(L(detail)).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).fixedSize(horizontal:false,vertical:true) }
            }
            Spacer(minLength:16)
            accessory
        }.frame(maxWidth:.infinity,minHeight:SettingsMetrics.rowHeight)
    }
}

/// Leading identity block (icon, name, status) used at the top of a page or catalog card.
struct SettingsIdentityRow<Icon:View,Badge:View,Accessory:View>:View {
    let title:String
    let subtitle:String
    var subtitleColor:Color = SettingsMetrics.muted
    @ViewBuilder let icon:Icon
    @ViewBuilder let badge:Badge
    @ViewBuilder let accessory:Accessory
    var body:some View {
        HStack(spacing:12) {
            icon.frame(width:40,height:40)
            VStack(alignment:.leading,spacing:3) {
                HStack(spacing:6) {
                    Text(L(title)).font(.system(size:15,weight:.semibold)).foregroundStyle(SettingsMetrics.ink)
                    badge
                }
                Text(L(subtitle)).font(.system(size:13)).foregroundStyle(subtitleColor).lineLimit(2)
            }
            Spacer(minLength:16)
            accessory
        }.frame(maxWidth:.infinity,minHeight:44)
    }
}

extension SettingsIdentityRow where Badge == EmptyView {
    init(title:String,subtitle:String,subtitleColor:Color = SettingsMetrics.muted,@ViewBuilder icon:()->Icon,@ViewBuilder accessory:()->Accessory) {
        self.title=title
        self.subtitle=subtitle
        self.subtitleColor=subtitleColor
        self.icon=icon()
        self.badge=EmptyView()
        self.accessory=accessory()
    }
}

/// Plain grouped card without a section title.
struct SettingsCard<Content:View>:View {
    @ViewBuilder let content:Content
    var body:some View {
        SettingsDividedStack { content }
            .font(SettingsMetrics.body)
            .padding(.horizontal,SettingsMetrics.cardInset).padding(.vertical,4)
            .frame(maxWidth:.infinity,alignment:.leading)
            .background(SettingsMetrics.card,in:RoundedRectangle(cornerRadius:SettingsMetrics.cardRadius,style:.continuous))
    }
}

/// Titled settings section with optional header detail, grouped divided card, and footer caption.
struct SettingsSection<Content:View>:View {
    let title:String
    var detail:String? = nil
    var footer:String? = nil
    /// Compact sections (for example companion display) keep rows together without hairlines.
    var divided=true
    let palette:ThemePalette
    @ViewBuilder let content:()->Content
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            VStack(alignment:.leading,spacing:3) {
                Text(L(title)).font(SettingsMetrics.sectionTitle).foregroundStyle(palette.ink)
                if let detail { Text(L(detail)).font(SettingsMetrics.caption).foregroundStyle(palette.muted).fixedSize(horizontal:false,vertical:true) }
            }.padding(.horizontal,SettingsMetrics.cardInset)
            SettingsDividedStack(divider:palette.isDark ? palette.ink.opacity(0.1) : SettingsMetrics.divider,showsDividers:divided,content:content)
                .font(SettingsMetrics.body).controlSize(.regular)
                .padding(.horizontal,SettingsMetrics.cardInset).padding(.vertical,4)
                .frame(maxWidth:.infinity,alignment:.leading)
                .background(palette.isDark ? palette.panel : SettingsMetrics.card,in:RoundedRectangle(cornerRadius:SettingsMetrics.cardRadius,style:.continuous))
            if let footer { Text(L(footer)).font(SettingsMetrics.caption).foregroundStyle(palette.muted).fixedSize(horizontal:false,vertical:true).padding(.horizontal,SettingsMetrics.cardInset) }
        }
    }
}

struct SettingsToggleRow:View {
    let title:String
    var detail:String? = nil
    @Binding var value:Bool
    var body:some View {
        SettingsRow(title:title,detail:detail) {
            Toggle(L(title),isOn:$value).labelsHidden().toggleStyle(.switch).controlSize(.regular).fixedSize()
        }
    }
}
struct SettingsSegmentStyle:ButtonStyle {
    let selected:Bool
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(SettingsMetrics.body).foregroundStyle(SettingsMetrics.ink)
            .frame(maxWidth:.infinity).frame(height:26)
            .background(selected ? Color.white : Color.clear,in:RoundedRectangle(cornerRadius:6))
            .shadow(color:.black.opacity(selected ? 0.08 : 0),radius:1,y:1)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// One plate and one shadow, including for AppKit icons with a baked-in shadow.
struct SettingsAppIconArtwork: View {
    let image: NSImage?
    var size: CGFloat = SettingsAppIconChoice.iconSize

    var body: some View {
        Group {
            if let image {
                let plate = size * 13 / 16
                Image(nsImage: image).resizable().renderingMode(.original).scaledToFit()
                    .frame(width: size, height: size)
                    .frame(width: plate, height: plate)
                    .clipShape(RoundedRectangle(cornerRadius: size * 17 / 96))
                    .shadow(color: .black.opacity(0.28), radius: size / 24, y: size / 24)
            } else {
                Image(systemName: "app").resizable().scaledToFit()
            }
        }.frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// App icons in a settings row share the same hit area and selection outline.
struct SettingsAppIconChoice: ButtonStyle {
    static let iconSize: CGFloat = 24
    static let spacing: CGFloat = 4
    let selected: Bool
    let accent: Color

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7)
        configuration.label
            .frame(width: 34, height: 32)
            .background(accent.opacity(selected ? 0.18 : 0), in: shape)
            .overlay(shape.strokeBorder(accent.opacity(selected ? 0.8 : 0), lineWidth: 1))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
