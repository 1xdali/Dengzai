import SwiftUI

struct CardSettingsView: View {
    let palette: ThemePalette
    @ObservedObject private var lexicon = SpecimenLexiconStore.shared
    @ObservedObject private var exportPrefs = CardExportPreferences.shared

    @State private var previewStyle: CardStyle = CardStyle.lastSelected
    @State private var selectedLexiconKind: SpecimenHighlightKind = .positiveEmotion
    @State private var lexiconInput = ""
    @State private var sampleIndex = 0
    @State private var customSampleText = ""
    @State private var editingSample = false

    private static let builtInSamples: [String] = [
        "插针过程非常折磨，一度担心反弹；但严格执行计划、没有打到止损位反而打到止盈位，保持冷静这一单就是成功的。",
        "早盘放量突破阻力位，忍住没有追高；回踩支撑位后从容入场，仓位克制、心态稳，这才是顺势而为的舒服节奏。"
    ]

    private var activeSampleText: String {
        let custom = customSampleText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { return custom }
        return Self.builtInSamples[sampleIndex % Self.builtInSamples.count]
    }

    private var isDarkCardStyle: Bool {
        previewStyle == .telemetry || previewStyle == .film
    }

    private var aspectMetaText: String {
        switch exportPrefs.aspectRatio {
        case .auto: return "AUTO · 3× PNG"
        case .portrait3x4: return "3:4 · 1242×1656"
        case .story9x16: return "9:16 · 1170×2082"
        case .square1x1: return "1:1 · 1200×1200"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                proofingStudioCard
                highlighterStudioSection
                shortcutSection
            }
            .padding(.horizontal, SettingsMetrics.pageInset)
            .padding(.top, 8)
            .padding(.bottom, SettingsMetrics.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Live Proofing Studio (Hero)

    private var proofingStudioCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                Circle()
                    .fill(SpecimenPalette.vermilion)
                    .frame(width: 7, height: 7)
                Text("PROOFING STUDIO")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(SettingsMetrics.ink)
                Text("·")
                    .foregroundStyle(SettingsMetrics.muted.opacity(0.6))
                Text(L("实时打样，改动同步吐卡机与手机导出"))
                    .font(SettingsMetrics.caption)
                    .foregroundStyle(SettingsMetrics.muted)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button {
                    CardToasterWindow.shared.show()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "rectangle.stack.badge.play")
                            .font(.system(size: 11, weight: .semibold))
                        Text(L("打开吐卡机"))
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(SettingsMetrics.ink)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(Color.black.opacity(0.06), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .top, spacing: 16) {
                liveCardCanvas
                    .frame(width: 248)

                VStack(alignment: .leading, spacing: 14) {
                    styleSwatchesBlock
                    aspectRatioVisualBlock
                    stampAndShareBlock
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.black.opacity(0.07), lineWidth: 0.75)
        )
    }

    private var liveCardCanvas: some View {
        VStack(spacing: 10) {
            HStack {
                Text(aspectMetaText)
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isDarkCardStyle ? Color.white.opacity(0.55) : SettingsMetrics.muted)
                Spacer(minLength: 4)
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        customSampleText = ""
                        sampleIndex = (sampleIndex + 1) % Self.builtInSamples.count
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 9, weight: .semibold))
                        Text(L("换一句"))
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(isDarkCardStyle ? Color.white.opacity(0.75) : SettingsMetrics.muted)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        (isDarkCardStyle ? Color.white.opacity(0.10) : Color.black.opacity(0.05)),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        editingSample.toggle()
                        if editingSample && customSampleText.isEmpty {
                            customSampleText = activeSampleText
                        }
                    }
                } label: {
                    Image(systemName: editingSample ? "checkmark" : "pencil")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(
                            editingSample
                                ? Color.white
                                : (isDarkCardStyle ? Color.white.opacity(0.75) : SettingsMetrics.muted)
                        )
                        .frame(width: 22, height: 20)
                        .background(
                            editingSample
                                ? SpecimenPalette.vermilion
                                : (isDarkCardStyle ? Color.white.opacity(0.10) : Color.black.opacity(0.05)),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .help(L("自定义试写预览文字"))
            }

            SpecimenCardView(
                serialText: "NO.042",
                dateText: "2026.12.11",
                timeText: "21:18",
                text: activeSampleText,
                images: [],
                style: previewStyle,
                width: 220,
                isExport: false,
                lexiconRevision: lexicon.revision,
                showSerial: exportPrefs.showSerial,
                watermarkText: exportPrefs.currentOptions.resolvedWatermark
            )
            .equatable()
            .shadow(
                color: Color.black.opacity(isDarkCardStyle ? 0.42 : 0.12),
                radius: isDarkCardStyle ? 14 : 10,
                x: 0,
                y: 6
            )
            .id(previewStyle)
            .transition(.asymmetric(
                insertion: .scale(scale: 0.96).combined(with: .opacity),
                removal: .opacity
            ))
            .animation(.spring(response: 0.28, dampingFraction: 0.84), value: previewStyle)
            .animation(.easeInOut(duration: 0.18), value: exportPrefs.showSerial)
            .animation(.easeInOut(duration: 0.18), value: exportPrefs.showWatermark)

            if editingSample {
                TextField(L("输入一句带情绪或交易词的话试试高亮…"), text: $customSampleText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(isDarkCardStyle ? Color.white : SettingsMetrics.ink)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        (isDarkCardStyle ? Color.white.opacity(0.10) : SettingsMetrics.raised),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                isDarkCardStyle ? Color.white.opacity(0.16) : Color.black.opacity(0.10),
                                lineWidth: 0.75
                            )
                    )
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(isDarkCardStyle ? Color(hex: 0x1D1E22) : Color(hex: 0xE7E6E0))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(
                    isDarkCardStyle ? Color.white.opacity(0.08) : Color.black.opacity(0.06),
                    lineWidth: 0.75
                )
        )
        .animation(.easeInOut(duration: 0.22), value: isDarkCardStyle)
    }

    private var styleSwatchesBlock: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(L("卡片皮肤试色"))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(SettingsMetrics.muted)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 7),
                    GridItem(.flexible(), spacing: 7),
                    GridItem(.flexible(), spacing: 7)
                ],
                spacing: 7
            ) {
                ForEach(CardStyle.allCases) { style in
                    let selected = previewStyle == style
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                            previewStyle = style
                            CardStyle.lastSelected = style
                        }
                    } label: {
                        HStack(spacing: 6) {
                            styleSwatchBadge(for: style)
                            Text(style.shortTitle)
                                .font(.system(size: 12, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? SettingsMetrics.ink : SettingsMetrics.muted)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 30)
                        .background(
                            selected ? SettingsMetrics.raised : SettingsMetrics.ink.opacity(0.045),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(
                                    selected ? SpecimenPalette.vermilion.opacity(0.85) : Color.black.opacity(0.06),
                                    lineWidth: selected ? 1.25 : 0.6
                                )
                        )
                        .shadow(color: Color.black.opacity(selected ? 0.06 : 0), radius: 3, x: 0, y: 1)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func styleSwatchBadge(for style: CardStyle) -> some View {
        let (fill, accent): (Color, Color) = {
            switch style {
            case .specimen: return (SpecimenPalette.paper, SpecimenPalette.vermilion)
            case .receipt: return (SpecimenPalette.receiptPaper, SpecimenPalette.receiptInk)
            case .telemetry: return (SpecimenPalette.telemetryBase, SpecimenPalette.telemetryAmber)
            case .film: return (SpecimenPalette.filmBase, SpecimenPalette.filmGold)
            case .boardingPass: return (SpecimenPalette.passPaper, Color(hex: 0x18181A))
            case .eink: return (SpecimenPalette.einkPaper, SpecimenPalette.einkInk)
            }
        }()

        return ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(fill)
                .frame(width: 14, height: 14)
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.18), lineWidth: 0.6)
                )
            Circle()
                .fill(accent)
                .frame(width: 5, height: 5)
                .offset(x: 1, y: 1)
        }
    }

    private var aspectRatioVisualBlock: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(L("手机导出画幅"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(SettingsMetrics.muted)
                Spacer(minLength: 4)
                Text(L("超长自动语义分页"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(SettingsMetrics.muted.opacity(0.8))
            }

            HStack(spacing: 7) {
                ForEach(CardExportAspectRatio.allCases) { ratio in
                    let selected = exportPrefs.aspectRatio == ratio
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            exportPrefs.aspectRatio = ratio
                        }
                    } label: {
                        VStack(spacing: 5) {
                            aspectFrameGlyph(for: ratio, selected: selected)
                                .frame(height: 22)
                            Text(ratio.shortHardwareLabel)
                                .font(.system(size: 11, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? SettingsMetrics.ink : SettingsMetrics.muted)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            selected ? SettingsMetrics.raised : SettingsMetrics.ink.opacity(0.045),
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(
                                    selected ? SettingsMetrics.ink.opacity(0.75) : Color.black.opacity(0.06),
                                    lineWidth: selected ? 1.15 : 0.6
                                )
                        )
                        .shadow(color: Color.black.opacity(selected ? 0.05 : 0), radius: 3, x: 0, y: 1)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func aspectFrameGlyph(for ratio: CardExportAspectRatio, selected: Bool) -> some View {
        let stroke = selected ? SpecimenPalette.vermilion : SettingsMetrics.muted.opacity(0.75)
        let fill = selected ? SpecimenPalette.vermilion.opacity(0.10) : Color.clear
        let size: CGSize = {
            switch ratio {
            case .auto: return CGSize(width: 12, height: 20)
            case .portrait3x4: return CGSize(width: 14, height: 18)
            case .story9x16: return CGSize(width: 11, height: 20)
            case .square1x1: return CGSize(width: 16, height: 16)
            }
        }()

        return RoundedRectangle(cornerRadius: 2.5, style: .continuous)
            .fill(fill)
            .overlay(
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .strokeBorder(
                        stroke,
                        style: StrokeStyle(
                            lineWidth: selected ? 1.4 : 1.1,
                            dash: ratio == .auto ? [2.2, 1.8] : []
                        )
                    )
            )
            .frame(width: size.width, height: size.height)
    }

    private var stampAndShareBlock: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(L("卡片印记与分享"))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(SettingsMetrics.muted)

            HStack(spacing: 8) {
                toggleChip(
                    title: "NO.042 编号",
                    isOn: $exportPrefs.showSerial
                )
                toggleChip(
                    title: "底部水印",
                    isOn: $exportPrefs.showWatermark
                )
            }

            if exportPrefs.showWatermark {
                HStack(spacing: 8) {
                    Text(L("水印文字"))
                        .font(.system(size: 12))
                        .foregroundStyle(SettingsMetrics.muted)
                    TextField(L("Delight"), text: $exportPrefs.watermarkText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .padding(.horizontal, 9)
                        .frame(height: 26)
                        .background(SettingsMetrics.raised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.10), lineWidth: 0.75)
                        )
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            HStack(spacing: 8) {
                Text(L("分享按钮"))
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsMetrics.muted)
                Spacer(minLength: 4)
                SettingsSegmentedControl(
                    options: CardShareBehavior.allCases,
                    selection: $exportPrefs.shareBehavior,
                    title: \.label
                )
            }
        }
        .animation(.easeInOut(duration: 0.16), value: exportPrefs.showWatermark)
    }

    private func toggleChip(title: String, isOn: Binding<Bool>) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                isOn.wrappedValue.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(isOn.wrappedValue ? SpecimenPalette.vermilion : Color.black.opacity(0.18))
                    .frame(width: 6.5, height: 6.5)
                Text(L(title))
                    .font(.system(size: 12, weight: isOn.wrappedValue ? .semibold : .regular))
                    .foregroundStyle(isOn.wrappedValue ? SettingsMetrics.ink : SettingsMetrics.muted)
                Spacer(minLength: 0)
                Text(isOn.wrappedValue ? L("开") : L("关"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isOn.wrappedValue ? SpecimenPalette.vermilion : SettingsMetrics.muted.opacity(0.75))
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .frame(maxWidth: .infinity)
            .background(
                isOn.wrappedValue ? SettingsMetrics.raised : SettingsMetrics.ink.opacity(0.045),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        isOn.wrappedValue ? Color.black.opacity(0.12) : Color.black.opacity(0.05),
                        lineWidth: 0.75
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Semantic Highlighter Studio

    private var highlighterStudioSection: some View {
        let meta = lexiconMeta(for: selectedLexiconKind)
        let words = lexicon.terms(for: selectedLexiconKind)
        let allDefault = lexicon.isDefault(for: .positiveEmotion)
            && lexicon.isDefault(for: .negativeEmotion)
            && lexicon.isDefault(for: .tradingTerm)

        return SettingsSection(
            title: "语义荧光笔词库",
            detail: "按通道管理自动染色词条，修改后上方打样卡与吐卡机立即生效",
            footer: LF("当前通道共 %d 个词，支持逗号、顿号或空格一次添加多个词；点击词条右侧 × 移除", words.count),
            palette: palette
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    lexiconChannelTab(.positiveEmotion)
                    lexiconChannelTab(.negativeEmotion)
                    lexiconChannelTab(.tradingTerm)
                    Spacer(minLength: 4)
                    Button(L("全部恢复默认")) {
                        lexicon.resetToDefaults()
                    }
                    .buttonStyle(SettingsActionStyle(horizontalPadding: 10))
                    .disabled(allDefault)
                }

                HStack(spacing: 8) {
                    TextField(L(meta.placeholder), text: $lexiconInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .padding(.horizontal, 10)
                        .frame(height: 29)
                        .background(SettingsMetrics.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.10), lineWidth: 0.75)
                        )
                        .onSubmit {
                            commitLexiconInput()
                        }

                    Button(L("添加")) {
                        commitLexiconInput()
                    }
                    .buttonStyle(SettingsActionStyle(role: .prominent, horizontalPadding: 12))
                    .disabled(lexiconInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button(L("恢复本类")) {
                        lexicon.resetToDefaults(kind: selectedLexiconKind)
                    }
                    .buttonStyle(SettingsActionStyle(horizontalPadding: 10))
                    .disabled(lexicon.isDefault(for: selectedLexiconKind))
                }

                if words.isEmpty {
                    Text(L("暂无词条，可在上方输入添加"))
                        .font(SettingsMetrics.caption)
                        .foregroundStyle(SettingsMetrics.muted)
                        .padding(.vertical, 6)
                } else {
                    LexiconTagFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(words, id: \.self) { word in
                            HStack(spacing: 4) {
                                Text(word)
                                    .font(.system(size: 12, weight: selectedLexiconKind == .tradingTerm ? .semibold : .medium))
                                    .foregroundStyle(meta.tint)
                                Button {
                                    lexicon.removeTerm(word, from: selectedLexiconKind)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(meta.tint.opacity(0.65))
                                        .frame(width: 14, height: 14)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help(LF("移除「%@」", word))
                            }
                            .padding(.leading, 9)
                            .padding(.trailing, 5)
                            .padding(.vertical, 4)
                            .background(meta.chipFill, in: Capsule())
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func lexiconChannelTab(_ kind: SpecimenHighlightKind) -> some View {
        let meta = lexiconMeta(for: kind)
        let selected = selectedLexiconKind == kind
        let count = lexicon.terms(for: kind).count

        return Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                selectedLexiconKind = kind
            }
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(meta.tint)
                    .frame(width: 7, height: 7)
                Text(L(meta.title))
                    .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? SettingsMetrics.ink : SettingsMetrics.muted)
                Text("\(count)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(selected ? meta.tint : SettingsMetrics.muted.opacity(0.75))
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(
                selected ? SettingsMetrics.raised : SettingsMetrics.ink.opacity(0.045),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        selected ? meta.tint.opacity(0.45) : Color.black.opacity(0.06),
                        lineWidth: selected ? 1.1 : 0.6
                    )
            )
            .shadow(color: Color.black.opacity(selected ? 0.05 : 0), radius: 2, x: 0, y: 1)
        }
        .buttonStyle(.plain)
    }

    private func lexiconMeta(for kind: SpecimenHighlightKind) -> (title: String, placeholder: String, tint: Color, chipFill: Color) {
        switch kind {
        case .positiveEmotion:
            return (
                "积极情绪",
                "例如：从容、拿住了、顺势而为",
                SpecimenTextHighlighter.positiveGreen,
                SpecimenTextHighlighter.positiveGreen.opacity(0.11)
            )
        case .negativeEmotion:
            return (
                "消极情绪",
                "例如：折磨、担心、上头",
                SpecimenTextHighlighter.negativeRed,
                SpecimenTextHighlighter.negativeRed.opacity(0.10)
            )
        case .tradingTerm, .normal:
            return (
                "交易词",
                "例如：止损、止盈、插针、开空单",
                SpecimenTextHighlighter.tradingBlack,
                Color.black.opacity(0.08)
            )
        }
    }

    private func commitLexiconInput() {
        let trimmed = lexiconInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lexicon.addTerms(from: trimmed, to: selectedLexiconKind)
        lexiconInput = ""
    }

    // MARK: - Shortcut

    private var shortcutSection: some View {
        SettingsSection(title: "快捷键", detail: "全局唤出或收起吐卡机浮窗", palette: palette) {
            AppShortcutControl(
                palette: palette,
                store: .cardToaster,
                title: "卡片快捷键",
                detail: "在任意应用中唤出或收起吐卡机"
            )
        }
    }
}

private struct LexiconTagFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 480
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
        }
    }
}
