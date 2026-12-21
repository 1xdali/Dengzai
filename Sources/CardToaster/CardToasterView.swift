import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum CardToasterStage: Equatable { case idle, popped(UUID), compose, archive }

struct CardToasterView: View {
    private enum ComposerMode: String, CaseIterable, Identifiable {
        case note, tweet
        var id: String { rawValue }
        var label: String { self == .note ? L("手写卡片") : L("推文卡片") }
    }

    private struct CardPreview {
        let id: UUID
        let images: [NSImage]
        let tweetAssets: TweetCardAssetBundle
    }

    @ObservedObject var store: CardNoteStore
    var initialStage: CardToasterStage = .idle
    @ObservedObject var layout: ToasterLayout
    @State private var composerHeight: CGFloat = 480
    private var below: Bool { layout.placement.below }
    private var stageHeight: CGFloat {
        below ? layout.placement.extensionHeight + bottomShadowBleed - 12
              : layout.placement.frame.height - bottomShadowBleed - slotFloorFromBottom
    }
    var onClose: () -> Void
    var onOpenSettings: () -> Void

    @State private var stage: CardToasterStage = .idle
    @State private var cardVisible = false
    @State private var dockVisible = false
    @State private var leverOffset: CGFloat = 0
    @State private var preview: CardPreview?

    @State private var draftStyle: CardStyle = CardStyle.lastSelected
    @State private var composerMode: ComposerMode = .note
    @State private var tweetURLInput = ""
    @State private var tweetTheme: TweetCardTheme = TweetCardTheme.lastSelected
    @State private var fetchedTweet: FetchedTweetCard?
    @State private var tweetFetching = false
    @State private var tweetFetchTask: Task<Void, Never>?
    @State private var manualTweetMode = false
    @State private var manualTweetAuthorName = ""
    @State private var manualTweetHandle = ""
    @State private var manualTweetText = ""
    @State private var manualTweetAvatar: NSImage?
    @State private var manualTweetVerifiedType: String?
    @State private var manualLoadedHandle = ""
    @State private var manualProfileLoading = false
    @State private var manualProfileTask: Task<Void, Never>?
    @State private var draftText = ""
    @State private var draftImages: [CardDraftPhoto] = []
    @State private var editAttachmentsUnavailable = false
    @State private var editingCardID: UUID?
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

    private let frontWidth: CGFloat = 282
    private let frontHeight: CGFloat = 118
    private let boxDepthX: CGFloat = 6.5
    private let boxDepthY: CGFloat = 7.5
    private let slotWidth: CGFloat = 238
    private let slotFloorFromBottom: CGFloat = 121.0
    private let poppedCardWidth: CGFloat = 234
    private let composeCardWidth: CGFloat = 264
    private let bottomShadowBleed: CGFloat = 52
    private let stageWidth = ToasterPlacement.width

    init(store: CardNoteStore, initialStage: CardToasterStage = .idle, layout: ToasterLayout,
         onClose: @escaping () -> Void, onOpenSettings: @escaping () -> Void) {
        self.store = store; self.initialStage = initialStage; self.layout = layout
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
        stage == .idle ? 541 : max(1, min(541, stageHeight - 32))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ToasterChassisBackdrop(frontWidth: frontWidth, frontHeight: frontHeight, depthX: boxDepthX, depthY: boxDepthY, slotWidth: slotWidth)
                .equatable().offset(x: -21, y: chassisBounce).zIndex(0)

            slotCardStage
                .frame(width: stageWidth, height: stageHeight, alignment: below ? .top : .bottom)
                .clipped().contentShape(Rectangle())
                .allowsHitTesting(stage != .idle)
                .offset(y: below ? stageHeight + 12 : -slotFloorFromBottom).zIndex(1)

            toasterFrontPanel.offset(x: -21 - boxDepthX * 0.5, y: chassisBounce).zIndex(2)

            CardToasterLever(offset: leverOffset, onBegin: { leverTask?.cancel(); leverOffset = 0 },
                             onClick: animateLeverClickAndPop, onPull: { triggerPopAnimation(playSound: false) })
                .allowsHitTesting(!savingAnimation)
                // 右侧面中轴在 x = -21 + frontWidth/2 (= +120.0)；拨杆视图宽 44、轨道在局部 x = 5.5，故 center = +120 + (22 - 5.5) = +136.5
                .offset(x: -21 + frontWidth * 0.5 + 16.5, y: chassisBounce - 2).zIndex(3)
        }
        .padding(.bottom, bottomShadowBleed + layout.placement.extensionHeight)
        .frame(width: stageWidth, height: layout.placement.frame.height, alignment: .bottom)
        .onChange(of: stage != .idle) { expanded in layout.expand(expanded) }
        .background(Color.clear)
        .onAppear {
            windowVisible = true
            installKeyMonitor()
            consumeExternalActionIfNeeded()
        }
        .onReceive(CardToasterActionBus.shared.$pending) { pending in
            guard pending != nil else { return }
            consumeExternalActionIfNeeded()
        }
        .onDisappear {
            windowVisible = false
            popTask?.cancel(); leverTask?.cancel(); cancelDraftImport(); cancelTweetFetch(); resetManualTweetDraft()
            leverOffset = 0; finishInsertionIfNeeded()
            CardToasterSound.shared.suspend(); removeKeyMonitor()
        }
        .task {
            if let card = activeCard {
                let images = await store.previewImages(for: card)
                let tweetAssets = card.isTweetCard ? await store.tweetAssets(for: card) : .empty
                guard !Task.isCancelled, activeCard?.id == card.id else { return }
                preview = CardPreview(id: card.id, images: images, tweetAssets: tweetAssets)
                store.prefetchNextCard(excluding: card.id)
            }
        }
        .task(id: stage) {
            guard stage == .idle, let next = store.peekNextRandomCard(excluding: nil), next.id != preview?.id else { return }
            let images = await store.previewImages(for: next)
            let tweetAssets = next.isTweetCard ? await store.tweetAssets(for: next) : .empty
            if let tweet = next.tweet {
                let colors = TweetCardPalette.colors(for: tweet.theme)
                _ = TweetTextFormatter.attributedText(tweet.text, fontSize: 11.5, primary: colors.primaryText, link: colors.linkBlue, isDark: colors.isDark)
            }
            guard !Task.isCancelled, stage == .idle, store.cards.contains(where: { $0.id == next.id }) else { return }
            preview = CardPreview(id: next.id, images: images, tweetAssets: tweetAssets)
        }
        .overlay(alignment: .bottom) {
            if let status = store.statusMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SpecimenPalette.vermilion)
                    Text(status)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(SpecimenPalette.ink)
                        .lineLimit(2)
                    Button { store.statusMessage = nil } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(SpecimenPalette.muted)
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(SpecimenPalette.paper, in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(SpecimenPalette.ink.opacity(0.14), lineWidth: 0.75))
                .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
                .padding(.bottom, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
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
                .overlay(ToasterDragSurface(layout: layout))
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 7) {
                    microKey("power", tint: ToasterMetalPalette.inkDark, label: L("关闭吐卡机"), action: onClose)
                    SoundToggleMicroKey()
                    microKey("chevron.down", tint: stage == .idle ? ToasterMetalPalette.inkMuted : ToasterMetalPalette.inkDark,
                             label: L("收起当前卡片"), action: retractCurrentCard)
                        .disabled(stage == .idle || savingAnimation)
                    microKey("gearshape", tint: ToasterMetalPalette.inkDark, label: L("设置"), action: onOpenSettings)
                    Spacer(minLength: 0)
                    AspectRatioMicroKey()
                    Circle()
                        .fill(store.cards.isEmpty ? Color(hex: 0xA8AEB8) : ToasterMetalPalette.orangeFaceTop)
                        .frame(width: 5, height: 5)
                        .shadow(color: store.cards.isEmpty ? .clear : ToasterMetalPalette.orangeFaceTop.opacity(0.65), radius: 2)
                        .overlay(Circle().strokeBorder(.black.opacity(0.25), lineWidth: 0.45))
                        .padding(1.8)
                        .background(Circle().fill(Color(hex: 0xC1C6CE)).overlay(Circle().strokeBorder(.white.opacity(0.85), lineWidth: 0.5)))
                }
                .padding(.top, 11).padding(.horizontal, 14)

                Spacer(minLength: 0)

                HStack(alignment: .center, spacing: 9) {
                    Spacer(minLength: 0)
                    Button(action: toggleArchive) {
                        RecessedLEDCounterView(count: store.cards.count, ledPulse: ledPulse).equatable()
                            .background(HardwareDragBlocker())
                    }
                    .buttonStyle(.plain)
                    .disabled(savingAnimation)
                    .accessibilityLabel(stage == .archive ? L("收起卡包总览") : L("浏览全部小卡"))
                    .help(stage == .archive ? L("收起卡包总览") : L("浏览全部小卡"))
                    Button(action: toggleCompose) {
                        Image(systemName: stage == .compose ? "minus" : "plus")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(Color(hex: 0x1D110A))
                            .frame(width: 34, height: 28)
                    }
                    .buttonStyle(TactileKeyStyle(compact: false, cornerRadius: 6.5, variant: .orange))
                    .disabled(savingAnimation)
                    .accessibilityLabel(stage == .compose ? L("收起写卡") : L("写一张新小卡"))
                    .help(stage == .compose ? L("收起写卡") : L("写一张新小卡"))
                }
                .padding(.horizontal, 16).padding(.bottom, 13)
            }
        }
        .frame(width: frontWidth, height: frontHeight)
    }

    private func microKey(_ icon: String, tint: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 9.5, weight: .bold)).foregroundStyle(tint).frame(width: 22, height: 22)
        }
        .buttonStyle(TactileKeyStyle(compact: true, cornerRadius: 5.5))
        .accessibilityLabel(label).help(label)
    }

    // MARK: - 卡片舞台

    private var dockOffset: CGFloat {
        guard dockVisible else { return below ? -310 : 310 }
        return below ? 10 : -min(36, max(8, stageHeight - 262))
    }

    private var slotCardStage: some View {
        ZStack(alignment: below ? .top : .bottom) {
            let popped = activeCard
            if let card = popped ?? store.cards.first(where: { $0.id == preview?.id }) {
                let paperVisible = popped != nil && cardVisible
                // Keep the staged card in the same render tree. The slot clips it at its resting offset.
                PoppedCardStageView(card: card,
                                    images: preview?.id == card.id ? preview?.images ?? [] : [],
                                    tweetAssets: preview?.id == card.id ? preview?.tweetAssets ?? .empty : .empty,
                                    cardWidth: poppedCardWidth, maxHeight: maxCardViewportHeight,
                                    cardVisible: paperVisible, reduceMotion: reduceMotion, below: below)
                    .accessibilityHidden(!paperVisible)
                SideHardwareDockView(card: card, store: store, onEdit: { openEditor(for: card) })
                    .scaleEffect(min(1, max(0.5, (stageHeight - 20) / 248)), anchor: below ? .top : .bottom)
                    .offset(x: 132, y: dockOffset)
                    .opacity(dockVisible ? 1 : 0)
                    .allowsHitTesting(dockVisible)
                    .accessibilityHidden(!dockVisible)
            }
            if stage == .compose {
                ScrollView(.vertical, showsIndicators: false) {
                    composerCardView
                        .fixedSize(horizontal: false, vertical: true)
                        .background(GeometryReader { proxy in
                            Color.clear.preference(key: CardContentHeightKey.self, value: proxy.size.height)
                        })
                }
                .onPreferenceChange(CardContentHeightKey.self) { if $0 > 0 { composerHeight = $0 } }
                .frame(width: composeCardWidth + 40, height: min(maxCardViewportHeight, composerHeight))
                .offset(x: -21, y: (below ? -1 : 1) * (insertingCard ? insertPhaseOffset : (cardVisible ? -18 : 560)))
                    .opacity(insertingCard || cardVisible ? 1 : 0)
            }
            if stage == .archive {
                CardArchiveCardView(
                    cards: store.cards,
                    cardWidth: composeCardWidth,
                    maxViewportHeight: maxCardViewportHeight,
                    onClose: closeArchive,
                    onPop: { popSpecificCard($0) },
                    onEdit: { openEditor(for: $0) }
                )
                .fixedSize(horizontal: false, vertical: true)
                .offset(x: -21, y: (below ? -1 : 1) * (cardVisible ? -18 : 560))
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
            if editingCard == nil {
                composerModePicker
                    .frame(width: composeCardWidth)
                    .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                    .shadow(color: .black.opacity(0.09), radius: 10, y: 4)
            }

            if composerMode == .tweet && editingCard == nil {
                tweetComposerCardView
            } else {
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
    }

    private var composerModePicker: some View {
        HStack(spacing: 3) {
            ForEach(ComposerMode.allCases) { mode in
                let selected = (composerMode == mode)
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                    withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.84)) {
                        composerMode = mode
                        composerError = nil
                    }
                } label: {
                    HStack(spacing: 5) {
                        if mode == .tweet {
                            XBrandMark()
                                .fill(selected ? .white : SpecimenPalette.ink.opacity(0.75), style: FillStyle(eoFill: true))
                                .frame(width: 9.5, height: 9.5)
                        } else {
                            Image(systemName: "square.and.pencil")
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        Text(mode.label).font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                    }
                    .foregroundStyle(selected ? .white : SpecimenPalette.ink.opacity(0.74))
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

    private var tweetComposerCardView: some View {
        let colors = TweetCardPalette.colors(for: tweetTheme)
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(spacing: 8) {
            HStack(spacing: 3) {
                ForEach(TweetCardTheme.allCases) { theme in
                    let selected = (tweetTheme == theme)
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.84)) {
                            tweetTheme = theme
                            TweetCardTheme.lastSelected = theme
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(theme == .light ? Color.white : Color.black)
                                .frame(width: 8, height: 8)
                                .overlay(Circle().strokeBorder(selected ? .white.opacity(0.55) : .black.opacity(0.28), lineWidth: 0.6))
                            Text(theme.label).font(.system(size: 10, weight: selected ? .semibold : .medium)).lineLimit(1)
                        }
                        .foregroundStyle(selected ? .white : SpecimenPalette.ink.opacity(0.72))
                        .frame(maxWidth: .infinity).padding(.vertical, 5)
                        .background(selected ? SpecimenPalette.ink : .clear,
                                    in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(savingAnimation)
                }
            }
            .padding(3.5)
            .background(SpecimenPalette.paper.opacity(0.96), in: RoundedRectangle(cornerRadius: 9.5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9.5, style: .continuous).strokeBorder(SpecimenPalette.ink.opacity(0.12), lineWidth: 0.75))
            .frame(width: composeCardWidth)
            .shadow(color: .black.opacity(0.08), radius: 2, y: 1)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    XBrandMark()
                        .fill(colors.primaryText.opacity(0.85), style: FillStyle(eoFill: true))
                        .frame(width: 11, height: 11)
                    TextField(L("粘贴 X / Twitter 推文链接"), text: $tweetURLInput,
                              prompt: Text(L("粘贴 x.com 推文链接…")).foregroundColor(colors.secondaryText.opacity(0.78)))
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5))
                        .foregroundStyle(colors.primaryText)
                        .disabled(tweetFetching || savingAnimation)
                        .onSubmit { fetchTweetFromInput() }

                    if !tweetURLInput.isEmpty && !tweetFetching {
                        Button {
                            tweetURLInput = ""
                            fetchedTweet = nil
                            composerError = nil
                            resetManualTweetDraft()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(colors.secondaryText.opacity(0.65))
                        }.buttonStyle(.plain)
                    }

                    Button {
                        fetchTweetFromInput()
                    } label: {
                        if tweetFetching {
                            ProgressView().controlSize(.mini).frame(width: 14, height: 14)
                        } else {
                            Text(L("识别"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(colors.isDark ? Color.black : Color.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(colors.primaryText, in: Capsule())
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(tweetFetching || savingAnimation || tweetURLInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(colors.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.045),
                            in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8.5, style: .continuous).strokeBorder(colors.cardBorder, lineWidth: 0.7))
                .padding(.horizontal, 12)
                .padding(.top, 12)

                if let fetched = fetchedTweet {
                    let previewPayload = TweetCardPayload(
                        tweetID: fetched.tweetID,
                        sourceURL: fetched.sourceURL,
                        authorName: fetched.authorName,
                        authorHandle: fetched.authorHandle,
                        avatarFilename: nil,
                        verifiedType: fetched.verifiedType,
                        publishedAt: fetched.publishedAt,
                        text: fetched.text,
                        replies: fetched.replies,
                        retweets: fetched.retweets,
                        likes: fetched.likes,
                        views: fetched.views,
                        bookmarks: fetched.bookmarks,
                        theme: tweetTheme,
                        quoted: fetched.quoted.map {
                            TweetQuotedPayload(
                                authorName: $0.authorName,
                                authorHandle: $0.authorHandle,
                                avatarFilename: nil,
                                verifiedType: $0.verifiedType,
                                text: $0.text,
                                mediaFilenames: []
                            )
                        }
                    )
                    let previewAssets = TweetCardAssetBundle(
                        avatar: fetched.avatarImage,
                        media: fetched.mediaImages,
                        quotedAvatar: fetched.quoted?.avatarImage,
                        quotedMedia: fetched.quoted?.mediaImages ?? []
                    )

                    Rectangle().fill(colors.divider).frame(height: 0.75)

                    ScrollView(.vertical, showsIndicators: false) {
                        TweetCardView(
                            payload: previewPayload,
                            assets: previewAssets,
                            width: composeCardWidth,
                            isExport: false
                        )
                    }
                    .frame(maxHeight: min(290, max(160, maxCardViewportHeight - 190)))
                } else if manualTweetMode {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            ZStack {
                                if let avatar = manualTweetAvatar {
                                    Image(nsImage: avatar)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 24, height: 24)
                                        .clipShape(Circle())
                                } else {
                                    Circle()
                                        .fill(colors.avatarFallbackFill)
                                        .frame(width: 24, height: 24)
                                    if manualProfileLoading {
                                        ProgressView().controlSize(.mini).scaleEffect(0.6)
                                    } else {
                                        Image(systemName: "person.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(colors.secondaryText.opacity(0.7))
                                    }
                                }
                            }
                            .frame(width: 24, height: 24)

                            HStack(spacing: 3) {
                                Text("@")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(colors.secondaryText)
                                TextField(L("账号"), text: $manualTweetHandle)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(colors.primaryText)
                                    .onSubmit { loadManualTweetProfile(for: manualTweetHandle, forceName: true) }
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 5)
                            .background(colors.isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.04),
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(colors.cardBorder, lineWidth: 0.6))

                            TextField(L("昵称（选填）"), text: $manualTweetAuthorName)
                                .textFieldStyle(.plain)
                                .font(.system(size: 11))
                                .foregroundStyle(colors.primaryText)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 5)
                                .background(colors.isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.04),
                                            in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(colors.cardBorder, lineWidth: 0.6))
                        }

                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $manualTweetText)
                                .font(.system(size: 11.5))
                                .foregroundStyle(colors.primaryText)
                                .scrollContentBackground(.hidden)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 6)
                                .frame(height: 118)
                            if manualTweetText.isEmpty {
                                Text(L("粘贴推文正文…"))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(colors.secondaryText.opacity(0.68))
                                    .padding(.horizontal, 11)
                                    .padding(.top, 7)
                                    .allowsHitTesting(false)
                            }
                        }
                        .background(colors.isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.035),
                                    in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8.5, style: .continuous).strokeBorder(colors.cardBorder, lineWidth: 0.65))

                        HStack(spacing: 8) {
                            Button {
                                if let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !clip.isEmpty {
                                    manualTweetText = clip
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "doc.on.clipboard")
                                        .font(.system(size: 10))
                                    Text(L("粘贴剪贴板"))
                                        .font(.system(size: 10.5, weight: .medium))
                                }
                                .foregroundStyle(colors.linkBlue)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(colors.linkBlue.opacity(colors.isDark ? 0.16 : 0.10), in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            Button {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    resetManualTweetDraft()
                                }
                            } label: {
                                Text(L("返回"))
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(colors.secondaryText)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                } else {
                    VStack(spacing: 7) {
                        if tweetFetching {
                            ProgressView().controlSize(.small)
                            Text(L("正在获取推文内容与配图…"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(colors.secondaryText)
                        } else {
                            XBrandMark()
                                .fill(colors.secondaryText.opacity(0.45), style: FillStyle(eoFill: true))
                                .frame(width: 20, height: 20)
                            Text(L("粘贴推文链接后自动生成只读 X 卡片"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(colors.secondaryText)
                            Text(L("支持长推文、配图与引用推文 · 不可编辑"))
                                .font(.system(size: 9.5))
                                .foregroundStyle(colors.secondaryText.opacity(0.75))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 146)
                    .padding(.horizontal, 12)
                }

                if let composerError {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(composerError)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(colors.isDark ? Color(hex: 0xF87171) : Color(hex: 0xB91C1C))
                        if !manualTweetMode && !tweetFetching {
                            Button {
                                enterManualTweetFallback()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "square.and.pencil")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(L("手动粘贴正文生成"))
                                        .font(.system(size: 10.5, weight: .semibold))
                                }
                                .foregroundStyle(colors.linkBlue)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(colors.linkBlue.opacity(colors.isDark ? 0.16 : 0.10), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                }

                Rectangle().fill(colors.divider).frame(height: 0.75)

                HStack(spacing: 8) {
                    Button(action: closeComposer) {
                        Text(L("取消"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(colors.secondaryText)
                            .padding(.horizontal, 10).padding(.vertical, 6).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(savingAnimation)

                    Spacer(minLength: 0)

                    let hasManualText = manualTweetMode && !manualTweetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    let canSaveTweet = (fetchedTweet != nil || hasManualText) && !tweetFetching && !savingAnimation
                    Button(action: saveFetchedTweetCard) {
                        Text(L("保存卡片"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(canSaveTweet ? (colors.isDark ? Color.black : Color.white) : colors.secondaryText.opacity(0.65))
                            .padding(.horizontal, 13).padding(.vertical, 6)
                            .background(canSaveTweet ? colors.primaryText : colors.divider,
                                        in: Capsule())
                    }.buttonStyle(.plain).disabled(!canSaveTweet)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
            .frame(width: composeCardWidth)
            .background(colors.background)
            .clipShape(shape)
            .overlay(shape.strokeBorder(colors.cardBorder, lineWidth: 0.9))
            .background {
                shape.fill(colors.background)
                    .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                    .shadow(color: .black.opacity(0.14), radius: 16, y: 8)
            }
            .preferredColorScheme(colors.isDark ? .dark : .light)
        }
    }

    @ViewBuilder
    private func composerPhysicalBody(serialLabel: String, badgeAction: String) -> some View {
        let isDark = draftStyle == .telemetry
        let isEInk = draftStyle == .eink
        let isFilm = draftStyle == .film
        let railW: CGFloat = isFilm ? 21 : 0
        let accent = draftStyle.composerAccent
        let saveTextColor: Color = switch draftStyle {
        case .telemetry: SpecimenPalette.telemetryBase
        case .film: SpecimenPalette.filmBase
        case .eink: SpecimenPalette.einkPaper
        case .stamp: Color(hex: 0xF7F2E8)
        default: .white
        }
        let ruleColor: Color = isDark ? SpecimenPalette.telemetryHairline : (isEInk ? SpecimenPalette.einkRule : SpecimenPalette.hairline)
        let metaColor: Color = isDark ? SpecimenPalette.telemetryMuted : (isEInk ? SpecimenPalette.einkMuted : SpecimenPalette.muted)

        ZStack {
            draftStyle.backdropFill
            if draftStyle == .specimen {
                SpecimenPixelGridBackdrop(cell: 14).allowsHitTesting(false)
                SpecimenCornerMarks(inset: 7.5, size: 5.5).allowsHitTesting(false)
            } else if isDark {
                TelemetryRulerMarks(inset: 5.5).allowsHitTesting(false)
            } else if isEInk {
                EInkPaperGrainBackdrop().allowsHitTesting(false)
            } else if isFilm {
                HStack(spacing: 0) {
                    FilmSprocketRail(isExport: false, leadingSide: true).frame(width: railW)
                    Spacer(minLength: 0)
                    FilmSprocketRail(isExport: false, leadingSide: false).frame(width: railW)
                }.allowsHitTesting(false)
            }

            VStack(alignment: .leading, spacing: isFilm ? 8 : 10) {
                composerPhotoBlock
                    .saturation(isEInk ? 0 : 1)
                    .contrast(isEInk ? 1.12 : 1)
                    .padding(isFilm || isDark ? 4 : 0)
                    .background(isFilm ? SpecimenPalette.filmCream : (isDark ? SpecimenPalette.telemetryWell : .clear),
                                in: RoundedRectangle(cornerRadius: 5.5, style: .continuous))

                HStack(spacing: 6) {
                    Text("\(badgeAction) \(draftStyle.badgePrefix) // \(serialLabel)")
                        .font(.system(size: 8.5, weight: .bold, design: isEInk ? .serif : .monospaced))
                        .tracking(0.7)
                        .foregroundStyle(isFilm ? SpecimenPalette.filmBase : (isDark ? SpecimenPalette.telemetryAmber : (isEInk ? SpecimenPalette.einkInk : .white)))
                        .padding(.horizontal, isEInk ? 0 : 7)
                        .padding(.vertical, isEInk ? 0 : 3)
                        .background(isEInk ? Color.clear : (isDark ? SpecimenPalette.telemetryAmberBg : accent),
                                    in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                    Spacer(minLength: 0)
                    composerImageCountMeta(color: metaColor)
                }

                VStack(alignment: .leading, spacing: 8) {
                    composerTextEditor(dark: isDark, serif: isEInk)
                    composerErrorBanner(dark: isDark)
                    Rectangle().fill(ruleColor).frame(height: 0.75)
                    composerActionFooter(dark: isDark, accent: accent, saveTextColor: saveTextColor)
                }
                .padding(isFilm ? 9 : 0)
                .background(isFilm ? SpecimenPalette.filmCream : .clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
            .padding(.horizontal, isFilm ? railW + 4 : 16)
            .padding(.vertical, isFilm ? 12 : 15)
        }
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

    private func composerTextEditor(dark: Bool, serif: Bool = false) -> some View {
        TextField(L("卡片正文"), text: $draftText,
                  prompt: Text(serif ? L("在墨水屏上写下这一刻…") : L("写下此刻的想法… 情绪词与交易词会自动高亮"))
                    .foregroundColor((dark ? SpecimenPalette.telemetryMuted : (serif ? SpecimenPalette.einkMuted : SpecimenPalette.muted)).opacity(0.78)),
                  axis: .vertical)
            .textFieldStyle(.plain).lineLimit(6...9).disabled(savingAnimation)
            .font(.system(size: 13, weight: serif ? .regular : .medium, design: serif ? .serif : .default))
            .foregroundStyle(dark ? .white.opacity(0.92) : (serif ? SpecimenPalette.einkBody : SpecimenPalette.ink))
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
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

    private var composerStylePicker: some View {
        HStack(spacing: 2) {
            ForEach(CardStyle.allCases) { style in
                let selected = (draftStyle == style)
                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                    withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.84)) {
                        draftStyle = style; CardStyle.lastSelected = style
                    }
                } label: {
                    HStack(spacing: 2.5) {
                        Circle().fill(style.swatchColor).frame(width: 4.8, height: 4.8)
                            .overlay(Circle().strokeBorder(.black.opacity(0.20), lineWidth: 0.4))
                        Text(style.shortTitle).font(.system(size: 9, weight: selected ? .semibold : .medium)).lineLimit(1)
                    }
                    .foregroundStyle(selected ? .white : SpecimenPalette.ink.opacity(0.72))
                    .frame(maxWidth: .infinity).padding(.vertical, 5.5)
                    .background(selected ? SpecimenPalette.ink : .clear,
                                in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(savingAnimation)
            }
        }
        .padding(3)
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
        withAnimation(.timingCurve(0.22, 0.88, 0.32, 1.0, duration: 0.06)) { leverOffset = 42 }
        leverTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 55_000_000)
            guard !Task.isCancelled else { return }
            CardToasterSound.shared.playSpringPop()
            withAnimation(.spring(response: 0.20, dampingFraction: 0.62)) { leverOffset = 0 }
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
        let cachedImages = mounted?.images ?? store.previewImagesIfCached(for: card)
        let cachedTweet = mounted?.tweetAssets ?? (card.isTweetCard ? store.tweetAssetsIfCached(for: card) : .empty)
        popTask = Task { @MainActor in
            let departingID = activeCard?.id
            async let decoded: [NSImage] = cachedImages != nil ? cachedImages! : await store.previewImages(for: card)
            async let decodedTweetAssets: TweetCardAssetBundle = cachedTweet != nil ? cachedTweet! : await store.tweetAssets(for: card)
            if !reduceMotion, stage != .idle && cardVisible {
                withAnimation(.easeIn(duration: 0.085)) { cardVisible = false }
                try? await Task.sleep(nanoseconds: 90_000_000)
            }
            let prepared = await decoded
            let preparedTweetAssets = await decodedTweetAssets
            guard !Task.isCancelled else { return }
            guard store.cards.contains(where: { $0.id == card.id }) else {
                if let departingID, departingID == activeCard?.id { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) { cardVisible = true } }
                return
            }
            if mounted == nil { preview = CardPreview(id: card.id, images: prepared, tweetAssets: preparedTweetAssets) }
            if reduceMotion {
                stage = .popped(card.id)
                cardVisible = true; dockVisible = true
            } else {
                cardVisible = false
                stage = .popped(card.id)
                await Task.yield()
                try? await Task.sleep(nanoseconds: 16_000_000)
                guard !Task.isCancelled, activeCard?.id == card.id else { return }
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) { cardVisible = true; dockVisible = true }
            }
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
        withAnimation(.easeInOut(duration: 0.17)) { cardVisible = false; dockVisible = false }
        popTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 175_000_000)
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
        withAnimation(.spring(response: 0.23, dampingFraction: 0.82)) { cardVisible = true }
    }

    private func closeArchive() {
        guard !savingAnimation else { return }
        popTask?.cancel()
        if reduceMotion { cardVisible = false; stage = .idle; return }
        withAnimation(.easeIn(duration: 0.12)) { cardVisible = false }
        popTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 125_000_000)
            guard !Task.isCancelled else { return }
            if stage == .archive { stage = .idle }
        }
    }

    private func toggleCompose() {
        guard !savingAnimation else { return }
        leverTask?.cancel(); leverOffset = 0
        stage == .compose ? closeComposer() : openComposer()
    }

    private func consumeExternalActionIfNeeded() {
        guard let action = CardToasterActionBus.shared.consume() else { return }
        switch action {
        case .open:
            break
        case .compose(let text, let style):
            openComposer(prefillText: text, preferredStyle: style)
        case .tweet(let url):
            openTweetComposer(url: url)
        case .draw:
            animateLeverClickAndPop()
        case .archive:
            openArchive()
        }
    }

    private func openComposer(prefillText: String? = nil, preferredStyle: CardStyle? = nil) {
        popTask?.cancel(); cancelDraftImport(); cancelTweetFetch(); editingCardID = nil; composerError = nil
        editAttachmentsUnavailable = false
        draftText = prefillText ?? ""; draftImages = []
        draftStyle = preferredStyle ?? CardStyle.lastSelected
        if let preferredStyle { CardStyle.lastSelected = preferredStyle }
        fetchedTweet = nil; tweetTheme = TweetCardTheme.lastSelected; resetManualTweetDraft()
        if prefillText == nil,
           let clip = NSPasteboard.general.string(forType: .string),
           TweetURLParser.extractTweetID(from: clip) != nil {
            composerMode = .tweet
            tweetURLInput = clip.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            composerMode = .note
            tweetURLInput = ""
        }
        insertingCard = false; insertPhaseOffset = -18; dockVisible = false; stage = .compose
        if reduceMotion { cardVisible = true } else {
            cardVisible = false
            withAnimation(.spring(response: 0.23, dampingFraction: 0.82)) { cardVisible = true }
        }
        if composerMode == .tweet && !tweetURLInput.isEmpty {
            fetchTweetFromInput()
        }
    }

    private func openTweetComposer(url: String) {
        popTask?.cancel(); cancelDraftImport(); cancelTweetFetch(); editingCardID = nil; composerError = nil
        editAttachmentsUnavailable = false
        draftText = ""; draftImages = []; draftStyle = CardStyle.lastSelected
        fetchedTweet = nil; tweetTheme = TweetCardTheme.lastSelected; resetManualTweetDraft()
        composerMode = .tweet
        tweetURLInput = url.trimmingCharacters(in: .whitespacesAndNewlines)
        insertingCard = false; insertPhaseOffset = -18; dockVisible = false; stage = .compose
        if reduceMotion { cardVisible = true } else {
            cardVisible = false
            withAnimation(.spring(response: 0.23, dampingFraction: 0.82)) { cardVisible = true }
        }
        if !tweetURLInput.isEmpty {
            fetchTweetFromInput()
        }
    }

    private func openEditor(for card: CardNoteRecord) {
        guard !savingAnimation, !card.isTweetCard else { return }
        leverTask?.cancel(); leverOffset = 0
        popTask?.cancel(); cancelDraftImport(); cancelTweetFetch(); composerError = nil
        composerMode = .note
        editingCardID = card.id
        editAttachmentsUnavailable = !card.imageFilenames.isEmpty
        draftStyle = card.style
        draftText = card.text
        draftImages = []
        insertingCard = false; insertPhaseOffset = -18; dockVisible = false; stage = .compose
        if reduceMotion { cardVisible = true } else {
            cardVisible = false
            withAnimation(.spring(response: 0.23, dampingFraction: 0.82)) { cardVisible = true }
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
        popTask?.cancel(); cancelDraftImport(); cancelTweetFetch(); editingCardID = nil; composerError = nil; insertingCard = false
        fetchedTweet = nil; tweetURLInput = ""; resetManualTweetDraft()
        if reduceMotion { cardVisible = false; stage = .idle; return }
        withAnimation(.easeIn(duration: 0.12)) { cardVisible = false }
        popTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 125_000_000)
            guard !Task.isCancelled else { return }
            if stage == .compose { stage = .idle }
        }
    }

    private func cancelTweetFetch() {
        tweetFetchTask?.cancel()
        tweetFetchTask = nil
        tweetFetching = false
    }

    private func resetManualTweetDraft() {
        manualProfileTask?.cancel()
        manualProfileTask = nil
        manualProfileLoading = false
        manualTweetMode = false
        manualTweetAuthorName = ""
        manualTweetHandle = ""
        manualTweetText = ""
        manualTweetAvatar = nil
        manualTweetVerifiedType = nil
        manualLoadedHandle = ""
    }

    private func loadManualTweetProfile(for handle: String, forceName: Bool = false) {
        manualProfileTask?.cancel()
        let cleaned = handle.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        guard !cleaned.isEmpty else {
            manualProfileLoading = false
            return
        }
        manualProfileLoading = true
        manualProfileTask = Task { @MainActor in
            let profile = await TweetCardFetcher.fetchProfile(handle: cleaned)
            guard !Task.isCancelled, manualTweetMode else { return }
            manualProfileLoading = false
            manualProfileTask = nil
            guard let profile else { return }
            manualTweetHandle = profile.authorHandle
            manualLoadedHandle = profile.authorHandle
            if forceName || manualTweetAuthorName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                manualTweetAuthorName = profile.authorName
            }
            manualTweetAvatar = profile.avatarImage
            manualTweetVerifiedType = profile.verifiedType
        }
    }

    private func enterManualTweetFallback() {
        let extractedHandle = TweetURLParser.extractHandle(from: tweetURLInput) ?? ""
        manualTweetHandle = extractedHandle
        manualTweetAuthorName = ""
        manualTweetText = ""
        manualTweetAvatar = nil
        manualTweetVerifiedType = nil
        manualLoadedHandle = ""
        composerError = nil
        withAnimation(.easeOut(duration: 0.18)) {
            manualTweetMode = true
        }
        if !extractedHandle.isEmpty {
            loadManualTweetProfile(for: extractedHandle)
        }
    }

    private func fetchTweetFromInput() {
        let raw = tweetURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        cancelTweetFetch()
        composerError = nil
        fetchedTweet = nil
        resetManualTweetDraft()
        tweetFetching = true
        tweetFetchTask = Task { @MainActor in
            do {
                let result = try await TweetCardFetcher.fetch(from: raw)
                guard !Task.isCancelled, stage == .compose else { return }
                fetchedTweet = result
                tweetFetching = false
                tweetFetchTask = nil
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            } catch is CancellationError {
                tweetFetching = false
                tweetFetchTask = nil
            } catch {
                guard !Task.isCancelled, stage == .compose else { return }
                tweetFetching = false
                tweetFetchTask = nil
                composerError = error.localizedDescription
            }
        }
    }

    private func saveFetchedTweetCard() {
        guard !savingAnimation, !tweetFetching else { return }
        let isManual = fetchedTweet == nil && manualTweetMode && !manualTweetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard fetchedTweet != nil || isManual else { return }
        composerError = nil
        savingAnimation = true
        let theme = tweetTheme
        let existingFetched = fetchedTweet
        let rawURL = tweetURLInput
        let draftName = manualTweetAuthorName
        let draftHandle = manualTweetHandle
        let draftText = manualTweetText
        let draftAvatar = manualTweetAvatar
        let draftVerified = manualTweetVerifiedType
        let loadedHandle = manualLoadedHandle
        let inflightProfile = manualProfileTask
        Task { @MainActor in
            do {
                let target: FetchedTweetCard
                if let existingFetched {
                    target = existingFetched
                } else {
                    if let inflightProfile { await inflightProfile.value }
                    var resolvedName = manualTweetAuthorName.isEmpty ? draftName : manualTweetAuthorName
                    var resolvedHandle = manualTweetHandle.isEmpty ? draftHandle : manualTweetHandle
                    let normalizedHandle = resolvedHandle.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "@"))
                    let handleChanged = !normalizedHandle.isEmpty && normalizedHandle.lowercased() != (manualLoadedHandle.isEmpty ? loadedHandle : manualLoadedHandle).lowercased()
                    var resolvedAvatar = handleChanged ? nil : (manualTweetAvatar ?? draftAvatar)
                    var resolvedVerified = handleChanged ? nil : (manualTweetVerifiedType ?? draftVerified)
                    if (resolvedAvatar == nil || handleChanged), !normalizedHandle.isEmpty,
                       let profile = await TweetCardFetcher.fetchProfile(handle: normalizedHandle) {
                        resolvedHandle = profile.authorHandle
                        if handleChanged || resolvedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            resolvedName = profile.authorName
                        }
                        resolvedAvatar = profile.avatarImage
                        resolvedVerified = profile.verifiedType
                    }
                    target = FetchedTweetCard.manual(
                        sourceURL: rawURL,
                        authorName: resolvedName,
                        authorHandle: resolvedHandle,
                        text: draftText,
                        avatarImage: resolvedAvatar,
                        verifiedType: resolvedVerified
                    )
                }
                let created = try await store.createTweetCard(from: target, theme: theme)
                fetchedTweet = nil
                tweetURLInput = ""
                resetManualTweetDraft()
                savingAnimation = false
                preview = nil
                popSpecificCard(created, playSound: true)
            } catch {
                savingAnimation = false
                composerError = error.localizedDescription
            }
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
        guard stage == .compose, composerMode == .note, !savingAnimation, draftImportTask == nil, !editAttachmentsUnavailable,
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

extension CardStyle {
    var composerSurface: Color {
        switch self {
        case .specimen: return SpecimenPalette.paper
        case .receipt: return SpecimenPalette.receiptPaper
        case .telemetry: return SpecimenPalette.telemetryBase
        case .film: return SpecimenPalette.filmCream
        case .boardingPass: return SpecimenPalette.passPaper
        case .eink: return SpecimenPalette.einkPaper
        case .stamp: return Color(hex: 0xF7F2E8)
        }
    }
    var backdropFill: Color { self == .film ? SpecimenPalette.filmBase : composerSurface }
    var composerAccent: Color {
        switch self {
        case .specimen, .boardingPass: return SpecimenPalette.vermilion
        case .receipt: return SpecimenPalette.receiptInk
        case .telemetry: return SpecimenPalette.telemetryAmber
        case .film: return SpecimenPalette.filmGold
        case .eink: return SpecimenPalette.einkInk
        case .stamp: return Color(hex: 0xD84323)
        }
    }
    var swatchColor: Color {
        switch self {
        case .specimen: return SpecimenPalette.vermilion
        case .receipt: return Color(hex: 0xD8DCD6)
        case .telemetry: return Color(hex: 0x1E2024)
        case .film: return SpecimenPalette.filmGold
        case .boardingPass: return Color(hex: 0x3B82F6)
        case .eink: return Color(hex: 0xC9C7BE)
        case .stamp: return Color(hex: 0xD84323)
        }
    }
    var archiveSpineColor: Color {
        switch self {
        case .specimen: return SpecimenPalette.vermilion
        case .receipt: return Color(hex: 0x8F938C)
        case .telemetry: return Color(hex: 0x22252A)
        case .film: return Color(hex: 0xC88A28)
        case .boardingPass: return Color(hex: 0x3A6296)
        case .eink: return Color(hex: 0x5A5C56)
        case .stamp: return Color(hex: 0xD84323)
        }
    }
    var archiveTagTint: Color {
        switch self {
        case .specimen: return Color(hex: 0xD84315)
        case .receipt: return Color(hex: 0x5E625D)
        case .telemetry: return Color(hex: 0x25282E)
        case .film: return Color(hex: 0xA86E14)
        case .boardingPass: return Color(hex: 0x2F568B)
        case .eink: return Color(hex: 0x3F413C)
        case .stamp: return Color(hex: 0xC63B1E)
        }
    }
}
