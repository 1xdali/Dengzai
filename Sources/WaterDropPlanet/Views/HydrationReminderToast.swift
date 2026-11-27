import AppKit
import SwiftUI

/// Pixel-art drop-down hydration reminder Toast.
/// Drops smoothly from beneath the Companion/Notch bar when Companion mode is active,
/// or directly from the top center of the main screen when not in Companion mode.
@MainActor final class HydrationReminderToastController: NSObject {
    static let shared = HydrationReminderToastController()
    static let toastSize = NSSize(width: 416, height: 108)

    private var panel: NSPanel?
    private var dismissTimer: Timer?
    private var isHovered = false
    private(set) var isVisible = false

    func show() {
        PlanetStore.shared.prepare()
        dismissTimer?.invalidate()
        let panel = self.panel ?? makePanel()
        let root = HydrationReminderToastView(
            onRecord: { [weak self] amount in
                self?.handleRecord(amount)
            },
            onSnooze: { [weak self] in
                HydrationReminderScheduler.shared.snooze(minutes: 15)
                self?.hide()
            },
            onDismiss: { [weak self] in
                self?.hide()
            },
            onHoverChange: { [weak self] hovering in
                self?.isHovered = hovering
                if !hovering { self?.scheduleAutoDismiss(after: 12) }
            }
        )
        let host = NSHostingView(rootView: root)
        host.frame = NSRect(origin: .zero, size: Self.toastSize)
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = host

        let targetFrame = computeTargetFrame()
        let startFrame = NSRect(x: targetFrame.origin.x, y: targetFrame.origin.y + 24, width: targetFrame.width, height: targetFrame.height)
        panel.setFrame(startFrame, display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        isVisible = true

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.28
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(targetFrame, display: true)
            panel.animator().alphaValue = 1
        }
        scheduleAutoDismiss(after: 25)
    }

    func hide() {
        dismissTimer?.invalidate()
        dismissTimer = nil
        guard let panel, isVisible else { return }
        isVisible = false
        let endFrame = NSRect(x: panel.frame.origin.x, y: panel.frame.origin.y + 20, width: panel.frame.width, height: panel.frame.height)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.20
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(endFrame, display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in
                if !self.isVisible {
                    panel.orderOut(nil)
                    panel.contentView = nil
                }
            }
        })
    }

    private func handleRecord(_ amount: QuickAmount) {
        PlanetStore.shared.record(volumeML: amount.volumeML, type: amount.drinkType, source: .notification)
        scheduleAutoDismiss(after: 1.0)
    }

    private func scheduleAutoDismiss(after seconds: TimeInterval) {
        dismissTimer?.invalidate()
        dismissTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.isHovered || seconds <= 1.2 else { return }
                self.hide()
            }
        }
    }

    private func computeTargetFrame() -> NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let full = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let visible = screen?.visibleFrame ?? full
        let w = Self.toastSize.width
        let h = Self.toastSize.height

        // Detect if Companion / Notch bar is currently visible at top center of the screen
        if let notch = NSApp.windows.first(where: { win in
            win !== panel
                && win.isVisible
                && win.frame.height >= 24 && win.frame.height <= 96
                && win.frame.width >= 180 && win.frame.width <= 720
                && abs(win.frame.midX - full.midX) < 120
                && win.frame.maxY >= full.maxY - 8
        }) {
            let x = (notch.frame.midX - w / 2).rounded()
            let y = (notch.frame.minY - h - 8).rounded()
            return NSRect(x: max(visible.minX + 12, min(visible.maxX - w - 12, x)), y: y, width: w, height: h)
        }

        // Non-companion mode: drop directly from the top center of the screen
        let x = (full.midX - w / 2).rounded()
        let y = (visible.maxY - h - 10).rounded()
        return NSRect(x: x, y: y, width: w, height: h)
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.toastSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        panel = p
        return p
    }
}

private struct HydrationReminderToastView: View {
    @ObservedObject var store: PlanetStore = .shared
    @ObservedObject private var languageStore = AppLanguageStore.shared
    let onRecord: (QuickAmount) -> Void
    let onSnooze: () -> Void
    let onDismiss: () -> Void
    let onHoverChange: (Bool) -> Void

    @State private var confirmedText: String?

    private var quickOptions: [QuickAmount] {
        let compact = store.archive.profile.favorites(for: .compact)
        if !compact.isEmpty { return Array(compact.prefix(3)) }
        let world = store.archive.profile.favorites(for: .world)
        if !world.isEmpty { return Array(world.prefix(3)) }
        return Array(QuickAmount.defaults.prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                WaterDropGlyph(size: 16)
                    .foregroundStyle(PlanetPalette.water)
                VStack(alignment: .leading, spacing: 1) {
                    Text(confirmedText ?? L("水滴星球 · 该喝口水啦"))
                        .font(PlanetFont.pixel(13))
                        .foregroundStyle(confirmedText == nil ? PlanetPalette.ink : PlanetPalette.xp)
                    Text(store.archive.profile.dailyGoalML.map {
                        LF("今日已喝 %d mL / %d mL · 点一下直接记录", store.todaySummary.totalML, $0)
                    } ?? LF("今日已喝 %d mL · 点一下直接记录", store.todaySummary.totalML))
                        .font(PlanetFont.body(10))
                        .foregroundStyle(PlanetPalette.muted)
                        .monospacedDigit()
                }
                Spacer(minLength: 4)
                Button(L("稍后")) { onSnooze() }
                    .buttonStyle(PixelButtonStyle(tint: PlanetPalette.muted))
                    .help(L("15 分钟后再提醒"))
                Button { onDismiss() } label: {
                    Text("✕").font(PlanetFont.pixel(10)).foregroundStyle(PlanetPalette.coral)
                        .frame(width: 22, height: 22)
                        .background(PixelNotchShape(notch: 2).fill(PlanetPalette.panelHigh))
                        .overlay(PixelNotchShape(notch: 2).strokeBorder(PlanetPalette.coral.opacity(0.5), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("关闭喝水提醒"))
            }

            HStack(spacing: 8) {
                ForEach(quickOptions) { amount in
                    let tint = Color(hex: UInt(amount.drinkType.tint))
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            confirmedText = LF("已记录 %@ +%d mL ✓", amount.localizedName, amount.volumeML)
                        }
                        onRecord(amount)
                    } label: {
                        HStack(spacing: 5) {
                            PixelArtImage(canvas: PlanetIcons.drink(amount.drinkType), scale: 1.35)
                            Text(amount.localizedName).font(PlanetFont.pixel(11)).lineLimit(1)
                            Text("\(amount.volumeML)mL")
                                .font(PlanetFont.body(9, weight: .semibold))
                                .foregroundStyle(tint.opacity(0.9))
                                .monospacedDigit()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(PixelArcadeButtonStyle(tint: tint, prominent: false))
                    .disabled(confirmedText != nil)
                    .accessibilityLabel(LF("%@ %d 毫升", amount.localizedName, amount.volumeML))
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: HydrationReminderToastController.toastSize.width, height: HydrationReminderToastController.toastSize.height)
        .pixelPanel(fill: PlanetPalette.deep.opacity(0.97), accent: confirmedText == nil ? PlanetPalette.water : PlanetPalette.xp, notch: 4, rivets: true)
        .onHover(perform: onHoverChange)
    }
}
