import SwiftUI

struct CardSettingsView: View {
    @ObservedObject private var lexicon = SpecimenLexiconStore.shared
    @ObservedObject private var exportPrefs = CardExportPreferences.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var previewStyle: CardStyle = CardStyle.lastSelected
    @State private var sampleIndex = 0
    @State private var customSampleText = ""
    @State private var editingSample = false

    private static let tradingSamples: [String] = [
        "插针过程非常折磨，一度担心反弹；但严格执行计划、没有打到止损位反而打到止盈位，保持冷静这一单就是成功的。",
        "早盘放量突破阻力位，忍住没有追高；回踩支撑位后从容入场，仓位克制、心态稳，这才是顺势而为的舒服节奏。"
    ]

    private static let everydaySamples = [
        "早上散步时觉得很轻松，但想到截止日期还是有点焦虑。我把下一步写进待办，心里踏实了不少。",
        "会议结束后，我为自己的进步感到自豪。虽然有点疲惫，还是想留出时间休息，明天再整理计划。"
    ]

    private var builtInSamples: [String] {
        lexicon.preset.isTrading ? Self.tradingSamples : Self.everydaySamples
    }

    private var activeSampleText: String {
        let custom = customSampleText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { return custom }
        let sample = builtInSamples[sampleIndex % builtInSamples.count]
        if lexicon.preset.isEnglish { return AppLocalization.shared.table(for: "en")[sample] ?? sample }
        if AppLocalization.shared.current == .traditionalChinese { return L(sample) }
        return sample
    }

    private var isDarkCardStyle: Bool { false }

    private var aspectMetaText: String {
        switch exportPrefs.aspectRatio {
        case .auto: return "3× PNG"
        case .portrait3x4: return "1242 × 1656"
        case .story9x16: return "1170 × 2082"
        case .square1x1: return "1200 × 1200"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                proofingStudioCard
                HighlightDictionarySection(previewStyle: previewStyle)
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
                Text(L("卡片打样"))
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(SettingsMetrics.ink)
                Spacer(minLength: 8)
                sampleActions
                Divider().frame(height: 17)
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

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    previewControls.frame(width: 248)
                    exportControls.frame(width: 258)
                }
                VStack(alignment: .leading, spacing: 16) {
                    previewControls.frame(width: 248).frame(maxWidth: .infinity)
                    exportControls
                }
            }
        }
        .padding(16)
        .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.black.opacity(0.07), lineWidth: 0.75)
        )
    }

    private var sampleActions: some View {
        HStack(spacing: 4) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    customSampleText = ""
                    sampleIndex = (sampleIndex + 1) % builtInSamples.count
                }
            } label: {
                Label(L("换一句"), systemImage: "arrow.triangle.2.circlepath")
                    .padding(.horizontal, 7)
                    .frame(height: 24)
                    .contentShape(Capsule())
            }
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    if !editingSample && customSampleText.isEmpty { customSampleText = activeSampleText }
                    editingSample.toggle()
                }
            } label: {
                Image(systemName: editingSample ? "checkmark" : "pencil")
                    .frame(width: 24, height: 24)
                    .foregroundStyle(editingSample ? SpecimenPalette.vermilion : SettingsMetrics.muted)
                    .background(editingSample ? SpecimenPalette.vermilion.opacity(0.10) : .clear, in: Circle())
                    .contentShape(Circle())
            }
            .help(L("自定义试写预览文字"))
            .accessibilityLabel(L("自定义试写预览文字"))
            .accessibilityAddTraits(editingSample ? .isSelected : [])
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(SettingsMetrics.muted)
        .buttonStyle(.plain)
        .fixedSize()
    }

    private var previewControls: some View {
        VStack(spacing: 8) {
            CardStyleStrip(selection: previewStyle) { style in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    previewStyle = style
                    CardStyle.lastSelected = style
                }
            }
            liveCardCanvas
        }
    }

    private var exportControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            aspectRatioVisualBlock
            exportMarksBlock
            shareMethodRow
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var liveCardCanvas: some View {
        VStack(spacing: 10) {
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
            .fixedSize(horizontal: false, vertical: true)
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
                TextField(L("输入包含重点词的句子试试高亮…"), text: $customSampleText)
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

    private var aspectRatioVisualBlock: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(L("手机导出画幅"))
                    .font(.system(size: 11.5, weight: .semibold))
                Spacer(minLength: 4)
                Text(aspectMetaText)
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .fixedSize()
            }
            .foregroundStyle(SettingsMetrics.muted)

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
                    .accessibilityLabel(ratio.label)
                    .help(ratio.label)
                }
            }
            Text(L("固定画幅会自动分页"))
                .font(.system(size: 10.5))
                .foregroundStyle(SettingsMetrics.muted)
                .fixedSize(horizontal: false, vertical: true)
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

    private var exportMarksBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("卡片印记"))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(SettingsMetrics.muted)

            VStack(alignment: .leading, spacing: 6) {
                markToggle("卡片编号", isOn: $exportPrefs.showSerial)
                Divider()
                markToggle("底部水印", isOn: $exportPrefs.showWatermark)

                if exportPrefs.showWatermark {
                    TextField(L("水印文字"), text: $exportPrefs.watermarkText, prompt: Text("Delight"))
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(.horizontal, 8)
                        .frame(height: 27)
                        .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: 6))
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(SettingsMetrics.border, lineWidth: 0.75)
                                .allowsHitTesting(false)
                        }
                }
            }
            .font(.system(size: 12))
            .toggleStyle(.switch)
            .controlSize(.small)
            .padding(9)
            .background(SettingsMetrics.ink.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: exportPrefs.showWatermark)
    }

    private func markToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            Text(L(title)).accessibilityHidden(true)
            Spacer(minLength: 4)
            Toggle(L(title), isOn: isOn).labelsHidden()
        }
    }

    private var shareMethodRow: some View {
        let title = Text(L("分享方式"))
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(SettingsMetrics.muted)
        let choices = SettingsSegmentedControl(
            options: CardShareBehavior.allCases,
            selection: $exportPrefs.shareBehavior,
            title: \.label
        ).accessibilityLabel(L("分享方式"))

        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                title.fixedSize()
                Spacer(minLength: 4)
                choices
            }
            VStack(alignment: .leading, spacing: 6) {
                title
                choices
            }
        }
    }

}

private struct HighlightDictionarySection: View {
    let previewStyle: CardStyle
    @ObservedObject private var lexicon = SpecimenLexiconStore.shared
    @State private var selectedLexiconKind: SpecimenHighlightKind = .positiveEmotion
    @State private var lexiconInput = ""

    @State private var groupPickerOpen = false
    @State private var namingGroup: GroupNaming?
    @State private var groupName = ""

    private enum GroupNaming: Hashable, Identifiable {
        case save, rename(UUID)
        var id: Self { self }
        var groupID: UUID? {
            if case .rename(let id) = self { return id }
            return nil
        }
        var title: String { groupID == nil ? L("另存为自定义组") : L("重命名词库组") }
    }

    var body: some View {
        let meta = lexiconMeta(for: selectedLexiconKind)
        let words = lexicon.terms(for: selectedLexiconKind)

        return VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    dictionaryTitle.fixedSize()
                    Spacer(minLength: 4)
                    dictionaryGroupPicker
                }
                VStack(alignment: .leading, spacing: 6) {
                    dictionaryTitle
                    dictionaryGroupPicker
                }
            }
            .padding(.horizontal, Spacing.xxs)

            VStack(alignment: .leading, spacing: 10) {
                LexiconTagFlowLayout(horizontalSpacing: 8) {
                    lexiconChannelTab(.positiveEmotion)
                    lexiconChannelTab(.negativeEmotion)
                    lexiconChannelTab(.tradingTerm)
                }

                HStack(spacing: 8) {
                    TextField(lexiconPlaceholder, text: $lexiconInput)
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

                    if lexicon.selectedGroup == nil && !lexicon.isDefault(for: selectedLexiconKind) {
                        Button(L("恢复本类")) { lexicon.resetToDefaults(kind: selectedLexiconKind) }
                            .buttonStyle(SettingsActionStyle(horizontalPadding: 10))
                    }
                }

                if words.isEmpty {
                    Text(L("暂无词条，可在上方输入添加"))
                        .font(SettingsMetrics.caption)
                        .foregroundStyle(SettingsMetrics.muted)
                        .padding(.vertical, 6)
                } else {
                    LexiconTagFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(words, id: \.self) { word in
                            let removeLabel = LF("移除「%@」", word)
                            HStack(spacing: 4) {
                                Text(word)
                                    .font(lexiconWordFont)
                                    .underline(previewStyle == .eink && selectedLexiconKind == .negativeEmotion)
                                    .foregroundStyle(meta.tint)
                                    .lineLimit(1)
                                    .help(word)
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
                                .accessibilityLabel(removeLabel)
                                .help(removeLabel)
                            }
                            .padding(.leading, 9)
                            .padding(.trailing, 5)
                            .padding(.vertical, 4)
                            .background(meta.chipFill, in: Capsule())
                        }
                    }
                }
            }
            .padding(SettingsMetrics.cardInset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SettingsMetrics.card, in: RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius))
            .overlay {
                RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius)
                    .strokeBorder(SettingsMetrics.border, lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
        }
    }

    private var dictionaryTitle: some View {
        Text(L("语义荧光笔词库"))
            .font(SettingsMetrics.sectionTitle)
            .foregroundStyle(SettingsMetrics.ink.opacity(0.86))
    }

    private var dictionaryGroupPicker: some View {
        let title = lexicon.selectedGroup?.name ?? lexicon.presetTitle(lexicon.preset)
        return HStack(spacing: 6) {
            Button {
                groupPickerOpen.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.stack")
                        .foregroundStyle(SettingsMetrics.accent)
                        .accessibilityHidden(true)
                    Text(title)
                        .lineLimit(1)
                        .frame(maxWidth: 170, alignment: .leading)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(SettingsMetrics.muted)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(SettingsActionStyle(horizontalPadding: 9))
            .help(title)
            .accessibilityLabel(L("词库组"))
            .accessibilityValue(title)
            .popover(isPresented: $groupPickerOpen, arrowEdge: .bottom) {
                dictionaryGroupList
            }

            Button(L("另存为…")) { beginNaming(.save) }
                .buttonStyle(SettingsActionStyle(role: lexicon.isCustom && lexicon.selectedGroup == nil ? .prominent : .normal,
                                                 horizontalPadding: 9))
                .fixedSize()

            if let group = lexicon.selectedGroup {
                Button(L("重命名")) { beginNaming(.rename(group.id), name: group.name) }
                    .buttonStyle(SettingsActionStyle(horizontalPadding: 9))
                    .fixedSize()
            }
        }
        .popover(item: $namingGroup, arrowEdge: .bottom) { operation in
            groupNamingPopover(operation)
        }
    }

    private var dictionaryGroupList: some View {
        VStack(alignment: .leading, spacing: 8) {
            dictionaryGroupHeading(L("预设"))
            VStack(spacing: 2) {
                ForEach(HighlightPreset.builtInGroups, id: \.self) { preset in
                    dictionaryGroupRow(lexicon.presetTitle(preset), selection: .preset(preset))
                }
            }

            if !lexicon.savedGroups.isEmpty {
                Divider()
                dictionaryGroupHeading(L("自定义分组"))
                if lexicon.savedGroups.count > 5 {
                    ScrollView { savedGroupRows }
                        .frame(height: 148)
                } else {
                    savedGroupRows
                }
            }

            if lexicon.selectedGroup == nil && lexicon.isCustom {
                Divider()
                Button(L("恢复预设")) {
                    lexicon.resetToDefaults()
                    groupPickerOpen = false
                }
                .buttonStyle(SettingsActionStyle(horizontalPadding: 9))
            }
        }
        .padding(10)
        .frame(width: 252)
        .background(SettingsMetrics.card)
    }

    private var savedGroupRows: some View {
        VStack(spacing: 2) {
            ForEach(lexicon.savedGroups) { group in
                dictionaryGroupRow(group.name, selection: .saved(group.id))
            }
        }
    }

    private func dictionaryGroupHeading(_ title: String) -> some View {
        Text(title)
            .font(SettingsMetrics.caption.weight(.semibold))
            .foregroundStyle(SettingsMetrics.muted)
            .padding(.horizontal, 8)
            .accessibilityAddTraits(.isHeader)
    }

    private func dictionaryGroupRow(_ title: String, selection: SpecimenLexiconStore.Selection) -> some View {
        let selected = lexicon.selection == selection
        return Button {
            lexicon.select(selection)
            groupPickerOpen = false
        } label: {
            HStack(spacing: 7) {
                Text(title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .foregroundStyle(SettingsMetrics.ink)
                    .lineLimit(1)
                Spacer(minLength: 5)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(SettingsMetrics.accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(selected ? SettingsMetrics.accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func beginNaming(_ operation: GroupNaming, name: String = "") {
        groupName = name
        namingGroup = operation
    }

    private func groupNamingPopover(_ operation: GroupNaming) -> some View {
        let valid = lexicon.isValidGroupName(groupName, excluding: operation.groupID)
        return VStack(alignment: .leading, spacing: 10) {
            Text(operation.title).font(.headline)
            TextField(L("分组名称"), text: $groupName)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if valid { confirmGroupName(operation) } }
            if !valid && !groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(L("这个分组名称已存在"))
                    .foregroundStyle(SettingsMetrics.muted)
                    .font(SettingsMetrics.caption)
            }
            HStack {
                Spacer()
                Button(L("取消")) { namingGroup = nil }
                    .buttonStyle(SettingsActionStyle(horizontalPadding: 10))
                    .keyboardShortcut(.cancelAction)
                Button(L("保存")) { confirmGroupName(operation) }
                    .buttonStyle(SettingsActionStyle(role: .prominent, horizontalPadding: 10))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!valid)
            }
        }
        .padding(14)
        .frame(width: 260)
        .background(SettingsMetrics.card)
    }

    private func confirmGroupName(_ operation: GroupNaming) {
        guard lexicon.isValidGroupName(groupName, excluding: operation.groupID) else { return }
        switch operation {
        case .save:
            commitLexiconInput()
            if lexicon.saveGroup(named: groupName) { namingGroup = nil }
        case .rename(let id):
            if lexicon.renameGroup(id, to: groupName) { namingGroup = nil }
        }
    }

    private var lexiconPlaceholder: String {
        let kind = selectedLexiconKind
        let english = lexicon.preset.isEnglish
        switch kind {
        case .positiveEmotion: return english ? "e.g. calm, confident" : chineseExample("例如：安心、从容")
        case .negativeEmotion: return english ? "e.g. worried, frustrated" : chineseExample("例如：担心、紧张")
        case .tradingTerm, .normal:
            if lexicon.preset.isTrading {
                return english ? "e.g. stop loss, breakout" : chineseExample("例如：止损、突破")
            }
            return english ? "e.g. next step, deadline" : chineseExample("例如：待办、截止日期")
        }
    }

    private func lexiconChannelTab(_ kind: SpecimenHighlightKind) -> some View {
        let meta = lexiconMeta(for: kind)
        let selected = selectedLexiconKind == kind
        let count = lexicon.terms(for: kind).count

        return Button {
            selectedLexiconKind = kind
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

    private func chineseExample(_ text: String) -> String {
        AppLocalization.shared.current == .traditionalChinese ? AppLocalization.shared.convertToTraditional(text) : text
    }

    private var lexiconWordFont: Font {
        if previewStyle == .eink {
            let font = Font.system(size: 12, weight: selectedLexiconKind == .tradingTerm ? .bold : .regular, design: .serif)
            return selectedLexiconKind == .positiveEmotion ? font.italic() : font
        }
        return .system(size: 12, weight: selectedLexiconKind == .tradingTerm ? .semibold : .medium,
                       design: previewStyle == .stamp ? .serif : .default)
    }

    private func lexiconMeta(for kind: SpecimenHighlightKind) -> (title: String, tint: Color, chipFill: Color) {
        let appearance: SpecimenTextHighlighter.Appearance = switch previewStyle {
        case .eink: .eink
        case .stamp: .stamp
        default: .standard
        }
        let title = switch kind {
        case .positiveEmotion: "积极情绪"
        case .negativeEmotion: "消极情绪"
        case .normal, .tradingTerm: "重点词"
        }
        let ink = appearance.ink(for: kind)
        return (title, ink, ink.opacity(kind == .tradingTerm ? 0.08 : 0.11))
    }

    private func commitLexiconInput() {
        let trimmed = lexiconInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lexicon.addTerms(from: trimmed, to: selectedLexiconKind)
        lexiconInput = ""
    }
}

private struct LexiconTagFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    struct Cache {
        var idealSizes: [CGSize]
        var rows: Arrangement?
    }

    struct Arrangement {
        let width: CGFloat
        let horizontalSpacing: CGFloat
        let verticalSpacing: CGFloat
        let frames: [CGRect]
        let height: CGFloat
    }

    func makeCache(subviews: Subviews) -> Cache {
        Cache(idealSizes: subviews.map { $0.sizeThatFits(.unspecified) })
    }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache = makeCache(subviews: subviews)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 480
        let rows = arrangement(width: width, subviews: subviews, cache: &cache)
        return CGSize(width: width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let rows = arrangement(width: bounds.width, subviews: subviews, cache: &cache)
        for (subview, frame) in zip(subviews, rows.frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrangement(width: CGFloat, subviews: Subviews, cache: inout Cache) -> Arrangement {
        if let rows = cache.rows, rows.width == width,
           rows.horizontalSpacing == horizontalSpacing, rows.verticalSpacing == verticalSpacing {
            return rows
        }

        var frames: [CGRect] = []
        frames.reserveCapacity(subviews.count)
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for (subview, preferred) in zip(subviews, cache.idealSizes) {
            let size: CGSize
            if preferred.width > width {
                let measured = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
                size = CGSize(width: width, height: measured.height)
            } else {
                size = preferred
            }
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
        }

        let rows = Arrangement(width: width, horizontalSpacing: horizontalSpacing, verticalSpacing: verticalSpacing,
                               frames: frames, height: y + rowHeight)
        cache.rows = rows
        return rows
    }
}
