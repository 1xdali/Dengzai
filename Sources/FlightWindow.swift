import AppKit
import SwiftUI

/// One retained, nonactivating itinerary; no outside-click or resign-active dismissal.
@MainActor final class FlightWindowController: NSObject, NSWindowDelegate {
    static let shared = FlightWindowController()
    static let willShowTime = Notification.Name("Dengzai.WillShowTimeFloat")
    static let willShowFlight = Notification.Name("Dengzai.WillShowFlightFloat")
    private(set) var panel: ControlFloatingPanel?
    private var allowed = true
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults; super.init(); NotificationCenter.default.addObserver(self,selector:#selector(hideForTimeFloat),name:Self.willShowTime,object:nil) }
    @objc private func hideForTimeFloat() { hide() }
    func toggle(model: ClockModel) { toggle(model:model,flights:.shared) }
    func toggle(model: ClockModel, flights: FlightStore, mapEnabled: Bool = true) {
        if panel?.isVisible == true { hide() } else { show(model: model, flights: flights, mapEnabled: mapEnabled) }
    }
    func show(model:ClockModel) {
        show(model:model,flights:FlightStore.shared)
    }
    func show(model: ClockModel, flights:FlightStore, mapEnabled:Bool = true) {
        guard allowed else { return }
        NotificationCenter.default.post(name:Self.willShowFlight,object:self)
        if panel == nil {
            let p = ControlFloatingPanel(contentRect:NSRect(x:0,y:0,width:300,height:460),styleMask:[.borderless,.resizable,.nonactivatingPanel],backing:.buffered,defer:false)
            p.minSize = NSSize(width:300,height:460)
            p.maxSize = NSSize(width:900,height:1000)
            p.title = "专注航程 · 灯仔"; p.isReleasedWhenClosed = false
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
            p.hidesOnDeactivate = false
            p.level = .statusBar; p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
            p.isMovableByWindowBackground = true; p.delegate = self
            p.cancel = { [weak self] in self?.hide() }
            let host = NSHostingView(rootView:FlightPanel(model:model,flights:flights,mapEnabled:mapEnabled) { [weak self] in self?.hide() })
            host.autoresizingMask = [.width, .height]
            host.wantsLayer = true; host.layer?.cornerRadius = 14; host.layer?.masksToBounds = true
            p.contentView = host
            let saved = defaults.string(forKey:"flight.window.frame").map(NSRectFromString)
            let area = NSScreen.screens.first { screen in saved.map { screen.visibleFrame.intersects($0) } ?? false }?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1000,height:800)
            p.setFrame(Self.placed(size:NSSize(width:300,height:460),saved:saved,area:area),display:false)
            panel = p
        }
        panel?.orderFrontRegardless()
    }
    static func placed(size:NSSize,saved:NSRect?,area:NSRect) -> NSRect {
        let targetSize: NSSize
        if let saved, saved.width >= 300, saved.height >= 400 {
            targetSize = NSSize(width: min(saved.width, area.width), height: min(max(460,saved.height), area.height))
        } else {
            targetSize = size
        }
        let origin = saved?.origin ?? NSPoint(x:area.midX-targetSize.width/2,y:area.midY-targetSize.height/2)
        return NSRect(x:max(area.minX,min(origin.x,area.maxX-targetSize.width)),y:max(area.minY,min(origin.y,area.maxY-targetSize.height)),width:targetSize.width,height:targetSize.height)
    }
    func hide() { panel?.orderOut(nil) }
    func setClockVisible(_ value:Bool) { allowed = value; if !value { hide() } }
    func windowDidMove(_ notification:Notification) {
        if let panel { defaults.set(NSStringFromRect(panel.frame),forKey:"flight.window.frame") }
    }
    func windowDidResize(_ notification:Notification) {
        if let panel { defaults.set(NSStringFromRect(panel.frame),forKey:"flight.window.frame") }
    }
}
