import AppKit
import SwiftUI

enum HissoryDockGeometry {
    static let size = NSSize(width:18,height:72)
    static let summarySize = NSSize(width:36,height:154)
    static let entryDiameter:CGFloat = 32
    static let shoulderDepth:CGFloat = 12
    static let summaryContentInset:CGFloat = shoulderDepth + 8
    static let summarySectionGap:CGFloat = 8
    static let summarySnakeHeight:CGFloat = 46
    private static let entryGap:CGFloat = 5-shoulderDepth

    static func edge(in screen:NSRect,visible:NSRect,side:HissoryDockSide,centerY:CGFloat) -> NSRect {
        let x = side == .right ? screen.maxX-size.width : screen.minX
        return NSRect(x:x,y:min(max(visible.minY+8,centerY-size.height/2),visible.maxY-size.height-8),width:size.width,height:size.height)
    }
    static func summaryFrames(in screen:NSRect,visible:NSRect,side:HissoryDockSide,centerY:CGFloat) -> (body:NSRect,entry:NSRect) {
        let x = side == .right ? screen.maxX-summarySize.width : screen.minX
        let y = min(max(visible.minY+8+entryDiameter+entryGap,centerY-summarySize.height/2),visible.maxY-summarySize.height-8)
        let body = NSRect(origin:NSPoint(x:x,y:y),size:summarySize)
        return (body,NSRect(x:body.midX-entryDiameter/2,y:y-entryGap-entryDiameter,width:entryDiameter,height:entryDiameter))
    }
    static func expanded(in area:NSRect,preferred:NSRect?) -> NSRect {
        let size = NSSize(width:260,height:min(450,area.height-24))
        let origin = preferred?.origin ?? NSPoint(x:area.minX+60,y:area.midY)
        return NSRect(x:min(max(area.minX+8,origin.x),area.maxX-size.width-8),y:min(max(area.minY+8,origin.y),area.maxY-size.height-8),width:size.width,height:size.height)
    }
}
/// The records panel is shared; only the companion bar can detach its snake.
@MainActor final class HissorySidebarController:NSObject,NSWindowDelegate {
    let tracker: HissoryTracker
    private let defaults:UserDefaults
    private var panel:ControlFloatingPanel?
    private var host:NotchHostingView<AnyView>?
    private var visible = false
    private(set) var detail = false
    private var positioning = false
    private var expandedFrame:NSRect?
    private weak var screen:NSScreen?
    private let model:ClockModel
    private var companion = false
    private var edgePanel:ControlFloatingPanel?
    private var entryPanel:ControlFloatingPanel?
    private var dragPanel:ControlFloatingPanel?
    private var edgePresentation:(HissoryDockSide,Bool)?
    private var summary = false
    private var dragOrigin:HissoryDockSide?
    private var returned = false
    private var centerY:CGFloat?
    private weak var dockScreen:NSScreen?
    private var dock:HissoryDockState { .shared }

    init(model:ClockModel? = nil,tracker:HissoryTracker? = nil,defaults:UserDefaults = .standard) {
        self.defaults = defaults; self.model = model ?? ClockModel(); self.tracker = tracker ?? HissoryTracker(); super.init()
        HissoryDockState.shared.controller = self
        NotificationCenter.default.addObserver(self,selector:#selector(closeForOtherPanel(_:)),name:CompanionPanelEvent.willShow,object:nil)
    }
    func setClockVisible(_ value:Bool,screen:NSScreen?,companion:Bool = false) {
        visible = value
        self.screen = screen
        self.companion = value && companion
        if !self.companion { summary = false; cancelDrag() }
        refresh()
    }
    @objc private func closeForOtherPanel(_ notification: Notification) {
        guard notification.object as AnyObject? !== self, detail || summary else { return }
        detail = false; summary = false; refresh()
    }
    /// Notch snake and clock screen: one click opens the records, the next closes them.
    func toggle() {
        guard visible else { return }
        if detail { detail = false; refresh() } else { expand() }
    }
    func expand() {
        guard visible else { return }
        NotificationCenter.default.post(name:CompanionPanelEvent.willShow,object:self)
        detail = true; summary = false; refresh()
        panel?.makeKey()
    }
    var expandedVisible:Bool { visible && detail && (panel?.isVisible ?? false) }
    func tapSnake(embedded:Bool) {
        if embedded { toggle(); return }
        guard companion else { return }
        if !summary { NotificationCenter.default.post(name:CompanionPanelEvent.willShow,object:self) }
        summary.toggle()
        refreshEdge()
        if summary { edgePanel?.makeKey() }
    }
    private func setSide(_ side:HissoryDockSide) {
        if dock.side != side { dock.side = side }
    }
    func resetDock() {
        guard dock.side != .notch || dragOrigin != nil else { return }
        cancelDrag()
        summary = false
        setSide(.notch)
        refreshEdge()
    }
    func drag(to point:NSPoint,fromNotch:Bool,ended:Bool) {
        guard companion, let target = NSScreen.screens.first(where:{ $0.frame.contains(point) }) ?? dockScreen ?? screen ?? NSScreen.main else { return }
        if dragOrigin == nil {
            dragOrigin = dock.side
            returned = false
            detail = false; panel?.orderOut(nil)
            edgePanel?.orderOut(nil); entryPanel?.orderOut(nil)
        }
        let top = target.frame.maxY
        let inMenu = point.y >= top-max(NSStatusBar.system.thickness,target.safeAreaInsets.top) && point.y <= top
        if returned || (inMenu && (!fromNotch || dock.side != .notch || ended)) {
            returned = true
            setSide(.notch)
            summary = false
            dragPanel?.orderOut(nil)
        } else if !inMenu {
            let side:HissoryDockSide = point.x < target.frame.midX ? .left : .right
            setSide(side)
            if ended { dockScreen = target; centerY = point.y }
            else { showDrag(at:point) }
        }
        if ended {
            dragOrigin = nil
            dragPanel?.orderOut(nil)
            refreshEdge()
        }
    }
    func cancelDrag() {
        guard let origin = dragOrigin else { return }
        dragOrigin = nil
        if !returned { setSide(origin) }
        dragPanel?.orderOut(nil)
        refreshEdge()
    }
    private func makeDockPanel(title:String) -> ControlFloatingPanel {
        let panel = ControlFloatingPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.title = title; panel.isOpaque = false; panel.backgroundColor = .clear
        panel.isReleasedWhenClosed = false; panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        return panel
    }
    private func showDrag(at point:NSPoint) {
        if dragPanel == nil {
            let panel = makeDockPanel(title:L("拖动时间小蛇 · 灯仔"))
            panel.ignoresMouseEvents = true; panel.hasShadow = true
            let host = NotchHostingView(rootView:HissoryPocketDevice(accent:Color(hex:model.theme.glow)))
            host.sizingOptions = []
            panel.contentView = host
            dragPanel = panel
        }
        let size = HissoryPocketDevice.size
        dragPanel?.setFrame(NSRect(x:point.x-size.width/2,y:point.y-size.height/2,width:size.width,height:size.height),display:true)
        dragPanel?.orderFrontRegardless()
    }
    private func refreshEdge() {
        let side = dock.side
        guard companion, !detail, dragOrigin == nil, side != .notch, let screen = dockScreen ?? screen ?? NSScreen.main else {
            edgePanel?.orderOut(nil); entryPanel?.orderOut(nil); return
        }
        if edgePanel == nil {
            let panel = makeDockPanel(title:L("侧边小蛇 · 灯仔"))
            panel.cancel = { [weak self] in self?.summary = false; self?.refreshEdge() }
            edgePanel = panel
        }
        if edgePresentation.map({ $0 != (side,summary) }) ?? true {
            let host = NotchHostingView(rootView:HissoryLiveDockView(model:model,tracker:tracker,summary:summary,right:side == .right))
            host.sizingOptions = []
            edgePanel?.contentView = host
            edgePanel?.hasShadow = summary
            edgePresentation = (side,summary)
        }
        let area = screen.visibleFrame
        let y = centerY ?? area.maxY-100
        if summary {
            let frames = HissoryDockGeometry.summaryFrames(in:screen.frame,visible:area,side:side,centerY:y)
            edgePanel?.setFrame(frames.body,display:true)
            if entryPanel == nil {
                let panel = makeDockPanel(title:L("时间小蛇入口 · 灯仔"))
                let host = NotchHostingView(rootView:HissoryDockEntry(model:model,expand:{ [weak self] in self?.expand() }))
                host.sizingOptions = []
                panel.contentView = host
                entryPanel = panel
            }
            entryPanel?.setFrame(frames.entry,display:true)
            entryPanel?.orderFrontRegardless()
        } else {
            entryPanel?.orderOut(nil)
            edgePanel?.setFrame(HissoryDockGeometry.edge(in:screen.frame,visible:area,side:side,centerY:y),display:true)
        }
        edgePanel?.orderFrontRegardless()
    }
    private func ensurePanel() {
        guard panel == nil else { return }
        let panel = ControlFloatingPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.title = L("时间小蛇 · 灯仔"); panel.isOpaque = false; panel.backgroundColor = .clear
        panel.isReleasedWhenClosed = false; panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        panel.cancel = { [weak self] in self?.detail = false; self?.refresh() }
        panel.delegate = self
        panel.isMovableByWindowBackground = true; panel.hasShadow = true
        let host = NotchHostingView(rootView:AnyView(EmptyView())); host.sizingOptions = []
        host.wantsLayer = true; host.layer?.cornerRadius = 16; host.layer?.masksToBounds = true
        panel.contentView = host; self.panel = panel; self.host = host
    }
    private func refresh() {
        refreshEdge()
        guard visible, detail else { panel?.orderOut(nil); return }
        ensurePanel()
        guard let panel,let screen = screen ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        positioning = true; defer { positioning = false }
        host?.rootView = AnyView(HissoryContentView(tracker:tracker,collapse:{ [weak self] in
            self?.detail = false; self?.refresh()
        }).defaultAppStorage(defaults))
        let preferred = expandedFrame ?? NSRect(x:area.midX-130,y:area.midY-min(450,area.height-24)/2,width:260,height:min(450,area.height-24))
        panel.setFrame(HissoryDockGeometry.expanded(in:area,preferred:preferred),display:true)
        panel.orderFrontRegardless()
    }
    func windowDidMove(_ notification:Notification) { if detail && !positioning { expandedFrame = panel?.frame } }
    func stop() {
        setClockVisible(false,screen:nil)
        tracker.stop()
        NotificationCenter.default.removeObserver(self)
    }
}

#if !UNIT_TEST
extension HissorySidebarController {
    func preparePluginRemoval(screen: NSScreen?) async throws {
        setClockVisible(false, screen: screen)
        try await tracker.stopPlugin()
    }
}
#endif
