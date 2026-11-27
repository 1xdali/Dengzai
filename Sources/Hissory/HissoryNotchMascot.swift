import AppKit
import Combine
import SwiftUI

/// Foreground-app icons for the notch mascot. Updates on activation and changes to Dengzai's icon.
@MainActor final class ForegroundAppIconStore: ObservableObject {
    static let shared = ForegroundAppIconStore()
    @Published private(set) var bundleID: String?
    @Published private(set) var name: String?
    @Published private(set) var icon: NSImage?
    private var cache: [String: NSImage] = [:]
    private var showingDengzai = false
    private var observer: NSObjectProtocol?
    private var iconSelection: AnyCancellable?

    private init() {
        if let app = NSWorkspace.shared.frontmostApplication { adopt(app) }
        observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            MainActor.assumeIsolated { self?.adopt(app) }
        }
        iconSelection = AppIconStore.shared.$selected.removeDuplicates().dropFirst().sink { [weak self] choice in
            guard let self, self.showingDengzai else { return }
            self.icon = Self.downscaled(AppIconStore.shared.image(for: choice))
        }
    }

    private func adopt(_ app: NSRunningApplication) {
        let ownApp = app.processIdentifier == ProcessInfo.processInfo.processIdentifier
        let id = app.bundleIdentifier ?? "pid.\(app.processIdentifier)"
        guard id != bundleID || ownApp != showingDengzai else { return }
        showingDengzai = ownApp
        if ownApp {
            let icons = AppIconStore.shared
            icon = Self.downscaled(icons.image(for: icons.selected))
        } else {
            if cache[id] == nil, let source = app.icon { cache[id] = Self.downscaled(source) }
            icon = cache[id]
        }
        name = ownApp ? L("灯仔") : app.localizedName
        bundleID = id
    }

    /// Rendered once at 32×32 px so the 16pt slot draws a pre-sized bitmap on Retina.
    private static func downscaled(_ source: NSImage) -> NSImage {
        let px = 32
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return source }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        source.draw(in: NSRect(x: 0, y: 0, width: px, height: px), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: NSSize(width: 16, height: 16))
        image.addRepresentation(rep)
        return image
    }
}

/// Pixel snake guarding the current app. Each presence mood has its own stepped idle loop.
struct HissoryNotchMascot: View {
    let color: Color
    @ObservedObject private var store = ForegroundAppIconStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var visibility = WindowVisibilityState()
    @State private var shown: NSImage? = ForegroundAppIconStore.shared.icon
    @State private var tucked: CGFloat = 0
    @State private var arrive: CGFloat = 0
    @State private var lift: CGFloat = 0
    @State private var generation = 0
    @ObservedObject private var presence = SnakePresenceState.shared

    /// Layout width ends at the snake's outline so the notch's right inset matches the left one.
    static let size = CGSize(width: 22, height: 20)
    /// Drawing area; the extra 4pt on the right only holds the sleeping "z" and overflows the layout.
    static let canvas = CGSize(width: 26, height: 20)

    var body: some View {
        // Stepped frames keep the pixels on the grid; the loop pauses while hidden or with Reduce Motion.
        TimelineView(.animation(minimumInterval:presence.mood == .peeking ? 0.2 : 0.5,paused:!visibility.visible || reduceMotion)) { context in
            HissoryMascotFrame(color:color,icon:shown,tucked:tucked,arrive:arrive,lift:lift,
                mood:presence.mood,frame:reduceMotion ? 0 : Int(context.date.timeIntervalSinceReferenceDate / (presence.mood == .peeking ? 0.2 : 0.5)))
        }
            .background(WindowVisibilityReader(state:visibility))
            .onChange(of:store.icon) { _ in swap() }
            .onDisappear { cancel() }
            .onChange(of:visibility.visible) { visible in if !visible { cancel() } }
            .onChange(of:reduceMotion) { reduced in if reduced { cancel() } }
    }

    private func swap() {
        let next = store.icon
        generation += 1
        let token = generation
        guard visibility.visible, !reduceMotion else { reset(to:next); return }
        // A small bite and nod accompanies the change to the newest app icon.
        withAnimation(.easeInOut(duration:0.16)) { tucked = 1; arrive = 0; lift = -0.5 }
        DispatchQueue.main.asyncAfter(deadline:.now() + 0.16) {
            guard token == generation else { return }
            var transaction = Transaction(); transaction.disablesAnimations = true
            withTransaction(transaction) { shown = next; tucked = 0; arrive = 1 }
            withAnimation(.spring(response:0.28,dampingFraction:0.78)) { arrive = 0; lift = 1 }
            DispatchQueue.main.asyncAfter(deadline:.now() + 0.15) {
                guard token == generation else { return }
                withAnimation(.spring(response:0.3,dampingFraction:0.85)) { lift = 0 }
            }
        }
    }

    private func cancel() {
        generation += 1
        reset(to:store.icon)
    }

    private func reset(to icon:NSImage?) {
        var transaction = Transaction(); transaction.disablesAnimations = true
        withTransaction(transaction) { shown = icon; tucked = 0; arrive = 0; lift = 0 }
    }

    var accessibilityText: String {
        LF("小蛇叼着%@的图标；切换 App 时轻轻咬合并换上新图标。点击查看使用记录，可拖到屏幕左右侧。", store.name ?? L("当前 App"))
    }
}

/// Pixel snake guarding the frontmost app icon: its body wraps the icon's right and bottom edges and the head
/// peeks over the top-right corner. Moods:
/// - peeking (just switched app): head pops up and the tongue flicks toward the new icon.
/// - roaming (normal use): head glances at the icon now and then, with an occasional blink.
/// - settled (10+ min in one app): head rests on the corner, tail tip wags slowly, slow blinks.
/// - sleeping (idle or unavailable session): head tucked down, eye closed, pixel "z" drifts up.
struct HissoryMascotFrame: View {
    let color: Color
    let icon: NSImage?
    var tucked: CGFloat = 0
    var arrive: CGFloat = 0
    var lift: CGFloat = 0
    var mood: SnakeMood = .roaming
    var frame: Int = 0
    private var bite:CGFloat { max(tucked,arrive) }
    static let iconRect = CGRect(x:1,y:1,width:14.5,height:14.5)
    static let eye = (x:15,y:2)

    /// Whole-cell offsets for the head and tail, plus overlays, for the current mood and frame.
    private struct Pose { var head=(x:0,y:0); var tail=0; var eye=true; var tongue=false; var z:Int?=nil }
    private var pose:Pose {
        var p = Pose()
        switch mood {
        case .peeking:
            let f = frame % 6
            p.head.y = f < 3 ? -1 : 0
            p.tongue = f == 1 || f == 3
        case .roaming:
            let f = frame % 12
            if f == 4 || f == 5 { p.head.x = -1 }
            p.eye = f != 9
        case .settled:
            let f = frame % 16
            p.head.y = 1
            p.tail = f % 4 < 2 ? 0 : -1
            p.eye = f != 12 && f != 13
        case .sleeping:
            p.head.y = 2; p.eye = false
            p.z = frame % 6
        }
        return p
    }

    var body:some View {
        let p = pose
        ZStack(alignment:.topLeading) {
            Color.clear
            appIcon
            Canvas { context,_ in
                let base = NSColor(color).usingColorSpace(.deviceRGB) ?? .white
                let fill = Color(nsColor:base), light = Self.mix(base,.white,0.45), dark = Self.mix(base,.black,0.3), ink = Self.mix(base,.black,0.78)
                func cell(_ x:Int,_ y:Int,_ c:Color) { context.fill(Path(CGRect(x:x,y:y,width:1,height:1)),with:.color(c)) }
                let on = Self.cells
                func draw(_ part:(Int)->Bool,dx:Int,dy:Int) {
                    for key in Self.outline where part(key) { cell(key % 100 + dx,key / 100 + dy,ink) }
                    for key in on where part(key) {
                        cell(key % 100 + dx,key / 100 + dy,!on.contains(key - 100) ? light : !on.contains(key + 100) ? dark : fill)
                    }
                }
                let isHead = { (k:Int) in Self.head.contains(k) }, isTail = { (k:Int) in Self.tail.contains(k) }
                draw({ !isHead($0) && !isTail($0) },dx:0,dy:0)
                draw(isTail,dx:0,dy:p.tail)
                // Lifting or glancing would open a gap at the neck, so the resting head stays underneath as filler.
                if p.head.y < 0 || p.head.x != 0 { draw(isHead,dx:0,dy:0) }
                draw(isHead,dx:p.head.x,dy:p.head.y)
                let ex = Self.eye.x+p.head.x, ey = Self.eye.y+p.head.y
                if p.eye { cell(ex,ey,.white); cell(ex,ey+1,ink) } else { cell(ex,ey+1,ink); cell(ex+1,ey+1,ink) }
                if p.tongue {
                    let red = Color(red:0.93,green:0.3,blue:0.36)
                    cell(13+p.head.x,3+p.head.y,red); cell(12+p.head.x,3+p.head.y,red)
                    cell(11+p.head.x,2+p.head.y,red); cell(11+p.head.x,4+p.head.y,red)
                }
                if let z = p.z {
                    // A 4×4 "z" rising from beside the head and fading out.
                    let zx = 21 + z/3, zy = 6 - z
                    let tone = fill.opacity(1 - Double(z) * 0.14)
                    for (dx,dy) in [(0,0),(1,0),(2,0),(3,0),(2,1),(1,2),(0,3),(1,3),(2,3),(3,3)] { cell(zx+dx,zy+dy,tone) }
                }
            }
            .frame(width:HissoryNotchMascot.canvas.width,height:HissoryNotchMascot.canvas.height)
            .offset(x:lift * 0.5,y:-bite - lift * 0.5)
        }
        .frame(width:HissoryNotchMascot.size.width,height:HissoryNotchMascot.size.height,alignment:.topLeading)
    }

    private static func mix(_ c:NSColor,_ t:NSColor,_ a:CGFloat)->Color {
        let t = t.usingColorSpace(.deviceRGB) ?? t
        return Color(red:c.redComponent*(1-a)+t.redComponent*a,green:c.greenComponent*(1-a)+t.greenComponent*a,blue:c.blueComponent*(1-a)+t.blueComponent*a)
    }

    /// Spine from head to tail with a body radius per point; filled cells are keys y*100+x.
    private static let cells:Set<Int> = {
        let spine:[(CGPoint,CGFloat)] = [(CGPoint(x:16.5,y:3),2.8),(CGPoint(x:19.2,y:6),1.6),(CGPoint(x:19.2,y:16),1.5),(CGPoint(x:16.5,y:18.4),1.3),(CGPoint(x:4,y:18.4),0.6)]
        var samples:[(CGPoint,CGFloat)] = []
        for i in 0..<(spine.count-1) {
            let (a,ra) = spine[i], (b,rb) = spine[i+1]
            for s in 0..<24 { let t = CGFloat(s)/24; samples.append((CGPoint(x:a.x+(b.x-a.x)*t,y:a.y+(b.y-a.y)*t),ra+(rb-ra)*t)) }
        }
        samples.append(spine[spine.count-1])
        var on = Set<Int>()
        for y in 0..<20 { for x in 0..<34 {
            let p = CGPoint(x:CGFloat(x)+0.5,y:CGFloat(y)+0.5)
            if samples.contains(where:{ hypot($0.0.x-p.x,$0.0.y-p.y) <= $0.1 }) { on.insert(y*100+x) }
        } }
        return on
    }()
    private static let outline:[Int] = {
        var result:[Int] = []
        for y in 0..<20 { for x in 0..<34 where !cells.contains(y*100+x) {
            if [y*100+x-1,y*100+x+1,(y-1)*100+x,(y+1)*100+x].contains(where:{ cells.contains($0) }) { result.append(y*100+x) }
        } }
        return result
    }()
    /// Head = everything above the neck; tail = the thin end under the icon. Outline cells move with them.
    private static let head:Set<Int> = Set((cells.map { $0 } + outline).filter { $0 / 100 <= 5 && $0 % 100 >= 12 })
    private static let tail:Set<Int> = Set((cells.map { $0 } + outline).filter { $0 % 100 <= 7 && $0 / 100 >= 16 })

    private var appIcon:some View {
        Group {
            if let icon { Image(nsImage:icon).resizable().interpolation(.high) }
            else { RoundedRectangle(cornerRadius:3).fill(color.opacity(0.65)) }
        }
        .frame(width:Self.iconRect.width,height:Self.iconRect.height)
        .clipShape(RoundedRectangle(cornerRadius:3.4,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:3.4,style:.continuous).strokeBorder(color,lineWidth:1))
        .scaleEffect(1 - bite * 0.2)
        .opacity(mood == .sleeping ? 0.55 * (1 - bite) : 1 - bite)
        .offset(x:Self.iconRect.minX,y:Self.iconRect.minY)
    }
}
