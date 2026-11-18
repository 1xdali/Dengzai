import AppKit
import SwiftUI

enum HissoryDockGeometry {
    static func expanded(in area:NSRect,preferred:NSRect?) -> NSRect {
        let size = NSSize(width:260,height:min(450,area.height-24))
        let origin = preferred?.origin ?? NSPoint(x:area.minX+60,y:area.midY)
        return NSRect(x:min(max(area.minX+8,origin.x),area.maxX-size.width-8),y:min(max(area.minY+8,origin.y),area.maxY-size.height-8),width:size.width,height:size.height)
    }
}
/// The time-snake records panel. The snake itself lives on the clock screen and
/// in the notch; there is no floating edge companion any more, whichever face
/// the clock's left screen shows.
@MainActor final class HissorySidebarController:NSObject,NSWindowDelegate {
    let tracker: HissoryTracker
    private let flights:FlightStore
    private let defaults:UserDefaults
    private var panel:ControlFloatingPanel?
    private var host:NotchHostingView<AnyView>?
    private var visible = false
    private(set) var detail = false
    private var positioning = false
    private var expandedFrame:NSRect?
    private weak var screen:NSScreen?
    init(tracker:HissoryTracker? = nil,flights:FlightStore? = nil,defaults:UserDefaults = .standard) {
        self.defaults = defaults; self.tracker = tracker ?? HissoryTracker(); self.flights = flights ?? .shared; super.init()
        HissoryDockState.shared.controller = self
        NotificationCenter.default.addObserver(self,selector:#selector(closeForFlight),name:FlightWindowController.willShowFlight,object:nil)
        self.tracker.isResting = { [weak store = self.flights] in store?.resting ?? false }
    }
    func setClockVisible(_ value:Bool,screen:NSScreen?) {
        visible = value
        self.screen = screen
        guard value else { panel?.orderOut(nil); return }
        refresh()
    }
    @objc private func closeForFlight() {
        guard detail else { return }
        detail = false; refresh()
    }
    /// Notch snake and clock screen: one click opens the records, the next closes them.
    func toggle() {
        guard visible else { return }
        if detail { detail = false; refresh() } else { expand() }
    }
    func expand() {
        guard visible else { return }
        NotificationCenter.default.post(name:FlightWindowController.willShowTime,object:self)
        detail = true; refresh()
    }
    var expandedVisible:Bool { visible && detail && (panel?.isVisible ?? false) }
    private func ensurePanel() {
        guard panel == nil else { return }
        let panel = ControlFloatingPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.title = "时间小蛇 · 灯仔"; panel.isOpaque = false; panel.backgroundColor = .clear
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
        guard visible, detail else { panel?.orderOut(nil); return }
        ensurePanel()
        guard let panel,let screen = screen ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        positioning = true; defer { positioning = false }
        host?.rootView = AnyView(HissoryContentView(tracker:tracker,flights:flights,collapse:{ [weak self] in
            self?.detail = false; self?.refresh()
        }).defaultAppStorage(defaults))
        let preferred = expandedFrame ?? NSRect(x:area.midX-130,y:area.midY-min(450,area.height-24)/2,width:260,height:min(450,area.height-24))
        panel.setFrame(HissoryDockGeometry.expanded(in:area,preferred:preferred),display:true)
        panel.orderFrontRegardless()
    }
    func windowDidMove(_ notification:Notification) { if detail && !positioning { expandedFrame = panel?.frame } }
    func stop() { tracker.stop(); panel?.orderOut(nil); NotificationCenter.default.removeObserver(self) }
}
