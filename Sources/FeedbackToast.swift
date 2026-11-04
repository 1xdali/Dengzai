import AppKit
import SwiftUI

struct FeedbackToastView: View {
    let text: String
    let accent: Color
    var width: CGFloat = 240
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
    func show(_ text: String, below anchor: NSWindow, accent: Color) {
        hide()
        guard !text.isEmpty, anchor.isVisible, !NSApp.isHidden else { return }
        let host = NSHostingView(rootView: FeedbackToastView(text: text, accent: accent, width: min(260, max(180, anchor.frame.width - 16))))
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
    func reposition(below anchor: NSWindow) {
        guard let panel else { return }
        let size = panel.frame.size
        var point = NSPoint(x: anchor.frame.midX - size.width / 2, y: anchor.frame.minY - size.height - 8)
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
        panel.setFrameOrigin(point)
    }
    func hide() {
        dismissal?.cancel(); dismissal = nil
        if let panel { panel.parent?.removeChildWindow(panel); panel.orderOut(nil) }
        panel = nil
    }
}
