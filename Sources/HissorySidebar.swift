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
    private var dragSide:HissoryDockSide = .left
    private var dragReturned = false
    private var dragSourceHost:NotchHostingView<AnyView>?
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
        if !detail, state.side != .notch, let panel { centerY = panel.frame.midY }
        if detail { detail = false; summary = false }
        else if state.side == .notch {
            expandedFrame = nil; detail = true; summary = false
        }
        else { summary.toggle() }
        refresh()
    }
    func drag(to point:NSPoint,ended:Bool) {
        let starting = !dragging
        let targetScreen = NSScreen.screens.first { $0.frame.contains(point) } ?? screen ?? NSScreen.main
        guard let targetScreen else { return }
        if starting {
            dragReturned = false
            dragSide = state.side == .notch ? (point.x < targetScreen.frame.midX ? .left : .right) : state.side
            let source = state.side == .notch ? state.notchFrame : (panel?.frame ?? .zero)
            dragOffset = NSPoint(x:point.x-source.minX,y:point.y-source.minY)
            detail = false
        }
        screen = targetScreen; centerY = point.y
        dragging = !ended
        let inMenu = NotchPreferences.shared.enabled && point.y >= targetScreen.frame.maxY-max(NSStatusBar.system.thickness,targetScreen.safeAreaInsets.top)
        if inMenu || dragReturned {
            if let host { panel?.contentView = host }
            if ended { dragSourceHost = nil }
            dragReturned = true
            state.side = .notch
            panel?.orderOut(nil)
            if ended { dragging = false; refresh() }
            return
        }
        state.side = dragSide
        if ended {
            if let host { panel?.contentView = host }
            dragSourceHost = nil
            state.side = point.x < targetScreen.frame.midX ? .left : .right
            dragging = false
            refresh()
        } else {
            ensurePanel()
            if starting {
                // Preserve the original pointer view for the ongoing gesture.
                dragSourceHost = host
                let device = NotchHostingView(rootView:AnyView(HissoryPocketDevice(accent:Color(hex:model.theme.glow))))
                device.sizingOptions = []
                panel?.contentView = device
                panel?.setContentSize(HissoryPocketDevice.size)
                dragOffset = NSPoint(x:HissoryPocketDevice.size.width/2,y:HissoryPocketDevice.size.height/2)
            }
            let x = point.x-dragOffset.x
            let y = min(max(targetScreen.visibleFrame.minY,point.y-dragOffset.y),targetScreen.frame.maxY-HissoryPocketDevice.size.height)
            panel?.setFrameOrigin(NSPoint(x:x,y:y))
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
        host?.wantsLayer = true
        host?.layer?.cornerRadius = detail ? 16 : 0
        host?.layer?.masksToBounds = detail
        if detail {
            host?.rootView = AnyView(HissoryContentView(tracker:tracker,collapse:{ [weak self] in
                guard let self else { return }
                self.centerY = self.panel?.frame.midY
                self.detail = false; self.summary = false; self.refresh()
            }))
            let preferred = expandedFrame ?? NSRect(x:panel.frame.midX-140,y:(centerY ?? area.midY)-min(680,area.height-24)/2,width:280,height:min(680,area.height-24))
            panel.setFrame(HissoryDockGeometry.expanded(in:area,preferred:preferred),display:true)
        } else if summary {
            host?.rootView = AnyView(HissoryDockView(model:model,previous:tracker.demoSessions.dropLast().last!,current:tracker.demoSessions.last!,summary:true,right:state.side == .right,expand:{ [weak self] in self?.detail = true; self?.summary = false; self?.refresh() }))
            let width:CGFloat = 44,height:CGFloat = 166
            let x = state.side == .right ? screen.frame.maxX-width : state.side == .notch ? min(area.maxX-width,state.notchFrame.midX-width/2) : screen.frame.minX
            let y = state.side == .notch ? area.maxY-height-8 : min(max(area.minY+8,(centerY ?? area.midY)-height/2),area.maxY-height-8)
            panel.setFrame(NSRect(x:x,y:y,width:width,height:height),display:true)
        } else {
            host?.rootView = AnyView(HissoryDockView(model:model,previous:tracker.demoSessions.dropLast().last!,current:tracker.demoSessions.last!,right:state.side == .right,expand:{ }))
            panel.setFrame(HissoryDockTarget.edgeFrame(screen:screen.frame,visible:area,side:state.side,y:centerY ?? area.maxY-100),display:true)
        }
        panel.orderFrontRegardless()
    }
    func windowDidMove(_ notification:Notification) { if detail && !positioning { expandedFrame = panel?.frame } }
    func stop() { panel?.orderOut(nil) }
}
