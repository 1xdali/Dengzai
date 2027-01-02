import AppKit
import SwiftUI

struct CompanionToolbarEditor: View {
    @ObservedObject var preferences: NotchPreferences = .shared
    let provider: MusicProvider
    let palette: ThemePalette
    var use24Hour = true
    var marketArtwork: CGImage? = nil
    @State private var drag = DragSession()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var insertion: Insertion?
    @State private var message: String?
    @GestureState private var dividerDrag: CGFloat?
    @State private var dividerHovered = false
    @State private var trayContentWidths: [CompanionZone: TrayWingMeasure] = [:]

    private enum Payload { case item(CompanionItem), preset(Int) }
    private struct Insertion: Equatable {
        let item: CompanionItem
        let zone: CompanionZone
        let layout: CompanionLayout
    }
    private struct Landing: Equatable {
        let zone: CompanionZone
        let before: CompanionItem?
    }
    private final class DragSession {
        var frames: [DropTarget: CGRect] = [:]
        var hitFrames: [DropTarget: CGRect]?
        var landing: Landing?
    }

    private var layout: CompanionLayout { preferences.layout }
    private var shownLayout: CompanionLayout { layout }
    private var screen: NSScreen? { NSScreen.main }
    private var cameraGap: CGFloat {
        guard let screen, screen.safeAreaInsets.top > 0 else { return 0 }
        return NotchGeometry.cameraGap(screen)
    }
    private var maxWing: CGFloat {
        CompanionLayout.maxWing(screenWidth: screen?.frame.width ?? 1440, gap: cameraGap)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                well.animation(
                    reduceMotion ? nil : .interactiveSpring(response: 0.20, dampingFraction: 1),
                    value: insertion
                )
                if shownLayout.expandable {
                    Rectangle()
                        .fill(Color.black.opacity(0.06))
                        .frame(height: 0.5)
                    CompactBarWidthSlider(width: preferences.compactWidth, muted: palette.muted)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(SettingsMetrics.raised.opacity(0.55))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.8)
                    .allowsHitTesting(false)
            )

            if let message {
                Label(message, systemImage: "exclamationmark.circle")
                    .font(SettingsMetrics.caption)
                    .foregroundStyle(Color(hex: 0xC4314B))
                    .transition(.opacity)
            }

            VStack(alignment: .leading, spacing: 12) {
                ForEach(CompanionItemGroup.allCases) { group in
                    let groupItems = CompanionItem.items(in: group)
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(group.title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.ink.opacity(0.86))
                            Text(group.subtitle)
                                .font(.system(size: 11))
                                .foregroundStyle(palette.muted.opacity(0.85))
                            Spacer(minLength: 6)
                            if group == .info {
                                Text(L("拖入上方或右键放置，拖回移除"))
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.muted)
                            }
                        }

                        CompanionFlowLayout(horizontalSpacing: 7, verticalSpacing: 7) {
                            ForEach(groupItems) { item in
                                tile(item)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            SettingsMetrics.raised.opacity(palette.isDark ? 0.55 : 0.62),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(SettingsMetrics.border, lineWidth: 0.6)
                        )
                    }
                }
            }
            .contentShape(Rectangle())
            .transformAnchorPreference(key: DropAnchors.self, value: .bounds) { $0[.library] = $1 }

            Rectangle()
                .fill(SettingsMetrics.divider)
                .frame(height: 0.5)

            VStack(alignment: .leading, spacing: 8) {
                sectionHeader(title: L("快速预设"), hint: L("点击应用或拖入预览区"))
                HStack(spacing: 10) {
                    ForEach(Array(CompanionLayout.presets.enumerated()), id: \.offset) { index, preset in
                        presetCard(index, preset)
                    }
                }
            }
        }
        .padding(.top, 2)
        .padding(.bottom, 6)
        .overlayPreferenceValue(DropAnchors.self) { anchors in
            GeometryReader { bounds in
                Color.clear.preference(key: DropFrames.self, value: anchors.mapValues { bounds[$0] })
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .onPreferenceChange(DropFrames.self) { drag.frames = $0 }
        .overlay {
            PointerSurface(
                ink: NSColor(palette.ink),
                paper: NSColor(palette.paper),
                title: title(for:),
                payloadAt: payload(at:),
                moved: moveDrag,
                ended: finishDrag
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .animation(.easeOut(duration: 0.15), value: message)
    }

    private func sectionHeader(title: String, hint: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.ink.opacity(0.8))
            Spacer(minLength: 8)
            Text(hint)
                .font(.system(size: 11))
                .foregroundStyle(palette.muted)
        }
    }

    private var well: some View {
        GeometryReader { proxy in
            let shown = insertion?.layout ?? shownLayout
            let style = preferences.appearanceStyle
            let geometry = NotchGeometry.resolve(screen: screen, layout: shown, use24Hour: use24Hour, style: style)
                .expanded(shown.expandable, layout: shown, style: style)
            let total = geometry.size.width
            let previewWidth = shown.expandable ? total : max(280, total)
            let previewHeight = geometry.size.height + (shown.expandable ? 0 : 10 + Self.emptyTrayHeight)
            let scale = min(1, max(0, proxy.size.width - 28) / previewWidth)

            VStack(spacing: 10) {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        zone(.left, layout: shown, geometry: geometry)
                        if geometry.gap > 0 {
                            Color.clear
                                .frame(width: geometry.gap)
                                .accessibilityLabel(L("摄像头避让区域"))
                        }
                        zone(.right, layout: shown, geometry: geometry)
                    }
                    if shown.expandable {
                        trayRow(layout: shown, width: total, baseline: geometry.wing + geometry.gap / 2, scale: scale)
                    }
                }
                .frame(width: total, height: geometry.size.height)
                .foregroundStyle(preferences.appearanceStyle.barForegroundColor(expandable: shown.expandable))
                .companionSilhouette(style: style, barHeight: geometry.height, liveBackdrop: false)
                .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
                .environment(\.colorScheme, .dark)

                if !shown.expandable {
                    trayRow(layout: shown, width: previewWidth, baseline: previewWidth / 2, scale: scale)
                }
            }
            .frame(width: previewWidth)
            .scaleEffect(scale, anchor: .top)
            .frame(width: previewWidth * scale, height: previewHeight * scale, alignment: .top)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(
                LinearGradient(
                    colors: [SettingsMetrics.adaptive(0xDCE8EF, 0x172A36), SettingsMetrics.page],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color.black.opacity(0.12))
                    .frame(height: 1)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: 112)
        .transformAnchorPreference(key: DropAnchors.self, value: .bounds) { $0[.well] = $1 }
        .overlay(alignment: .bottom) {
            if (insertion?.layout ?? shownLayout).expandable {
                PixelDengzaiPlaygroundView()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("陪伴栏预览"))
    }

    private static let emptyTrayHeight: CGFloat = 34

    private func zone(_ zone: CompanionZone, layout: CompanionLayout, geometry: NotchGeometry) -> some View {
        let width = zone.isLeft ? geometry.wing : geometry.rightWing ?? geometry.wing
        return CompanionWing(layout: layout, side: zone, width: width, style: preferences.appearanceStyle,
                             hasCameraGap: geometry.gap > 0, isExpanded: geometry.expansionHeight > 0) { item, _, timeLeading in
            chip(item, context: .bar, zone: zone, timeLeading: timeLeading)
        }
        .frame(height: geometry.height)
        .background(insertion?.zone == zone ? Color.white.opacity(0.18) : .clear)
        .overlay {
            if layout[zone].isEmpty { emptyLabel(zone, color: .white.opacity(0.5)) }
        }
        .transformAnchorPreference(key: DropAnchors.self, value: .bounds) { $0[.zone(zone)] = $1 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(zone.title)
    }

    private func trayRow(layout: CompanionLayout, width: CGFloat, baseline: CGFloat, scale: CGFloat) -> some View {
        let style = preferences.appearanceStyle
        let saved = layout.trayDivider(width: width, fraction: preferences.trayDividerFraction, measured: trayContentWidths, style: style)
        let save: (CGFloat) -> Void = {
            preferences.setTrayDividerFraction(layout.trayDividerFraction(for: $0, width: width, measured: trayContentWidths, style: style))
        }
        let range = layout.trayDividerRange(width: width, measured: trayContentWidths, style: style)
        let clamped: (CGFloat) -> CGFloat = { min(range.upperBound, max(range.lowerBound, $0)) }
        let delta: (DragGesture.Value) -> CGFloat = { $0.translation.width / max(scale, 0.01) }
        let divider = layout.expandable ? clamped(saved + (dividerDrag ?? 0)) : baseline

        return HStack(spacing: 0) {
            trayWing(.trayLeft, layout: layout, width: divider, style: style)
            trayWing(.trayRight, layout: layout, width: width - divider, style: style)
        }
        .overlay(alignment: .top) {
            if layout.expandable && style != .classic {
                CompanionDrawerTopSeparator(style: style)
            }
        }
        .overlay(alignment: .leading) {
            if layout.expandable {
                CompanionTrayDivider(highlighted: dividerHovered || dividerDrag != nil)
                    .frame(width: 16, height: 26)
                    .contentShape(Rectangle())
                    .onHover { dividerHovered = $0 }
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .global)
                            .updating($dividerDrag) { value, state, _ in state = delta(value) }
                            .onEnded { save(clamped(saved + delta($0))) }
                    )
                    .help(L("左右拖动可调整展开区的空间"))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L("展开区分隔线"))
                    .accessibilityIdentifier("companion-tray-divider")
                    .accessibilityValue(LF("左侧 %d%%", Int(divider / width * 100)))
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: save(clamped(saved + 12))
                        case .decrement: save(clamped(saved - 12))
                        @unknown default: break
                        }
                    }
                    .offset(x: divider - 8)
            }
        }
    }

    private func trayWing(_ zone: CompanionZone, layout: CompanionLayout, width: CGFloat, style: CompanionAppearanceStyle) -> some View {
        Group {
            if layout.expandable {
                CompanionTrayWing(
                    items: layout[zone],
                    zone: zone,
                    width: width,
                    style: style,
                    measured: {
                        if $0.differs(from: trayContentWidths[zone]) { trayContentWidths[zone] = $0 }
                    }
                ) { item, _ in
                    chip(item, context: .tray, zone: zone)
                }
                .background(insertion?.zone == zone ? Color.white.opacity(0.18) : .clear)
                .overlay {
                    if layout[zone].isEmpty { emptyLabel(zone, color: .white.opacity(0.5)) }
                }
            } else {
                emptyLabel(zone, color: palette.muted)
                    .frame(width: width, height: Self.emptyTrayHeight)
                    .background(insertion?.zone == zone ? palette.muted.opacity(0.12) : SettingsMetrics.raised.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(palette.muted.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .padding(.horizontal, 2)
                            .allowsHitTesting(false)
                    }
            }
        }
        .transformAnchorPreference(key: DropAnchors.self, value: .bounds) { $0[.zone(zone)] = $1 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L(zone.title))
    }

    private func emptyLabel(_ zone: CompanionZone, color: Color) -> some View {
        Text(L(zone.title))
            .font(.system(size: 11))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(color)
            .padding(.horizontal, 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func chip(_ item: CompanionItem, context: CompanionItemView.Context, zone: CompanionZone, timeLeading: Bool = false) -> some View {
        let reserved = insertion?.item == item
        return CompanionSampleItem(
            item: item,
            context: context,
            asset: preferences.marketAsset,
            provider: provider,
            style: preferences.appearanceStyle,
            timeLeading: timeLeading,
            use24Hour: use24Hour,
            marketArtwork: marketArtwork
        )
        .opacity(reserved ? 0.35 : 1)
        .contentShape(Rectangle())
        .modifier(PreviewChipHighlight(reserved: reserved))
        .help(L(item.title))
        .anchorPreference(key: DropAnchors.self, value: .bounds) { [.item(item): $0] }
        .contextMenu { menu(for: item) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L(item.title))
        .accessibilityValue(LF("位于%@", L(zone.title)))
        .accessibilityIdentifier("companion-preview-\(item.rawValue)-\(zone.rawValue)")
        .accessibilityActions {
            ForEach(CompanionZone.allCases.filter { $0 != zone }) { target in
                Button(LF("放到%@", L(target.title))) { add(item, to: target) }
            }
            Button(L("移除")) { remove(item) }
        }
    }

    private func tile(_ item: CompanionItem) -> some View {
        let placed = layout.zone(of: item)
        let isDraggingThis = insertion?.item == item
        return CompanionHardwareTrayPiece(
            item: item,
            asset: preferences.marketAsset,
            provider: provider,
            style: preferences.appearanceStyle,
            marketArtwork: marketArtwork,
            palette: palette,
            isPlaced: placed != nil,
            isDragging: isDraggingThis
        )
        .anchorPreference(key: DropAnchors.self, value: .bounds) { [.tile(item): $0] }
        .contextMenu { menu(for: item) }
        .help("\(L(item.title)) · \(L(item.detail))")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L(item.title))
        .accessibilityIdentifier("companion-library-\(item.rawValue)")
        .accessibilityValue(placed.map { LF("已放在%@", L($0.title)) } ?? L("未使用"))
        .accessibilityHint(L(item.detail))
        .accessibilityActions {
            ForEach(CompanionZone.allCases) { zone in
                Button(LF("放到%@", L(zone.title))) { add(item, to: zone) }
            }
            if placed != nil { Button(L("移除")) { remove(item) } }
        }
    }

    @ViewBuilder private func menu(for item: CompanionItem) -> some View {
        ForEach(CompanionZone.allCases) { zone in
            Button(LF("放到%@", L(zone.title))) { add(item, to: zone) }
                .disabled(layout.zone(of: item) == zone)
        }
        if layout.contains(item) {
            Divider()
            Button(L("移除")) { remove(item) }
        }
    }

    private func presetCard(_ index: Int, _ preset: (name: String, detail: String, layout: CompanionLayout)) -> some View {
        let current = layout == preset.layout
        return VStack(alignment: .leading, spacing: 10) {
            PresetThumbnail(layout: preset.layout)
                .drawingGroup()
                .anchorPreference(key: DropAnchors.self, value: .bounds) { [.preset(index): $0] }

            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L(preset.name))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.ink)
                    Text(L(preset.detail))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.muted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if current {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                        Text(L("当前"))
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(Color(hex: 0x0A72F5))
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .background(Color(hex: 0x0A72F5).opacity(0.1), in: Capsule())
                    .accessibilityLabel(L("当前"))
                } else {
                    Button(L("使用")) { apply(preset.layout) }
                        .buttonStyle(SettingsActionStyle(horizontalPadding: 12))
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            SettingsMetrics.raised.opacity(current ? 1 : 0.72),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(
                    current ? Color(hex: 0x0A72F5).opacity(0.55) : Color.black.opacity(0.065),
                    lineWidth: current ? 1.2 : 0.7
                )
        )
    }

    private func add(_ item: CompanionItem, to zone: CompanionZone) {
        commit { try layoutPlacing(item, in: zone) }
    }
    private func remove(_ item: CompanionItem) {
        commit { try layout.removing(item) }
    }
    private func apply(_ next: CompanionLayout) {
        message = nil
        preferences.setLayout(next)
    }

    private func payload(at point: CGPoint) -> Payload? {
        for (target, frame) in drag.frames where frame.contains(point) {
            switch target {
            case .item(let item), .tile(let item): return .item(item)
            case .preset(let index): return .preset(index)
            default: continue
            }
        }
        return nil
    }

    private func title(for payload: Payload) -> String {
        switch payload {
        case .item(let item): return L(item.title)
        case .preset(let index): return L(CompanionLayout.presets[index].name)
        }
    }

    private func landing(at point: CGPoint, for item: CompanionItem, frames: [DropTarget: CGRect]) -> Landing? {
        guard frames[.well]?.contains(point) == true else { return nil }
        for (left, right) in [(CompanionZone.left, CompanionZone.right), (.trayLeft, .trayRight)] {
            guard let l = frames[.zone(left)], let r = frames[.zone(right)],
                  (l.minY..<l.maxY).contains(point.y) || (r.minY..<r.maxY).contains(point.y) else { continue }
            let zone = point.x < (l.maxX + r.minX) / 2 ? left : right
            let before = shownLayout[zone].first { neighbour in
                neighbour != item && frames[.item(neighbour)].map { point.x < $0.midX } == true
            }
            return Landing(zone: zone, before: before)
        }
        return nil
    }

    private func proposedLayout(for item: CompanionItem, at drop: Landing) throws -> CompanionLayout {
        let neighbours = layout[drop.zone].filter { $0 != item }
        let index = drop.before.flatMap { neighbours.firstIndex(of: $0) }
        return try layoutPlacing(item, in: drop.zone, at: index)
    }

    private func layoutPlacing(_ item: CompanionItem, in zone: CompanionZone, at index: Int? = nil) throws -> CompanionLayout {
        try layout.placing(item, in: zone, at: index, maxWing: maxWing,
                           style: preferences.appearanceStyle, hasCameraGap: cameraGap > 0, use24Hour: use24Hour)
    }

    private func moveDrag(_ payload: Payload, _ point: CGPoint) {
        guard case .item(let item) = payload else { return }
        if drag.hitFrames == nil { drag.hitFrames = drag.frames }
        guard let frames = drag.hitFrames else { return }
        let slot = landing(at: point, for: item, frames: frames)
        guard slot != drag.landing else { return }
        drag.landing = slot
        let next = slot.flatMap { drop in
            (try? proposedLayout(for: item, at: drop)).map { Insertion(item: item, zone: drop.zone, layout: $0) }
        }
        if insertion != next { insertion = next }
    }

    private func finishDrag(_ payload: Payload, _ point: CGPoint) {
        let frames = drag.hitFrames ?? drag.frames
        drag.hitFrames = nil
        drag.landing = nil
        switch payload {
        case .item(let item):
            if frames[.library]?.contains(point) == true {
                if layout.contains(item) { remove(item) }
            } else if let drop = landing(at: point, for: item, frames: frames) {
                commit { try proposedLayout(for: item, at: drop) }
            }
        case .preset(let index):
            if frames[.well]?.contains(point) == true {
                apply(CompanionLayout.presets[index].layout)
            }
        }
        insertion = nil
    }

    private func commit(_ change: () throws -> CompanionLayout) {
        do {
            preferences.setLayout(try change())
            message = nil
        } catch let error as CompanionLayout.EditError {
            message = L(error.message)
        } catch {
            message = L("无法完成这次调整。")
        }
    }

    private struct PointerSurface: NSViewRepresentable {
        let ink: NSColor
        let paper: NSColor
        let title: (Payload) -> String
        let payloadAt: (CGPoint) -> Payload?
        let moved: (Payload, CGPoint) -> Void
        let ended: (Payload, CGPoint) -> Void

        func makeNSView(context: Context) -> SurfaceView { SurfaceView() }
        func updateNSView(_ view: SurfaceView, context: Context) {
            view.ink = ink
            view.paper = paper
            view.title = title
            view.payloadAt = payloadAt
            view.moved = moved
            view.ended = ended
        }
        static func dismantleNSView(_ view: SurfaceView, coordinator: ()) { view.stopTracking() }

        final class SurfaceView: NSView {
            var ink: NSColor = .labelColor
            var paper: NSColor = .windowBackgroundColor
            var title: (Payload) -> String = { _ in "" }
            var payloadAt: (CGPoint) -> Payload? = { _ in nil }
            var moved: (Payload, CGPoint) -> Void = { _, _ in }
            var ended: (Payload, CGPoint) -> Void = { _, _ in }
            private var press: (payload: Payload, origin: CGPoint)?
            private var dragging = false
            private var monitor: Any?
            private var badge: CALayer?

            private func showBadge(for payload: Payload, at point: CGPoint) {
                wantsLayer = true
                if badge == nil, let host = layer {
                    let scale = window?.backingScaleFactor ?? 2
                    let text = NSAttributedString(
                        string: title(payload),
                        attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: ink]
                    )
                    let size = text.size()
                    let label = CATextLayer()
                    label.string = text
                    label.contentsScale = scale
                    label.frame = CGRect(x: 8, y: 4, width: ceil(size.width), height: ceil(size.height))
                    let pill = CALayer()
                    pill.bounds = CGRect(x: 0, y: 0, width: ceil(size.width) + 16, height: ceil(size.height) + 8)
                    pill.anchorPoint = .zero
                    pill.backgroundColor = paper.cgColor
                    pill.cornerRadius = pill.bounds.height / 2
                    pill.borderWidth = 1
                    pill.borderColor = ink.withAlphaComponent(0.12).cgColor
                    pill.contentsScale = scale
                    pill.addSublayer(label)
                    host.addSublayer(pill)
                    badge = pill
                }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                badge?.position = CGPoint(x: point.x + 8, y: point.y + 8)
                CATransaction.commit()
            }

            private func removeBadge() {
                badge?.removeFromSuperlayer()
                badge = nil
            }

            override var isFlipped: Bool { true }

            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                stopTracking()
                guard window != nil else { return }
                monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
                    guard let self else { return event }
                    return handle(event)
                }
            }

            func stopTracking() {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
                press = nil
                dragging = false
                removeBadge()
            }

            private func handle(_ event: NSEvent) -> NSEvent? {
                guard let window, event.windowNumber == window.windowNumber else { return event }
                let point = convert(event.locationInWindow, from: nil)
                switch event.type {
                case .leftMouseDown:
                    guard !event.modifierFlags.contains(.control),
                          !isHiddenOrHasHiddenAncestor,
                          visibleRect.contains(point),
                          let payload = payloadAt(point) else { return event }
                    press = (payload, point)
                    dragging = false
                case .leftMouseDragged:
                    guard let press else { return event }
                    if dragging || hypot(point.x - press.origin.x, point.y - press.origin.y) >= 3 {
                        dragging = true
                        showBadge(for: press.payload, at: point)
                        moved(press.payload, point)
                    }
                case .leftMouseUp:
                    guard let press else { return event }
                    self.press = nil
                    if dragging {
                        dragging = false
                        removeBadge()
                        ended(press.payload, point)
                    }
                default:
                    return event
                }
                return nil
            }
        }
    }

    private enum DropTarget: Hashable {
        case well, library, zone(CompanionZone), item(CompanionItem), tile(CompanionItem), preset(Int)
    }
    private struct DropAnchors: PreferenceKey {
        static let defaultValue: [DropTarget: Anchor<CGRect>] = [:]
        static func reduce(value: inout [DropTarget: Anchor<CGRect>], nextValue: () -> [DropTarget: Anchor<CGRect>]) {
            value.merge(nextValue(), uniquingKeysWith: { _, new in new })
        }
    }
    private struct DropFrames: PreferenceKey {
        static let defaultValue: [DropTarget: CGRect] = [:]
        static func reduce(value: inout [DropTarget: CGRect], nextValue: () -> [DropTarget: CGRect]) {
            value.merge(nextValue(), uniquingKeysWith: { _, new in new })
        }
    }
}

private struct PreviewChipHighlight: ViewModifier {
    let reserved: Bool
    @State private var hovered = false
    func body(content: Content) -> some View {
        content
            .background(reserved || hovered ? Color.white.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .onHover { hovered = $0 }
    }
}

private struct CompactBarWidthSlider: View {
    @ObservedObject var width: CompactBarWidth
    let muted: Color
    @State private var editing = false

    var body: some View {
        HStack(spacing: 12) {
            Text(L("收起宽度"))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(SettingsMetrics.ink.opacity(0.8))
            Slider(value: Binding(get: { width.fraction }, set: { value in
                width.fraction = value
                if !editing { width.save() }
            }), in: 0...1) {
                EmptyView()
            } minimumValueLabel: {
                Text(L("窄")).font(.system(size: 11)).foregroundStyle(muted)
            } maximumValueLabel: {
                Text(L("宽")).font(.system(size: 11)).foregroundStyle(muted)
            } onEditingChanged: { active in
                editing = active
                if !active { width.save() }
            }
            .controlSize(.small)
            .accessibilityLabel(L("收起宽度"))
            .accessibilityIdentifier("companion-compact-width")
        }
    }
}

private struct PresetThumbnail: View {
    let layout: CompanionLayout
    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 0) {
                pills(layout.left.count)
                Spacer(minLength: 0)
                Capsule().fill(Color.white.opacity(0.12)).frame(width: 18, height: 3).padding(.horizontal, 8)
                Spacer(minLength: 0)
                pills(layout.right.count)
            }
            .padding(.horizontal, 8)
            .frame(height: 18)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 6, style: .continuous))

            if layout.expandable {
                HStack {
                    pills(layout.trayLeft.count)
                    Spacer(minLength: 0)
                    pills(layout.trayRight.count)
                }
                .padding(.horizontal, 8)
                .frame(height: 14)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                Color.clear.frame(height: 14)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private func pills(_ count: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { _ in
                Capsule().fill(Color.white.opacity(0.55)).frame(width: 7, height: 4)
            }
        }
    }
}

struct CompanionSampleItem: View {
    let item: CompanionItem
    let context: CompanionItemView.Context
    let asset: MarketAsset
    let provider: MusicProvider
    var style: CompanionAppearanceStyle = .classic
    var timeLeading = false
    var use24Hour = true
    var marketArtwork: CGImage? = nil

    private var bar: Bool { context == .bar }
    private var samplePrice: Double {
        switch asset {
        case .btc: return 78_646.25
        case .eth: return 3_128.45
        case .hype: return 38.621
        case .xau: return 2_651.30
        default: return 128.45
        }
    }

    var body: some View {
        switch item {
        case .market:
            CompanionMarketLabel(asset: asset, price: samplePrice, artwork: marketArtwork, style: style)
        case .aiUsage:
            let aiStore = AIUsageStore.shared
            let aiSnap = aiStore.snapshot(for: aiStore.selectedProvider)
            CompanionAIUsageLabel(
                provider: aiStore.selectedProvider,
                readout: aiSnap.hasData
                    ? aiSnap.compactReadout(mode: aiStore.displayMode, windowPreference: aiStore.preferredWindow)
                    : "74%",
                displayPercent: aiSnap.displayPercent(mode: aiStore.displayMode, windowPreference: aiStore.preferredWindow) ?? 74,
                displayMode: aiStore.displayMode,
                style: style
            )
        case .weather:
            let reading = WeatherStore.shared.reading
            CompanionWeatherLabel(
                symbol: reading?.condition.symbol ?? "cloud.sun.fill",
                temperature: reading.map { "\(Int($0.temperature.rounded()))°" } ?? "22°",
                style: style
            )
        case .stock:
            let store = CompanionStockStore.shared
            CompanionStockLabel(
                label: store.selectedSymbol.displayLabel,
                price: store.currentQuote?.price ?? 123.3,
                changePercent: store.currentQuote?.changePercent ?? 3.4,
                style: style
            )
        case .fx:
            let store = CompanionFXStore.shared
            CompanionFXLabel(
                code: store.selectedPair.shortCode,
                rateText: store.ratesToCNY[store.selectedPair].map { String(format: "%.2f", $0) } ?? "6.71",
                style: style
            )
        case .countdown:
            let info = CompanionCountdownStore.shared.readout()
            CompanionCountdownLabel(title: info.title, value: info.value, reached: info.reached, style: style)
        case .hydration:
            CompanionHydrationLabel(count: HydrationPreferences.shared.todayDrinkCount, style: style)
        case .nowPlaying:
            CompanionNowPlaying(image: nil, title: L("星航"), artist: L("灯仔"), context: context, scrollsOnHover: false)
                .companionMusicSlot(context)
        case .musicControls:
            if style == .braunCharcoal {
                HStack(spacing: 3) {
                    BraunMusicKeyGroup {
                        ForEach(["skip-back", "pause", "skip-forward"], id: \.self) { name in
                            let systemSymbol = provider == .podcasts && name != "pause"
                                ? (name == "skip-back" ? "gobackward" : "goforward")
                                : nil
                            BraunMusicKeycap(symbol: name, systemSymbol: systemSymbol, inBar: bar, accent: name == "pause")
                        }
                    }
                    if provider.supportsPlaylists {
                        PhosphorIcon("playlist", size: bar ? 16 : 15)
                            .foregroundStyle(Color(hex: 0xF2F0E8).opacity(0.85))
                            .background(PhosphorInk("playlist", size: bar ? 16 : 15))
                            .frame(width: 22, height: bar ? 22 : 24)
                    }
                }
            } else if style == .obsidianGlass {
                HStack(spacing: 3) {
                    ObsidianMusicKeyGroup {
                        ForEach(["skip-back", "pause", "skip-forward"], id: \.self) { name in
                            let systemSymbol = provider == .podcasts && name != "pause"
                                ? (name == "skip-back" ? "gobackward" : "goforward")
                                : nil
                            ObsidianMusicKeycap(symbol: name, systemSymbol: systemSymbol, inBar: bar, accent: name == "pause")
                        }
                    }
                    if provider.supportsPlaylists {
                        PhosphorIcon("playlist", size: bar ? 16 : 15)
                            .foregroundStyle(.white.opacity(0.88))
                            .background(PhosphorInk("playlist", size: bar ? 16 : 15))
                            .frame(width: 22, height: bar ? 22 : 24)
                    }
                }
            } else {
                HStack(spacing: 0) {
                    HStack(spacing: 0) {
                        ForEach(["skip-back", "pause", "skip-forward"], id: \.self) { name in
                            Group {
                                if provider == .podcasts && name != "pause" {
                                    Image(systemName: name == "skip-back" ? "gobackward" : "goforward").font(.system(size: 13))
                                } else {
                                    PhosphorIcon(name, size: 15).background(PhosphorInk(name, size: 15))
                                }
                            }
                            .frame(width: bar ? 22 : 24, height: bar ? 24 : 26)
                        }
                    }
                    .foregroundStyle(.white.opacity(bar ? 0.85 : 0.95))
                    if provider.supportsPlaylists {
                        PhosphorIcon("playlist", size: bar ? 17 : 16)
                            .foregroundStyle(.white.opacity(0.85))
                            .background(PhosphorInk("playlist", size: bar ? 17 : 16))
                            .frame(width: 24, height: bar ? 24 : 26)
                    }
                }
            }
        case .time:
            let color: Color = switch style {
            case .braunCharcoal: Color(hex: 0xF2F0E8)
            case .obsidianGlass: .white.opacity(0.96)
            case .classic: Color(hex: NotchMinuteColor.colors[0])
            }
            CompanionTimeLabel(
                time: use24Hour ? "09:41" : "9:41 AM",
                color: color,
                alignment: timeLeading ? .leading : .trailing,
                style: style
            )
            .fixedSize(horizontal: true, vertical: false)
        default:
            CompanionToolbarIcon(item: item, context: context, asset: asset, style: style)
        }
    }
}

private struct CompanionFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 7
    var verticalSpacing: CGFloat = 7

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .greatestFiniteMagnitude
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, usedWidth: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0; y += rowHeight + verticalSpacing; rowHeight = 0
            }
            usedWidth = max(usedWidth, x + size.width)
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
        }
        return CGSize(width: proposal.width ?? usedWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX; y += rowHeight + verticalSpacing; rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
        }
    }
}

private struct CompanionHardwareTrayPiece: View {
    let item: CompanionItem
    let asset: MarketAsset
    let provider: MusicProvider
    let style: CompanionAppearanceStyle
    let marketArtwork: CGImage?
    let palette: ThemePalette
    let isPlaced: Bool
    let isDragging: Bool

    @State private var hovering = false

    private var recessed: Bool { isPlaced || isDragging }

    private var moduleInk: Color {
        style == .braunCharcoal ? Color(hex: 0xF2F0E8) : Color.white.opacity(0.94)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let lifted = hovering && !isDragging

        Group {
            if recessed {
                recessedSlotContent
            } else {
                activeLegoContent
            }
        }
        .padding(.horizontal, item.group == .info ? 8 : 10)
        .frame(height: 32)
        .background {
            if recessed {
                shape.fill(palette.ink.opacity(palette.isDark ? 0.045 : 0.03))
            } else {
                legoSurface(shape: shape)
            }
        }
        .overlay {
            if recessed {
                shape.strokeBorder(
                    (isDragging ? SettingsMetrics.accent : palette.ink).opacity(isDragging ? 0.65 : (hovering ? 0.28 : 0.16)),
                    style: StrokeStyle(lineWidth: 0.9, dash: [3.5, 3])
                )
            } else {
                shape.strokeBorder(
                    lifted ? Color.white.opacity(0.36) : Color.white.opacity(style == .obsidianGlass ? 0.24 : 0.13),
                    lineWidth: lifted ? 0.95 : 0.65
                )
            }
        }
        .overlay(alignment: .bottom) {
            if !recessed {
                shape
                    .strokeBorder(Color.black.opacity(0.42), lineWidth: 1.2)
                    .mask(VStack { Spacer(); Rectangle().frame(height: 2.5) })
                    .allowsHitTesting(false)
            }
        }
        .offset(y: lifted && !recessed ? -1.5 : 0)
        .animation(.easeOut(duration: 0.12), value: lifted)
        .contentShape(Rectangle())
        .onHover { over in
            hovering = over
            if over { NSCursor.openHand.set() } else { NSCursor.arrow.set() }
        }
        .onDisappear {
            if hovering { NSCursor.arrow.set() }
        }
    }

    // MARK: Active LEGO Brick Content (Both Info & Control)

    @ViewBuilder
    private var activeLegoContent: some View {
        if item.group == .info {
            Group {
                if item == .nowPlaying {
                    HStack(spacing: 5) {
                        Image(systemName: "music.note")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(moduleInk.opacity(0.84))
                        Text(L("星航 · 灯仔"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(moduleInk)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 4)
                } else {
                    CompanionSampleItem(
                        item: item,
                        context: .bar,
                        asset: asset,
                        provider: provider,
                        style: style,
                        marketArtwork: marketArtwork
                    )
                }
            }
            .foregroundStyle(moduleInk)
        } else {
            HStack(spacing: 6) {
                trayGlyph(size: 14, style: style)
                    .foregroundStyle(moduleInk)
                    .frame(width: item == .time ? nil : 16, height: 16)

                Text(L(item.title))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(moduleInk)
                    .lineLimit(1)
            }
        }
    }

    // MARK: Recessed Empty Slot (Placed or Dragging)

    private var recessedSlotContent: some View {
        HStack(spacing: 5.5) {
            trayGlyph(size: 13, style: .classic)
                .foregroundStyle(palette.ink.opacity(hovering ? 0.56 : 0.36))
                .frame(width: item == .time ? nil : 15, height: 15)

            Text(L(item.title))
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(palette.ink.opacity(hovering ? 0.62 : 0.40))
                .lineLimit(1)
        }
        .padding(.horizontal, 2)
    }

    @ViewBuilder
    private func trayGlyph(size: CGFloat, style: CompanionAppearanceStyle) -> some View {
        if item == .clock {
            // Scale the complete clock so its strokes and gaps shrink together in the tray.
            let clockSize: CGFloat = 17
            FloatingClockIcon(size: clockSize)
                .fixedSize()
                .scaleEffect(size / clockSize)
        } else {
            CompanionItemGlyph(item: item, asset: asset, size: size, artwork: marketArtwork, style: style)
        }
    }

    @ViewBuilder
    private func legoSurface(shape: RoundedRectangle) -> some View {
        switch style {
        case .classic:
            shape.fill(Color(hex: 0x0D0E10))
        case .braunCharcoal:
            shape.fill(
                LinearGradient(
                    colors: [Color(hex: 0x262522), Color(hex: 0x181715)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        case .obsidianGlass:
            shape.fill(
                LinearGradient(
                    colors: [Color(hex: 0x1D2536), Color(hex: 0x10141F)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        }
    }
}
