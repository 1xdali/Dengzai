import AppKit
import SwiftUI
enum DengzaiIcon:String,CaseIterable,Identifiable {
    case classic,peek,pixel,vinyl,face,retro,blueprint,venom
    var id:String { rawValue }
    var title:String { switch self {
        case .classic:return L("经典")
        case .peek:return L("探头")
        case .pixel:return L("像素")
        case .vinyl:return L("软胶")
        case .face:return L("灯脸")
        case .retro:return L("暖阳")
        case .blueprint:return L("蓝图")
        case .venom:return L("毒液") } } }
@MainActor final class AppIconStore:ObservableObject { static let shared=AppIconStore()
    @Published private(set) var selected:DengzaiIcon
    private var images:[DengzaiIcon:NSImage]=[:]
    private struct ThumbnailKey: Hashable { let icon: DengzaiIcon; let pixels: Int }
    private var sidebarThumbnails: [ThumbnailKey:CGImage] = [:]
    private let defaults:UserDefaults
    init(defaults:UserDefaults = .standard) { self.defaults=defaults
        selected=DengzaiIcon(rawValue:defaults.string(forKey:"Dengzai.AppIcon") ?? "") ?? .classic }
    func image(for icon:DengzaiIcon)->NSImage { if let cached=images[icon] { return cached }
        let url=Bundle.main.url(forResource:icon.rawValue,withExtension:"png",subdirectory:"AppIcons") ?? Bundle.main.url(forResource:"AppIcon",withExtension:"icns")
        guard let url,let data=try? Data(contentsOf:url),let bitmap=NSBitmapImageRep(data:data) else { return NSImage(named:NSImage.applicationIconName) ?? NSImage(size:NSSize(width:128,height:128)) }
        bitmap.size=NSSize(width:128,height:128)
        let image=NSImage(size:bitmap.size)
        image.addRepresentation(bitmap)
        images[icon]=image
        return image }
    func select(_ icon:DengzaiIcon) { selected=icon
        defaults.set(icon.rawValue,forKey:"Dengzai.AppIcon")
        apply() }
    func sidebarThumbnail(for icon: DengzaiIcon, pixels: Int) -> CGImage? { let key = ThumbnailKey(icon: icon, pixels: pixels)
        if let cached = sidebarThumbnails[key] { return cached }
        guard let source = image(for: icon).cgImage(forProposedRect: nil, context: nil, hints: nil), let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        let ratio = min(CGFloat(pixels) / CGFloat(source.width), CGFloat(pixels) / CGFloat(source.height))
        let scaled = CGSize(width: CGFloat(source.width) * ratio, height: CGFloat(source.height) * ratio)
        context.draw(source, in: CGRect(x: (CGFloat(pixels) - scaled.width) / 2, y: (CGFloat(pixels) - scaled.height) / 2, width: scaled.width, height: scaled.height))
        guard let thumbnail = context.makeImage() else { return nil }
        sidebarThumbnails[key] = thumbnail
        return thumbnail }
    func apply() { NSApp.applicationIconImage=image(for:selected) }
    func applyAsync() {
        let target = selected
        guard target != .classic else { return }
        if let cached = images[target] { NSApp.applicationIconImage = cached; return }
        preloadIconsAsync([target], applySelected: true)
    }

    func preloadAllAsync() {
        let missing = DengzaiIcon.allCases.filter { images[$0] == nil }
        guard !missing.isEmpty else { return }
        preloadIconsAsync(missing, applySelected: false)
    }

    func releaseUnusedCache() {
        if selected == .classic {
            images.removeAll()
        } else if let current = images[selected] {
            images = [selected: current]
        } else {
            images.removeAll()
        }
        sidebarThumbnails.removeAll()
    }

    private func preloadIconsAsync(_ icons: [DengzaiIcon], applySelected: Bool) {
        let entries: [(DengzaiIcon, URL)] = icons.compactMap { icon in
            guard let url = Bundle.main.url(forResource: icon.rawValue, withExtension: "png", subdirectory: "AppIcons")
                ?? Bundle.main.url(forResource: "AppIcon", withExtension: "icns") else { return nil }
            return (icon, url)
        }
        guard !entries.isEmpty else { return }
        Task.detached(priority: .utility) {
            var decoded: [(DengzaiIcon, NSImage)] = []
            for (icon, url) in entries {
                guard let data = try? Data(contentsOf: url), let bitmap = NSBitmapImageRep(data: data) else { continue }
                bitmap.size = NSSize(width: 128, height: 128)
                let image = NSImage(size: bitmap.size)
                image.addRepresentation(bitmap)
                decoded.append((icon, image))
            }
            let finalDecoded = decoded
            await MainActor.run {
                let store = AppIconStore.shared
                for (icon, image) in finalDecoded {
                    if store.images[icon] == nil { store.images[icon] = image }
                    if applySelected && store.selected == icon { NSApp.applicationIconImage = image }
                }
            }
        }
    } }
struct SettingsSidebarAppIcon: View { let store: AppIconStore
    let icon: DengzaiIcon
    @Environment(\.displayScale) private var displayScale
    private let size: CGFloat = 36
    var body: some View { Group { if let thumbnail = store.sidebarThumbnail(for: icon, pixels: max(1, Int((size * displayScale).rounded()))) { Image(decorative: thumbnail, scale: displayScale)
            } else { Image(nsImage: store.image(for: icon)).resizable().interpolation(.high).scaledToFit() }
        }.frame(width: size, height: size).accessibilityHidden(true) } }
struct AppIconGallery:View {
    @ObservedObject var icons:AppIconStore = .shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var browsing:DengzaiIcon?
    private let styles=DengzaiIcon.allCases
    private var focused:DengzaiIcon { browsing ?? icons.selected }
    private var focusedIndex:Int { styles.firstIndex(of:focused) ?? 0 }
    private var inUse:Bool { focused == icons.selected }
    var body:some View { VStack(spacing:0) { HStack { Text(L("应用图标")).font(SettingsMetrics.sectionTitle).foregroundStyle(SettingsMetrics.ink)
                Spacer()
                Text("\(focusedIndex+1) / \(styles.count)").font(SettingsMetrics.caption).monospacedDigit().foregroundStyle(SettingsMetrics.muted)
            }.padding(.top,4)
            AppIconStage(images:styles.map { icons.image(for:$0) },focusedIndex:focusedIndex, reducedMotion:reduceMotion,reducedTransparency:reduceTransparency,
                         browse:{ index in browsing=styles[index] },use:{ index in icons.select(styles[index]) }).frame(height:190).accessibilityLabel(L("应用图标展示台")).accessibilityAdjustableAction { direction in
                    if direction == .increment { browse(to:focusedIndex+1) }
                    if direction == .decrement { browse(to:focusedIndex-1) } }
            HStack(spacing:20) { navigationButton("chevron.left",label:L("上一个图标"),enabled:focusedIndex > 0) { browse(to:focusedIndex-1) }
                VStack(spacing:7) { Text(focused.title).font(.system(size:16,weight:.semibold)).foregroundStyle(SettingsMetrics.ink)
                    Button { if !inUse { icons.select(focused) } } label: { HStack(spacing:4) { if inUse { Image(systemName:"checkmark").font(.system(size:11,weight:.semibold)) }
                            Text(inUse ? L("正在使用") : L("使用此图标")).font(.system(size:12,weight:.medium))
                        }.foregroundStyle(inUse ? Color(hex:0xBA6847) : SettingsMetrics.muted).frame(minWidth:100,minHeight:22).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }.frame(width:132)
                navigationButton("chevron.right",label:L("下一个图标"),enabled:focusedIndex < styles.count-1) { browse(to:focusedIndex+1) }
            }.padding(.top,1)
            HStack(spacing:7) { ForEach(Array(styles.enumerated()),id:\.element) { index,icon in
                    Button { browse(to:index) } label: { Circle().fill(index == focusedIndex ? Color(hex:0xBA6847) : Color.black.opacity(0.16)).frame(width:4,height:4).frame(width:13,height:18).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(LF("预览%@", icon.title)) }
            }.padding(.top,10)
            Text(L("应用到 Dock 和应用切换器。")).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).frame(maxWidth:.infinity,alignment:.leading).padding(.top,12)
        }.onMoveCommand { direction in
            if direction == .left { browse(to:focusedIndex-1) }
            if direction == .right { browse(to:focusedIndex+1) }
        }.onAppear { browsing=icons.selected }.onChange(of:icons.selected) { icon in browsing=icon } }
    private func browse(to index:Int) { browsing=styles[AppIconStageLayout.clamped(index,count:styles.count)] }
    private func navigationButton(_ symbol:String,label:String,enabled:Bool,action:@escaping ()->Void)->some View { Button(action:action) {
            Image(systemName:symbol).font(.system(size:12,weight:.medium)).foregroundStyle(SettingsMetrics.ink.opacity(enabled ? 0.65 : 0.18)).frame(width:30,height:30)
                .background(SettingsMetrics.raised.opacity(enabled ? 0.8 : 0.3),in:Circle()).overlay(Circle().strokeBorder(SettingsMetrics.divider,lineWidth:0.5))
        }.buttonStyle(.plain).disabled(!enabled).accessibilityLabel(label) } }
struct AppIconStageLayout { static func clamped(_ index:Int,count:Int)->Int { min(max(0,index),max(0,count-1)) }
    static func scale(at distance:CGFloat)->CGFloat { max(0.6,1-min(abs(distance),2)*0.21) }
    static func opacity(at distance:CGFloat)->Double { Double(min(1,max(0,(2.25-abs(distance))/0.9))) }
    let width:CGFloat
    var step:CGFloat { min(132,max(100,width*0.26)) } }
