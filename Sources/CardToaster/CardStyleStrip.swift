import SwiftUI

struct CardStyleStrip: View {
    let selection: CardStyle
    let onSelect: (CardStyle) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Text(L("卡片样式"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(SpecimenPalette.muted)
                Spacer(minLength: 8)
                Text(selection.shortTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(SpecimenPalette.ink)
                    .lineLimit(1)
            }
            .padding(.horizontal, 5)

            HStack(spacing: 3) {
                ForEach(CardStyle.allCases) { style in
                    styleButton(style)
                }
            }
        }
        .padding(5)
        .background(SpecimenPalette.paper.opacity(0.96), in: RoundedRectangle(cornerRadius: 9.5, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                .strokeBorder(SpecimenPalette.ink.opacity(0.12), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("卡片样式"))
    }

    private func styleButton(_ style: CardStyle) -> some View {
        let selected = style == selection
        return Button {
            if !selected { onSelect(style) }
        } label: {
            Image(systemName: icon(style))
                .font(.system(size: 13, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.white : SpecimenPalette.ink.opacity(0.72))
                .frame(maxWidth: .infinity, minHeight: 26)
                .background(selected ? SpecimenPalette.ink : SpecimenPalette.ink.opacity(0.045),
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(style.shortTitle)
        .accessibilityLabel(style.shortTitle)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func icon(_ style: CardStyle) -> String {
        switch style {
        case .specimen: return "viewfinder"
        case .receipt: return "receipt"
        case .telemetry: return "terminal"
        case .film: return "film"
        case .boardingPass: return "airplane"
        case .eink: return "book.closed"
        case .stamp: return "envelope"
        }
    }
}
