import SwiftUI

struct SettingsSegmentedControl<Option: Hashable & Identifiable, Label: View>: View {
    let options: [Option]
    @Binding var selection: Option
    @ViewBuilder let label: (Option) -> Label

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Namespace private var pillNamespace
    @State private var hovered: Option?

    private let track = SettingsMetrics.adaptive(0xE9EAEC, 0x151618)
    private let highlight = SettingsMetrics.adaptive(0xFFFFFF, 0x45484D)
    private let secondary = SettingsMetrics.adaptive(0x565B61, 0xB2B6BC)

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let selected = selection == option
                Button {
                    selection = option
                } label: {
                    label(option)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(selected || hovered == option ? SettingsMetrics.ink : secondary)
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(highlight)
                                    .overlay {
                                        if contrast == .increased {
                                            Capsule().strokeBorder(SettingsMetrics.ink.opacity(0.55), lineWidth: 1)
                                        }
                                    }
                                    .shadow(color: .black.opacity(0.09), radius: 2.5, y: 1)
                                    .matchedGeometryEffect(id: "settingsSegPill", in: pillNamespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { hovered = option }
                    else if hovered == option { hovered = nil }
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: selection)
        .padding(3)
        .background(track, in: Capsule())
        .fixedSize()
    }
}

extension SettingsSegmentedControl where Label == Text {
    init(options: [Option], selection: Binding<Option>, title: @escaping (Option) -> String) {
        self.init(options: options, selection: selection, label: { Text(title($0)) })
    }
}
