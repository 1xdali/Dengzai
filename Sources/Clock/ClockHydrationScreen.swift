import SwiftUI

struct ClockHydrationScreen: View {
    @ObservedObject var prefs: HydrationPreferences = .shared
    @Environment(\.clockInstrumentStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var justDrank = false
    @State private var resetTask: Task<Void, Never>?

    private var usesPixels: Bool { style.isPixel || style.isCRT }
    private var ink: Color { Color(hex: style.flightInk) }
    private var countText: String { "\(prefs.todayDrinkCount)" }

    private var captionText: String {
        if justDrank { return L("已喝 ✓") }
        return L("该喝水啦")
    }

    private var accessibilityValueText: String {
        prefs.todayDrinkCount > 0
            ? LF("今日已喝 %d 次", prefs.todayDrinkCount)
            : L("该喝水啦")
    }

    var body: some View {
        Button(action: recordDrink) {
            VStack(spacing: 6) {
                HStack(spacing: usesPixels ? 4 : 5) {
                    if usesPixels {
                        PixelDropIcon(checked: justDrank)
                            .frame(width: 17, height: 19)
                        PixelClockText(
                            text: justDrank ? "OK" : countText,
                            pixel: countText.count > 1 || justDrank ? 1.7 : 2.0
                        )
                    } else {
                        Image(systemName: symbolName)
                            .font(.system(size: justDrank ? 15 : 16, weight: style.isBlueprint ? .light : .medium))
                            .scaleEffect(justDrank ? 1.12 : 1)
                        Text(justDrank ? "✓" : countText)
                            .font(style.timeFont(size: 20))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .opacity(prefs.todayDrinkCount == 0 && !justDrank ? 0.85 : 1)

                Text(captionText)
                    .font(style.font(size: usesPixels ? 12 : 9))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .opacity(justDrank ? 0.96 : 0.86)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
            .foregroundStyle(ink)
            .scaleEffect(justDrank && !reduceMotion ? 1.03 : 1)
            .animation(.spring(response: 0.24, dampingFraction: 0.7), value: justDrank)
        }
        .buttonStyle(.plain)
        .clockPointerAction(recordDrink)
        .accessibilityLabel(L("喝水提醒"))
        .accessibilityValue(accessibilityValueText)
        .accessibilityHint(L("点击记录已喝水"))
        .help(L("点击记录已喝水"))
        .onAppear { prefs.refreshDayIfNeeded() }
        .onDisappear {
            resetTask?.cancel()
            resetTask = nil
            if justDrank {
                justDrank = false
                HydrationReminderScheduler.shared.clearReminder()
            }
        }
    }

    private var symbolName: String {
        if justDrank {
            return style.isBlueprint ? "checkmark.circle" : "drop.fill"
        }
        if style.isBlueprint { return "drop" }
        return "drop.fill"
    }

    private func recordDrink() {
        guard !justDrank else { return }
        prefs.recordDrink()
        HealthRhythmCoordinator.shared.recordDrink()
        HydrationReminderToastController.shared.hide()
        resetTask?.cancel()
        withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.72)) {
            justDrank = true
        }
        resetTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
                justDrank = false
            }
            HydrationReminderScheduler.shared.clearReminder()
        }
    }
}

private struct PixelDropIcon: View {
    let checked: Bool

    private static let drop: [String] = [
        "000010000",
        "000111000",
        "001111100",
        "011111110",
        "111011111",
        "110111111",
        "110111111",
        "111111111",
        "011111110",
        "001111100"
    ]

    private static let check: [String] = [
        "000000001",
        "000000011",
        "000000110",
        "100001100",
        "110011000",
        "011110000",
        "001100000"
    ]

    var body: some View {
        Canvas { context, size in
            let rows = checked ? Self.check : Self.drop
            let cols = rows.first?.count ?? 9
            let unit = min(size.width / CGFloat(cols), size.height / CGFloat(rows.count))
            let origin = CGPoint(
                x: (size.width - CGFloat(cols) * unit) / 2,
                y: (size.height - CGFloat(rows.count) * unit) / 2
            )
            var path = Path()
            for (row, line) in rows.enumerated() {
                for (col, pixel) in line.enumerated() where pixel == "1" {
                    path.addRect(CGRect(
                        x: origin.x + CGFloat(col) * unit,
                        y: origin.y + CGFloat(row) * unit,
                        width: unit,
                        height: unit
                    ))
                }
            }
            context.fill(path, with: .foreground)
        }
        .accessibilityHidden(true)
    }
}
