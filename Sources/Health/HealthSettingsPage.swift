import SwiftUI

struct HealthSettingsPage: View {
    let palette: ThemePalette
    @ObservedObject private var hydration = HydrationPreferences.shared
    @ObservedObject private var light = EdgeLightPreferences.shared
    @ObservedObject private var scheduler = EdgeLightScheduler.shared
    @ObservedObject private var coordinator = HealthRhythmCoordinator.shared
    @ObservedObject private var languageStore = AppLanguageStore.shared
    @State private var colorPickerScene: EdgeLightScene?

    private var isPausedToday: Bool {
        guard let until = hydration.reminderPausedUntil else { return false }
        return until > Date()
    }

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
        guard !isPausedToday else { return false }
        switch scene {
        case .hydration: return hydration.reminderEnabled
        case .lookFar: return light.enabled && light.lookFarEnabled
        case .standUp: return light.enabled && light.standUpEnabled
        case .deepBreath: return light.enabled && light.deepBreathEnabled
        }
    }

    private var anyHabitConfigured: Bool {
        coordinator.currentConfig().anySceneEnabled
    }

    private var nextEventSummary: String {
        coordinator.statusSummaryText()
    }

    var body: some View {
        let _ = languageStore.effective
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                rhythmHeroCard

                HealthRhythmSentenceCard(
                    palette: palette,
                    hydration: hydration,
                    light: light
                )

                SettingsSection(
                    title: "自适应节律",
                    palette: palette
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            ForEach(HealthReminderPace.allCases) { pace in
                                paceOptionButton(pace)
                            }
                        }

                        Text(light.reminderPace.summary)
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.muted)
                            .padding(.horizontal, 2)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }

                SettingsSection(
                    title: "光环与显示",
                    palette: palette
                ) {
                    SettingsRow(title: "光环配色") {
                        HStack(spacing: 6) {
                            ForEach(EdgeLightScene.allCases) { scene in
                                sceneColorChip(scene)
                            }
                        }
                    }

                    SettingsRow(title: "光晕强度", detail: "\(Int((light.intensity * 100).rounded()))%") {
                        Slider(value: $light.intensity, in: 0.25...1.0, step: 0.05)
                            .frame(width: 150)
                            .disabled(!light.enabled)
                            .opacity(light.enabled ? 1 : 0.45)
                            .onChange(of: light.intensity) { newValue in
                                EdgeLightOverlayController.shared.updateIntensity(newValue)
                            }
                    }

                    SettingsToggleRow(
                        title: "同步显示顶部轻提示",
                        detail: "看远处、站起来与深呼吸触发时在顶部同步弹出胶囊提示",
                        value: $light.showsToast
                    )

                    SettingsToggleRow(
                        title: "全屏时自动跳过",
                        detail: "全屏观影或演示时不打扰（手动试光仍可见）",
                        value: $light.hideInFullscreen
                    )
                }

                footerUtilityBar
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

    // MARK: - Scene Color Chip + 6-Color Popover

    private func sceneColorChip(_ scene: EdgeLightScene) -> some View {
        let preset = light.color(for: scene)
        let swatchColor = Color(hex: preset.primaryHex)
        let isOpen = colorPickerScene == scene

        return Button {
            colorPickerScene = isOpen ? nil : scene
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: preset.highlightHex), swatchColor],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 10, height: 10)
                    .shadow(color: swatchColor.opacity(0.45), radius: 2)
                Text(scene.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(SettingsMetrics.ink)
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(
                (palette.isDark ? Color.white.opacity(isOpen ? 0.14 : 0.08) : Color.black.opacity(isOpen ? 0.09 : 0.045)),
                in: Capsule(style: .continuous)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(isOpen ? swatchColor.opacity(0.6) : Color.clear, lineWidth: 0.9)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .popover(
            isPresented: Binding(
                get: { colorPickerScene == scene },
                set: { open in colorPickerScene = open ? scene : (colorPickerScene == scene ? nil : colorPickerScene) }
            ),
            arrowEdge: .bottom
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(scene.title)
                        .font(.system(size: 12, weight: .semibold))
                    Spacer(minLength: 8)
                    Text(preset.title)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 7) {
                    ForEach(EdgeLightColorPreset.allCases) { swatch in
                        let selected = preset == swatch
                        let c = Color(hex: swatch.primaryHex)
                        Button {
                            light.setColor(swatch, for: scene)
                            EdgeLightOverlayController.shared.updateColor(swatch, for: scene)
                            EdgeLightToastController.shared.updateColor(swatch, for: scene)
                            colorPickerScene = nil
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color(hex: swatch.highlightHex), c],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 18, height: 18)
                                if selected {
                                    Circle()
                                        .strokeBorder(Color.white, lineWidth: 1.6)
                                        .frame(width: 18, height: 18)
                                    Circle()
                                        .strokeBorder(c.opacity(0.9), lineWidth: 1.2)
                                        .frame(width: 22, height: 22)
                                }
                            }
                            .frame(width: 22, height: 22)
                            .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(swatch.title)
                    }
                }
            }
            .padding(11)
        }
        .help(L("选择光环颜色"))
    }

    // MARK: - Adaptive Pace Selector

    private func paceOptionButton(_ pace: HealthReminderPace) -> some View {
        let selected = light.reminderPace == pace
        return Button {
            withAnimation(.easeOut(duration: 0.16)) {
                light.reminderPace = pace
            }
        } label: {
            HStack(spacing: 5) {
                Text(pace.title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                if let badge = pace.badgeText {
                    Text(badge)
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            (selected ? Color.white.opacity(0.22) : palette.accent.opacity(0.14)),
                            in: Capsule()
                        )
                        .foregroundStyle(selected ? Color.white : palette.accent)
                }
            }
            .foregroundStyle(selected ? Color.white : SettingsMetrics.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            .background(
                selected
                    ? AnyShapeStyle(palette.accent)
                    : AnyShapeStyle(palette.isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.04)),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        selected ? Color.clear : (palette.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)),
                        lineWidth: 0.8
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Quiet Footer Utility Bar

    private var footerUtilityBar: some View {
        HStack(spacing: 10) {
            if isPausedToday {
                Button(L("恢复今日健康提醒")) {
                    hydration.reminderPausedUntil = nil
                    coordinator.reschedule()
                }
                .buttonStyle(SettingsActionStyle())
            } else {
                Button(L("今日暂停全部提醒")) {
                    hydration.reminderPausedUntil = Calendar.current.startOfDay(
                        for: Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
                    )
                    coordinator.stopActiveReminder()
                }
                .buttonStyle(SettingsActionStyle())
                .disabled(!anyHabitConfigured)
            }

            Spacer(minLength: 8)

            Button(L("恢复默认")) {
                resetAllHealthDefaults()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(palette.muted)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .padding(.horizontal, 4)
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
        coordinator.stopActiveReminder()
        scheduler.stopActiveLight()
        HydrationReminderToastController.shared.hide()
        hydration.resetReminderDefaults()
        light.resetToDefaults()
        HydrationReminderScheduler.shared.reschedule()
        scheduler.reschedule()
        coordinator.reschedule()
    }
}
