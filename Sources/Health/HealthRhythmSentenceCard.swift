import SwiftUI

// MARK: - Pure Model & State Transitions (Testable)

enum HealthRhythmSentenceLogic {
    static let hydrationIntervals = [30, 45, 60, 90, 120]
    static let startHours = Array(6...22)
    static let endHours = Array(7...23)

    static func hourLabel(_ minutes: Int) -> String {
        let clampedHour = max(0, min(23, minutes / 60))
        return String(format: "%02d:00", clampedHour)
    }

    static func intervalLabel(enabled: Bool, minutes: Int, isEnglish: Bool) -> String {
        guard enabled else { return isEnglish ? "off" : L("暂不") }
        return isEnglish ? "every \(minutes)m" : LF("每 %d 分钟", minutes)
    }

    static func lunchLabel(skipLunch: Bool, isEnglish: Bool) -> String {
        if isEnglish {
            return skipLunch ? "skip lunch" : "no lunch break"
        }
        return skipLunch ? L("午休免打扰") : L("午休照常")
    }

    static func lightModeLabel(enabled: Bool, isEnglish: Bool) -> String {
        if isEnglish {
            return enabled ? "edge light" : "toast only"
        }
        return enabled ? L("亮起边缘流光") : L("仅顶部轻提示")
    }

    @MainActor
    static func applyStartHour(_ hour: Int, to hydration: HydrationPreferences) {
        let clamped = max(6, min(22, hour))
        let minutes = clamped * 60
        hydration.reminderStart = minutes
        if hydration.reminderEnd <= minutes {
            hydration.reminderEnd = min(23 * 60, minutes + 60)
        }
    }

    @MainActor
    static func applyEndHour(_ hour: Int, to hydration: HydrationPreferences) {
        let clamped = max(7, min(23, hour))
        let minutes = clamped * 60
        hydration.reminderEnd = max(hydration.reminderStart + 60, minutes)
    }

    @MainActor
    static func applyHydrationInterval(_ minutes: Int?, to hydration: HydrationPreferences) {
        if let minutes {
            hydration.reminderEnabled = true
            hydration.reminderIntervalMinutes = minutes
            if let until = hydration.reminderPausedUntil, until > Date() {
                hydration.reminderPausedUntil = nil
            }
        } else {
            hydration.reminderEnabled = false
        }
    }

    @MainActor
    static func applyLookFarInterval(_ minutes: Int?, to light: EdgeLightPreferences) {
        if let minutes {
            light.lookFarEnabled = true
            light.lookFarIntervalMinutes = minutes
            if !light.enabled { light.enabled = true }
        } else {
            light.lookFarEnabled = false
        }
    }

    @MainActor
    static func applyStandUpInterval(_ minutes: Int?, to light: EdgeLightPreferences) {
        if let minutes {
            light.standUpEnabled = true
            light.standUpIntervalMinutes = minutes
            if !light.enabled { light.enabled = true }
        } else {
            light.standUpEnabled = false
        }
    }

    @MainActor
    static func applyDeepBreathInterval(_ minutes: Int?, to light: EdgeLightPreferences) {
        if let minutes {
            light.deepBreathEnabled = true
            light.deepBreathIntervalMinutes = minutes
            if !light.enabled { light.enabled = true }
        } else {
            light.deepBreathEnabled = false
        }
    }

    @MainActor
    static func isPactActive(hydration: HydrationPreferences, light: EdgeLightPreferences, now: Date = Date()) -> Bool {
        let hydrationPaused = hydration.reminderPausedUntil.map { $0 > now } ?? false
        let hydrationOn = hydration.reminderEnabled && !hydrationPaused
        let lightHabitOn = light.enabled && (light.lookFarEnabled || light.standUpEnabled || light.deepBreathEnabled)
        return hydrationOn || lightHabitOn
    }

    @MainActor
    static func activateRecommendedPact(hydration: HydrationPreferences, light: EdgeLightPreferences) {
        hydration.reminderPausedUntil = nil
        hydration.reminderEnabled = true
        light.enabled = true
        if !light.lookFarEnabled && !light.standUpEnabled && !light.deepBreathEnabled {
            light.lookFarEnabled = true
            light.standUpEnabled = true
        }
    }
}

// MARK: - Vertically Centered Editorial Flow Layout

private struct HealthSentenceFlowLayout: Layout {
    var itemSpacing: CGFloat = 5
    var lineSpacing: CGFloat = 9

    private struct Line {
        var indices: [Int] = []
        var sizes: [CGSize] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func computeLines(maxWidth: CGFloat, subviews: Subviews) -> [Line] {
        var lines: [Line] = []
        var current = Line()

        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + itemSpacing + size.width
            if !current.indices.isEmpty && needed > maxWidth {
                lines.append(current)
                current = Line()
            }
            if !current.indices.isEmpty {
                current.width += itemSpacing
            }
            current.indices.append(index)
            current.sizes.append(size)
            current.width += size.width
            current.height = max(current.height, size.height)
        }
        if !current.indices.isEmpty {
            lines.append(current)
        }
        return lines
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 520
        let lines = computeLines(maxWidth: maxW, subviews: subviews)
        let totalHeight = lines.enumerated().reduce(CGFloat(0)) { acc, pair in
            acc + pair.element.height + (pair.offset > 0 ? lineSpacing : 0)
        }
        return CGSize(width: maxW, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let lines = computeLines(maxWidth: bounds.width, subviews: subviews)
        var y = bounds.minY
        for line in lines {
            var x = bounds.minX
            for (idxInLine, subviewIndex) in line.indices.enumerated() {
                let sz = line.sizes[idxInLine]
                let centeredY = y + (line.height - sz.height) * 0.5
                subviews[subviewIndex].place(
                    at: CGPoint(x: x, y: centeredY),
                    proposal: ProposedViewSize(sz)
                )
                x += sz.width + itemSpacing
            }
            y += line.height + lineSpacing
        }
    }
}

// MARK: - Interactive Natural-Language Rhythm Card

struct HealthRhythmSentenceCard: View {
    let palette: ThemePalette
    @ObservedObject var hydration: HydrationPreferences
    @ObservedObject var light: EdgeLightPreferences

    @ObservedObject private var languageStore = AppLanguageStore.shared
    @State private var hoveredSlot: Int?
    @State private var activePopover: Int?

    private var isEnglish: Bool {
        languageStore.effective == .english
    }

    private var coral: Color {
        Color(hex: 0xF04A1A)
    }

    private var isHydrationPausedToday: Bool {
        guard let until = hydration.reminderPausedUntil else { return false }
        return until > Date()
    }

    private var pactActive: Bool {
        HealthRhythmSentenceLogic.isPactActive(hydration: hydration, light: light)
    }

    private var cardBackground: Color {
        palette.isDark ? palette.panel : Color.white
    }

    private var cardBorder: Color {
        palette.isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.07)
    }

    private var proseColor: Color {
        palette.isDark ? Color(hex: 0xF4F3EE) : Color(hex: 0x1D1D1F)
    }

    var body: some View {
        let _ = languageStore.effective

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 6) {
                Text(L("节律契约"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(coral)
                Text("·")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.muted.opacity(0.5))
                Text(L("点按胶囊即可改写频率与光环配色"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.muted)
                Spacer(minLength: 4)
                if isHydrationPausedToday {
                    Button {
                        hydration.reminderPausedUntil = nil
                    } label: {
                        Text(L("已暂停 · 点按恢复"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(coral)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(coral.opacity(palette.isDark ? 0.18 : 0.1), in: Capsule())
                    }
                    .buttonStyle(.plain)
                } else if !pactActive {
                    Text(L("未开启"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.muted)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            (palette.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)),
                            in: Capsule()
                        )
                }
            }

            if isEnglish {
                englishSentence
            } else {
                chineseSentence
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(cardBorder, lineWidth: 0.85)
        )
        .shadow(
            color: palette.isDark ? Color.black.opacity(0.22) : Color.black.opacity(0.045),
            radius: 10,
            y: 3
        )
    }

    // MARK: - Chinese Sentence Flow

    private var chineseSentence: some View {
        HealthSentenceFlowLayout(itemSpacing: 5, lineSpacing: 10) {
            prose("每天")
            startHourPill(index: 1)
            prose("到")
            endHourPill(index: 2)
            prose("·")
            lunchPill(index: 3)
            prose("离席自动休息，")
            prose("连续工作")
            lookFarPill(index: 4)
            prose("看远处，")
            prose("久坐约")
            standUpPill(index: 5)
            prose("站起来，")
            prose("距上次喝水")
            hydrationPill(index: 6)
            prose("补水，")
            prose("偶尔")
            deepBreathPill(index: 7)
            prose("深呼吸，")
            prose("触发时")
            edgeLightPill(index: 8)
            prose("。")
        }
    }

    // MARK: - English Sentence Flow

    private var englishSentence: some View {
        HealthSentenceFlowLayout(itemSpacing: 5, lineSpacing: 10) {
            prose("Daily")
            startHourPill(index: 1)
            prose("to")
            endHourPill(index: 2)
            prose("·")
            lunchPill(index: 3)
            prose("Resting when away.")
            prose("Remind me")
            lookFarPill(index: 4)
            prose("to look far,")
            standUpPill(index: 5)
            prose("to stand up,")
            hydrationPill(index: 6)
            prose("to hydrate,")
            deepBreathPill(index: 7)
            prose("to breathe, using")
            edgeLightPill(index: 8)
            prose(".")
        }
    }

    private func prose(_ text: String) -> some View {
        Text(L(text))
            .font(.system(size: 16.5, weight: .medium))
            .tracking(-0.2)
            .foregroundStyle(proseColor)
            .fixedSize()
    }

    // MARK: - Interactive Pills (① ~ ⑧ + ✓)

    private func popoverBinding(for index: Int) -> Binding<Bool> {
        Binding(
            get: { activePopover == index },
            set: { open in activePopover = open ? index : (activePopover == index ? nil : activePopover) }
        )
    }

    private func startHourPill(index: Int) -> some View {
        Button {
            activePopover = (activePopover == index) ? nil : index
        } label: {
            pillVisual(
                index: index,
                label: HealthRhythmSentenceLogic.hourLabel(hydration.reminderStart),
                active: true,
                monospaced: true,
                hovered: hoveredSlot == index || activePopover == index
            )
        }
        .buttonStyle(.plain)
        .onHover { over in
            hoveredSlot = over ? index : (hoveredSlot == index ? nil : hoveredSlot)
        }
        .popover(isPresented: popoverBinding(for: index), arrowEdge: .bottom) {
            hourPopover(
                title: L("开始时间"),
                hours: HealthRhythmSentenceLogic.startHours,
                selectedHour: hydration.reminderStart / 60
            ) { hour in
                withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                    HealthRhythmSentenceLogic.applyStartHour(hour, to: hydration)
                }
                activePopover = nil
            }
        }
        .help(L("调整每日开始提醒时间"))
    }

    private func endHourPill(index: Int) -> some View {
        Button {
            activePopover = (activePopover == index) ? nil : index
        } label: {
            pillVisual(
                index: index,
                label: HealthRhythmSentenceLogic.hourLabel(hydration.reminderEnd),
                active: true,
                monospaced: true,
                hovered: hoveredSlot == index || activePopover == index
            )
        }
        .buttonStyle(.plain)
        .onHover { over in
            hoveredSlot = over ? index : (hoveredSlot == index ? nil : hoveredSlot)
        }
        .popover(isPresented: popoverBinding(for: index), arrowEdge: .bottom) {
            hourPopover(
                title: L("结束时间"),
                hours: HealthRhythmSentenceLogic.endHours,
                selectedHour: hydration.reminderEnd / 60
            ) { hour in
                withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                    HealthRhythmSentenceLogic.applyEndHour(hour, to: hydration)
                }
                activePopover = nil
            }
        }
        .help(L("调整每日结束提醒时间"))
    }

    private func lunchPill(index: Int) -> some View {
        Button {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                hydration.skipLunch.toggle()
            }
        } label: {
            pillVisual(
                index: index,
                label: HealthRhythmSentenceLogic.lunchLabel(skipLunch: hydration.skipLunch, isEnglish: isEnglish),
                active: hydration.skipLunch,
                monospaced: false,
                hovered: hoveredSlot == index
            )
        }
        .buttonStyle(.plain)
        .onHover { over in
            hoveredSlot = over ? index : (hoveredSlot == index ? nil : hoveredSlot)
        }
        .help(L("点按切换 12:00 – 13:30 午休免打扰"))
    }

    private func hydrationPill(index: Int) -> some View {
        let active = hydration.reminderEnabled && !isHydrationPausedToday
        return Button {
            activePopover = (activePopover == index) ? nil : index
        } label: {
            pillVisual(
                index: index,
                label: HealthRhythmSentenceLogic.intervalLabel(
                    enabled: active,
                    minutes: hydration.reminderIntervalMinutes,
                    isEnglish: isEnglish
                ),
                active: active,
                monospaced: false,
                hovered: hoveredSlot == index || activePopover == index
            )
        }
        .buttonStyle(.plain)
        .onHover { over in
            hoveredSlot = over ? index : (hoveredSlot == index ? nil : hoveredSlot)
        }
        .popover(isPresented: popoverBinding(for: index), arrowEdge: .bottom) {
            habitPopover(
                scene: .hydration,
                options: HealthRhythmSentenceLogic.hydrationIntervals,
                active: active,
                selectedMinutes: hydration.reminderIntervalMinutes
            ) { minutes in
                withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                    HealthRhythmSentenceLogic.applyHydrationInterval(minutes, to: hydration)
                }
                activePopover = nil
            }
        }
        .help(L("调整喝水提醒频率与光环颜色"))
    }

    private func lookFarPill(index: Int) -> some View {
        let active = light.enabled && light.lookFarEnabled
        return Button {
            activePopover = (activePopover == index) ? nil : index
        } label: {
            pillVisual(
                index: index,
                label: HealthRhythmSentenceLogic.intervalLabel(
                    enabled: active,
                    minutes: light.lookFarIntervalMinutes,
                    isEnglish: isEnglish
                ),
                active: active,
                monospaced: false,
                hovered: hoveredSlot == index || activePopover == index
            )
        }
        .buttonStyle(.plain)
        .onHover { over in
            hoveredSlot = over ? index : (hoveredSlot == index ? nil : hoveredSlot)
        }
        .popover(isPresented: popoverBinding(for: index), arrowEdge: .bottom) {
            habitPopover(
                scene: .lookFar,
                options: EdgeLightPreferences.lookFarIntervals,
                active: active,
                selectedMinutes: light.lookFarIntervalMinutes
            ) { minutes in
                withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                    HealthRhythmSentenceLogic.applyLookFarInterval(minutes, to: light)
                }
                activePopover = nil
            }
        }
        .help(L("调整看远处护眼提醒频率与光环颜色"))
    }

    private func standUpPill(index: Int) -> some View {
        let active = light.enabled && light.standUpEnabled
        return Button {
            activePopover = (activePopover == index) ? nil : index
        } label: {
            pillVisual(
                index: index,
                label: HealthRhythmSentenceLogic.intervalLabel(
                    enabled: active,
                    minutes: light.standUpIntervalMinutes,
                    isEnglish: isEnglish
                ),
                active: active,
                monospaced: false,
                hovered: hoveredSlot == index || activePopover == index
            )
        }
        .buttonStyle(.plain)
        .onHover { over in
            hoveredSlot = over ? index : (hoveredSlot == index ? nil : hoveredSlot)
        }
        .popover(isPresented: popoverBinding(for: index), arrowEdge: .bottom) {
            habitPopover(
                scene: .standUp,
                options: EdgeLightPreferences.standUpIntervals,
                active: active,
                selectedMinutes: light.standUpIntervalMinutes
            ) { minutes in
                withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                    HealthRhythmSentenceLogic.applyStandUpInterval(minutes, to: light)
                }
                activePopover = nil
            }
        }
        .help(L("调整站起来伸展提醒频率与光环颜色"))
    }

    private func deepBreathPill(index: Int) -> some View {
        let active = light.enabled && light.deepBreathEnabled
        return Button {
            activePopover = (activePopover == index) ? nil : index
        } label: {
            pillVisual(
                index: index,
                label: HealthRhythmSentenceLogic.intervalLabel(
                    enabled: active,
                    minutes: light.deepBreathIntervalMinutes,
                    isEnglish: isEnglish
                ),
                active: active,
                monospaced: false,
                hovered: hoveredSlot == index || activePopover == index
            )
        }
        .buttonStyle(.plain)
        .onHover { over in
            hoveredSlot = over ? index : (hoveredSlot == index ? nil : hoveredSlot)
        }
        .popover(isPresented: popoverBinding(for: index), arrowEdge: .bottom) {
            habitPopover(
                scene: .deepBreath,
                options: EdgeLightPreferences.deepBreathIntervals,
                active: active,
                selectedMinutes: light.deepBreathIntervalMinutes
            ) { minutes in
                withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                    HealthRhythmSentenceLogic.applyDeepBreathInterval(minutes, to: light)
                }
                activePopover = nil
            }
        }
        .help(L("调整深呼吸提醒频率与光环颜色"))
    }

    private func edgeLightPill(index: Int) -> some View {
        Button {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                light.enabled.toggle()
            }
        } label: {
            pillVisual(
                index: index,
                label: HealthRhythmSentenceLogic.lightModeLabel(enabled: light.enabled, isEnglish: isEnglish),
                active: light.enabled,
                monospaced: false,
                hovered: hoveredSlot == index
            )
        }
        .buttonStyle(.plain)
        .onHover { over in
            hoveredSlot = over ? index : (hoveredSlot == index ? nil : hoveredSlot)
        }
        .help(L("点按切换是否联动屏幕边缘流光"))
    }

    // MARK: - Popover Option Pickers

    private func hourPopover(
        title: String,
        hours: [Int],
        selectedHour: Int,
        onSelect: @escaping (Int) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.muted)
                .padding(.horizontal, 6)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(60), spacing: 4), count: 3), spacing: 4) {
                ForEach(hours, id: \.self) { hour in
                    let isSelected = hour == selectedHour
                    Button {
                        onSelect(hour)
                    } label: {
                        Text(String(format: "%02d:00", hour))
                            .font(.system(size: 12, weight: isSelected ? .semibold : .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? Color.white : proseColor)
                            .frame(maxWidth: .infinity)
                            .frame(height: 26)
                            .background(
                                isSelected ? coral : (palette.isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.04)),
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(10)
    }

    private func habitPopover(
        scene: EdgeLightScene,
        options: [Int],
        active: Bool,
        selectedMinutes: Int,
        onSelect: @escaping (Int?) -> Void
    ) -> some View {
        let currentColor = light.color(for: scene)

        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(scene.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(proseColor)
                Spacer(minLength: 8)
                Text(currentColor.title)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.muted)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 3)

            // 6-color glow preset swatches inside the habit popover
            HStack(spacing: 6) {
                ForEach(EdgeLightColorPreset.allCases) { swatch in
                    let selected = currentColor == swatch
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
                                .frame(width: 15, height: 15)
                            if selected {
                                Circle()
                                    .strokeBorder(Color.white, lineWidth: 1.5)
                                    .frame(width: 15, height: 15)
                                Circle()
                                    .strokeBorder(swatchColor.opacity(0.9), lineWidth: 1.1)
                                    .frame(width: 19, height: 19)
                            }
                        }
                        .frame(width: 19, height: 19)
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(swatch.title)
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 5)

            Divider().padding(.bottom, 3)

            ForEach(options, id: \.self) { minutes in
                let isSelected = active && selectedMinutes == minutes
                Button {
                    onSelect(minutes)
                } label: {
                    HStack(spacing: 8) {
                        Text(LF("每 %d 分钟", minutes))
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? coral : proseColor)
                        Spacer(minLength: 14)
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(coral)
                        }
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 26)
                    .background(
                        isSelected ? coral.opacity(palette.isDark ? 0.18 : 0.1) : .clear,
                        in: RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Divider().padding(.vertical, 3)

            Button {
                onSelect(nil)
            } label: {
                HStack(spacing: 8) {
                    Text(L("暂不提醒"))
                        .font(.system(size: 12.5, weight: !active ? .semibold : .regular))
                        .foregroundStyle(!active ? coral : palette.muted)
                    Spacer(minLength: 14)
                    if !active {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(coral)
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(
                    !active ? coral.opacity(palette.isDark ? 0.18 : 0.1) : .clear,
                    in: RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .frame(minWidth: 162)
    }

    // MARK: - Shared Pill Chrome (① Badge + Soft Tinted Surface)

    private func pillVisual(
        index: Int,
        label: String,
        active: Bool,
        monospaced: Bool,
        hovered: Bool
    ) -> some View {
        let badgeBg: Color = active
            ? coral
            : (palette.isDark ? Color.white.opacity(0.24) : Color.black.opacity(0.22))
        let fill: Color = active
            ? coral.opacity(hovered ? (palette.isDark ? 0.24 : 0.16) : (palette.isDark ? 0.16 : 0.095))
            : (palette.isDark ? Color.white.opacity(hovered ? 0.13 : 0.08) : Color.black.opacity(hovered ? 0.08 : 0.045))
        let stroke: Color = active
            ? coral.opacity(hovered ? 0.42 : 0.18)
            : (palette.isDark ? Color.white.opacity(hovered ? 0.18 : 0.08) : Color.black.opacity(hovered ? 0.14 : 0.06))
        let textColor: Color = active
            ? coral
            : (palette.isDark ? Color.white.opacity(0.56) : Color.black.opacity(0.45))

        return HStack(spacing: 5.5) {
            Text("\(index)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .frame(width: 15.5, height: 15.5)
                .background(badgeBg, in: Circle())

            Text(label)
                .font(
                    monospaced
                        ? .system(size: 15, weight: .semibold, design: .monospaced)
                        : .system(size: 15.5, weight: .semibold)
                )
                .monospacedDigit()
                .foregroundStyle(textColor)
                .fixedSize()
        }
        .padding(.leading, 6)
        .padding(.trailing, 8.5)
        .frame(height: 27)
        .background(fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(stroke, lineWidth: 0.75)
        )
        .scaleEffect(hovered ? 1.02 : 1.0)
        .animation(.spring(response: 0.2, dampingFraction: 0.8), value: hovered)
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
