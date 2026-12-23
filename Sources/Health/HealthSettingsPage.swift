import SwiftUI

struct HealthSettingsPage: View {
    let palette: ThemePalette
    @ObservedObject private var hydration = HydrationPreferences.shared
    @ObservedObject private var light = EdgeLightPreferences.shared
    @ObservedObject private var scheduler = EdgeLightScheduler.shared
    @ObservedObject private var coordinator = HealthRhythmCoordinator.shared
    @ObservedObject private var keepAwake = KeepAwakeController.shared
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
            VStack(alignment: .leading, spacing: Spacing.md) {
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
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        HStack(spacing: Spacing.xs) {
                            ForEach(HealthReminderPace.allCases) { pace in
                                paceOptionButton(pace)
                            }
                        }

                        Text(light.reminderPace.summary)
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.muted)
                            .padding(.horizontal, Spacing.xxs)
                    }
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.sm)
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
                        detail: "顶部同步弹出胶囊提示",
                        value: $light.showsToast
                    )

                    SettingsToggleRow(
                        title: "全屏时自动跳过",
                        detail: "全屏观影或演示时不打扰",
                        value: $light.hideInFullscreen
                    )

                    SettingsToggleRow(
                        title: "防休眠（保持常亮）",
                        detail: "开启后阻止屏幕熄屏与系统空闲休眠",
                        value: $keepAwake.enabled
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

    // MARK: - Unified 4-Track Daily Health Rhythm Instrument Card

    private var rhythmHeroCard: some View {
        let nowComponents = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let nowMinutes = (nowComponents.hour ?? 9) * 60 + (nowComponents.minute ?? 0)
        let activeScene = scheduler.activeScene
        let activeColor = activeScene.map { Color(hex: light.color(for: $0).primaryHex) }
        let drinkCount = hydration.todayDrinkCount
        let lastDrinkTimeText: String? = {
            guard let last = hydration.lastDrinkAt, Calendar.current.isDateInToday(last) else { return nil }
            let comps = Calendar.current.dateComponents([.hour, .minute], from: last)
            return String(format: "%02d:%02d", comps.hour ?? 0, comps.minute ?? 0)
        }()
        let inWindow = anyHabitConfigured && !isPausedToday && nowMinutes >= hydration.reminderStart && nowMinutes <= hydration.reminderEnd

        return VStack(alignment: .leading, spacing: Spacing.md) {
            // Precision instrument top telemetry bar (no pink heart circle)
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(activeColor ?? (inWindow ? Color(hex: 0x34D399) : Color.white.opacity(0.28)))
                            .frame(width: 6, height: 6)
                        Text("DAILY RHYTHM")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(1.2)
                            .foregroundStyle(Color.white.opacity(0.92))
                    }
                    Text(nextEventSummary)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.52))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if activeScene != nil {
                    Button {
                        scheduler.stopActiveLight()
                        HydrationReminderToastController.shared.hide()
                    } label: {
                        Text(L("停止"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x0F1117))
                            .padding(.horizontal, 12)
                            .frame(height: 24)
                            .background(Color.white.opacity(0.94), in: Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else if let lastTime = lastDrinkTimeText {
                    Text(LF("上次 %@", lastTime))
                        .font(.system(size: 11, weight: .medium, design: .monospaced).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.46))
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background(Color.white.opacity(0.06), in: Capsule(style: .continuous))
                }
            }

            let labelFont = NSFont.systemFont(ofSize: 10.5, weight: .medium)
            let labelWidth = EdgeLightScene.allCases.map { scene in
                ceil((scene.title as NSString).size(withAttributes: [.font: labelFont]).width) + 12
            }.max() ?? 48

            // 4-track daily timeline: single Canvas for all rails, ~75 dots, and time needle (zero per-dot shadows / GeometryReaders)
            VStack(spacing: 7) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(EdgeLightScene.allCases) { scene in
                            let enabled = isSceneEnabled(scene)
                            let accent = Color(hex: light.color(for: scene).primaryHex)
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(enabled ? accent : Color.white.opacity(0.20))
                                    .frame(width: 5, height: 5)
                                Text(scene.title)
                                    .font(.system(size: 10.5, weight: enabled ? .medium : .regular))
                                    .foregroundStyle(enabled ? Color.white.opacity(0.86) : Color.white.opacity(0.34))
                                    .lineLimit(1)
                            }
                            .frame(width: labelWidth, height: 18, alignment: .leading)
                        }
                    }

                    timelineTracksCanvas(nowMinutes: nowMinutes)
                        .frame(height: 18 * 4 + 7 * 3)
                        .allowsHitTesting(false)

                    VStack(spacing: 7) {
                        ForEach(EdgeLightScene.allCases) { scene in
                            let accent = Color(hex: light.color(for: scene).primaryHex)
                            let running = scheduler.activeScene == scene
                            Button {
                                if scene == .hydration {
                                    previewHydration()
                                } else {
                                    scheduler.preview(scene)
                                }
                            } label: {
                                Image(systemName: running ? "stop.fill" : "play.fill")
                                    .font(.system(size: 7.5, weight: .bold))
                                    .foregroundStyle(running ? Color(hex: 0x0F1117) : Color.white.opacity(0.68))
                                    .frame(width: 20, height: 18)
                                    .background(
                                        running ? accent : Color.white.opacity(0.08),
                                        in: Capsule(style: .continuous)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack(spacing: 8) {
                    Color.clear.frame(width: labelWidth, height: 1)
                    HStack {
                        ForEach(["06:00", "10:00", "14:00", "18:00", "23:00"], id: \.self) { tick in
                            Text(tick)
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.32))
                            if tick != "23:00" { Spacer(minLength: 0) }
                        }
                    }
                    Color.clear.frame(width: 20, height: 1)
                }
            }

            // Pressure-free hydration tally strip (records how many times you've drunk, never a 0-100% quota)
            hydrationTallyStrip(drinkCount: drinkCount)
        }
        .padding(Spacing.md)
        .background(
            LinearGradient(
                stops: [
                    .init(color: Color(hex: 0x17181D), location: 0),
                    .init(color: Color(hex: 0x0E0F13), location: 1)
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
                        colors: [Color.white.opacity(0.14), Color.white.opacity(0.04)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
        )
        .shadow(color: .black.opacity(0.16), radius: 6, y: 2)
    }

    private func hydrationTallyStrip(drinkCount: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let visibleMarks = min(drinkCount, 16)
        let overflow = max(0, drinkCount - 16)

        return HStack(spacing: 12) {
            Text(L("今日已喝"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.90))
                .lineLimit(1)

            if drinkCount == 0 {
                Text(L("还没有记录"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.34))
                    .lineLimit(1)
                Spacer(minLength: 8)
            } else {
                HStack(spacing: 6) {
                    Canvas { ctx, size in
                        let markW: CGFloat = 4.5
                        let markH: CGFloat = 14
                        let gap: CGFloat = 5.5
                        let y = (size.height - markH) * 0.5
                        var glowPath = Path()
                        var bodyPath = Path()
                        var capPath = Path()

                        for i in 0..<visibleMarks {
                            let x = CGFloat(i) * (markW + gap) + 2
                            guard x + markW <= size.width else { break }
                            let rect = CGRect(x: x, y: y, width: markW, height: markH)
                            glowPath.addRoundedRect(in: rect.insetBy(dx: -2, dy: -2), cornerSize: CGSize(width: 4, height: 4))
                            bodyPath.addRoundedRect(in: rect, cornerSize: CGSize(width: markW * 0.5, height: markW * 0.5))
                            capPath.addRoundedRect(in: CGRect(x: x, y: y, width: markW, height: 4.5), cornerSize: CGSize(width: markW * 0.5, height: markW * 0.5))
                        }

                        ctx.fill(glowPath, with: .color(Color(hex: 0x0EA5E9).opacity(0.24)))
                        ctx.fill(bodyPath, with: .color(Color(hex: 0x38BDF8).opacity(0.86)))
                        ctx.fill(capPath, with: .color(Color(hex: 0xBAE6FD).opacity(0.92)))
                    }
                    .frame(width: CGFloat(visibleMarks) * 10 + 2, height: 22)
                    .drawingGroup()
                    .allowsHitTesting(false)

                    if overflow > 0 {
                        Text("+\(overflow)")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced).monospacedDigit())
                            .foregroundStyle(Color(hex: 0x7DD3FC).opacity(0.85))
                    }
                }
                Spacer(minLength: 8)
            }

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(drinkCount)")
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.96))
                    .contentTransition(.numericText())
                Text(drinkCount == 1 && languageStore.effective == .english ? "drink" : L("次"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.54))
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
        .background(
            LinearGradient(
                colors: [Color(hex: 0x0C1520), Color(hex: 0x0B0C0F)],
                startPoint: .leading,
                endPoint: .trailing
            ),
            in: shape
        )
        .overlay(shape.strokeBorder(Color.white.opacity(0.09), lineWidth: 0.6))
    }

    private func timelineTracksCanvas(nowMinutes: Int) -> some View {
        let scenes = EdgeLightScene.allCases
        let trackData = scenes.map { scene in
            (
                enabled: isSceneEnabled(scene),
                accent: Color(hex: light.color(for: scene).primaryHex),
                slots: slots(for: scene)
            )
        }
        let startMin = hydration.reminderStart
        let endMin = hydration.reminderEnd
        let skipLunch = hydration.skipLunch

        return Canvas { ctx, size in
            let w = size.width
            guard w > 4 else { return }
            let rowHeight: CGFloat = 18
            let rowSpacing: CGFloat = 7
            let startX = timelineX(startMin, width: w)
            let endX = timelineX(endMin, width: w)
            let lunchStart = timelineX(12 * 60, width: w)
            let lunchEnd = timelineX(13 * 60 + 30, width: w)

            for (index, track) in trackData.enumerated() {
                let cy = CGFloat(index) * (rowHeight + rowSpacing) + rowHeight * 0.5

                // Base rail
                ctx.fill(
                    Path(roundedRect: CGRect(x: 0, y: cy - 1.25, width: w, height: 2.5), cornerRadius: 1.25),
                    with: .color(Color.white.opacity(0.06))
                )
                // Active window rail
                ctx.fill(
                    Path(roundedRect: CGRect(x: startX, y: cy - 1.25, width: max(2, endX - startX), height: 2.5), cornerRadius: 1.25),
                    with: .color(track.accent.opacity(track.enabled ? 0.24 : 0.08))
                )
                // Lunch gap cutout
                if skipLunch {
                    ctx.fill(
                        Path(roundedRect: CGRect(x: lunchStart, y: cy - 2.25, width: max(2, lunchEnd - lunchStart), height: 4.5), cornerRadius: 2.25),
                        with: .color(Color(hex: 0x16181D))
                    )
                }

                // Batch dots per track (passed vs upcoming + soft glow halo)
                var passedPath = Path()
                var upcomingPath = Path()
                var glowPath = Path()
                for slot in track.slots {
                    let x = timelineX(slot, width: w)
                    let passed = slot <= nowMinutes
                    let dotSize: CGFloat = passed ? 4.2 : (track.enabled ? 5.6 : 4.2)
                    let r = dotSize * 0.5
                    let dotRect = CGRect(x: x - r, y: cy - r, width: dotSize, height: dotSize)
                    if passed {
                        passedPath.addEllipse(in: dotRect)
                    } else {
                        upcomingPath.addEllipse(in: dotRect)
                        if track.enabled {
                            let gr = r + 2.4
                            glowPath.addEllipse(in: CGRect(x: x - gr, y: cy - gr, width: gr * 2, height: gr * 2))
                        }
                    }
                }
                if !glowPath.isEmpty {
                    ctx.fill(glowPath, with: .color(track.accent.opacity(0.24)))
                }
                if !passedPath.isEmpty {
                    ctx.fill(passedPath, with: .color(Color.white.opacity(0.28)))
                }
                if !upcomingPath.isEmpty {
                    ctx.fill(upcomingPath, with: .color(track.enabled ? track.accent : Color.white.opacity(0.18)))
                }
            }

            // Shared signal-orange current-time needle across all 4 tracks
            if nowMinutes >= 6 * 60 && nowMinutes <= 23 * 60 {
                let nx = timelineX(nowMinutes, width: w)
                ctx.fill(
                    Path(roundedRect: CGRect(x: nx - 2.5, y: 0, width: 5, height: size.height), cornerRadius: 2.5),
                    with: .color(Color(hex: 0xF56B24).opacity(0.22))
                )
                ctx.fill(
                    Path(roundedRect: CGRect(x: nx - 0.75, y: 0, width: 1.5, height: size.height), cornerRadius: 0.75),
                    with: .color(Color(hex: 0xF56B24))
                )
            }
        }
        .drawingGroup()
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
        keepAwake.reset()
        HydrationReminderScheduler.shared.reschedule()
        scheduler.reschedule()
        coordinator.reschedule()
    }
}
