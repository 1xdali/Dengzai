import AppKit
import SwiftUI

extension Notification.Name { static let toggleHissory = Notification.Name("Dengzai.ToggleHissory") }
struct HissoryControl: View {
    var body: some View {
        Button { NotificationCenter.default.post(name:.toggleHissory,object:nil) } label: {
            Image(systemName:"clock.arrow.circlepath").font(.system(size:15))
                .frame(width:24,height:28).contentShape(Rectangle())
        }.buttonStyle(ClockToolButtonStyle()).accessibilityLabel("Hissory 应用使用轨迹")
    }
}

@MainActor final class HissorySidebarController: NSObject, NSWindowDelegate {
    let tracker = HissoryTracker()
    private var panel:NSPanel?
    private var clockVisible = false
    private var compact = false
    private var positioning = false
    private weak var preferredScreen:NSScreen?
    private var wanted:Bool {
        get { UserDefaults.standard.object(forKey:"Dengzai.Hissory.visible") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue,forKey:"Dengzai.Hissory.visible") }
    }
    func setClockVisible(_ visible:Bool,screen:NSScreen?) {
        clockVisible = visible; preferredScreen = screen
        if visible && wanted { show() } else { panel?.orderOut(nil) }
    }
    func toggle() {
        wanted.toggle()
        if wanted && clockVisible { show(focus:true) } else { panel?.orderOut(nil) }
    }
    private func show(focus:Bool = false) {
        if panel == nil {
            let panel = ControlFloatingPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            panel.title = "Hissory · 灯仔"
            panel.cancel = { [weak self] in self?.wanted = false; self?.panel?.orderOut(nil) }
            panel.isReleasedWhenClosed = false
            panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
            panel.isMovableByWindowBackground = true
            panel.delegate = self
            panel.contentView = NotchHostingView(rootView:HissoryContentView(tracker:tracker,close:{ [weak self] in
                self?.wanted = false; self?.panel?.orderOut(nil)
            },resize:{ [weak self] compact in
                self?.compact = compact; self?.position()
            }))
            self.panel = panel
        }
        position()
        if focus { panel?.makeKeyAndOrderFront(nil) } else { panel?.orderFrontRegardless() }
    }
    private func position() {
        guard !positioning, let panel, let screen = preferredScreen ?? panel.screen ?? NSScreen.main else { return }
        positioning = true; defer { positioning = false }
        let area = screen.visibleFrame
        let height = compact ? 52 : min(680,area.height-24)
        let y = panel.frame.height > 0 ? min(max(area.minY+12,panel.frame.maxY-height),area.maxY-height-12) : area.maxY-height-12
        panel.setFrame(NSRect(x:area.minX+8,y:y,width:260,height:height),display:true)
    }
    func windowDidMove(_ notification:Notification) { position() }
    func windowDidChangeScreen(_ notification:Notification) { preferredScreen = panel?.screen; position() }
    func stop() { tracker.stop(); panel?.orderOut(nil) }
}
