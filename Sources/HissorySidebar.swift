import AppKit
import SwiftUI

extension Notification.Name { static let toggleHissory = Notification.Name("Dengzai.ToggleHissory") }

enum HissoryDockGeometry {
    static let size = NSSize(width:18,height:72)
    static let summarySize = NSSize(width:36,height:154)
    static let entryDiameter:CGFloat = 32
    static let shoulderDepth:CGFloat = 12
    static let summaryContentInset:CGFloat = shoulderDepth + 8
    static let summarySectionGap:CGFloat = 8
    static let summarySnakeHeight:CGFloat = 46
    static let entryVisualGap:CGFloat = 5
    // The contour ends above the body's frame at the button's centerline.
    // Overlap only the transparent shoulder area to keep the visible gap compact.
    static let entryGap:CGFloat = entryVisualGap - shoulderDepth
    static func summaryFrames(screen:NSRect,visible:NSRect,side:HissoryDockSide,centerY:CGFloat) -> (body:NSRect,entry:NSRect) {
        // Clamp the whole assembly, keeping the summary centered on the snake
        // whenever there is enough space below it for the detached entry.
        let x = side == .right ? screen.maxX-summarySize.width : screen.minX
        let y = min(max(visible.minY+8+entryDiameter+entryGap,centerY-summarySize.height/2),visible.maxY-summarySize.height-8)
        let body = NSRect(origin:NSPoint(x:x,y:y),size:summarySize)
        let entry = NSRect(x:body.midX-entryDiameter/2,y:y-entryGap-entryDiameter,width:entryDiameter,height:entryDiameter)
        return (body,entry)
    }
    static func docked(in area:NSRect,centerY:CGFloat) -> NSRect {
        HissoryDockTarget.edgeFrame(screen:area,visible:area,side:.left,y:centerY)
    }
    static func expanded(in area:NSRect,preferred:NSRect?) -> NSRect {
        let size = NSSize(width:260,height:min(450,area.height-24))
        let origin = preferred?.origin ?? NSPoint(x:area.minX+60,y:area.midY)
        return NSRect(x:min(max(area.minX+8,origin.x),area.maxX-size.width-8),y:min(max(area.minY+8,origin.y),area.maxY-size.height-8),width:size.width,height:size.height)
    }
}
@MainActor final class HissorySidebarController:NSObject,NSWindowDelegate {
    let tracker: HissoryTracker
    private let model:ClockModel
    private let flights:FlightStore
    private let defaults:UserDefaults
    private var panel:ControlFloatingPanel?
    private var entryPanel:ControlFloatingPanel?
    private var host:NotchHostingView<AnyView>?
    private var visible = false
    /// False while the clock screen carries the snake; only the records panel may open then.
    private var docked = true
    private(set) var detail = false
    private(set) var summary = false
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
    init(model:ClockModel,tracker:HissoryTracker? = nil,flights:FlightStore? = nil,defaults:UserDefaults = .standard) {
        self.defaults = defaults; self.model = model; self.tracker = tracker ?? HissoryTracker(); self.flights = flights ?? .shared; super.init()
        state.controller = self
        NotificationCenter.default.addObserver(self,selector:#selector(toggleForTimeFloat),name:FlightWindowController.willShowFlight,object:nil)
        self.tracker.isResting = { [weak store = self.flights] in store?.resting ?? false }
    }
    func setClockVisible(_ value:Bool,screen:NSScreen?,docked:Bool = true) {
        visible = value
        self.docked = docked
        if !dragging { self.screen = state.side == .notch ? screen : (panel?.screen ?? screen) }
        guard value else { panel?.orderOut(nil); entryPanel?.orderOut(nil); return }
        refresh()
    }
    @objc private func toggleForTimeFloat() {
        guard detail || summary else { return }
        detail = false; summary = false; refresh()
    }
    func toggle() {
        guard visible else { return }
        if !detail && !summary { NotificationCenter.default.post(name:FlightWindowController.willShowTime,object:self) }
        if !detail, state.side != .notch, let panel { centerY = panel.frame.midY }
        if detail { detail = false; summary = false }
        else if state.side == .notch {
            expandedFrame = nil; detail = true; summary = false
        }
        else { summary.toggle() }
        refresh()
    }
    func expand() {
        guard visible else { return }
        NotificationCenter.default.post(name:FlightWindowController.willShowTime,object:self)
        detail = true; summary = false; refresh()
    }
    /// Records panel from the clock screen: one click opens it, the next closes it.
    func toggleRecords() {
        if detail { detail = false; summary = false; refresh(); return }
        visible = true
        NotificationCenter.default.post(name:FlightWindowController.willShowTime,object:self)
        detail = true; summary = false; refresh()
    }
    var expandedVisible:Bool { visible && (detail || summary) && (panel?.isVisible ?? false) }
    func drag(to point:NSPoint,ended:Bool) {
        let starting = !dragging
        let targetScreen = NSScreen.screens.first { $0.frame.contains(point) } ?? screen ?? NSScreen.main
        guard let targetScreen else { return }
        if starting {
            entryPanel?.orderOut(nil)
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
        panel.title = "时间小蛇 · 灯仔"; panel.isOpaque = false; panel.backgroundColor = .clear
        panel.isReleasedWhenClosed = false; panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        panel.cancel = { [weak self] in self?.summary = false; self?.detail = false; self?.refresh() }
        panel.delegate = self
        let host = NotchHostingView(rootView:AnyView(EmptyView())); host.sizingOptions = []
        panel.contentView = host; self.panel = panel; self.host = host
    }
    private func showEntry(frame:NSRect) {
        if entryPanel == nil {
            let entry = ControlFloatingPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            entry.title = "时间小蛇入口 · 灯仔"
            entry.isOpaque = false; entry.backgroundColor = .clear
            entry.isReleasedWhenClosed = false; entry.level = .statusBar
            entry.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
            entry.hasShadow = false; entry.isMovableByWindowBackground = false
            entry.cancel = { [weak self] in self?.summary = false; self?.refresh() }
            let entryHost = NotchHostingView(rootView:HissoryDockEntry(model:model,expand:{ [weak self] in self?.expand() }))
            entryHost.sizingOptions = []
            entry.contentView = entryHost
            entryPanel = entry
        }
        entryPanel?.setFrame(frame,display:true)
        entryPanel?.orderFrontRegardless()
    }
    private func refresh() {
        guard visible,!dragging else { return }
        entryPanel?.orderOut(nil)
        if state.side == .notch && !NotchPreferences.shared.enabled { state.side = .left }
        // Without the edge dock the clock screen carries the snake, so only the
        // records panel may appear; the dock returns if the screen shows flight alone.
        if !docked && !detail { summary = false; panel?.orderOut(nil); return }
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
            host?.rootView = AnyView(HissoryContentView(tracker:tracker,flights:flights,collapse:{ [weak self] in
                guard let self else { return }
                self.centerY = self.panel?.frame.midY
                self.detail = false; self.summary = false; self.refresh()
            }).defaultAppStorage(defaults))
            let preferred = expandedFrame ?? NSRect(x:panel.frame.midX-130,y:(centerY ?? area.midY)-min(450,area.height-24)/2,width:260,height:min(450,area.height-24))
            panel.setFrame(HissoryDockGeometry.expanded(in:area,preferred:preferred),display:true)
        } else if summary {
            host?.rootView = AnyView(HissoryLiveDockView(model:model,tracker:tracker,summary:true,right:state.side == .right))
            let frames = HissoryDockGeometry.summaryFrames(screen:screen.frame,visible:area,side:state.side,centerY:centerY ?? area.midY)
            panel.setFrame(frames.body,display:true)
            showEntry(frame:frames.entry)
        } else {
            host?.rootView = AnyView(HissoryLiveDockView(model:model,tracker:tracker,right:state.side == .right))
            panel.setFrame(HissoryDockTarget.edgeFrame(screen:screen.frame,visible:area,side:state.side,y:centerY ?? area.maxY-100),display:true)
        }
        panel.orderFrontRegardless()
    }
    func windowDidMove(_ notification:Notification) { if detail && !positioning { expandedFrame = panel?.frame } }
    func stop() { tracker.stop(); panel?.orderOut(nil); entryPanel?.orderOut(nil); NotificationCenter.default.removeObserver(self) }
}
