import AppKit
import SwiftUI

extension Notification.Name { static let toggleHissory = Notification.Name("Dengzai.ToggleHissory") }
struct HissoryControl: View {
    var body: some View {
        Button { NotificationCenter.default.post(name:.toggleHissory,object:nil) } label: {
            Image(systemName:"clock.arrow.circlepath").font(.system(size:15)).frame(width:24,height:28)
        }.buttonStyle(ClockToolButtonStyle()).accessibilityLabel("撑开 Hissory 小蛇")
    }
}
enum HissoryDockGeometry {
    static let size = NSSize(width:26,height:72)
    static func docked(in area:NSRect,centerY:CGFloat) -> NSRect {
        HissoryDockTarget.edgeFrame(screen:area,visible:area,side:.left,y:centerY)
    }
    static func expanded(in area:NSRect,preferred:NSRect?) -> NSRect {
        let size = NSSize(width:280,height:min(680,area.height-24))
        let origin = preferred?.origin ?? NSPoint(x:area.minX+60,y:area.midY)
        return NSRect(x:min(max(area.minX+8,origin.x),area.maxX-size.width-8),y:min(max(area.minY+8,origin.y),area.maxY-size.height-8),width:size.width,height:size.height)
    }
}
@MainActor final class HissorySidebarController:NSObject,NSWindowDelegate {
    let tracker = HissoryTracker()
    private let model:ClockModel
    private var panel:ControlFloatingPanel?
    private var host:NotchHostingView<AnyView>?
    private var visible = false
    private var detail = false
    private var summary = false
    private var dragging = false
    private var dragOffset = NSPoint.zero
    private var positioning = false
    private var centerY:CGFloat?
    private var expandedFrame:NSRect?
    private weak var screen:NSScreen?
    private var state:HissoryDockState { .shared }
    init(model:ClockModel) {
        self.model = model; super.init(); tracker.demo = true
        state.controller = self
    }
    func setClockVisible(_ value:Bool,screen:NSScreen?) {
        visible = value
        if !dragging { self.screen = screen }
        guard value else { panel?.orderOut(nil); return }
        refresh()
    }
    func toggle() {
        if detail { detail = false; summary = false }
        else { summary.toggle() }
        refresh()
    }
    func drag(to point:NSPoint,ended:Bool) {
        let starting = !dragging
        if starting {
            let source = state.side == .notch ? state.notchFrame : (panel?.frame ?? .zero)
            dragOffset = NSPoint(x:point.x-source.minX,y:point.y-source.minY)
        }
        dragging = !ended; summary = false; detail = false
        let targetScreen = NSScreen.screens.first { $0.frame.contains(point) } ?? screen ?? NSScreen.main
        guard let targetScreen else { return }
        screen = targetScreen; centerY = point.y
        if ended {
            state.side = HissoryDockTarget.side(point:point,screen:targetScreen.frame,notch:NotchPreferences.shared.enabled ? state.notchFrame : .zero)
            refresh()
        } else {
            ensurePanel()
            if starting && state.side == .notch {
                host?.rootView = AnyView(HissoryEatingSnake(color:.white,accent:.gray).padding(4).background(.black).overlay(HissoryPointerSurface(embedded:false)))
                panel?.setContentSize(NSSize(width:30,height:20))
            }
            // Side docks keep their existing host and shape for the whole drag.
            // No rehosting or size jump on the first pointer movement.
            panel?.setFrameOrigin(NSPoint(x:point.x-dragOffset.x,y:point.y-dragOffset.y))
            panel?.orderFrontRegardless()
        }
    }
    private func ensurePanel() {
        guard panel == nil else { return }
        let panel = ControlFloatingPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.title = "Hissory · 灯仔"; panel.isOpaque = false; panel.backgroundColor = .clear
        panel.isReleasedWhenClosed = false; panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        panel.cancel = { [weak self] in self?.summary = false; self?.detail = false; self?.refresh() }
        panel.delegate = self
        let host = NotchHostingView(rootView:AnyView(EmptyView())); host.sizingOptions = []
        panel.contentView = host; self.panel = panel; self.host = host
    }
    private func refresh() {
        guard visible,!dragging else { return }
        if state.side == .notch && !NotchPreferences.shared.enabled { state.side = .left }
        if state.side == .notch && !summary && !detail { panel?.orderOut(nil); return }
        ensurePanel()
        guard let panel,let screen = screen ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        positioning = true; defer { positioning = false }
        panel.isMovableByWindowBackground = detail; panel.hasShadow = detail || summary
        if detail {
            host?.rootView = AnyView(HissoryContentView(tracker:tracker,collapse:{ [weak self] in self?.detail = false; self?.summary = false; self?.refresh() }))
            panel.setFrame(HissoryDockGeometry.expanded(in:area,preferred:expandedFrame),display:true)
        } else if summary {
            host?.rootView = AnyView(HissorySnakeSummary(tracker:tracker,right:state.side == .right,open:{ [weak self] in self?.detail = true; self?.summary = false; self?.refresh() },collapse:{ [weak self] in self?.summary = false; self?.refresh() }))
            let width:CGFloat = 188,height:CGFloat = 154
            let x = state.side == .right ? screen.frame.maxX-width : state.side == .notch ? min(area.maxX-width,state.notchFrame.midX-width/2) : screen.frame.minX
            let y = state.side == .notch ? area.maxY-height-8 : min(max(area.midY,centerY ?? area.midY),area.maxY-height-8)
            panel.setFrame(NSRect(x:x,y:y,width:width,height:height),display:true)
        } else {
            host?.rootView = AnyView(HissoryEatingSnake(color:.white.opacity(0.9),accent:.gray).padding(3).background(.black).clipShape(RoundedRectangle(cornerRadius:6)).overlay(HissoryPointerSurface(embedded:false)))
            panel.setFrame(HissoryDockTarget.edgeFrame(screen:screen.frame,visible:area,side:state.side,y:centerY ?? area.maxY-100),display:true)
        }
        panel.orderFrontRegardless()
    }
    func windowDidMove(_ notification:Notification) { if detail && !positioning { expandedFrame = panel?.frame } }
    func stop() { panel?.orderOut(nil) }
}
struct HissorySnakeSummary:View {
    @ObservedObject var tracker:HissoryTracker
    let right:Bool
    let open:()->Void
    let collapse:()->Void
    var body:some View {
        VStack(alignment:right ? .trailing : .leading,spacing:10) {
            HStack {
                Text("HISSORY").font(.system(size:10,weight:.bold,design:.monospaced))
                Spacer()
                Button(action:collapse) { Image(systemName:right ? "chevron.right" : "chevron.left") }.buttonStyle(.plain)
            }
            let previous = tracker.demoSessions.dropLast().last!
            let current = tracker.demoSessions.last!
            Text(previous.app+" · "+hissoryDurationText(previous.duration)).font(.system(size:11,design:.monospaced))
            Text("记录中 · "+current.app).font(.system(size:10,design:.monospaced)).foregroundStyle(.gray)
            Button(action:open) {
                HStack(spacing:8) {
                    HissoryEatingSnake(color:.white,accent:.gray).frame(width:30,height:20)
                    Text("循迹入场").font(.system(size:11,weight:.semibold,design:.monospaced))
                    Image(systemName:right ? "arrow.left" : "arrow.right")
                }.padding(8).frame(maxWidth:.infinity).background(.white.opacity(0.08),in:RoundedRectangle(cornerRadius:6))
            }.buttonStyle(.plain).accessibilityLabel("进入 Hissory 看板")
        }.padding(12).foregroundStyle(.white).background(.black).clipShape(RoundedRectangle(cornerRadius:10))
    }
}
