import SwiftUI

struct HealthSettingsPage: View {
    let palette: ThemePalette
    @ObservedObject private var hydration = HydrationPreferences.shared
    @ObservedObject private var light = EdgeLightPreferences.shared
    @ObservedObject private var scheduler = EdgeLightScheduler.shared
    @ObservedObject private var languageStore = AppLanguageStore.shared

    private let hydrationIntervals = [30, 45, 60, 90, 120]
    private let hours = Array(6...23)

    private var isHydrationPausedToday: Bool {
        guard let until = hydration.reminderPausedUntil else { return false }
        return until > Date()
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private func slots(for scene: EdgeLightScene) -> [Int] {
        let interval: Int
        switch scene {
        case .hydration: interval = hydration.reminderIntervalMinutes
        case .lookFar: interval = light.lookFarIntervalMinutes
        case .standUp: interval = light.standUpIntervalMinutes
        case .deepBreath: interval = light.deepBreathIntervalMinutes
        }
        return EdgeLightEnvelope.dailySlots(
            startMinute: hydration.reminderStart,
            endMinute: hydration.reminderEnd,
            intervalMinutes: interval,
            skipLunch: hydration.skipLunch
        )
    }

    private func isSceneEnabled(_ scene: EdgeLightScene) -> Bool {
        switch scene {
        case .hydration: return hydration.reminderEnabled && !isHydrationPausedToday
        case .lookFar: return light.enabled && light.lookFarEnabled
        case .standUp: return light.enabled && light.standUpEnabled
        case .deepBreath: return light.enabled && light.deepBreathEnabled
        }
    }

    private var nextEventSummary: String {
        let nowComponents = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let nowMinutes = (nowComponents.hour ?? 9) * 60 + (nowComponents.minute ?? 0)
        var earliest: (minute: Int, scene: EdgeLightScene)?
        for scene in EdgeLightScene.allCases where isSceneEnabled(scene) {
            if let next = slots(for: scene).first(where: { $0 > nowMinutes }) {
                if earliest == nil || next < earliest!.minute {
                    earliest = (next, scene)
                }
            }
        }
        if let earliest {
            let timeText = String(format: "%02d:%02d", earliest.minute / 60, earliest.minute % 60)
            return "NEXT \(timeText) · \(earliest.scene.title)"
        }
        if isHydrationPausedToday && !light.enabled { return L("今日已暂停") }
        let anyEnabled = EdgeLightScene.allCases.contains { isSceneEnabled($0) }
        return anyEnabled ? L("今日节律已完成") : L("未开启定时提醒")
    }

    var body: some View {
        let _ = languageStore.effective
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsMetrics.sectionGap) {
                rhythmHeroCard

                SettingsSection(
                    title: "健康习惯",
                    detail: "分别设定每项习惯的光环配色、提醒间隔与开关。",
                    palette: palette
                ) {
                    habitRow(
                        scene: .hydration,
                        enabled: $hydration.reminderEnabled,
                        interval: $hydration.reminderIntervalMinutes,
                        options: hydrationIntervals,
                        badgeSymbol: "drop.fill"
                    )
                    habitRow(
                        scene: .lookFar,
                        enabled: $light.lookFarEnabled,
                        interval: $light.lookFarIntervalMinutes,
                        options: EdgeLightPreferences.lookFarIntervals,
                        badgeSymbol: "eye"
                    )
                    habitRow(
                        scene: .standUp,
                        enabled: $light.standUpEnabled,
                        interval: $light.standUpIntervalMinutes,
                        options: EdgeLightPreferences.standUpIntervals,
                        badgeSymbol: "figure.stand"
                    )
                    habitRow(
                        scene: .deepBreath,
                        enabled: $light.deepBreathEnabled,
                        interval: $light.deepBreathIntervalMinutes,
                        options: EdgeLightPreferences.deepBreathIntervals,
                        badgeSymbol: "wind"
                    )
                }

                SettingsSection(
                    title: "生效时段",
                    detail: "控制喝水提醒与全天时间轴的活跃窗口。",
                    palette: palette
                ) {
                    SettingsRow(title: "提醒时段") {
                        HStack(spacing: 6) {
                            Picker("", selection: Binding(
                                get: { hydration.reminderStart / 60 },
                                set: { newHour in
                                    let minutes = newHour * 60
                                    hydration.reminderStart = minutes
                                    if hydration.reminderEnd <= minutes {
                                        hydration.reminderEnd = min(23 * 60, minutes + 60)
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
                                get: { hydration.reminderEnd / 60 },
                                set: { newHour in
                                    let minutes = newHour * 60
                                    hydration.reminderEnd = max(hydration.reminderStart + 60, minutes)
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

                    SettingsToggleRow(
                        title: "午休免打扰",
                        detail: "12:00 – 13:30 暂停提醒",
                        value: $hydration.skipLunch
                    )

                    SettingsRow(
                        title: isHydrationPausedToday ? "今日已暂停" : "临时暂停",
                        detail: isHydrationPausedToday ? "今天剩余时段不再弹出喝水提醒" : "今天不再弹出喝水提醒"
                    ) {
                        if isHydrationPausedToday {
                            Button(L("恢复提醒")) { hydration.reminderPausedUntil = nil }
                                .buttonStyle(SettingsActionStyle())
                        } else {
                            Button(L("今日暂停")) {
                                hydration.reminderPausedUntil = Calendar.current.startOfDay(
                                    for: Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
                                )
                            }
                            .buttonStyle(SettingsActionStyle())
                            .disabled(!hydration.reminderEnabled)
                        }
                    }
                }

                SettingsSection(
                    title: "屏幕光环与提醒",
                    palette: palette
                ) {
                    SettingsToggleRow(
                        title: "启用屏幕光环",
                        detail: "开启后，已启用的喝水与护眼活动提醒将自动联动屏幕边缘流光",
                        value: $light.enabled
                    )

                    SettingsRow(title: "光晕强度", detail: "\(Int((light.intensity * 100).rounded()))%") {
                        Slider(value: $light.intensity, in: 0.25...1.0, step: 0.05)
                            .frame(width: 150)
                            .onChange(of: light.intensity) { newValue in
                                EdgeLightOverlayController.shared.updateIntensity(newValue)
                            }
                    }

                    SettingsToggleRow(
                        title: "同步显示顶部轻提示",
                        detail: "看远处、站起来与深呼吸触发时，在屏幕顶部同步弹出动态轻提示",
                        value: $light.showsToast
                    )

                    SettingsToggleRow(
                        title: "全屏时自动跳过",
                        detail: "全屏看视频或演示时不打扰画面（手动试用仍可见）",
                        value: $light.hideInFullscreen
                    )

                    SettingsRow(
                        title: "恢复默认设置",
                        detail: "将喝水、护眼活动、光环颜色与强度重置为推荐配置"
                    ) {
                        Button(L("恢复默认")) {
                            resetAllHealthDefaults()
                        }
                        .buttonStyle(SettingsActionStyle())
                    }
                }
            }
            .padding(.horizontal, SettingsMetrics.pageInset)
            .padding(.top, 8)
            .padding(.bottom, SettingsMetrics.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(SettingsMetrics.body)
        .tint(palette.accent)
        .toggleStyle(.switch)
        .controlSize(.regular)
    }

    // MARK: - Unified 4-Track Daily Health Rhythm Hero Card

    private var rhythmHeroCard: some View {
        let nowComponents = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let nowMinutes = (nowComponents.hour ?? 9) * 60 + (nowComponents.minute ?? 0)
        let activeScene = scheduler.activeScene
        let activeColor = activeScene.map { Color(hex: light.color(for: $0).primaryHex) }

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 11) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    activeColor?.opacity(0.95) ?? Color(hex: 0xFF6B8B),
                                    activeColor?.opacity(0.65) ?? Color(hex: 0xE11D48)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 34, height: 34)
                        .shadow(color: (activeColor ?? Color(hex: 0xFF2D55)).opacity(0.45), radius: 6)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(L("今日健康节律"))
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xF4F3EE))
                    HStack(spacing: 7) {
                        Text(nextEventSummary)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color(hex: 0x7DD3FC))
                            .lineLimit(1)
                        if hydration.todayDrinkCount > 0 {
                            Text("·")
                                .foregroundStyle(Color.white.opacity(0.3))
                            Text(LF("今日已喝 %d 次", hydration.todayDrinkCount))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.58))
                        }
                    }
                }

                Spacer(minLength: 6)

                if activeScene != nil {
                    Button {
                        scheduler.stopActiveLight()
                        HydrationReminderToastController.shared.hide()
                    } label: {
                        Text(L("停止"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x0F1117))
                            .padding(.horizontal, 12)
                            .frame(height: 26)
                            .background(Color.white.opacity(0.92), in: Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            // 4-track daily timeline
            VStack(spacing: 7) {
                ZStack(alignment: .topLeading) {
                    VStack(spacing: 6) {
                        ForEach(EdgeLightScene.allCases) { scene in
                            timelineTrackRow(scene: scene, nowMinutes: nowMinutes)
                        }
                    }

                    // Shared Braun-orange current-time needle across all 4 tracks
                    if nowMinutes >= 6 * 60 && nowMinutes <= 23 * 60 {
                        HStack(spacing: 8) {
                            Color.clear.frame(width: 44)
                            GeometryReader { geo in
                                Capsule()
                                    .fill(Color(hex: 0xF56B24))
                                    .frame(width: 1.8)
                                    .shadow(color: Color(hex: 0xF56B24).opacity(0.75), radius: 3)
                                    .offset(x: timelineX(nowMinutes, width: geo.size.width) - 0.9)
                            }
                        }
                        .allowsHitTesting(false)
                    }
                }

                HStack(spacing: 8) {
                    Color.clear.frame(width: 44)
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

            // Quick preview strip: "试一下" label on the left + 4 clean scene pills
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                    Text(L("试一下"))
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(Color.white.opacity(0.50))
                .padding(.trailing, 2)

                ForEach(EdgeLightScene.allCases) { scene in
                    let color = Color(hex: light.color(for: scene).primaryHex)
                    let running = scheduler.activeScene == scene
                    Button {
                        if scene == .hydration {
                            previewHydration()
                        } else {
                            scheduler.preview(scene)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(running ? Color(hex: 0x0F1117).opacity(0.75) : color)
                                .frame(width: 6, height: 6)
                                .shadow(color: running ? .clear : color.opacity(0.75), radius: 2.5)
                            Text(scene.title)
                                .font(.system(size: 11, weight: running ? .semibold : .medium))
                                .foregroundStyle(running ? Color(hex: 0x0F1117) : Color.white.opacity(0.88))
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(
                            running ? color : Color.white.opacity(0.08),
                            in: Capsule(style: .continuous)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(running ? Color.clear : Color.white.opacity(0.11), lineWidth: 0.6)
                        )
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                stops: [
                    .init(color: Color(hex: 0x202227), location: 0),
                    .init(color: Color(hex: 0x131418), location: 1)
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

    private func timelineTrackRow(scene: EdgeLightScene, nowMinutes: Int) -> some View {
        let enabled = isSceneEnabled(scene)
        let accent = Color(hex: light.color(for: scene).primaryHex)
        let trackSlots = slots(for: scene)

        return HStack(spacing: 8) {
            HStack(spacing: 4) {
                Circle()
                    .fill(enabled ? accent : Color.white.opacity(0.22))
                    .frame(width: 5, height: 5)
                Text(scene.title)
                    .font(.system(size: 10.5, weight: enabled ? .medium : .regular))
                    .foregroundStyle(enabled ? Color.white.opacity(0.86) : Color.white.opacity(0.35))
                    .lineLimit(1)
            }
            .frame(width: 44, alignment: .leading)

            GeometryReader { geo in
                let w = geo.size.width
                let startX = timelineX(hydration.reminderStart, width: w)
                let endX = timelineX(hydration.reminderEnd, width: w)
                let lunchStart = timelineX(12 * 60, width: w)
                let lunchEnd = timelineX(13 * 60 + 30, width: w)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.06))
                        .frame(height: 2.5)

                    Capsule()
                        .fill(accent.opacity(enabled ? 0.24 : 0.08))
                        .frame(width: max(2, endX - startX), height: 2.5)
                        .offset(x: startX)

                    if hydration.skipLunch {
                        Capsule()
                            .fill(Color(hex: 0x16181D))
                            .frame(width: max(2, lunchEnd - lunchStart), height: 4.5)
                            .offset(x: lunchStart)
                    }

                    ForEach(trackSlots, id: \.self) { slot in
                        let passed = slot <= nowMinutes
                        let dotSize: CGFloat = passed ? 4.2 : (enabled ? 5.6 : 4.2)
                        Circle()
                            .fill(passed ? Color.white.opacity(0.28) : (enabled ? accent : Color.white.opacity(0.18)))
                            .frame(width: dotSize, height: dotSize)
                            .shadow(color: (!passed && enabled) ? accent.opacity(0.75) : .clear, radius: 3)
                            .offset(x: timelineX(slot, width: w) - dotSize / 2)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }
            .frame(height: 13)
        }
    }

    private func timelineX(_ minute: Int, width: CGFloat) -> CGFloat {
        let minM: CGFloat = 6 * 60
        let maxM: CGFloat = 23 * 60
        let clamped = max(minM, min(maxM, CGFloat(minute)))
        return ((clamped - minM) / (maxM - minM)) * width
    }

    // MARK: - Compact Single-Row Habit Configuration

    private func habitRow(
        scene: EdgeLightScene,
        enabled: Binding<Bool>,
        interval: Binding<Int>,
        options: [Int],
        badgeSymbol: String
    ) -> some View {
        let preset = light.color(for: scene)
        let accent = Color(hex: preset.primaryHex)
        let active = scene == .hydration ? enabled.wrappedValue : (light.enabled && enabled.wrappedValue)

        return HStack(alignment: .center, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(accent.opacity(active ? 0.16 : 0.08))
                    .frame(width: 26, height: 26)
                Image(systemName: badgeSymbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(active ? accent : SettingsMetrics.muted)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(scene.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SettingsMetrics.ink)
                Text(compactSubtitle(for: scene))
                    .font(.system(size: 11))
                    .foregroundStyle(SettingsMetrics.muted)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            // Compact 6-color preset swatches
            HStack(spacing: 4) {
                ForEach(EdgeLightColorPreset.allCases) { swatch in
                    let selected = preset == swatch
                    let swatchColor = Color(hex: swatch.primaryHex)
                    Button {
                        light.setColor(swatch, for: scene)
                        EdgeLightOverlayController.shared.updateColor(swatch, for: scene)
                        EdgeLightToastController.shared.updateColor(swatch, for: scene)
                    } label: {
                        ZStack {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [Color(hex: swatch.highlightHex), swatchColor],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 12.5, height: 12.5)
                            if selected {
                                Circle()
                                    .strokeBorder(Color.white, lineWidth: 1.4)
                                    .frame(width: 12.5, height: 12.5)
                                Circle()
                                    .strokeBorder(swatchColor.opacity(0.88), lineWidth: 1.0)
                                    .frame(width: 16, height: 16)
                            }
                        }
                        .frame(width: 16, height: 16)
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(swatch.title)
                    .accessibilityLabel(swatch.title)
                }
            }
            .opacity(enabled.wrappedValue ? 1 : 0.45)

            Picker("", selection: interval) {
                ForEach(options, id: \.self) { minutes in
                    Text(LF("每 %d 分钟", minutes)).tag(minutes)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .disabled(!enabled.wrappedValue)

            Toggle("", isOn: enabled)
                .labelsHidden()
        }
        .padding(.vertical, 1)
    }

    private func compactSubtitle(for scene: EdgeLightScene) -> String {
        switch scene {
        case .hydration: return L("按间隔轻提醒补水")
        case .lookFar: return L("眺望远处 20 秒护眼")
        case .standUp: return L("起身伸展唤醒循环")
        case .deepBreath: return L("4-3-5 节拍深呼吸")
        }
    }

    private func previewHydration() {
        if scheduler.activeScene == .hydration {
            scheduler.stopActiveLight()
            HydrationReminderToastController.shared.hide()
            return
        }
        if light.enabled {
            scheduler.preview(.hydration)
        } else {
            HydrationReminderToastController.shared.show()
        }
    }

    private func resetAllHealthDefaults() {
        scheduler.stopActiveLight()
        HydrationReminderToastController.shared.hide()
        hydration.resetReminderDefaults()
        light.resetToDefaults()
        HydrationReminderScheduler.shared.reschedule()
        scheduler.reschedule()
    }
}
