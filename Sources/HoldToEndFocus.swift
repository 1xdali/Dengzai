import SwiftUI

struct HoldToEndFocus: View {
    let accent: Color
    let finish: () -> Void
    @State private var pressing = false
    var body: some View {
        Text(pressing ? "保持按住…" : "长按结束专注")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(accent)
            .frame(maxWidth: .infinity).frame(height: 32)
            .background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                GeometryReader { geometry in
                    RoundedRectangle(cornerRadius: 9).fill(accent.opacity(0.18))
                        .frame(width: pressing ? geometry.size.width : 0)
                        .animation(pressing ? .linear(duration: 2) : nil, value: pressing)
                }.allowsHitTesting(false)
            }
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(accent.opacity(0.25), lineWidth: 0.7))
            .contentShape(RoundedRectangle(cornerRadius: 9))
            .onLongPressGesture(minimumDuration: 2, maximumDistance: 10, pressing: { pressing = $0 }, perform: finish)
            .accessibilityLabel("长按两秒结束专注，松开取消")
            .accessibilityAddTraits(.isButton)
    }
}
