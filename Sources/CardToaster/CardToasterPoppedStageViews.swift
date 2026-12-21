import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct CardContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { let n = nextValue(); if n > 0 { value = n } }
}

struct PoppedCardStageView: View {
    let card: CardNoteRecord
    let images: [NSImage]
    let tweetAssets: TweetCardAssetBundle
    let cardWidth: CGFloat
    let maxHeight: CGFloat
    let cardVisible: Bool
    let reduceMotion: Bool
    let below: Bool

    @ObservedObject private var lexicon = SpecimenLexiconStore.shared
    @State private var hoveringCard = false
    @State private var paperHeight: CGFloat?
    @State private var pointerNormalized: CGPoint = .zero
    @State private var shimmerPhase: CGFloat = -0.6
    @State private var shimmerOpacity: Double = 0

    private var isLongLazyTweet: Bool {
        (card.tweet?.text.count ?? 0) > 260
    }

    @ViewBuilder
    private var cardContent: some View {
        if let tweet = card.tweet {
            if isLongLazyTweet {
                // Avoid GeometryReader height measurement on long lazy tweets so LazyVStack
                // only lays out the visible paragraphs on screen instead of all 5000+ chars.
                TweetCardView(payload: tweet, assets: tweetAssets, width: cardWidth, isExport: false)
                    .equatable()
            } else {
                TweetCardView(payload: tweet, assets: tweetAssets, width: cardWidth, isExport: false)
                    .equatable().fixedSize(horizontal: false, vertical: true)
                    .background { GeometryReader { Color.clear.preference(key: CardContentHeightKey.self, value: $0.size.height) } }
            }
        } else {
            SpecimenCardView(serialText: card.formattedSerial, dateText: card.formattedDate, timeText: card.formattedTime,
                             text: card.text, images: images, style: card.style, width: cardWidth, isExport: false, lexiconRevision: lexicon.revision)
                .equatable().fixedSize(horizontal: false, vertical: true)
                .background { GeometryReader { Color.clear.preference(key: CardContentHeightKey.self, value: $0.size.height) } }
        }
    }

    var body: some View {
        let viewportHeight = isLongLazyTweet ? maxHeight : min(paperHeight ?? maxHeight, maxHeight)
        let hiddenOffsetY = viewportHeight + 18
        let scrollContent = ScrollView(.vertical, showsIndicators: false) {
            cardContent
        }
        .id(card.id)
        .scrollDisabled(!isLongLazyTweet && (paperHeight ?? maxHeight) <= maxHeight)
        .frame(width: cardWidth, height: viewportHeight)
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [.clear, .black.opacity(0.16)], startPoint: .top, endPoint: .bottom).frame(height: 12).allowsHitTesting(false)
        }

        let foil = foilPalette
        let foilOverlay = ZStack {
            // Subtle theme-tinted foil sheen following pointer tilt
            if hoveringCard && !reduceMotion {
                let cx = 0.5 + pointerNormalized.x * 0.42
                let cy = 0.5 + pointerNormalized.y * 0.42
                RadialGradient(
                    stops: [
                        .init(color: foil.core.opacity(foil.isDark ? 0.18 : 0.12), location: 0),
                        .init(color: foil.mid.opacity(foil.isDark ? 0.11 : 0.08), location: 0.34),
                        .init(color: foil.edge.opacity(foil.isDark ? 0.06 : 0.04), location: 0.60),
                        .init(color: .clear, location: 1.0)
                    ],
                    center: UnitPoint(x: cx, y: cy),
                    startRadius: 4,
                    endRadius: max(cardWidth, viewportHeight) * 0.62
                )
                .blendMode(foil.isDark ? .screen : .multiply)
                .transition(.opacity)
            }

            // One-shot pack-opening diagonal foil shimmer sweep on card reveal
            if shimmerOpacity > 0.001 && !reduceMotion {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: max(0, shimmerPhase - 0.26)),
                        .init(color: foil.edge.opacity(foil.isDark ? 0.12 : 0.08), location: max(0, min(1, shimmerPhase - 0.10))),
                        .init(color: foil.core.opacity(foil.isDark ? 0.24 : 0.15), location: max(0, min(1, shimmerPhase))),
                        .init(color: foil.mid.opacity(foil.isDark ? 0.12 : 0.09), location: max(0, min(1, shimmerPhase + 0.10))),
                        .init(color: .clear, location: min(1, shimmerPhase + 0.26))
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .opacity(shimmerOpacity)
                .blendMode(foil.isDark ? .screen : .multiply)
            }
        }
        .allowsHitTesting(false)

        Group {
            if let tweet = card.tweet {
                let colors = TweetCardPalette.colors(for: tweet.theme)
                let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                scrollContent
                    .overlay(foilOverlay)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(colors.cardBorder, lineWidth: 0.9))
                    .background {
                        // Bake shadow into a single Metal texture so sliding animation does zero per-frame blur
                        shape.fill(colors.background)
                            .shadow(color: .black.opacity(0.13), radius: 10, y: 5)
                            .padding(24)
                            .drawingGroup()
                            .padding(-24)
                            .allowsHitTesting(false)
                    }
            } else {
                let silhouette = CardSilhouetteShape(style: card.style, isExport: false)
                scrollContent
                    .overlay(foilOverlay)
                    .clipShape(silhouette, style: FillStyle(eoFill: true))
                    .background {
                        silhouette.fill(card.style.backdropFill, style: FillStyle(eoFill: true))
                            .shadow(color: .black.opacity(0.10), radius: 10, y: 5)
                            .padding(24)
                            .drawingGroup()
                            .padding(-24)
                            .allowsHitTesting(false)
                    }
            }
        }
        .onPreferenceChange(CardContentHeightKey.self) { height in
            if height > 0 { paperHeight = height }
        }
        .rotation3DEffect(
            .degrees(hoveringCard && !reduceMotion ? Double(-pointerNormalized.y) * 4.2 : 0),
            axis: (x: 1, y: 0, z: 0),
            anchor: below ? .top : .bottom, perspective: 0.32
        )
        .rotation3DEffect(
            .degrees(hoveringCard && !reduceMotion ? Double(pointerNormalized.x) * 4.5 : 0),
            axis: (x: 0, y: 1, z: 0),
            anchor: below ? .top : .bottom, perspective: 0.32
        )
        .scaleEffect(hoveringCard && !reduceMotion ? 1.006 : 1, anchor: below ? .top : .bottom)
        .allowsHitTesting(cardVisible)
        .onContinuousHover(coordinateSpace: .local) { phase in
            guard !reduceMotion && cardVisible else { return }
            switch phase {
            case .active(let location):
                let nx = max(-1, min(1, (location.x / max(1, cardWidth) - 0.5) * 2))
                let ny = max(-1, min(1, (location.y / max(1, viewportHeight) - 0.5) * 2))
                withAnimation(reduceMotion ? nil : .interactiveSpring(response: 0.22, dampingFraction: 0.8)) {
                    hoveringCard = true
                    pointerNormalized = CGPoint(x: nx, y: ny)
                }
            case .ended:
                withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.78)) {
                    hoveringCard = false
                    pointerNormalized = .zero
                }
            }
        }
        .offset(x: -21, y: below ? (cardVisible ? 4 : -hiddenOffsetY) : (cardVisible ? 3 : hiddenOffsetY))
        .onChange(of: cardVisible) { visible in
            if visible { triggerRevealShimmer() }
            else { hoveringCard = false; pointerNormalized = .zero }
        }
        .onChange(of: reduceMotion) { reduced in
            if reduced { hoveringCard = false; pointerNormalized = .zero }
        }
        .onChange(of: card.id) { _ in
            if cardVisible { triggerRevealShimmer() }
        }
    }

    private var foilPalette: (core: Color, mid: Color, edge: Color, isDark: Bool) {
        if let tweet = card.tweet {
            return tweet.theme == .dark
                ? (Color(hex: 0x38BDF8), Color(hex: 0x818CF8), SpecimenPalette.vermilion, true)
                : (Color(hex: 0x2563EB), Color(hex: 0x0EA5E9), SpecimenPalette.vermilion, false)
        }
        switch card.style {
        case .specimen:
            return (SpecimenPalette.vermilion, Color(hex: 0xF59E0B), Color(hex: 0xEA580C), false)
        case .receipt:
            return (SpecimenPalette.vermilion, Color(hex: 0xD97706), Color(hex: 0x9A3412), false)
        case .telemetry:
            return (SpecimenPalette.telemetryAmber, Color(hex: 0x34D399), SpecimenPalette.vermilion, true)
        case .film:
            return (SpecimenPalette.filmGold, SpecimenPalette.vermilion, Color(hex: 0xFDE68A), true)
        case .boardingPass:
            return (Color(hex: 0x2563EB), SpecimenPalette.vermilion, Color(hex: 0x38BDF8), false)
        case .eink:
            return (Color(hex: 0xA16207), Color(hex: 0x78716C), SpecimenPalette.vermilion, false)
        case .stamp:
            return (Color(hex: 0xD84323), Color(hex: 0xEA580C), Color(hex: 0xB45309), false)
        }
    }

    private func triggerRevealShimmer() {
        guard !reduceMotion else { return }
        shimmerPhase = -0.35
        shimmerOpacity = 1
        withAnimation(.easeInOut(duration: 0.68).delay(0.08)) {
            shimmerPhase = 1.35
        }
        withAnimation(.easeOut(duration: 0.26).delay(0.54)) {
            shimmerOpacity = 0
        }
    }
}

struct SideDockBackdrop: View, Equatable {
    var body: some View {
        let front = Capsule(style: .continuous)
        let inner = Capsule(style: .continuous)
        GeometryReader { geo in
            let dx: CGFloat = 2.6
            let dy: CGFloat = 3.0
            let hull = ExtrudedBoxHull(dx: dx, dy: dy, cornerRadius: geo.size.width * 0.5)
            ZStack(alignment: .bottomLeading) {
                // 超薄 3D 立体背壳：比主机更薄，保持一致的朝「右上角 (+dx, -dy)」延展
                hull
                    .fill(LinearGradient(stops: [
                        .init(color: Color(hex: 0xEEEFF3), location: 0.0),
                        .init(color: Color(hex: 0xCDD1D9), location: 0.24),
                        .init(color: Color(hex: 0x999FA9), location: 0.65),
                        .init(color: Color(hex: 0x6F7580), location: 1.0)
                    ], startPoint: .top, endPoint: .bottom))
                    .overlay(Image(nsImage: BeadBlastedAluminumGrain.image).resizable(resizingMode: .tile).blendMode(.overlay).opacity(0.16).clipShape(hull))
                    .overlay(hull.stroke(LinearGradient(colors: [.white.opacity(0.76), .white.opacity(0.22), Color(hex: 0x525862).opacity(0.55)], startPoint: .topTrailing, endPoint: .bottomLeading), lineWidth: 0.7))
                    .frame(width: geo.size.width + dx, height: geo.size.height + dy)
                    .shadow(color: .black.opacity(0.22), radius: 8, x: -3.5, y: 5)

                // 正面喷砂铝合金面板（位于左下前景，右上亮 → 左下沉）
                front
                    .fill(LinearGradient(colors: [Color(hex: 0xEBEEF2), Color(hex: 0xB8BDC6), Color(hex: 0x858A94)], startPoint: .topTrailing, endPoint: .bottomLeading))
                    .frame(width: geo.size.width, height: geo.size.height)
                inner
                    .fill(LinearGradient(colors: [ToasterMetalPalette.frontLit, ToasterMetalPalette.frontDeep], startPoint: .topTrailing, endPoint: .bottomLeading))
                    .overlay(Image(nsImage: BeadBlastedAluminumGrain.image).resizable(resizingMode: .tile).blendMode(.overlay).opacity(0.16).clipShape(inner))
                    .padding(1.1)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .padding(24)
        .drawingGroup()
        .padding(-24)
    }
}

struct SideHardwareDockView: View {
    let card: CardNoteRecord
    let store: CardNoteStore
    var onEdit: () -> Void = {}

    @ObservedObject private var exportPrefs = CardExportPreferences.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copiedFeedback = false
    @State private var exportBusy = false
    @State private var exportTask: Task<Void, Never>?
    @State private var exportGeneration = 0
    @State private var confirmDeleteID: UUID?

    var body: some View {
        VStack(spacing: 9) {
            dockKey(copiedFeedback ? "checkmark" : "doc.on.doc",
                    tint: copiedFeedback ? Color(hex: 0x15803D) : Color(hex: 0x3F3E3A),
                    help: copiedFeedback ? L("已拷贝手机卡片图片") : L("拷贝手机卡片图片")) {
                let target = store.cards.first { $0.id == card.id } ?? card
                performExport {
                    if try await store.copyExportedImageToPasteboard(target) {
                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        copiedFeedback = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copiedFeedback = false }
                    }
                }
            }.disabled(exportBusy)

            HardwareDockShareKey(
                icon: exportPrefs.shareBehavior == .airDrop ? "paperplane.fill" : "square.and.arrow.up",
                help: exportPrefs.shareBehavior == .airDrop ? L("一键 AirDrop 到手机") : L("AirDrop 或系统分享到手机")
            ) { anchor in
                let target = store.cards.first { $0.id == card.id } ?? card
                let behavior = exportPrefs.shareBehavior
                performExport {
                    let urls = try await store.ensureExportFiles(for: target)
                    DispatchQueue.main.async {
                        CardShareCoordinator.shared.present(urls: urls, relativeTo: anchor, behavior: behavior)
                    }
                }
            }.disabled(exportBusy)

            dockKey("arrow.down.to.line", tint: Color(hex: 0x3F3E3A), help: L("导出手机高清 PNG（按住 Option 在 Finder 中显示）")) {
                let reveal = NSEvent.modifierFlags.contains(.option)
                let target = store.cards.first { $0.id == card.id } ?? card
                performExport {
                    let urls = try await store.ensureExportFiles(for: target)
                    if reveal { NSWorkspace.shared.activateFileViewerSelecting(urls) } else { store.saveExportsWithPanel(from: urls, for: target) }
                }
            }.disabled(exportBusy)

            Capsule().fill(.black.opacity(0.14)).frame(width: 18, height: 1).overlay(Capsule().fill(.white.opacity(0.65)).offset(y: 0.8))

            if !card.isTweetCard {
                dockKey("pencil", tint: Color(hex: 0x3F3E3A), help: L("编辑这张小卡")) {
                    onEdit()
                }.disabled(exportBusy)
            }

            dockKey(card.isTweetCard ? (card.tweet?.theme == .dark ? "sun.max.fill" : "moon.fill") : "shuffle",
                    tint: card.isTweetCard ? Color(hex: 0x1D9BF0) : SpecimenPalette.vermilion,
                    help: card.isTweetCard ? L("切换纯白 / 纯黑主题") : L("随机切换当前卡片主题")) {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                CardToasterSound.shared.playRatchetNotch(step: 2)
                copiedFeedback = false
                cancelExport()
                if card.isTweetCard {
                    // Instant switch avoids per-frame CoreText AttributedString color interpolation on long tweets
                    _ = store.toggleTweetTheme(card.id)
                } else {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.85)) {
                        _ = store.randomizeCardStyle(card.id)
                    }
                }
            }

            dockKey("trash", tint: Color(hex: 0xB91C1C), help: L("删除这张小卡")) { confirmDeleteID = card.id }
                .popover(isPresented: Binding(get: { confirmDeleteID == card.id }, set: { if !$0 { confirmDeleteID = nil } }), arrowEdge: .trailing) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("删除这张小卡？")).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(hex: 0x1D1D1F))
                        Text(L("将同时移除本地卡包记录与导出的手机图片。")).font(.system(size: 11.5)).foregroundStyle(Color(hex: 0x66676D)).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Spacer(minLength: 0)
                            Button(L("取消")) { confirmDeleteID = nil }.buttonStyle(.bordered).controlSize(.small)
                            Button(L("删除"), role: .destructive) { confirmDeleteID = nil; store.deleteCard(card.id) }
                                .buttonStyle(.borderedProminent).tint(Color(hex: 0xDC2626)).controlSize(.small)
                        }
                    }.padding(14).frame(width: 224).preferredColorScheme(.light)
                }
        }
        .padding(.vertical, 12).padding(.horizontal, 7.5)
        .background { SideDockBackdrop().equatable() }
        .onChange(of: card.id) { _ in
            copiedFeedback = false
            confirmDeleteID = nil
            cancelExport()
        }
        .onChange(of: card.style) { _ in
            copiedFeedback = false
            cancelExport()
        }
        .onDisappear { cancelExport() }
    }

    private func cancelExport() {
        exportGeneration &+= 1
        exportTask?.cancel()
        exportTask = nil
        exportBusy = false
    }

    private func performExport(_ action: @escaping @MainActor () async throws -> Void) {
        guard !exportBusy else { return }
        exportGeneration &+= 1
        let generation = exportGeneration
        exportBusy = true
        exportTask = Task { @MainActor in
            defer {
                if exportGeneration == generation {
                    exportBusy = false
                    exportTask = nil
                }
            }
            do { try await action() } catch is CancellationError { } catch { store.statusMessage = error.localizedDescription }
        }
    }

    private func dockKey(_ icon: String, tint: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint).frame(width: 28, height: 28)
        }.buttonStyle(TactileKeyStyle(compact: false, cornerRadius: 8)).accessibilityLabel(help).help(help)
    }
}

@MainActor
private final class CardShareCoordinator: NSObject, @preconcurrency NSSharingServicePickerDelegate, NSSharingServiceDelegate {
    static let shared = CardShareCoordinator()
    private var activePicker: NSSharingServicePicker?
    private var activeService: NSSharingService?
    private weak var hostWindow: NSWindow?
    private var savedLevel: NSWindow.Level?

    func present(urls: [URL], relativeTo anchor: NSView, behavior: CardShareBehavior = .systemShare) {
        guard !urls.isEmpty, let window = anchor.window, window.isVisible else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        hostWindow = window
        if behavior == .airDrop,
           let airDrop = NSSharingService(named: .sendViaAirDrop),
           airDrop.canPerform(withItems: urls) {
            airDrop.delegate = self
            activeService = airDrop
            airDrop.perform(withItems: urls)
            return
        }
        let picker = NSSharingServicePicker(items: urls)
        picker.delegate = self
        activePicker = picker
        picker.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxX)
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        activePicker = nil
        if let service { activeService = service } else if activeService == nil { restoreLevel() }
    }
    func sharingServicePicker(_ picker: NSSharingServicePicker, delegateFor service: NSSharingService) -> NSSharingServiceDelegate? { self }
    func sharingService(_ service: NSSharingService, sourceWindowForShareItems items: [Any], sharingContentScope: UnsafeMutablePointer<NSSharingService.SharingContentScope>) -> NSWindow? {
        // CardToasterWindow is a transparent borderless window; returning nil prevents macOS
        // from attaching a sheet dim overlay across the entire transparent window bounds.
        nil
    }
    func sharingService(_ service: NSSharingService, willShareItems items: [Any]) {
        guard let w = hostWindow else { return }
        if savedLevel == nil && w.level == .floating { savedLevel = w.level }
        if w.level == .floating { w.level = .normal }
    }
    func sharingService(_ service: NSSharingService, didShareItems items: [Any]) { activeService = nil; restoreLevel() }
    func sharingService(_ service: NSSharingService, didFailToShareItems items: [Any], error: Error) { activeService = nil; restoreLevel() }

    private func restoreLevel() {
        if let w = hostWindow, let savedLevel { w.level = savedLevel }
        savedLevel = nil
    }
}
