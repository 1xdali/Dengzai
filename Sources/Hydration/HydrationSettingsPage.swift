import SwiftUI

struct HydrationSettingsPage: View {
    @ObservedObject var prefs = HydrationPreferences.shared
    let palette: ThemePalette

    private let intervals = [30, 45, 60, 90, 120]
    private let hours = Array(6...23)

    private var isPausedToday: Bool {
        guard let until = prefs.reminderPausedUntil else { return false }
        return until > Date()
    }

    private var todaySlots: [Int] {
        guard prefs.reminderIntervalMinutes >= 15, prefs.reminderEnd > prefs.reminderStart else { return [] }
        var slots: [Int] = []
        var m = prefs.reminderStart + prefs.reminderIntervalMinutes
        while m <= prefs.reminderEnd {
            if !(prefs.skipLunch && m > 12 * 60 && m < 13 * 60 + 30) {
                slots.append(m)
            }
            m += prefs.reminderIntervalMinutes
        }
        return slots
    }

    private var nextFireLabel: String {
        guard prefs.reminderEnabled else { return L("已关闭") }
        guard !isPausedToday else { return L("今日已暂停") }
        guard let next = HydrationReminderScheduler.plan(from: Date(), preferences: prefs, limit: 1).first else {
            return "—"
        }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: next)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {
                rhythmPreviewCard

                SettingsSection(title: "节律设置", palette: palette) {
                    SettingsToggleRow(
                        title: "开启定时提醒",
                        detail: "不统计水量，只按间隔轻提醒",
                        value: $prefs.reminderEnabled
                    )

                    SettingsRow(title: "提醒间隔") {
                        HStack(spacing: 4) {
                            ForEach(intervals, id: \.self) { minutes in
                                let selected = prefs.reminderIntervalMinutes == minutes
                                Button {
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                                        prefs.reminderIntervalMinutes = minutes
                                    }
                                } label: {
                                    Text("\(minutes)m")
                                        .font(.system(size: 11.5, weight: selected ? .semibold : .medium, design: .monospaced))
                                        .foregroundStyle(selected ? Color.white : palette.ink.opacity(0.75))
                                        .padding(.horizontal, 9)
                                        .frame(height: 24)
                                        .background(
                                            selected ? Color(hex: 0x0EA5E9) : palette.ink.opacity(0.055),
                                            in: Capsule(style: .continuous)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .disabled(!prefs.reminderEnabled)
                    .opacity(prefs.reminderEnabled ? 1 : 0.45)

                    SettingsRow(title: "提醒时段") {
                        HStack(spacing: 6) {
                            Picker("", selection: Binding(
                                get: { prefs.reminderStart / 60 },
                                set: { newHour in
                                    let minutes = newHour * 60
                                    prefs.reminderStart = minutes
                                    if prefs.reminderEnd <= minutes {
                                        prefs.reminderEnd = min(23 * 60, minutes + 60)
                                    }
                                }
                            )) {
                                ForEach(hours.dropLast(), id: \.self) { h in
                                    Text(String(format: "%02d:00", h)).tag(h)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 82)

                            Text("—").foregroundStyle(.secondary)

                            Picker("", selection: Binding(
                                get: { prefs.reminderEnd / 60 },
                                set: { newHour in
                                    let minutes = newHour * 60
                                    prefs.reminderEnd = max(prefs.reminderStart + 60, minutes)
                                }
                            )) {
                                ForEach(hours.dropFirst(), id: \.self) { h in
                                    Text(String(format: "%02d:00", h)).tag(h)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 82)
                        }
                    }
                    .disabled(!prefs.reminderEnabled)
                    .opacity(prefs.reminderEnabled ? 1 : 0.45)

                    SettingsToggleRow(
                        title: "午休免打扰",
                        detail: "12:00 – 13:30 暂停提醒",
                        value: $prefs.skipLunch
                    )
                    .disabled(!prefs.reminderEnabled)
                    .opacity(prefs.reminderEnabled ? 1 : 0.45)

                    SettingsRow(
                        title: isPausedToday ? "今日已暂停" : "临时暂停",
                        detail: isPausedToday ? "今天剩余时段不再提醒" : "今天不再弹出喝水提醒"
                    ) {
                        if isPausedToday {
                            Button(L("恢复提醒")) { prefs.reminderPausedUntil = nil }
                                .buttonStyle(SettingsActionStyle())
                        } else {
                            Button(L("今日暂停")) {
                                prefs.reminderPausedUntil = Calendar.current.startOfDay(
                                    for: Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
                                )
                            }
                            .buttonStyle(SettingsActionStyle())
                            .disabled(!prefs.reminderEnabled)
                        }
                    }
                }
            }
            .padding(SettingsMetrics.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(SettingsMetrics.body)
        .tint(palette.accent)
        .toggleStyle(.switch)
        .controlSize(.regular)
    }

    private func timelineX(_ minute: Int, width: CGFloat) -> CGFloat {
        let minM: CGFloat = 6 * 60
        let maxM: CGFloat = 23 * 60
        let clamped = max(minM, min(maxM, CGFloat(minute)))
        return ((clamped - minM) / (maxM - minM)) * width
    }

    // MARK: - Visual Rhythm Timeline Hero Card

    private var rhythmPreviewCard: some View {
        let nowComponents = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let nowMinutes = (nowComponents.hour ?? 9) * 60 + (nowComponents.minute ?? 0)
        let active = prefs.reminderEnabled && !isPausedToday
        let aqua = Color(hex: 0x38BDF8)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0x7DD3FC), Color(hex: 0x0284C7)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 34, height: 34)
                        .opacity(active ? 1 : 0.35)
                    Image(systemName: "drop.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(L("喝水"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xF4F3EE))
                    HStack(spacing: 8) {
                        Text(active ? "NEXT \(nextFireLabel)" : nextFireLabel)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(active ? aqua : Color.white.opacity(0.45))
                        Text("·")
                            .foregroundStyle(Color.white.opacity(0.3))
                        Text(prefs.todayDrinkCount > 0 ? LF("今日已喝 %d 次", prefs.todayDrinkCount) : LF("每日 %d 次", todaySlots.count))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.55))
                    }
                }

                Spacer(minLength: 0)

                Button {
                    HydrationReminderToastController.shared.show()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(L("预览提醒"))
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Color(hex: 0x09131C))
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: 0xBAE6FD), aqua],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        in: Capsule(style: .continuous)
                    )
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 6) {
                GeometryReader { geo in
                    let w = geo.size.width
                    let startX = timelineX(prefs.reminderStart, width: w)
                    let endX = timelineX(prefs.reminderEnd, width: w)
                    let lunchStart = timelineX(12 * 60, width: w)
                    let lunchEnd = timelineX(13 * 60 + 30, width: w)

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.08))
                            .frame(height: 3)

                        Capsule()
                            .fill(aqua.opacity(active ? 0.28 : 0.12))
                            .frame(width: max(2, endX - startX), height: 3)
                            .offset(x: startX)

                        if prefs.skipLunch {
                            Capsule()
                                .fill(Color(hex: 0x16181D))
                                .frame(width: max(2, lunchEnd - lunchStart), height: 5)
                                .offset(x: lunchStart)
                        }

                        ForEach(todaySlots, id: \.self) { slot in
                            let passed = slot <= nowMinutes
                            Circle()
                                .fill(passed ? Color.white.opacity(0.32) : (active ? aqua : Color.white.opacity(0.24)))
                                .frame(width: passed ? 5 : 6.5, height: passed ? 5 : 6.5)
                                .shadow(color: (!passed && active) ? aqua.opacity(0.75) : .clear, radius: 4)
                                .offset(x: timelineX(slot, width: w) - (passed ? 2.5 : 3.25))
                        }

                        if nowMinutes >= 6 * 60 && nowMinutes <= 23 * 60 {
                            Capsule()
                                .fill(Color(hex: 0xF56B24))
                                .frame(width: 2, height: 12)
                                .offset(x: timelineX(nowMinutes, width: w) - 1)
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .center)
                }
                .frame(height: 16)
                .animation(.spring(response: 0.32, dampingFraction: 0.8), value: todaySlots)

                HStack {
                    ForEach(["06:00", "10:00", "14:00", "18:00", "23:00"], id: \.self) { tick in
                        Text(tick)
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.36))
                        if tick != "23:00" { Spacer(minLength: 0) }
                    }
                }
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                stops: [
                    .init(color: Color(hex: 0x202227), location: 0),
                    .init(color: Color(hex: 0x141519), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            ),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.16), Color.white.opacity(0.04)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.8
                )
        )
    }
}
