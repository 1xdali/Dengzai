import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum CardToasterStage: Equatable { case idle, popped(UUID), compose, archive }

struct CardToasterView: View {
    private struct CardPreview {
        let id: UUID
        let images: [NSImage]
    }

    @ObservedObject var store: CardNoteStore
    var initialStage: CardToasterStage = .idle
    var fixedStageHeight: CGFloat = 760
    var onClose: () -> Void
    var onOpenSettings: () -> Void

    @State private var stage: CardToasterStage = .idle
    @State private var cardVisible = false
    @State private var dockVisible = false
    @State private var leverOffset: CGFloat = 0
    @State private var preview: CardPreview?

    @State private var draftStyle: CardStyle = CardStyle.lastSelected
    @State private var draftText = ""
    @State private var draftImages: [CardDraftPhoto] = []
    @State private var editAttachmentsUnavailable = false
    @State private var editingCardID: UUID?
    @State private var archiveQuery = ""
    @State private var draftImportTask: Task<Void, Never>?
    @State private var isDropTargeted = false
    @State private var composerError: String?
    @State private var savingAnimation = false
    @State private var insertingCard = false
    @State private var insertPhaseOffset: CGFloat = -18
    @State private var chassisBounce: CGFloat = 0
    @State private var ledPulse = false
    @State private var keyMonitor: Any?
    @State private var leverTask: Task<Void, Never>?
    @State private var windowVisible = false
    @State private var popTask: Task<Void, Never>?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let shellWidth: CGFloat = 316
    private let shellHeight: CGFloat = 152
    private let frontWidth: CGFloat = 270
    private let frontHeight: CGFloat = 116
    private let slotWidth: CGFloat = 248
    private let slotFloorFromBottom: CGFloat = 130.5
    private let poppedCardWidth: CGFloat = 234
    private let composeCardWidth: CGFloat = 264
    private let bottomShadowBleed: CGFloat = 52
    private let topShadowBleed: CGFloat = 46
    private let stageWidth: CGFloat = 456

    init(store: CardNoteStore, initialStage: CardToasterStage = .idle, fixedStageHeight: CGFloat = 760,
         onClose: @escaping () -> Void, onOpenSettings: @escaping () -> Void) {
        self.store = store; self.initialStage = initialStage; self.fixedStageHeight = fixedStageHeight
        self.onClose = onClose; self.onOpenSettings = onOpenSettings
        _stage = State(initialValue: initialStage)
        _cardVisible = State(initialValue: initialStage != .idle)
        if case .popped = initialStage { _dockVisible = State(initialValue: true) }
    }

    private var activeCard: CardNoteRecord? {
        guard case .popped(let id) = stage else { return nil }
        return store.cards.first { $0.id == id }
    }

    private var maxCardViewportHeight: CGFloat {
        max(360, fixedStageHeight - slotFloorFromBottom - bottomShadowBleed - topShadowBleed - 20)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ToasterChassisBackdrop(shellWidth: shellWidth, shellHeight: shellHeight, slotWidth: slotWidth)
                .equatable().offset(x: -10, y: chassisBounce).zIndex(0)

            slotCardStage
                .frame(width: stageWidth, height: max(0, fixedStageHeight - bottomShadowBleed - slotFloorFromBottom), alignment: .bottom)
                .clipped().padding(.bottom, slotFloorFromBottom).zIndex(1)

            toasterFrontPanel.offset(y: chassisBounce).zIndex(2)

            CardToasterLever(offset: leverOffset, onBegin: { leverTask?.cancel(); leverOffset = 0 },
                             onClick: animateLeverClickAndPop, onPull: { triggerPopAnimation(playSound: false) })
                .allowsHitTesting(!savingAnimation)
                .offset(x: shellWidth * 0.5 - 11, y: chassisBounce).zIndex(3)
        }
        .padding(.bottom, bottomShadowBleed)
        .frame(width: stageWidth, height: fixedStageHeight, alignment: .bottom)
        .background(Color.clear)
        .onAppear { windowVisible = true; installKeyMonitor() }
        .onDisappear {
            windowVisible = false
            popTask?.cancel(); leverTask?.cancel(); cancelDraftImport()
            leverOffset = 0; finishInsertionIfNeeded()
            CardToasterSound.shared.suspend(); removeKeyMonitor()
        }
        .task {
            if let card = activeCard {
                let images = await store.previewImages(for: card)
                guard !Task.isCancelled, activeCard?.id == card.id else { return }
                preview = CardPreview(id: card.id, images: images)
                store.prefetchNextCard(excluding: card.id)
            }
        }
        .task(id: stage) {
            guard stage == .idle, let next = store.peekNextRandomCard(excluding: nil), next.id != preview?.id else { return }
            let images = await store.previewImages(for: next)
            guard !Task.isCancelled, stage == .idle, store.cards.contains(where: { $0.id == next.id }) else { return }
            preview = CardPreview(id: next.id, images: images)
        }
        .alert(L("卡片"), isPresented: Binding(get: { store.statusMessage != nil }, set: { if !$0 { store.statusMessage = nil } })) {
            Button(L("确定")) { store.statusMessage = nil }
        } message: { Text(store.statusMessage ?? "") }
        .onChange(of: store.cards) { cards in
            if case .popped(let id) = stage, !cards.contains(where: { $0.id == id }) {
                withAnimation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.82)) {
                    cardVisible = false; dockVisible = false; stage = .idle
                }
                preview = nil
            }
        }
    }

    // MARK: - 前面板

    private var toasterFrontPanel: some View {
        ZStack {
            ToasterFrontFaceBackdrop(frontWidth: frontWidth, frontHeight: frontHeight).equatable()
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 8) {
                    microKey("power", tint: Color(hex: 0x5B5852), label: L("关闭吐卡机"), action: onClose)
                    SoundToggleMicroKey()
                    microKey("chevron.down", tint: stage == .idle ? Color(hex: 0xABA79E) : Color(hex: 0x3D3B37),
                             label: L("收起当前卡片"), action: retractCurrentCard)
                        .disabled(stage == .idle || savingAnimation)
                    microKey("gearshape", tint: Color(hex: 0x3D3B37), label: L("设置"), action: onOpenSettings)
                    Spacer(minLength: 0)
                    Circle()
                        .fill(store.cards.isEmpty ? Color(hex: 0xC6C3BB) : SpecimenPalette.vermilion)
                        .frame(width: 5, height: 5)
                        .shadow(color: store.cards.isEmpty ? .clear : SpecimenPalette.vermilion.opacity(0.6), radius: 2.2)
                        .overlay(Circle().strokeBorder(.black.opacity(0.22), lineWidth: 0.45))
                        .padding(2)
                        .background(Circle().fill(Color(hex: 0xD4D1C8)).overlay(Circle().strokeBorder(.white.opacity(0.85), lineWidth: 0.5)))
                }
                .padding(.top, 11).padding(.horizontal, 14)

                Spacer(minLength: 0)

                HStack(alignment: .center, spacing: 9) {
                    Spacer(minLength: 0)
                    Button(action: toggleArchive) {
                        RecessedLEDCounterView(count: store.cards.count, ledPulse: ledPulse).equatable()
                    }
                    .buttonStyle(.plain)
                    .disabled(savingAnimation)
                    .accessibilityLabel(stage == .archive ? L("收起卡包总览") : L("浏览全部小卡"))
                    .help(stage == .archive ? L("收起卡包总览") : L("浏览全部小卡"))
                    Button(action: toggleCompose) {
                        Image(systemName: stage == .compose ? "minus" : "plus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(stage == .compose ? SpecimenPalette.vermilion : Color(hex: 0x4A4843))
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(TactileKeyStyle(compact: false))
                    .disabled(savingAnimation)
                    .accessibilityLabel(stage == .compose ? L("收起写卡") : L("写一张新小卡"))
                    .help(stage == .compose ? L("收起写卡") : L("写一张新小卡"))
                }
                .padding(.horizontal, 16).padding(.bottom, 13)
            }
        }
        .frame(width: frontWidth, height: frontHeight)
        .shadow(color: .black.opacity(0.08), radius: 2.5, y: 1.5)
        .padding(.bottom, 5).offset(x: -22)
    }

    private func microKey(_ icon: String, tint: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 9.5, weight: .bold)).foregroundStyle(tint).frame(width: 22, height: 22)
        }
        .buttonStyle(TactileKeyStyle(compact: true))
        .accessibilityLabel(label).help(label)
    }

    // MARK: - 卡片舞台

    private var slotCardStage: some View {
        ZStack(alignment: .bottom) {
            let popped = activeCard
            if let card = popped ?? store.cards.first(where: { $0.id == preview?.id }) {
                let paperVisible = popped != nil && cardVisible
                // Keep the staged card in the same render tree. The slot clips it at its resting offset.
                PoppedCardStageView(card: card, images: preview?.id == card.id ? preview?.images ?? [] : [],
                                    cardWidth: poppedCardWidth, maxHeight: maxCardViewportHeight,
                                    cardVisible: paperVisible, reduceMotion: reduceMotion)
                    .accessibilityHidden(!paperVisible)
                SideHardwareDockView(card: card, store: store, onEdit: { openEditor(for: card) })
                    .offset(x: 132, y: dockVisible ? -36 : 310)
                    .opacity(dockVisible ? 1 : 0)
                    .allowsHitTesting(dockVisible)
                    .accessibilityHidden(!dockVisible)
            }
            if stage == .compose {
                composerCardView
                    .fixedSize(horizontal: false, vertical: true)
                    .offset(x: -21, y: insertingCard ? insertPhaseOffset : (cardVisible ? -18 : 420))
                    .opacity(insertingCard || cardVisible ? 1 : 0)
            }
            if stage == .archive {
                archiveOverviewCardView
                    .fixedSize(horizontal: false, vertical: true)
                    .offset(x: -21, y: cardVisible ? -18 : 420)
                    .opacity(cardVisible ? 1 : 0)
            }
        }
    }

    // MARK: - 写卡窗（顶部悬浮 5 风格切换 + 所见即所得实体卡片）

    private var composerIsDark: Bool { draftStyle == .telemetry }

    private var composerCardView: some View {
        let editingCard = editingCardID.flatMap { id in store.cards.first { $0.id == id } }
        let serialLabel = editingCard?.formattedSerial ?? String(format: "NO.%03d", store.nextSerialNumber)
        let badgeAction = editingCard == nil ? "NEW" : "EDIT"
        let silhouette = CardSilhouetteShape(style: draftStyle, isExport: false)
        return VStack(spacing: 8) {
            composerStylePicker
                .frame(width: composeCardWidth)
                .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                .shadow(color: .black.opacity(0.09), radius: 10, y: 4)

            composerPhysicalBody(serialLabel: serialLabel, badgeAction: badgeAction)
                .frame(width: composeCardWidth)
                .clipShape(silhouette, style: FillStyle(eoFill: true))
                .overlay {
                    if isDropTargeted {
                        silhouette.stroke(SpecimenPalette.vermilion, lineWidth: 1.8)
                    } else if draftStyle == .telemetry {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.05), .black.opacity(0.45)], startPoint: .top, endPoint: .bottom), lineWidth: 0.9)
                    } else if draftStyle == .film {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 0.7)
                    } else {
                        silhouette.stroke(SpecimenPalette.ink.opacity(0.11), lineWidth: 0.9)
                    }
                }
                .background {
                    silhouette.fill(draftStyle.backdropFill, style: FillStyle(eoFill: true))
                        .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
                        .shadow(color: .black.opacity(0.10), radius: 16, y: 8)
                }
                .preferredColorScheme(composerIsDark ? .dark : .light)
                .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) { handleDroppedProviders($0) }
        }
    }

    @ViewBuilder
    private func composerPhysicalBody(serialLabel: String, badgeAction: String) -> some View {
        switch draftStyle {
        case .specimen:
            composerSpecimenBody(serialLabel: serialLabel, badgeAction: badgeAction)
        case .receipt:
            composerReceiptBody(serialLabel: serialLabel, badgeAction: badgeAction)
        case .telemetry:
            composerTelemetryBody(serialLabel: serialLabel, badgeAction: badgeAction)
        case .film:
            composerFilmBody(serialLabel: serialLabel, badgeAction: badgeAction)
        case .boardingPass:
            composerBoardingPassBody(serialLabel: serialLabel, badgeAction: badgeAction)
        }
    }

    private func composerSpecimenBody(serialLabel: String, badgeAction: String) -> some View {
        ZStack {
            SpecimenPalette.paper
            SpecimenPixelGridBackdrop(cell: 14).allowsHitTesting(false)
            SpecimenCornerMarks(inset: 7.5, size: 5.5).allowsHitTesting(false)
            VStack {
                HStack {
                    Spacer(minLength: 0)
                    Text("SPECIMEN")
                        .font(.system(size: 6.5, weight: .semibold, design: .monospaced))
                        .tracking(1.6).foregroundStyle(SpecimenPalette.ink.opacity(0.28))
                        .rotationEffect(.degrees(90)).fixedSize()
                        .frame(width: 10, height: 52)
                        .padding(.top, 22).padding(.trailing, 2)
                }
                Spacer(minLength: 0)
            }.allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 10) {
                composerPhotoBlock
                HStack(spacing: 8) {
                    Text("\(badgeAction) SPECIMEN // \(serialLabel)")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced)).tracking(0.7)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(SpecimenPalette.vermilion, in: RoundedRectangle(cornerRadius: 2.5, style: .continuous))
                    Spacer(minLength: 0)
                    composerImageCountMeta(color: SpecimenPalette.muted)
                }
                composerTextEditor(dark: false)
                composerErrorBanner(dark: false)
                Rectangle().fill(SpecimenPalette.hairline).frame(height: 0.75)
                composerActionFooter(dark: false, accent: SpecimenPalette.vermilion, saveTextColor: .white)
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 14)
        }
    }

    private func composerReceiptBody(serialLabel: String, badgeAction: String) -> some View {
        ZStack {
            SpecimenPalette.receiptPaper
            VStack(alignment: .leading, spacing: 9) {
                composerPhotoBlock
                    .padding(4)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(SpecimenPalette.receiptRule, style: StrokeStyle(lineWidth: 0.9, dash: [4, 3])))

                VStack(spacing: 2) {
                    composerDashedRule
                    composerDashedRule
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(badgeAction) RECEIPT // \(serialLabel)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced)).tracking(0.8)
                        .foregroundStyle(SpecimenPalette.receiptInk)
                    Spacer(minLength: 0)
                    composerImageCountMeta(color: SpecimenPalette.muted)
                }

                composerDashedRule
                composerTextEditor(dark: false)
                composerErrorBanner(dark: false)
                composerDashedRule
                composerActionFooter(dark: false, accent: SpecimenPalette.receiptInk, saveTextColor: .white)
                ReceiptBarcodeView(seed: "\(serialLabel)-PREVIEW").frame(height: 16).opacity(0.85)
            }
            .padding(.horizontal, 15).padding(.top, 15).padding(.bottom, 14)
        }
    }

    private func composerTelemetryBody(serialLabel: String, badgeAction: String) -> some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1A1C1F), SpecimenPalette.telemetryBase, Color(hex: 0x101113)], startPoint: .top, endPoint: .bottom)
            TelemetryRulerMarks(inset: 5.5).allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 10) {
                composerPhotoBlock
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(SpecimenPalette.telemetryWell))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))

                HStack(spacing: 8) {
                    Text("\(badgeAction) TELEMETRY // \(serialLabel)")
                        .font(.system(size: 8.2, weight: .bold, design: .monospaced)).tracking(0.7)
                        .foregroundStyle(SpecimenPalette.telemetryAmber)
                        .padding(.horizontal, 7.5).padding(.vertical, 3)
                        .background(SpecimenPalette.telemetryAmberBg, in: Capsule(style: .continuous))
                        .overlay(Capsule(style: .continuous).strokeBorder(SpecimenPalette.telemetryAmber.opacity(0.42), lineWidth: 0.7))
                    Spacer(minLength: 0)
                    HStack(spacing: 5) {
                        composerImageCountMeta(color: SpecimenPalette.telemetryMuted)
                        Circle().fill(SpecimenPalette.telemetryAmber).frame(width: 4.5, height: 4.5)
                            .shadow(color: SpecimenPalette.telemetryAmber.opacity(0.85), radius: 2.5)
                    }
                }

                composerTextEditor(dark: true)
                composerErrorBanner(dark: true)
                Rectangle().fill(SpecimenPalette.telemetryHairline).frame(height: 0.75)
                composerActionFooter(dark: true, accent: SpecimenPalette.telemetryAmber, saveTextColor: SpecimenPalette.telemetryBase)
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 14)
        }
    }

    private func composerFilmBody(serialLabel: String, badgeAction: String) -> some View {
        let railW: CGFloat = 21
        return ZStack {
            SpecimenPalette.filmBase
            HStack(spacing: 0) {
                FilmSprocketRail(isExport: false, leadingSide: true).frame(width: railW)
                Spacer(minLength: 0)
                FilmSprocketRail(isExport: false, leadingSide: false).frame(width: railW)
            }.allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 8) {
                composerPhotoBlock
                    .padding(4)
                    .background(SpecimenPalette.filmCream, in: RoundedRectangle(cornerRadius: 5, style: .continuous))

                HStack(spacing: 6) {
                    Text("\(badgeAction) FRAME // \(serialLabel)")
                        .font(.system(size: 8.2, weight: .bold, design: .monospaced)).tracking(0.7)
                        .foregroundStyle(SpecimenPalette.filmBase)
                    Spacer(minLength: 0)
                    composerImageCountMeta(color: SpecimenPalette.filmBase.opacity(0.82))
                }
                .padding(.horizontal, 7.5).padding(.vertical, 3.5)
                .background(SpecimenPalette.filmGold, in: RoundedRectangle(cornerRadius: 3.5, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    composerTextEditor(dark: false)
                    composerErrorBanner(dark: false)
                    Rectangle().fill(SpecimenPalette.hairline).frame(height: 0.75)
                    composerActionFooter(dark: false, accent: SpecimenPalette.filmGold, saveTextColor: SpecimenPalette.filmBase)
                }
                .padding(.horizontal, 9).padding(.vertical, 9)
                .background(SpecimenPalette.filmCream, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
            .padding(.horizontal, railW + 4).padding(.vertical, 12)
        }
    }

    private func composerBoardingPassBody(serialLabel: String, badgeAction: String) -> some View {
        ZStack {
            SpecimenPalette.passPaper
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 9) {
                    composerPhotoBlock

                    VStack(spacing: 0) {
                        Rectangle().fill(SpecimenPalette.passBorder).frame(height: 0.85)
                        HStack(spacing: 0) {
                            Text("PASS // \(serialLabel)")
                                .font(.system(size: 9.2, weight: .bold, design: .monospaced)).tracking(0.6)
                                .foregroundStyle(SpecimenPalette.ink)
                                .padding(.vertical, 5)
                            Spacer(minLength: 4)
                            Rectangle().fill(SpecimenPalette.passBorder).frame(width: 0.75, height: 20)
                            Text("\(draftImages.count)/\(CardNoteStore.maxImagesPerCard) IMG")
                                .font(.system(size: 7.8, weight: .semibold, design: .monospaced))
                                .foregroundStyle(SpecimenPalette.ink.opacity(0.75)).padding(.horizontal, 6)
                            Rectangle().fill(SpecimenPalette.passBorder).frame(width: 0.75, height: 20)
                            Text(badgeAction)
                                .font(.system(size: 7.8, weight: .semibold, design: .monospaced))
                                .foregroundStyle(SpecimenPalette.muted).padding(.leading, 6)
                        }
                        Rectangle().fill(SpecimenPalette.passBorder).frame(height: 0.85)
                    }

                    composerTextEditor(dark: false)
                    composerErrorBanner(dark: false)
                }
                .padding(.horizontal, 15).padding(.top, 15).padding(.bottom, 12)

                composerDashedRule.padding(.horizontal, 10)

                composerActionFooter(dark: false, accent: SpecimenPalette.vermilion, saveTextColor: .white)
                    .padding(.horizontal, 15)
                    .frame(height: 46)
            }
        }
    }

    private var composerDashedRule: some View {
        Rectangle()
            .fill(.clear)
            .frame(height: 1)
            .overlay(
                GeometryReader { geo in
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: 0.5))
                        p.addLine(to: CGPoint(x: geo.size.width, y: 0.5))
                    }
                    .stroke(SpecimenPalette.receiptRule, style: StrokeStyle(lineWidth: 0.9, dash: [3.5, 2.5]))
                }
            )
    }

    private var composerPhotoBlock: some View {
        composerPhotoZone
            .disabled(savingAnimation || draftImportTask != nil || editAttachmentsUnavailable)
            .overlay(alignment: .topTrailing) {
                if draftImportTask != nil { ProgressView().controlSize(.small).padding(7).allowsHitTesting(false) }
            }
    }

    private func composerImageCountMeta(color: Color) -> some View {
        Text("\(draftImages.count) / \(CardNoteStore.maxImagesPerCard) IMG")
            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(color)
    }

    private func composerTextEditor(dark: Bool) -> some View {
        TextField(L("卡片正文"), text: $draftText,
                  prompt: Text(L("写下此刻的想法… 情绪词与交易词会自动高亮"))
                    .foregroundColor((dark ? SpecimenPalette.telemetryMuted : SpecimenPalette.muted).opacity(0.78)),
                  axis: .vertical)
            .textFieldStyle(.plain).lineLimit(4, reservesSpace: true).disabled(savingAnimation)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(dark ? .white.opacity(0.92) : SpecimenPalette.ink)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .topLeading)
    }

    @ViewBuilder
    private func composerErrorBanner(dark: Bool) -> some View {
        if let composerError {
            Text(composerError).font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(dark ? Color(hex: 0xF87171) : Color(hex: 0xB91C1C))
        }
    }

    private func composerActionFooter(dark: Bool, accent: Color, saveTextColor: Color) -> some View {
        HStack(spacing: 8) {
            Button(action: closeComposer) {
                Text(L("取消")).font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(dark ? SpecimenPalette.telemetryMuted : SpecimenPalette.muted)
                    .padding(.horizontal, 10).padding(.vertical, 6).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(savingAnimation)
            Spacer(minLength: 0)
            let canSave = (!draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !draftImages.isEmpty)
                && !savingAnimation && draftImportTask == nil && !editAttachmentsUnavailable
            Button(action: saveComposedCard) {
                Text(L("保存")).font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(canSave ? saveTextColor : (dark ? .white.opacity(0.5) : .white))
                    .padding(.horizontal, 13).padding(.vertical, 6)
                    .background(canSave ? accent : (dark ? .white.opacity(0.18) : SpecimenPalette.ink.opacity(0.22)),
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }.buttonStyle(.plain).disabled(!canSave)
        }
    }

    // MARK: - 卡包总览

    private var filteredArchiveCards: [CardNoteRecord] {
        let q = archiveQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.cards }
        return store.cards.filter { card in
            card.text.localizedCaseInsensitiveContains(q)
                || card.formattedSerial.localizedCaseInsensitiveContains(q)
                || card.formattedDate.localizedCaseInsensitiveContains(q)
                || card.style.shortTitle.localizedCaseInsensitiveContains(q)
        }
    }

    private var archiveOverviewCardView: some View {
        let cards = filteredArchiveCards
        let maxListHeight = min(max(200, maxCardViewportHeight - 144), 348)
        let estimatedListHeight = min(CGFloat(cards.count) * 68 + 8, maxListHeight)
        return ZStack {
            SpecimenPalette.paper
            SpecimenPixelGridBackdrop(cell: 14).opacity(0.75).allowsHitTesting(false)
            SpecimenCornerMarks(inset: 8, size: 5.5).allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Circle().fill(SpecimenPalette.vermilion).frame(width: 5, height: 5)
                    Text("ARCHIVE")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(SpecimenPalette.ink)
                    Text("/")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(SpecimenPalette.ink.opacity(0.28))
                    if archiveQuery.isEmpty {
                        Text(String(format: "%02d", store.cards.count))
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(SpecimenPalette.muted)
                    } else {
                        Text(String(format: "%02d", cards.count))
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(SpecimenPalette.vermilion)
                        Text(String(format: "OF %02d", store.cards.count))
                            .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(SpecimenPalette.muted)
                    }
                    Spacer(minLength: 0)
                    Button(action: closeArchive) {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(SpecimenPalette.ink.opacity(0.55))
                            .frame(width: 20, height: 20)
                            .background(SpecimenPalette.ink.opacity(0.055), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("关闭总览"))
                }
                .padding(.bottom, 10)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(SpecimenPalette.muted.opacity(0.85))
                    TextField(L("搜索卡包"), text: $archiveQuery,
                              prompt: Text(L("搜索正文、编号或日期…")).foregroundColor(SpecimenPalette.muted.opacity(0.72)))
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5))
                        .foregroundStyle(SpecimenPalette.ink)
                    if !archiveQuery.isEmpty {
                        Button { archiveQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(SpecimenPalette.muted.opacity(0.65))
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9).padding(.vertical, 6.5)
                .background(Color.white.opacity(0.86), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(SpecimenPalette.ink.opacity(0.10), lineWidth: 0.75))
                .padding(.bottom, 10)

                Rectangle().fill(SpecimenPalette.hairline).frame(height: 0.75)

                if cards.isEmpty {
                    VStack(spacing: 7) {
                        Image(systemName: store.cards.isEmpty ? "tray" : "magnifyingglass")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(SpecimenPalette.muted.opacity(0.55))
                        Text(store.cards.isEmpty ? L("还没有小卡，点右下角 + 写一张吧") : L("没有找到匹配的小卡"))
                            .font(.system(size: 11))
                            .foregroundStyle(SpecimenPalette.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 128)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                                ArchiveCardRowView(
                                    card: card,
                                    showDivider: index < cards.count - 1,
                                    onPop: { popSpecificCard(card) },
                                    onEdit: { openEditor(for: card) }
                                )
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .frame(height: estimatedListHeight)
                }

                Rectangle().fill(SpecimenPalette.hairline).frame(height: 0.75).padding(.bottom, 8)

                HStack(alignment: .center) {
                    Text(L("点击弹出 · 悬停编辑"))
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundStyle(SpecimenPalette.muted.opacity(0.85))
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        Circle().fill(SpecimenPalette.vermilion).frame(width: 4, height: 4)
                        Text("Delight")
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .tracking(0.8)
                            .foregroundStyle(SpecimenPalette.ink.opacity(0.68))
                    }
                }
            }
            .padding(.horizontal, 15)
            .padding(.top, 14)
            .padding(.bottom, 12)
        }
        .frame(width: composeCardWidth)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SpecimenPalette.ink.opacity(0.11), lineWidth: 0.8))
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(SpecimenPalette.paper)
                .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
                .shadow(color: .black.opacity(0.10), radius: 16, y: 8)
        }
        .preferredColorScheme(.light)
    }

    private var composerStylePicker: some View {
        HStack(spacing: 3) {
            ForEach(CardStyle.allCases) { style in
                let selected = (draftStyle == style)
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                    withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.84)) {
                        draftStyle = style; CardStyle.lastSelected = style
                    }
                } label: {
                    HStack(spacing: 3.5) {
                        Circle().fill(style.swatchColor).frame(width: 5.5, height: 5.5)
                            .overlay(Circle().strokeBorder(.black.opacity(0.18), lineWidth: 0.4))
                        Text(style.shortTitle).font(.system(size: 9.5, weight: selected ? .semibold : .medium)).lineLimit(1)
                    }
                    .foregroundStyle(selected ? .white : SpecimenPalette.ink.opacity(0.72))
                    .frame(maxWidth: .infinity).padding(.vertical, 5.5)
                    .background(selected ? SpecimenPalette.ink : .clear,
                                in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(savingAnimation)
            }
        }
        .padding(3.5)
        .background(SpecimenPalette.paper.opacity(0.96), in: RoundedRectangle(cornerRadius: 9.5, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9.5, style: .continuous).strokeBorder(SpecimenPalette.ink.opacity(0.12), lineWidth: 0.75))
    }

    @ViewBuilder
    private var composerPhotoZone: some View {
        if draftImages.isEmpty {
            Button(action: pickImagesFromPanel) {
                VStack(spacing: 6) {
                    Image(systemName: "photo.badge.plus").font(.system(size: 19, weight: .medium))
                        .foregroundStyle(isDropTargeted ? SpecimenPalette.vermilion : (composerIsDark ? .white.opacity(0.6) : SpecimenPalette.ink.opacity(0.55)))
                    Text(L("点击、拖入或 ⌘V 粘贴 1～3 张图片")).font(.system(size: 11, weight: .medium))
                        .foregroundStyle(composerIsDark ? SpecimenPalette.telemetryMuted : SpecimenPalette.muted)
                }
                .frame(maxWidth: .infinity).frame(height: 128)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isDropTargeted ? SpecimenPalette.vermilion.opacity(0.06) : (composerIsDark ? .white.opacity(0.04) : SpecimenPalette.ink.opacity(0.035))))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(
                    isDropTargeted ? SpecimenPalette.vermilion.opacity(0.75) : (composerIsDark ? .white.opacity(0.18) : SpecimenPalette.ink.opacity(0.14)),
                    style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            }.buttonStyle(.plain)
        } else {
            VStack(spacing: 6) {
                composerPreviewGrid
                if draftImages.count < CardNoteStore.maxImagesPerCard {
                    Button(action: pickImagesFromPanel) {
                        HStack(spacing: 4) {
                            Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                            Text(LF("再加一张（最多 %d 张）", CardNoteStore.maxImagesPerCard)).font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(composerIsDark ? .white.opacity(0.75) : SpecimenPalette.ink.opacity(0.72))
                        .frame(maxWidth: .infinity).padding(.vertical, 5)
                        .background(composerIsDark ? .white.opacity(0.07) : SpecimenPalette.ink.opacity(0.045),
                                    in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var composerPreviewGrid: some View {
        let w = draftStyle == .film ? (composeCardWidth - 62) : (composeCardWidth - 38)
        switch draftImages.count {
        case 1: removablePhotoTile(0, maxW: w, maxH: 156)
        case 2: VStack(spacing: 4) { removablePhotoTile(0, maxW: w, maxH: 104); removablePhotoTile(1, maxW: w, maxH: 104) }
        default:
            let half = (w - 4) * 0.5
            VStack(spacing: 4) {
                removablePhotoTile(0, maxW: w, maxH: 100)
                HStack(spacing: 4) { removablePhotoTile(1, maxW: half, maxH: 76); removablePhotoTile(2, maxW: half, maxH: 76) }
            }
        }
    }

    private func removablePhotoTile(_ index: Int, maxW: CGFloat, maxH: CGFloat) -> some View {
        let img = draftImages[index].preview
        let ratio = img.size.height > 0 ? max(0.25, min(4.0, img.size.width / img.size.height)) : 1.5
        let h = min(maxH, maxW / ratio), w = min(maxW, h * ratio)
        return ZStack(alignment: .topTrailing) {
            Image(nsImage: img).resizable().frame(width: w, height: h).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    guard draftImages.indices.contains(index) else { return }
                    _ = draftImages.remove(at: index)
                }
            } label: {
                Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 18, height: 18).background(.black.opacity(0.62), in: Circle())
            }.buttonStyle(.plain).padding(5)
        }.frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: - 交互与动画

    private func animateLeverClickAndPop() {
        guard !savingAnimation else { return }
        leverTask?.cancel()
        if reduceMotion { triggerPopAnimation(); return }
        CardToasterSound.shared.playRatchetNotch(step: 1)
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        withAnimation(.timingCurve(0.25, 0.85, 0.35, 1.0, duration: 0.13)) { leverOffset = 46 }
        leverTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 75_000_000)
            guard !Task.isCancelled else { return }
            CardToasterSound.shared.playLatchClick()
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            try? await Task.sleep(nanoseconds: 70_000_000)
            guard !Task.isCancelled else { return }
            CardToasterSound.shared.playSpringPop()
            withAnimation(.spring(response: 0.22, dampingFraction: 0.50)) { leverOffset = 0 }
            triggerPopAnimation(playSound: false)
        }
    }

    private func triggerPopAnimation(playSound: Bool = true) {
        guard !savingAnimation else { return }
        guard !store.cards.isEmpty else { openComposer(); return }
        let currentID: UUID? = if case .popped(let id) = stage { id } else { nil }
        if let next = store.popRandomCard(excluding: currentID) { popSpecificCard(next, playSound: playSound) }
    }

    private func popSpecificCard(_ card: CardNoteRecord, playSound: Bool = true) {
        popTask?.cancel(); cancelDraftImport()
        if playSound { CardToasterSound.shared.playSpringPop() }
        let mounted = preview?.id == card.id ? preview : nil
        let cached = mounted?.images ?? store.previewImagesIfCached(for: card)
        popTask = Task { @MainActor in
            let departingID = activeCard?.id
            async let decoded: [NSImage] = cached != nil ? cached! : await store.previewImages(for: card)
            if !reduceMotion, stage != .idle && cardVisible {
                withAnimation(.easeIn(duration: 0.11)) { cardVisible = false }
                try? await Task.sleep(nanoseconds: 115_000_000)
            }
            let prepared = await decoded
            guard !Task.isCancelled else { return }
            guard store.cards.contains(where: { $0.id == card.id }) else {
                if let departingID, departingID == activeCard?.id { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { cardVisible = true } }
                return
            }
            if mounted == nil { preview = CardPreview(id: card.id, images: prepared) }
            stage = .popped(card.id)
            if !reduceMotion && mounted == nil {
                cardVisible = false
                try? await Task.sleep(nanoseconds: 16_000_000)
                guard !Task.isCancelled, activeCard?.id == card.id else { return }
            }
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            withAnimation(reduceMotion ? nil : .timingCurve(0.20, 0.75, 0.25, 1, duration: 0.34)) { cardVisible = true; dockVisible = true }
            store.prefetchNextCard(excluding: card.id)
        }
    }

    private func retractCurrentCard() {
        guard stage != .idle, !savingAnimation else { return }
        leverTask?.cancel(); leverOffset = 0
        if stage == .compose { closeComposer(); return }
        if stage == .archive { closeArchive(); return }
        popTask?.cancel()
        CardToasterSound.shared.playCardInsert()
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        if reduceMotion { cardVisible = false; dockVisible = false; stage = .idle; return }
        withAnimation(.easeIn(duration: 0.20)) { cardVisible = false; dockVisible = false }
        popTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 210_000_000)
            guard !Task.isCancelled else { return }
            stage = .idle
        }
    }

    private func toggleArchive() {
        guard !savingAnimation else { return }
        leverTask?.cancel(); leverOffset = 0
        stage == .archive ? closeArchive() : openArchive()
    }

    private func openArchive() {
        popTask?.cancel(); cancelDraftImport(); editingCardID = nil; composerError = nil
        insertingCard = false; dockVisible = false; stage = .archive
        if reduceMotion { cardVisible = true; return }
        cardVisible = false
        popTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 16_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) { cardVisible = true }
        }
    }

    private func closeArchive() {
        guard !savingAnimation else { return }
        popTask?.cancel()
        if reduceMotion { cardVisible = false; stage = .idle; return }
        withAnimation(.easeIn(duration: 0.18)) { cardVisible = false }
        popTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 190_000_000)
            guard !Task.isCancelled else { return }
            if stage == .archive { stage = .idle }
        }
    }

    private func toggleCompose() {
        guard !savingAnimation else { return }
        leverTask?.cancel(); leverOffset = 0
        stage == .compose ? closeComposer() : openComposer()
    }

    private func openComposer() {
        popTask?.cancel(); cancelDraftImport(); editingCardID = nil; composerError = nil
        editAttachmentsUnavailable = false
        draftText = ""; draftImages = []; draftStyle = CardStyle.lastSelected
        insertingCard = false; insertPhaseOffset = -18; dockVisible = false; stage = .compose
        if reduceMotion { cardVisible = true; return }
        cardVisible = false
        popTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 16_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) { cardVisible = true }
        }
    }

    private func openEditor(for card: CardNoteRecord) {
        guard !savingAnimation else { return }
        leverTask?.cancel(); leverOffset = 0
        popTask?.cancel(); cancelDraftImport(); composerError = nil
        editingCardID = card.id
        editAttachmentsUnavailable = !card.imageFilenames.isEmpty
        draftStyle = card.style
        draftText = card.text
        draftImages = []
        insertingCard = false; insertPhaseOffset = -18; dockVisible = false; stage = .compose
        if reduceMotion { cardVisible = true } else {
            cardVisible = false
            popTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 16_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) { cardVisible = true }
            }
        }
        guard !card.imageFilenames.isEmpty else { return }
        draftImportTask = Task { @MainActor in
            do {
                let photos = try await store.draftPhotos(for: card)
                guard !Task.isCancelled, editingCardID == card.id, stage == .compose else { return }
                draftImages = photos
                editAttachmentsUnavailable = false
                draftImportTask = nil
            } catch {
                guard !Task.isCancelled, editingCardID == card.id, stage == .compose else { return }
                composerError = error.localizedDescription
                draftImportTask = nil
            }
        }
    }

    private func closeComposer() {
        guard !savingAnimation else { return }
        popTask?.cancel(); cancelDraftImport(); editingCardID = nil; composerError = nil; insertingCard = false
        if reduceMotion { cardVisible = false; stage = .idle; return }
        withAnimation(.easeIn(duration: 0.18)) { cardVisible = false }
        popTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 190_000_000)
            guard !Task.isCancelled else { return }
            if stage == .compose { stage = .idle }
        }
    }

    private func saveComposedCard() {
        guard !savingAnimation, draftImportTask == nil, !editAttachmentsUnavailable else { return }
        composerError = nil; savingAnimation = true
        let text = draftText, images = draftImages.map(\.original), style = draftStyle
        let editID = editingCardID
        Task { @MainActor in
            do {
                if let editID {
                    let updated = try await store.updateCard(id: editID, text: text, images: images, style: style)
                    editingCardID = nil; draftText = ""; draftImages = []; savingAnimation = false
                    preview = nil
                    popSpecificCard(updated, playSound: true)
                } else {
                    try await store.createCard(text: text, images: images, style: style)
                    insertingCard = true
                    if windowVisible { startInsertion() } else { finishInsertionIfNeeded() }
                }
            } catch {
                savingAnimation = false; composerError = error.localizedDescription
            }
        }
    }

    private func startInsertion() {
        if reduceMotion { CardToasterSound.shared.playCardInsert(); finishInsertionIfNeeded(); return }
        insertPhaseOffset = -18
        withAnimation(.easeOut(duration: 0.085)) { insertPhaseOffset = -30 }
        popTask?.cancel()
        popTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 85_000_000)
            guard !Task.isCancelled else { return }
            CardToasterSound.shared.playCardInsert()
            withAnimation(.timingCurve(0.45, 0, 0.85, 0.45, duration: 0.28)) { insertPhaseOffset = 540 }
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard !Task.isCancelled else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            withAnimation(.easeOut(duration: 0.07)) { chassisBounce = 3.2; ledPulse = true }
            try? await Task.sleep(nanoseconds: 75_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.26, dampingFraction: 0.56)) { chassisBounce = 0 }
            withAnimation(.easeOut(duration: 0.28)) { ledPulse = false }
            finishInsertionIfNeeded()
        }
    }

    private func finishInsertionIfNeeded() {
        guard insertingCard else { return }
        draftText = ""; draftImages = []; insertingCard = false; insertPhaseOffset = -18
        chassisBounce = 0; ledPulse = false; cardVisible = false; savingAnimation = false; stage = .idle
    }

    // MARK: - 图片选择、拖放与粘贴

    private func pickImagesFromPanel() {
        let remaining = CardNoteStore.maxImagesPerCard - draftImages.count
        guard remaining > 0, !editAttachmentsUnavailable else { return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = remaining > 1; panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image]; panel.prompt = L("选择图片")
        if panel.runModal() == .OK { importDraftPhotos(panel.urls) { .file($0) } }
    }

    private func cancelDraftImport() { draftImportTask?.cancel(); draftImportTask = nil }

    private func importDraftPhotos<Input>(_ inputs: [Input], source: @escaping (Input) async -> CardDraftPhoto.Source?) {
        let remaining = CardNoteStore.maxImagesPerCard - draftImages.count
        guard stage == .compose, !savingAnimation, draftImportTask == nil, !editAttachmentsUnavailable, remaining > 0, !inputs.isEmpty else { return }
        composerError = nil
        draftImportTask = Task { @MainActor in
            var photos: [CardDraftPhoto] = []
            for input in inputs.prefix(remaining) {
                guard !Task.isCancelled, let src = await source(input), !Task.isCancelled else { continue }
                let worker = Task.detached(priority: .userInitiated) { Task.isCancelled ? nil : CardDraftPhoto.prepare(src) }
                if let photo = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() }) {
                    photos.append(photo)
                }
            }
            guard !Task.isCancelled else { return }
            draftImportTask = nil
            draftImages.append(contentsOf: photos)
            if photos.isEmpty { composerError = CardNoteError.invalidImageData.localizedDescription }
        }
    }

    private func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
        guard stage == .compose, !savingAnimation, draftImportTask == nil, !editAttachmentsUnavailable,
              draftImages.count < CardNoteStore.maxImagesPerCard else { return false }
        let accepted = Array(providers.lazy.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) || $0.canLoadObject(ofClass: NSImage.self)
        }.prefix(CardNoteStore.maxImagesPerCard - draftImages.count))
        let requests = accepted.map { provider in
            AsyncStream<CardDraftPhoto.Source> { stream in
                if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                    provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                        if let url = (item as? URL) ?? (item as? Data).flatMap({ URL(dataRepresentation: $0, relativeTo: nil) }), url.isFileURL {
                            stream.yield(.file(url))
                        }
                        stream.finish()
                    }
                } else {
                    let loading = provider.loadObject(ofClass: NSImage.self) { obj, _ in
                        if let img = obj as? NSImage { stream.yield(.image(img)) }
                        stream.finish()
                    }
                    stream.onTermination = { @Sendable reason in if case .cancelled = reason { loading.cancel() } }
                }
            }
        }
        guard !requests.isEmpty else { return false }
        importDraftPhotos(requests) { var it = $0.makeAsyncIterator(); return await it.next() }
        return true
    }

    private func pasteImageFromClipboardIfPresent() -> Bool {
        guard stage == .compose, !savingAnimation, draftImportTask == nil, !editAttachmentsUnavailable,
              draftImages.count < CardNoteStore.maxImagesPerCard else { return false }
        let pb = NSPasteboard.general
        let urls = (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? [])
            .filter { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true }
        if !urls.isEmpty { importDraftPhotos(urls) { .file($0) }; return true }
        guard let type = pb.types?.first(where: { UTType($0.rawValue)?.conforms(to: .image) == true }),
              let data = pb.data(forType: type) else { return false }
        importDraftPhotos([data]) { .data($0) }
        return true
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard CardToasterWindow.shared.isKey else { return event }
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if mods == .command, event.charactersIgnoringModifiers?.lowercased() == "v",
               MainActor.assumeIsolated({ pasteImageFromClipboardIfPresent() }) { return nil }
            if mods.isEmpty, event.keyCode == 49,
               MainActor.assumeIsolated({ guard stage != .compose && stage != .archive else { return false }; animateLeverClickAndPop(); return true }) { return nil }
            return event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor); self.keyMonitor = nil }
    }
}

private extension CardStyle {
    var composerSurface: Color {
        switch self {
        case .specimen: return SpecimenPalette.paper
        case .receipt: return SpecimenPalette.receiptPaper
        case .telemetry: return SpecimenPalette.telemetryBase
        case .film: return SpecimenPalette.filmCream
        case .boardingPass: return SpecimenPalette.passPaper
        }
    }
    var backdropFill: Color { self == .film ? SpecimenPalette.filmBase : composerSurface }
    var composerAccent: Color {
        switch self {
        case .specimen, .boardingPass: return SpecimenPalette.vermilion
        case .receipt: return SpecimenPalette.receiptInk
        case .telemetry: return SpecimenPalette.telemetryAmber
        case .film: return SpecimenPalette.filmGold
        }
    }
    var swatchColor: Color {
        switch self {
        case .specimen: return SpecimenPalette.vermilion
        case .receipt: return Color(hex: 0xD8DCD6)
        case .telemetry: return Color(hex: 0x1E2024)
        case .film: return SpecimenPalette.filmGold
        case .boardingPass: return Color(hex: 0x3B82F6)
        }
    }
    var archiveSpineColor: Color {
        switch self {
        case .specimen: return SpecimenPalette.vermilion
        case .receipt: return Color(hex: 0x8F938C)
        case .telemetry: return Color(hex: 0x22252A)
        case .film: return Color(hex: 0xC88A28)
        case .boardingPass: return Color(hex: 0x3A6296)
        }
    }
    var archiveTagTint: Color {
        switch self {
        case .specimen: return Color(hex: 0xD84315)
        case .receipt: return Color(hex: 0x5E625D)
        case .telemetry: return Color(hex: 0x25282E)
        case .film: return Color(hex: 0xA86E14)
        case .boardingPass: return Color(hex: 0x2F568B)
        }
    }
}

private struct ArchiveCardRowView: View {
    let card: CardNoteRecord
    let showDivider: Bool
    let onPop: () -> Void
    let onEdit: () -> Void

    @State private var hovering = false
    @State private var hoveringEdit = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Button(action: onPop) {
                    HStack(alignment: .top, spacing: 8) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(card.style.archiveSpineColor.opacity(hovering ? 0.95 : 0.72))
                            .frame(width: 2.5)
                            .padding(.vertical, 2)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Text(card.formattedSerial)
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(SpecimenPalette.ink)
                                Text(card.style.shortTitle)
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .foregroundStyle(card.style.archiveTagTint)
                                    .padding(.horizontal, 4.5).padding(.vertical, 1)
                                    .background(card.style.archiveTagTint.opacity(0.10), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                                Spacer(minLength: 4)
                                if !card.imageFilenames.isEmpty {
                                    HStack(spacing: 2) {
                                        Image(systemName: "photo").font(.system(size: 7.5))
                                        Text("\(card.imageFilenames.count)").font(.system(size: 8.5, design: .monospaced))
                                    }
                                    .foregroundStyle(SpecimenPalette.muted.opacity(0.85))
                                }
                                Text(card.formattedDate)
                                    .font(.system(size: 8.5, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(SpecimenPalette.muted.opacity(0.85))
                            }

                            Text(card.text.isEmpty ? L("（纯图片小卡）") : card.text)
                                .font(.system(size: 11.5, weight: .regular))
                                .lineSpacing(2)
                                .foregroundStyle(SpecimenPalette.ink.opacity(card.text.isEmpty ? 0.50 : 0.86))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if hovering {
                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(hoveringEdit ? .white : SpecimenPalette.ink.opacity(0.72))
                            .frame(width: 24, height: 24)
                            .background(hoveringEdit ? SpecimenPalette.vermilion : SpecimenPalette.ink.opacity(0.07), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .onHover { hoveringEdit = $0 }
                    .help(L("编辑这张小卡"))
                    .accessibilityLabel(L("编辑这张小卡"))
                    .transition(.opacity.combined(with: .scale(scale: 0.88)))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(hovering ? Color.white.opacity(0.88) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(hovering ? SpecimenPalette.ink.opacity(0.09) : Color.clear, lineWidth: 0.65)
            )
            .onHover { h in
                withAnimation(.easeOut(duration: 0.14)) {
                    hovering = h
                    if !h { hoveringEdit = false }
                }
            }
            .contextMenu {
                Button(L("弹出这张小卡"), action: onPop)
                Button(L("编辑这张小卡"), action: onEdit)
            }

            if showDivider {
                Rectangle()
                    .fill(SpecimenPalette.hairline)
                    .frame(height: 0.6)
                    .padding(.horizontal, 8)
                    .opacity(hovering ? 0 : 1)
            }
        }
    }
}

// MARK: - 右侧机械拉杆（非线性阻尼 + 5 档棘轮刻度 + 机械音效）

private struct CardToasterLever: View {
    let offset: CGFloat
    let onBegin: () -> Void
    let onClick: () -> Void
    let onPull: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var leverOffset: CGFloat = 0
    @State private var tracking = false
    @State private var dragging = false
    @State private var lastNotch = -1
    @State private var triggered = false

    private var displayedOffset: CGFloat { tracking ? leverOffset : offset + leverOffset }
    private let triggerThreshold: CGFloat = 32

    private func dampedTravel(_ rawY: CGFloat) -> CGFloat {
        guard rawY > 0 else { return 0 }
        if rawY <= 56 { return (1.0 - pow(1.0 - rawY / 56.0, 1.55)) * 48.0 }
        return 48.0 + 6.0 * (1.0 - exp(-(rawY - 56.0) / 38.0))
    }

    var body: some View {
        let litCount = displayedOffset > 2 ? min(5, Int(displayedOffset / 9.5) + 1) : 0
        ZStack(alignment: .topLeading) {
            VStack(spacing: 11) {
                ForEach(0..<5, id: \.self) { i in
                    let lit = i < litCount
                    Capsule()
                        .fill(lit ? SpecimenPalette.vermilion.opacity(i == 4 ? 1 : 0.88) : Color(hex: 0x62655E).opacity(i == 4 ? 0.85 : 0.42))
                        .frame(width: i == 4 ? 5.5 : 3.5, height: lit ? 1.3 : 1)
                }
            }.offset(x: -3, y: 14)

            ZStack {
                Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0x8F928A), Color(hex: 0xECEEE8)], startPoint: .leading, endPoint: .trailing)).frame(width: 9.5, height: 82)
                Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0x09090B), Color(hex: 0x1F2024)], startPoint: .leading, endPoint: .trailing)).frame(width: 6.5, height: 78)
                    .overlay(Capsule(style: .continuous).strokeBorder(.black.opacity(0.75), lineWidth: 0.7))
            }.offset(x: 3.5, y: 2)

            HStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xE6E9E2), Color(hex: 0x9CA198), Color(hex: 0x5E625B)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 12, height: 6)
                    .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(.black.opacity(0.25), lineWidth: 0.4))
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(LinearGradient(stops: [.init(color: Color(hex: 0xFF834D), location: 0), .init(color: SpecimenPalette.vermilion, location: 0.42),
                                                     .init(color: Color(hex: 0xC63208), location: 0.85), .init(color: Color(hex: 0x9C2404), location: 1)], startPoint: .top, endPoint: .bottom))
                    Capsule().fill(.white.opacity(dragging ? 0.44 : 0.34)).frame(width: 18, height: 2.2).offset(y: -4.2)
                    HStack(spacing: 3.5) {
                        ForEach(0..<3, id: \.self) { _ in
                            Capsule().fill(.black.opacity(0.22)).frame(width: 1, height: 7)
                                .overlay(Capsule().fill(.white.opacity(0.22)).frame(width: 0.6, height: 7).offset(x: 0.7))
                        }
                    }.offset(x: 2, y: 0.5)
                }
                .frame(width: 27, height: 16)
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .black.opacity(0.32)], startPoint: .top, endPoint: .bottom), lineWidth: 0.7))
                .scaleEffect(dragging ? 0.97 : 1)
                .shadow(color: .black.opacity(dragging ? 0.34 : 0.26), radius: dragging ? 2 : 3, y: dragging ? 1.2 : 2)
            }.offset(x: 6, y: 8 + displayedOffset)
        }
        .frame(width: 50, height: 92, alignment: .topLeading)
        .background(LeverDragBlocker()).contentShape(Rectangle())
        .help(L("下拉或点按拉杆，随机吐出一张小卡"))
        .highPriorityGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if !tracking { tracking = true; onBegin() }
                    if !dragging && abs(v.translation.height) >= 2 { dragging = true }
                    let travel = dampedTravel(v.translation.height)
                    leverOffset = travel
                    let notch = min(4, Int(travel / 9.5))
                    if notch > lastNotch && travel >= 7 {
                        lastNotch = notch
                        CardToasterSound.shared.playRatchetNotch(step: notch)
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    } else if notch < lastNotch { lastNotch = notch }
                    if travel >= triggerThreshold && !triggered {
                        triggered = true
                        CardToasterSound.shared.playLatchClick()
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    }
                }
                .onEnded { v in
                    let fire = leverOffset >= triggerThreshold || triggered
                    dragging = false; lastNotch = -1; triggered = false
                    withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.76)) { leverOffset = 0 }
                    tracking = false
                    if hypot(v.translation.width, v.translation.height) < 4 { onClick(); return }
                    if fire { CardToasterSound.shared.playSpringPop(); onPull() }
                }
        )
        .padding(.bottom, 28)
    }
}

// MARK: - 统一实体 3D 陶瓷按键样式 & 桥接辅助视图

private struct TactileKeyStyle: ButtonStyle {
    let compact: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        let rim: CGFloat = compact ? -1.2 : -1.6
        let wallY: CGFloat = pressed ? (compact ? 0.2 : 0.3) : (compact ? 1.1 : 1.4)
        configuration.label
            .opacity(isEnabled ? 1 : 0.55)
            .background {
                ZStack {
                    Circle().fill(Color(hex: 0x8F8C84).opacity(compact ? 0.45 : 0.55)).padding(rim)
                        .overlay(Circle().strokeBorder(LinearGradient(colors: [.black.opacity(0.22), .white.opacity(0.84)], startPoint: .top, endPoint: .bottom), lineWidth: 0.65).padding(rim))
                    Circle().fill(Color(hex: 0xC6C2B8)).offset(y: wallY)
                        .shadow(color: .black.opacity(pressed ? 0.07 : 0.20), radius: pressed ? 0.4 : 1.3, y: pressed ? 0.25 : 0.95)
                    Circle().fill(LinearGradient(colors: [Color(hex: 0xFCFBF8), Color(hex: 0xE7E3DA)], startPoint: .top, endPoint: .bottom))
                        .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.92), Color(hex: 0xB8B4AA).opacity(0.68)], startPoint: .top, endPoint: .bottom), lineWidth: 0.68))
                }
            }
            .offset(y: pressed ? (compact ? 0.9 : 1.1) : 0)
            .contentShape(Circle())
    }
}

private struct BraunVentGrid: View {
    var body: some View {
        Canvas { ctx, _ in
            for r in 0..<3 {
                for c in 0..<8 {
                    let x = CGFloat(c) * 5.4 + 1, y = CGFloat(r) * 5.4 + 1
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(Color(hex: 0x6E6B63).opacity(0.45)))
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y + 0.75, width: 2, height: 1.3)), with: .color(.white.opacity(0.65)))
                }
            }
        }
    }
}

private struct HardwareDockShareKey: View {
    let help: String
    let share: (NSView) -> Void
    @State private var anchorView: NSView?

    var body: some View {
        Button { if let anchorView { share(anchorView) } } label: {
            Image(systemName: "square.and.arrow.up").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(hex: 0x3F3E3A)).frame(width: 28, height: 28)
        }
        .buttonStyle(TactileKeyStyle(compact: false))
        .background(AnchorViewResolver(anchor: $anchorView))
        .help(help)
    }
}

private struct AnchorViewResolver: NSViewRepresentable {
    @Binding var anchor: NSView?
    func makeNSView(context: Context) -> NSView { let v = NSView(); DispatchQueue.main.async { anchor = v }; return v }
    func updateNSView(_ nsView: NSView, context: Context) { if anchor !== nsView { DispatchQueue.main.async { anchor = nsView } } }
}

private struct LeverDragBlocker: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NonDraggableView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
    private final class NonDraggableView: NSView { override var mouseDownCanMoveWindow: Bool { false } }
}

// MARK: - Metal 缓存硬件静物层 & 状态隔离高频子视图

private struct ToasterChassisBackdrop: View, Equatable {
    let shellWidth: CGFloat
    let shellHeight: CGFloat
    let slotWidth: CGFloat

    var body: some View {
        let shell = RoundedRectangle(cornerRadius: 29, style: .continuous)
        ZStack(alignment: .top) {
            Capsule(style: .continuous).fill(.black.opacity(0.11)).frame(width: shellWidth - 44, height: 10)
                .blur(radius: 10).offset(y: shellHeight - 1).allowsHitTesting(false)

            HStack { rubberFoot; Spacer(); rubberFoot }.frame(width: shellWidth - 64).offset(y: shellHeight - 4.5)

            shell
                .fill(LinearGradient(stops: [.init(color: Color(hex: 0xF1F2EE), location: 0), .init(color: Color(hex: 0xDCDED8), location: 0.18),
                                             .init(color: Color(hex: 0xC6C8C1), location: 0.58), .init(color: Color(hex: 0xA8ABA3), location: 1)], startPoint: .top, endPoint: .bottom))
                .overlay(Image(nsImage: ClockMetalGrain.image).resizable().opacity(0.15).clipShape(shell))
                .overlay(shell.fill(LinearGradient(colors: [.white.opacity(0.26), .clear, .black.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                .overlay(shell.inset(by: 0.5).strokeBorder(LinearGradient(colors: [.white.opacity(0.92), .white.opacity(0.22), Color(hex: 0x6E716A).opacity(0.65)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .overlay(shell.inset(by: 2.2).strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .clear, .black.opacity(0.14)], startPoint: .top, endPoint: .bottom), lineWidth: 0.6))
                .frame(width: shellWidth, height: shellHeight)
                .shadow(color: .black.opacity(0.11), radius: 2, y: 1.5)
                .shadow(color: .black.opacity(0.09), radius: 18, y: 10)

            ZStack {
                Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0x9C9F97), Color(hex: 0xE6E8E2)], startPoint: .top, endPoint: .bottom)).frame(width: slotWidth + 6, height: 18)
                Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0x060607), Color(hex: 0x161619), Color(hex: 0x242429)], startPoint: .top, endPoint: .bottom)).frame(width: slotWidth, height: 13)
                    .overlay(Capsule(style: .continuous).strokeBorder(.black.opacity(0.72), lineWidth: 1))
            }.padding(.top, 9).offset(x: -11)
        }
        .frame(width: shellWidth, height: shellHeight)
        .padding(.horizontal, 48).padding(.top, 32).padding(.bottom, 50)
        .drawingGroup()
        .padding(.horizontal, -48).padding(.top, -32).padding(.bottom, -50)
    }

    private var rubberFoot: some View {
        Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0x2C2D2B), Color(hex: 0x141514)], startPoint: .top, endPoint: .bottom))
            .frame(width: 28, height: 6.5).shadow(color: .black.opacity(0.28), radius: 2.2, y: 1.5)
    }
}

private struct ToasterFrontFaceBackdrop: View, Equatable {
    let frontWidth: CGFloat
    let frontHeight: CGFloat

    var body: some View {
        let face = RoundedRectangle(cornerRadius: 22, style: .continuous)
        ZStack(alignment: .bottomLeading) {
            face
                .fill(LinearGradient(stops: [.init(color: Color(hex: 0xFAF9F5), location: 0), .init(color: Color(hex: 0xF3F0E9), location: 0.45), .init(color: Color(hex: 0xE7E3D9), location: 1)], startPoint: .top, endPoint: .bottom))
                .overlay(Image(nsImage: ClockMetalGrain.image).resizable().opacity(0.04).clipShape(face))
                .overlay(face.strokeBorder(Color(hex: 0x7A7D76).opacity(0.24), lineWidth: 0.8))
                .overlay(face.inset(by: 0.9).strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.18), .black.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 0.9))
            VStack(alignment: .leading, spacing: 6) {
                BraunVentGrid().frame(width: 44, height: 14)
                Text("Delight").font(.system(size: 9.5, weight: .semibold, design: .monospaced)).tracking(1.1).foregroundStyle(Color(hex: 0x7D7A72).opacity(0.78))
            }.padding(.leading, 16).padding(.bottom, 13)
        }
        .frame(width: frontWidth, height: frontHeight)
        .drawingGroup()
    }
}

private struct SoundToggleMicroKey: View {
    @ObservedObject private var sound = CardToasterSound.shared
    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            sound.toggleMuted()
        } label: {
            Image(systemName: sound.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(sound.muted ? Color(hex: 0xA6A29A) : Color(hex: 0x3D3B37))
                .frame(width: 22, height: 22)
        }
        .buttonStyle(TactileKeyStyle(compact: true))
        .help(sound.muted ? L("开启机械音效") : L("关闭机械音效"))
    }
}

private struct RecessedLEDCounterView: View, Equatable {
    let count: Int
    let ledPulse: Bool

    var body: some View {
        let lens = Capsule(style: .continuous)
        ZStack {
            Text("888").font(.system(size: 13, weight: .bold, design: .monospaced)).monospacedDigit().tracking(1.6).foregroundStyle(Color(hex: 0xFF9F2E).opacity(0.11))
            Text(String(format: "%03d", count)).font(.system(size: 13, weight: .bold, design: .monospaced)).monospacedDigit().tracking(1.6)
                .foregroundStyle(ledPulse ? Color(hex: 0xFFE09E) : Color(hex: 0xFFB84D))
                .shadow(color: Color(hex: 0xFF8C00).opacity(ledPulse ? 1 : 0.85), radius: ledPulse ? 6 : 3)
                .scaleEffect(ledPulse ? 1.08 : 1)
        }
        .padding(.horizontal, 11).frame(height: 27)
        .background(lens.fill(LinearGradient(colors: [Color(hex: 0x0C0907), Color(hex: 0x1D1610), Color(hex: 0x130E0A)], startPoint: .top, endPoint: .bottom)))
        .overlay(lens.fill(LinearGradient(stops: [.init(color: .white.opacity(0.16), location: 0), .init(color: .white.opacity(0.03), location: 0.42), .init(color: .clear, location: 0.48)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        .overlay(lens.strokeBorder(LinearGradient(colors: [.black.opacity(0.88), .black.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom), lineWidth: 2))
        .overlay(lens.strokeBorder(.black.opacity(0.65), lineWidth: 0.75))
        .padding(2)
        .background(Capsule(style: .continuous).fill(LinearGradient(colors: [Color(hex: 0xB8B5AC), Color(hex: 0xF8F7F3)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Capsule(style: .continuous).strokeBorder(.black.opacity(0.12), lineWidth: 0.5)))
    }
}

private struct CardContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { let n = nextValue(); if n > 0 { value = n } }
}

private struct PoppedCardStageView: View {
    let card: CardNoteRecord
    let images: [NSImage]
    let cardWidth: CGFloat
    let maxHeight: CGFloat
    let cardVisible: Bool
    let reduceMotion: Bool

    @ObservedObject private var lexicon = SpecimenLexiconStore.shared
    @State private var hoveringCard = false
    @State private var paperHeight: CGFloat?

    private var cardContent: some View {
        SpecimenCardView(serialText: card.formattedSerial, dateText: card.formattedDate, timeText: card.formattedTime,
                         text: card.text, images: images, style: card.style, width: cardWidth, isExport: false, lexiconRevision: lexicon.revision)
            .equatable().fixedSize(horizontal: false, vertical: true)
            .background { GeometryReader { Color.clear.preference(key: CardContentHeightKey.self, value: $0.size.height) } }
    }

    var body: some View {
        let silhouette = CardSilhouetteShape(style: card.style, isExport: false)
        let viewportHeight = min(paperHeight ?? maxHeight, maxHeight)
        ScrollView(.vertical, showsIndicators: false) {
            cardContent
        }
        .id(card.id)
        .scrollDisabled((paperHeight ?? maxHeight) <= maxHeight)
        .frame(width: cardWidth, height: viewportHeight)
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [.clear, .black.opacity(0.16)], startPoint: .top, endPoint: .bottom).frame(height: 12).allowsHitTesting(false)
        }
        .clipShape(silhouette, style: FillStyle(eoFill: true))
        .background {
            silhouette.fill(card.style.backdropFill, style: FillStyle(eoFill: true))
                .shadow(color: .black.opacity(hoveringCard ? 0.08 : 0.06), radius: 2, y: 1)
                .shadow(color: .black.opacity(hoveringCard ? 0.11 : 0.08), radius: 15, y: 8)
                .allowsHitTesting(false)
        }
        .onPreferenceChange(CardContentHeightKey.self) { height in
            if height > 0 { paperHeight = height }
        }
        .rotationEffect(.degrees(hoveringCard ? 0 : -0.8), anchor: .bottom)
        .scaleEffect(hoveringCard ? 1.01 : 1)
        .offset(x: -21, y: cardVisible ? 3 : maxHeight + 24)
        .allowsHitTesting(cardVisible)
        .onHover { h in withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.8)) { hoveringCard = h } }
    }
}

private struct SideDockBackdrop: View, Equatable {
    var body: some View {
        let shape = Capsule(style: .continuous)
        shape
            .fill(LinearGradient(stops: [.init(color: Color(hex: 0xEEEEEC), location: 0), .init(color: Color(hex: 0xD8DAD4), location: 0.55), .init(color: Color(hex: 0xC2C5BD), location: 1)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Image(nsImage: ClockMetalGrain.image).resizable().opacity(0.12).clipShape(shape))
            .overlay(shape.inset(by: 0.5).strokeBorder(LinearGradient(colors: [.white.opacity(0.88), Color(hex: 0x7A7D75).opacity(0.45)], startPoint: .top, endPoint: .bottom), lineWidth: 0.9))
            .drawingGroup()
    }
}

private struct SideHardwareDockView: View {
    let card: CardNoteRecord
    let store: CardNoteStore
    var onEdit: () -> Void = {}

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

            HardwareDockShareKey(help: L("AirDrop 或系统分享到手机")) { anchor in
                let target = store.cards.first { $0.id == card.id } ?? card
                performExport {
                    let urls = try await store.ensureExportFiles(for: target)
                    DispatchQueue.main.async { CardShareCoordinator.shared.present(urls: urls, relativeTo: anchor) }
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

            dockKey("pencil", tint: Color(hex: 0x3F3E3A), help: L("编辑这张小卡")) {
                onEdit()
            }.accessibilityLabel(L("编辑这张小卡")).disabled(exportBusy)

            dockKey("shuffle", tint: SpecimenPalette.vermilion, help: L("随机切换当前卡片主题")) {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                CardToasterSound.shared.playRatchetNotch(step: 2)
                copiedFeedback = false
                cancelExport()
                withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82)) { _ = store.randomizeCardStyle(card.id) }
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
        .shadow(color: .black.opacity(0.10), radius: 2, y: 1.5)
        .shadow(color: .black.opacity(0.08), radius: 14, y: 7)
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
        }.buttonStyle(TactileKeyStyle(compact: false)).help(help)
    }
}

@MainActor
private final class CardShareCoordinator: NSObject, @preconcurrency NSSharingServicePickerDelegate, NSSharingServiceDelegate {
    static let shared = CardShareCoordinator()
    private var activePicker: NSSharingServicePicker?
    private var activeService: NSSharingService?
    private weak var hostWindow: NSWindow?
    private var savedLevel: NSWindow.Level?

    func present(urls: [URL], relativeTo anchor: NSView) {
        guard !urls.isEmpty, let window = anchor.window, window.isVisible else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        hostWindow = window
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
    func sharingService(_ service: NSSharingService, sourceWindowForShareItems items: [Any], sharingContentScope: UnsafeMutablePointer<NSSharingService.SharingContentScope>) -> NSWindow? { hostWindow }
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
