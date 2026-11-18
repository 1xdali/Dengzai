import AppKit
import SwiftUI

struct FeedbackToastView: View {
    let text: String
    let accent: Color
    var width: CGFloat
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkle").font(.system(size: 11)).foregroundStyle(accent)
            Text(text).font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.9))
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }.padding(.horizontal, 12).padding(.vertical, 8).frame(width: width)
            .background(.ultraThinMaterial, in: Capsule())
            .background(Color(white: 0.1).opacity(0.8), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.12), lineWidth: 0.6))
            .fixedSize(horizontal: false, vertical: true).preferredColorScheme(.dark)
    }
}

/// A noninteractive child panel BELOW the app, never an overlay on the clock.
@MainActor final class FeedbackToastPresenter {
    private(set) var panel: NSPanel?
    private var dismissal: Task<Void, Never>?
    private var matchesClockCabinet = false
    func show(_ text: String, below anchor: NSWindow, accent: Color, matchesClockCabinet: Bool = false) {
        hide()
        guard !text.isEmpty, anchor.isVisible, !NSApp.isHidden else { return }
        self.matchesClockCabinet = matchesClockCabinet
        let width = clockCabinet(in: anchor)?.width ?? compactWidth(in: anchor)
        let host = NSHostingView(rootView: FeedbackToastView(text: text, accent: accent, width: width))
        let size = host.fittingSize
        let toast = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        toast.isReleasedWhenClosed = false
        toast.isOpaque = false; toast.backgroundColor = .clear
        toast.ignoresMouseEvents = true; toast.hasShadow = true
        toast.contentView = host
        panel = toast
        reposition(below: anchor)
        guard panel != nil else { return }
        anchor.addChildWindow(toast, ordered: .above)
        toast.orderFrontRegardless()
        dismissal = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 3_500_000_000); try Task.checkCancellation(); self?.hide() }
            catch {}
        }
    }
    private func clockCabinet(in anchor: NSWindow) -> NSRect? {
        guard matchesClockCabinet, let host = anchor.contentView as? ClockHostingView<ClockModeView>,
              host.cabinetBounds.width > 0 else { return nil }
        return anchor.convertToScreen(host.convert(host.cabinetBounds, to: nil))
    }
    private func compactWidth(in anchor: NSWindow) -> CGFloat {
        min(260, max(180, anchor.frame.width - 16))
    }
    func reposition(below anchor: NSWindow) {
        guard let panel, let host = panel.contentView as? NSHostingView<FeedbackToastView> else { return }
        let cabinet = clockCabinet(in: anchor)
        let width = cabinet?.width ?? (matchesClockCabinet ? compactWidth(in: anchor) : host.rootView.width)
        var size = panel.frame.size
        if host.rootView.width != width {
            host.rootView.width = width
            size = host.fittingSize
        }
        var point = NSPoint(x: (cabinet ?? anchor.frame).midX - size.width / 2, y: anchor.frame.minY - size.height - 8)
        if let screen = anchor.screen?.visibleFrame {
            point.x = min(max(screen.minX + 4, point.x), screen.maxX - size.width - 4)
            if point.y < screen.minY + 4 {
                if anchor.frame.maxX + 8 + size.width < screen.maxX {
                    point = NSPoint(x: anchor.frame.maxX + 8, y: anchor.frame.minY)
                } else if anchor.frame.minX - size.width - 8 > screen.minX {
                    point = NSPoint(x: anchor.frame.minX - size.width - 8, y: anchor.frame.minY)
                } else { hide(); return }
            }
        }
        panel.setFrame(NSRect(origin: point, size: size), display: true)
    }
    func hide() {
        dismissal?.cancel(); dismissal = nil
        if let panel { panel.parent?.removeChildWindow(panel); panel.orderOut(nil) }
        panel = nil
    }
}
