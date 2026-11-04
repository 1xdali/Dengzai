import SwiftUI

/// Animate only the thumb; page layout and native appearance changes never
/// inherit this spring. The stable thumb can reverse without remounting.
struct SettingsModeSlider: View {
    @Binding var selection: SettingsTab
    let palette: ThemePalette
    @ObservedObject var indicator: SettingsTabIndicator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let inset: CGFloat = 3
            let width = (geometry.size.width - inset * 2) / CGFloat(SettingsTab.allCases.count)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(palette.ink.opacity(0.07))
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(palette.cardStrong)
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(palette.ink.opacity(0.07), lineWidth: 0.5))
                    .shadow(color: .black.opacity(palette.isDark ? 0.15 : 0.07), radius: 1, y: 1)
                    .transaction { $0.animation = nil }
                    .frame(width: width, height: geometry.size.height - inset * 2)
                    .offset(x: inset + width * indicator.position)
                    .transaction { $0.animation = nil }
                    .allowsHitTesting(false)
                HStack(spacing: 0) {
                    ForEach(SettingsTab.allCases, id: \.self) { tab in
                        Button {
                            indicator.move(to: tab, animated: !reduceMotion)
                            selection = tab
                        } label: {
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: selection == tab ? .semibold : .medium))
                                .foregroundStyle(selection == tab ? palette.ink : palette.muted)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                            .accessibilityLabel(tab.rawValue + "设置")
                            .accessibilityAddTraits(selection == tab ? .isSelected : [])
                    }
                }.padding(inset)
            }
        }
        .onAppear { indicator.move(to: selection, animated: !reduceMotion) }
        .onChange(of: selection) { tab in indicator.move(to: tab, animated: !reduceMotion) }
        .onChange(of: reduceMotion) { reduced in if reduced { indicator.snap(to: selection) } }
        .accessibilityElement(children: .contain).accessibilityLabel("设置模式")
    }
}
