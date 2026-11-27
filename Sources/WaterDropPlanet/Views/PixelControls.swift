import SwiftUI

// MARK: - Unified 16-Bit Pixel UI Controls for Water Drop Planet

/// 16-bit pixel toggle button with crisp LED indicator square.
struct PixelToggle: View {
    let title: String
    @Binding var isOn: Bool
    var tint: Color = PlanetPalette.water

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.12)) { isOn.toggle() }
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    Rectangle()
                        .fill(isOn ? tint : PlanetPalette.recess)
                        .frame(width: 12, height: 12)
                    Rectangle()
                        .strokeBorder(isOn ? tint.opacity(0.95) : PlanetPalette.bevelLight, lineWidth: 1)
                        .frame(width: 12, height: 12)
                    if isOn {
                        Rectangle()
                            .fill(Color(hex: 0x08111E))
                            .frame(width: 4, height: 4)
                    }
                }
                Text(title)
                    .font(PlanetFont.pixel(11))
                    .foregroundStyle(isOn ? PlanetPalette.ink : PlanetPalette.muted)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PixelNotchShape(notch: 2).fill(isOn ? tint.opacity(0.16) : PlanetPalette.panelHigh.opacity(0.75)))
            .overlay(PixelNotchShape(notch: 2).strokeBorder(isOn ? tint.opacity(0.75) : PlanetPalette.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? L("开启") : L("关闭"))
    }
}

/// 16-bit pixel `[-]` value `[+]` stepper replacing native macOS Stepper.
struct PixelStepper: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step: Int = 1
    var tint: Color = PlanetPalette.water
    var format: (Int) -> String = { "\($0)" }

    var body: some View {
        HStack(spacing: 4) {
            stepButton("−", enabled: value > range.lowerBound) {
                value = max(range.lowerBound, value - step)
            }
            Text(format(value))
                .font(PlanetFont.pixel(11))
                .foregroundStyle(PlanetPalette.ink)
                .monospacedDigit()
                .frame(minWidth: 44)
                .padding(.horizontal, 6)
                .frame(height: 22)
                .background(PixelNotchShape(notch: 2).fill(PlanetPalette.recess))
                .overlay(PixelNotchShape(notch: 2).strokeBorder(PlanetPalette.line, lineWidth: 1))
            stepButton("+", enabled: value < range.upperBound) {
                value = min(range.upperBound, value + step)
            }
        }
    }

    private func stepButton(_ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(PlanetFont.pixel(12))
                .foregroundStyle(enabled ? tint : PlanetPalette.muted.opacity(0.45))
                .frame(width: 22, height: 22)
                .background(PixelNotchShape(notch: 2).fill(PlanetPalette.panelHigh))
                .overlay(PixelNotchShape(notch: 2).strokeBorder((enabled ? tint : PlanetPalette.line).opacity(0.55), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// 16-bit recessed pixel text field replacing native `.roundedBorder` TextField.
struct PixelTextField: View {
    let placeholder: String
    @Binding var text: String
    var tint: Color = PlanetPalette.water

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(PlanetFont.body(12))
            .foregroundStyle(PlanetPalette.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(PixelNotchShape(notch: 2).fill(PlanetPalette.recess))
            .overlay(PixelNotchShape(notch: 2).strokeBorder(tint.opacity(0.55), lineWidth: 1))
    }
}

/// 16-bit draggable pixel track slider replacing native macOS Slider.
struct PixelSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var tint: Color = PlanetPalette.water

    var body: some View {
        GeometryReader { geo in
            let span = max(0.0001, range.upperBound - range.lowerBound)
            let fraction = max(0, min(1, (value - range.lowerBound) / span))
            let trackW = max(1, geo.size.width)
            let knobX = fraction * (trackW - 10)
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(PlanetPalette.recess)
                    .frame(height: 8)
                    .overlay(Rectangle().strokeBorder(PlanetPalette.line, lineWidth: 1))
                Rectangle()
                    .fill(tint.opacity(0.75))
                    .frame(width: max(2, knobX + 5), height: 6)
                    .padding(.leading, 1)
                Rectangle()
                    .fill(PlanetPalette.ink)
                    .frame(width: 10, height: 14)
                    .overlay(Rectangle().strokeBorder(tint, lineWidth: 1.5))
                    .offset(x: knobX)
            }
            .frame(height: 16)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let norm = max(0, min(1, drag.location.x / trackW))
                        value = range.lowerBound + norm * span
                    }
            )
        }
        .frame(height: 16)
    }
}

/// 16-bit pixel confirmation modal replacing native macOS `.alert` sheets inside the game window.
struct PixelConfirmAction: Identifiable {
    let id = UUID()
    let title: String
    let tint: Color
    let prominent: Bool
    let action: () -> Void
}

struct PixelConfirmOverlay: View {
    let title: String
    let message: String
    var accent: Color = PlanetPalette.gold
    let actions: [PixelConfirmAction]
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color(hex: 0x040912).opacity(0.72)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Text("◆").font(PlanetFont.pixel(12)).foregroundStyle(accent)
                    Text(title).font(PlanetFont.pixel(14)).foregroundStyle(PlanetPalette.ink)
                    Spacer()
                }
                Text(message)
                    .font(PlanetFont.body(11))
                    .foregroundStyle(PlanetPalette.muted)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Spacer()
                    ForEach(actions) { item in
                        Button(item.title) {
                            item.action()
                            onDismiss()
                        }
                        .buttonStyle(PixelArcadeButtonStyle(tint: item.tint, prominent: item.prominent))
                    }
                }
                .padding(.top, 4)
            }
            .padding(18)
            .frame(width: 360)
            .pixelPanel(fill: PlanetPalette.panelHigh.opacity(0.98), accent: accent, notch: 4, rivets: true)
        }
    }
}
