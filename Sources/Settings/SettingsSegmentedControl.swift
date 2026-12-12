import SwiftUI

/// Shared capsule segmented switcher for Settings pages (unified with CompanionStyleSwitcher).
struct SettingsSegmentedControl<Option: Hashable & Identifiable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    @Namespace private var pillNamespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let selected = selection == option
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(.system(size: 12, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? SettingsMetrics.ink : SettingsMetrics.muted)
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background {
                            if selected {
                                Capsule(style: .continuous)
                                    .fill(SettingsMetrics.raised)
                                    .shadow(color: .black.opacity(0.09), radius: 2.5, y: 1)
                                    .matchedGeometryEffect(id: "settingsSegPill", in: pillNamespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(.spring(response: 0.24, dampingFraction: 0.84), value: selection)
        .padding(3)
        .background(Color.black.opacity(0.06), in: Capsule(style: .continuous))
        .fixedSize()
    }
}
