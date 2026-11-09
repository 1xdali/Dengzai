import AppKit
import SwiftUI

extension Notification.Name { static let toggleHissory = Notification.Name("Dengzai.ToggleHissory") }
struct HissoryControl: View {
    var body: some View {
        Button { NotificationCenter.default.post(name:.toggleHissory,object:nil) } label: {
            Image(systemName:"clock.arrow.circlepath").font(.system(size:15))
                .frame(width:24,height:28).contentShape(Rectangle())
        }.buttonStyle(ClockToolButtonStyle()).accessibilityLabel("展开或收起 Hissory")
    }
}

enum HissoryDockGeometry {
    static let size = NSSize(width:26,height:88)
    static func docked(in area:NSRect,centerY:CGFloat) -> NSRect {
        NSRect(x:area.minX,y:min(max(area.minY+8,centerY-size.height/2),area.maxY-size.height-8),width:size.width,height:size.height)
    }
    static func expanded(in area:NSRect,preferred:NSRect?) -> NSRect {
        let size = NSSize(width:280,height:min(680,area.height-24))
        let origin = preferred?.origin ?? NSPoint(x:area.minX+92,y:area.midY-size.height/2)
        return NSRect(x:min(max(area.minX+8,origin.x),area.maxX-size.width-8),y:min(max(area.minY+8,origin.y),area.maxY-size.height-8),width:size.width,height:size.height)
    }
}

/// The dock is a small snake; the large panel is freely movable and never snaps.
@MainActor final class HissorySidebarController: NSObject, NSWindowDelegate {
    let tracker = HissoryTracker()
    private let model:ClockModel
    private var panel:ControlFloatingPanel?
    private var host:NotchHostingView<AnyView>?
    private var clockVisible = false
    private var expanded = false
    private var hovering = false
    private var dockCenter:CGFloat?
    private var dragStart:CGFloat?
    private var positioning = false
    private var expandedFrame:NSRect?
    private weak var preferredScreen:NSScreen?
    init(model:ClockModel) {
        self.model = model
        super.init()
        tracker.demo = true // Visual prototype only: no foreground sampler is started.
    }
    func setClockVisible(_ visible:Bool,screen:NSScreen?) {
        let changed = preferredScreen !== screen
        clockVisible = visible; preferredScreen = screen
        guard visible else { panel?.orderOut(nil); return }
        if panel == nil { createPanel() }
        if !expanded || changed { position() }
        panel?.orderFrontRegardless()
    }
    func toggle() { setExpanded(!expanded) }
    private func createPanel() {
        let panel = ControlFloatingPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.title = "Hissory · 灯仔"
        panel.cancel = { [weak self] in self?.setExpanded(false) }
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false; panel.backgroundColor = .clear
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        panel.delegate = self
        let host = NotchHostingView(rootView:content)
        host.sizingOptions = []
        panel.contentView = host
        self.panel = panel; self.host = host
        position()
    }
    private var content:AnyView {
        if expanded {
            return AnyView(HissoryContentView(tracker:tracker,collapse:{ [weak self] in self?.setExpanded(false) }))
        }
        return AnyView(HissoryDockView(model:model,previous:tracker.demoSessions.dropLast().last!,current:tracker.demoSessions.last!,expand:{ [weak self] in self?.setExpanded(true) },resize:{ [weak self] value in
            self?.hovering = value; self?.position()
        },move:{ [weak self] delta,ended in
            guard let self else { return }
            let center = self.dockCenter ?? self.preferredScreen?.visibleFrame.midY ?? 400
            if self.dragStart == nil { self.dragStart = center }
            self.dockCenter = self.dragStart! - delta
            self.position()
            if ended { self.dragStart = nil }
        }))
    }
    private func setExpanded(_ value:Bool) {
        if expanded, !value { expandedFrame = panel?.frame }
        expanded = value
        if panel == nil { createPanel() }
        host?.rootView = content
        position()
        if clockVisible { panel?.makeKeyAndOrderFront(nil) }
    }
    private func position() {
        guard !positioning, let panel, let screen = preferredScreen ?? panel.screen ?? NSScreen.main else { return }
        positioning = true; defer { positioning = false }
        let area = screen.visibleFrame
        panel.isMovableByWindowBackground = expanded
        panel.hasShadow = expanded
        var frame = expanded ? HissoryDockGeometry.expanded(in:area,preferred:expandedFrame) : HissoryDockGeometry.docked(in:NSRect(x:screen.frame.minX,y:area.minY,width:screen.frame.width,height:area.height),centerY:dockCenter ?? area.midY)
        if !expanded && hovering {
            let center = frame.midY
            frame.size = NSSize(width:44,height:194)
            frame.origin.y = min(max(area.minY+8,center-97),area.maxY-202)
        }
        panel.setFrame(frame,display:true)
    }
    func windowDidMove(_ notification:Notification) {
        guard !positioning else { return }
        if expanded { expandedFrame = panel?.frame } else { position() }
    }
    func windowDidChangeScreen(_ notification:Notification) {
        guard !positioning else { return }
        preferredScreen = panel?.screen
        if !expanded { position() }
    }
    func stop() { panel?.orderOut(nil) }
}
