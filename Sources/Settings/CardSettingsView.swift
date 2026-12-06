import SwiftUI

struct CardSettingsView: View {
    let palette: ThemePalette
    @ObservedObject private var lexicon = SpecimenLexiconStore.shared
    @ObservedObject private var exportPrefs = CardExportPreferences.shared

    @State private var positiveInput = ""
    @State private var negativeInput = ""
    @State private var tradingInput = ""

    private let previewSample = "插针过程非常折磨，一度担心反弹；但严格执行计划、没有打到止损位反而打到止盈位，保持冷静这一单就是成功的。"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {
                SettingsSection(title: "快捷键", detail: "全局唤出或收起吐卡机浮窗", palette: palette) {
                    AppShortcutControl(
                        palette: palette,
                        store: .cardToaster,
                        title: "卡片快捷键",
                        detail: "在任意应用中唤出或收起吐卡机"
                    )
                }
                exportSection
                previewSection
                lexiconSection(
                    title: "积极情绪词",
                    detail: "在卡片正文中以绿色突出显示，支持逗号、顿号或空格一次添加多个词",
                    placeholder: "例如：从容、拿住了、顺势而为",
                    kind: .positiveEmotion,
                    tint: SpecimenTextHighlighter.positiveGreen,
                    chipFill: SpecimenTextHighlighter.positiveGreen.opacity(0.11),
                    input: $positiveInput
                )
                lexiconSection(
                    title: "消极情绪词",
                    detail: "在卡片正文中以红色突出显示，便于复盘情绪波动点",
                    placeholder: "例如：折磨、担心、上头",
                    kind: .negativeEmotion,
                    tint: SpecimenTextHighlighter.negativeRed,
                    chipFill: SpecimenTextHighlighter.negativeRed.opacity(0.10),
                    input: $negativeInput
                )
                lexiconSection(
                    title: "交易词",
                    detail: "在卡片正文中以纯黑加粗显示，区分客观交易动作与情绪",
                    placeholder: "例如：止损、止盈、插针、开空单",
                    kind: .tradingTerm,
                    tint: SpecimenTextHighlighter.tradingBlack,
                    chipFill: Color.black.opacity(0.08),
                    input: $tradingInput
                )
            }
            .padding(.horizontal, SettingsMetrics.pageInset)
            .padding(.top, 8)
            .padding(.bottom, SettingsMetrics.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var exportSection: some View {
        SettingsSection(
            title: "手机导出",
            detail: "控制拷贝、AirDrop 与导出高清 PNG 的画幅比例、超长切图和水印",
            palette: palette
        ) {
            SettingsRow(title: "画幅比例", detail: "选择固定比例便于发小红书或朋友圈") {
                Picker("", selection: $exportPrefs.aspectRatio) {
                    ForEach(CardExportAspectRatio.allCases) { ratio in
                        Text(ratio.label).tag(ratio)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 320)
            }

            if exportPrefs.aspectRatio != .auto {
                SettingsToggleRow(
                    title: "超长自动切成多张",
                    detail: "内容超出画幅高度时自动避开文字行切分成多张图；关闭则导出单张长图",
                    value: $exportPrefs.splitLongCard
                )
            }

            SettingsToggleRow(
                title: "显示卡片编号",
                detail: "关闭后导出图隐藏 NO.001 编号",
                value: $exportPrefs.showSerial
            )

            SettingsToggleRow(
                title: "显示底部水印",
                detail: "开启后在卡片底部显示品牌或自定义文字",
                value: $exportPrefs.showWatermark
            )

            if exportPrefs.showWatermark {
                SettingsRow(title: "自定义水印", detail: "留空默认显示 Delight") {
                    TextField(L("Delight"), text: $exportPrefs.watermarkText)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12.5))
                        .frame(width: 170)
                }
            }
        }
    }

    private var previewSection: some View {
        SettingsSection(
            title: "卡片语义高亮",
            detail: "修改下方词库后，吐卡机展示与手机导出的高清图片都会立即生效",
            palette: palette
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 14) {
                    legendDot(color: SpecimenTextHighlighter.positiveGreen, label: "积极情绪")
                    legendDot(color: SpecimenTextHighlighter.negativeRed, label: "消极情绪")
                    legendDot(color: SpecimenTextHighlighter.tradingBlack, label: "交易词")
                    Spacer(minLength: 0)
                    Button(L("全部恢复默认")) {
                        lexicon.resetToDefaults()
                    }
                    .buttonStyle(SettingsActionStyle())
                    .disabled(
                        lexicon.isDefault(for: .positiveEmotion)
                        && lexicon.isDefault(for: .negativeEmotion)
                        && lexicon.isDefault(for: .tradingTerm)
                    )
                }

                Text(SpecimenTextHighlighter.attributedString(for: previewSample, fontSize: 13.5, store: lexicon))
                    .lineSpacing(4.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SpecimenPalette.paper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.black.opacity(0.07), lineWidth: 0.75)
                    )
            }
            .padding(.vertical, 4)
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(L(label))
                .font(SettingsMetrics.caption)
                .foregroundStyle(SettingsMetrics.muted)
        }
    }

    private func lexiconSection(
        title: String,
        detail: String,
        placeholder: String,
        kind: SpecimenHighlightKind,
        tint: Color,
        chipFill: Color,
        input: Binding<String>
    ) -> some View {
        let words = lexicon.terms(for: kind)
        return SettingsSection(
            title: title,
            detail: detail,
            footer: LF("共 %d 个词，点击词条右侧 × 即可移除", words.count),
            palette: palette
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    TextField(L(placeholder), text: input)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.10), lineWidth: 0.75)
                        )
                        .onSubmit {
                            commit(input: input, kind: kind)
                        }

                    Button(L("添加")) {
                        commit(input: input, kind: kind)
                    }
                    .buttonStyle(SettingsActionStyle(role: .prominent, horizontalPadding: 12))
                    .disabled(input.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button(L("恢复默认")) {
                        lexicon.resetToDefaults(kind: kind)
                    }
                    .buttonStyle(SettingsActionStyle(horizontalPadding: 11))
                    .disabled(lexicon.isDefault(for: kind))
                }

                if words.isEmpty {
                    Text(L("暂无词条，可在上方输入添加"))
                        .font(SettingsMetrics.caption)
                        .foregroundStyle(SettingsMetrics.muted)
                        .padding(.vertical, 4)
                } else {
                    LexiconTagFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(words, id: \.self) { word in
                            HStack(spacing: 4) {
                                Text(word)
                                    .font(.system(size: 12, weight: kind == .tradingTerm ? .semibold : .medium))
                                    .foregroundStyle(tint)
                                Button {
                                    lexicon.removeTerm(word, from: kind)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(tint.opacity(0.65))
                                        .frame(width: 14, height: 14)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help(LF("移除「%@」", word))
                            }
                            .padding(.leading, 9)
                            .padding(.trailing, 5)
                            .padding(.vertical, 4)
                            .background(chipFill, in: Capsule())
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func commit(input: Binding<String>, kind: SpecimenHighlightKind) {
        let trimmed = input.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lexicon.addTerms(from: trimmed, to: kind)
        input.wrappedValue = ""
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
