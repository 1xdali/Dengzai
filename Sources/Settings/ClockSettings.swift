import SwiftUI

struct ClockSettingsView: View {
    @ObservedObject var model: ClockModel
    var market: MarketStore? = nil
    var weather: WeatherStore? = nil
    let palette: ThemePalette
    var openAIUsage: () -> Void = {}
    @ObservedObject private var languageStore = AppLanguageStore.shared

    private var currentIndex: Int {
        clockThemes.indices.contains(model.themeIndex) ? model.themeIndex : 0
    }

    private var prevIndex: Int {
        (currentIndex - 1 + clockThemes.count) % clockThemes.count
    }

    private var nextIndex: Int {
        (currentIndex + 1) % clockThemes.count
    }

    private var currentTheme: ClockTheme {
        clockThemes[currentIndex]
    }

    var body: some View {
        let _ = languageStore.effective
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                horologicalShowroom
                bentoControlDeck
                topTickerCard
            }
            .padding(.horizontal, SettingsMetrics.pageInset)
            .padding(.top, Spacing.xs)
            .padding(.bottom, SettingsMetrics.pageInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(SettingsMetrics.body)
        .tint(palette.accent)
        .toggleStyle(.switch)
        .controlSize(.regular)
    }

    // MARK: - Ambient Horological Showroom Carousel + Watch-Tuner Dial Ruler

    private var horologicalShowroom: some View {
        let cardShape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let theme = currentTheme
        let prevTheme = clockThemes[prevIndex]
        let nextTheme = clockThemes[nextIndex]
        let ambient = Color(hex: theme.glow)

        return ZStack {
            // Deep obsidian showroom backdrop with subtle theme-matched ambient backlight
            cardShape.fill(
                LinearGradient(
                    colors: [Color(hex: 0x15161A), Color(hex: 0x0C0D10)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            RadialGradient(
                colors: [ambient.opacity(0.22), ambient.opacity(0.06), .clear],
                center: UnitPoint(x: 0.5, y: 0.42),
                startRadius: 10,
                endRadius: 210
            )
            .clipShape(cardShape)
            .allowsHitTesting(false)
            .animation(.easeOut(duration: 0.28), value: currentIndex)

            VStack(spacing: 14) {
                // Horizontal Cover-Flow Showcase: peeking prev / hero center / peeking next
                ZStack {
                    // Peeking previous clock on left edge
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                            model.themeIndex = prevIndex
                        }
                    } label: {
                        ClockThemeThumbnail(theme: prevTheme)
                            .frame(width: 175)
                            .opacity(0.32)
                            .scaleEffect(0.86)
                            .offset(x: -222)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    // Peeking next clock on right edge
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                            model.themeIndex = nextIndex
                        }
                    } label: {
                        ClockThemeThumbnail(theme: nextTheme)
                            .frame(width: 175)
                            .opacity(0.32)
                            .scaleEffect(0.86)
                            .offset(x: 222)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    // Hero active clock centered
                    ClockThemeThumbnail(theme: theme)
                        .frame(width: 248)
                        .shadow(color: Color.black.opacity(0.55), radius: 14, y: 8)
                        .id(theme.id)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 126)
                .clipped()

                // Watch-Tuner / Radio Dial Selector (no swatch chips!)
                VStack(spacing: 8) {
                    HStack(alignment: .center, spacing: 0) {
                        Button {
                            withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                model.themeIndex = prevIndex
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 9, weight: .semibold))
                                Text(L(prevTheme.name))
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                            .foregroundStyle(Color.white.opacity(0.36))
                            .frame(minWidth: 76, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Spacer(minLength: 8)

                        HStack(spacing: 7) {
                            Circle()
                                .fill(ambient)
                                .frame(width: 6, height: 6)
                            Text(L(theme.name))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.95))
                                .contentTransition(.numericText())
                            Text(String(format: "%02d", currentIndex + 1))
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.38))
                        }

                        Spacer(minLength: 8)

                        Button {
                            withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                model.themeIndex = nextIndex
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(L(nextTheme.name))
                                    .font(.system(size: 11.5, weight: .medium))
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9, weight: .semibold))
                            }
                            .foregroundStyle(Color.white.opacity(0.36))
                            .frame(minWidth: 76, alignment: .trailing)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 18)

                    // Interactive 9-Tick Horological Ruler
                    HStack(spacing: 0) {
                        ForEach(clockThemes.indices, id: \.self) { index in
                            let selected = index == currentIndex
                            let tickTheme = clockThemes[index]
                            Button {
                                withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                    model.themeIndex = index
                                }
                            } label: {
                                VStack(spacing: 0) {
                                    Capsule(style: .continuous)
                                        .fill(
                                            selected
                                                ? Color(hex: tickTheme.glow)
                                                : Color.white.opacity(0.20)
                                        )
                                        .frame(width: selected ? 3 : 1.5, height: selected ? 16 : 8)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 22)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(LF("时钟主题：%@", L(tickTheme.name)))
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 26)
                }
            }
            .padding(.top, 18)
            .padding(.bottom, 12)
        }
        .overlay(
            cardShape.strokeBorder(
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

    // MARK: - 2-Column Architectural Bento Control Deck

    private var bentoControlDeck: some View {
        let tileShape = RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)

        return HStack(alignment: .top, spacing: Spacing.sm) {
            // Left Bento Tile: Live 12H/24H Typographic Flip + Theme Lever
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        model.use24Hour.toggle()
                    }
                } label: {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        HStack {
                            Text(L("24 小时制"))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(SettingsMetrics.muted)
                            Spacer(minLength: 4)
                            Text(model.use24Hour ? "24H" : "12H")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(model.use24Hour ? SettingsMetrics.accent : SettingsMetrics.muted)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    (model.use24Hour ? SettingsMetrics.accent.opacity(0.14) : SettingsMetrics.raised),
                                    in: Capsule()
                                )
                        }

                        Text(model.use24Hour ? "18:05" : "6:05 PM")
                            .font(.system(size: 24, weight: .bold, design: .monospaced).monospacedDigit())
                            .foregroundStyle(SettingsMetrics.ink)
                            .contentTransition(.numericText())
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                Rectangle()
                    .fill(SettingsMetrics.divider)
                    .frame(height: 0.5)

                HStack {
                    Text(L("显示换肤摇杆"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(SettingsMetrics.ink)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Toggle(L("显示换肤摇杆"), isOn: $model.showsThemeLever)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(SettingsMetrics.card, in: tileShape)
            .overlay(tileShape.strokeBorder(SettingsMetrics.border, lineWidth: 0.5))
            .shadow(color: .black.opacity(palette.isDark ? 0 : 0.03), radius: 2, y: 1)

            // Right Bento Tile: Left Side Screen (Weather & Hydration)
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack {
                    Text(L("左侧小屏"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SettingsMetrics.ink)
                    Spacer(minLength: Spacing.xs)
                    Toggle(L("显示左侧小屏"), isOn: $model.showsFlightDisplay)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }

                Rectangle()
                    .fill(SettingsMetrics.divider)
                    .frame(height: 0.5)

                ClockWeatherBentoDetail(store: weather ?? .shared)
                    .disabled(!model.showsFlightDisplay)
                    .opacity(model.showsFlightDisplay ? 1 : 0.42)
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(SettingsMetrics.card, in: tileShape)
            .overlay(tileShape.strokeBorder(SettingsMetrics.border, lineWidth: 0.5))
            .shadow(color: .black.opacity(palette.isDark ? 0 : 0.03), radius: 2, y: 1)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Inline-Header Top Ticker Card

    private var topTickerCard: some View {
        let cardShape = RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(L("顶部轮播条"))
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(SettingsMetrics.ink)
                Spacer(minLength: 8)
                SettingsSegmentedControl(
                    options: ClockTopTickerMode.allCases,
                    selection: $model.topTickerMode,
                    title: \.title
                )
            }
            .padding(.vertical, 10)

            Rectangle()
                .fill(SettingsMetrics.divider)
                .frame(height: 0.5)

            SettingsDividedStack {
                if model.topTickerMode == .aiUsage {
                    ClockAIUsagePicker(openAIUsage: openAIUsage)
                } else if let market {
                    ClockContractSettings(store: market)
                }
            }
        }
        .padding(.horizontal, SettingsMetrics.cardInset)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SettingsMetrics.card, in: cardShape)
        .overlay(cardShape.strokeBorder(SettingsMetrics.border, lineWidth: 0.5))
        .shadow(color: .black.opacity(palette.isDark ? 0 : 0.03), radius: 2, y: 1)
    }
}

private struct ClockAIUsagePicker: View {
    let openAIUsage: () -> Void
    @ObservedObject private var store = AIUsageStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("轮播的 AI 账号"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SettingsMetrics.ink)
                Text(L("选择要在桌面时钟顶部轮播展示的账号"))
                    .font(SettingsMetrics.caption)
                    .foregroundStyle(SettingsMetrics.muted)
            }

            HStack(spacing: 8) {
                ForEach(AIUsageProvider.allCases) { provider in
                    let included = store.enabledProviders.contains(provider)
                    let locked = included && store.enabledProviders.count <= 1
                    Button {
                        store.toggleProvider(provider)
                    } label: {
                        HStack(spacing: 6) {
                            AIProviderBadge(provider: provider, size: 16, onLightSurface: true)
                            Text(provider.name)
                                .font(.system(size: 12, weight: included ? .semibold : .medium))
                                .foregroundStyle(included ? SettingsMetrics.ink : SettingsMetrics.muted)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .padding(.horizontal, 11)
                        .frame(height: 28)
                        .background(
                            included ? Color.white : Color.black.opacity(0.04),
                            in: Capsule(style: .continuous)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    included ? Color(hex: provider.lightSurfaceHex).opacity(0.55) : Color.black.opacity(0.06),
                                    lineWidth: included ? 1.0 : 0.6
                                )
                        )
                        .shadow(color: included ? .black.opacity(0.06) : .clear, radius: 2, y: 1)
                    }
                    .buttonStyle(.plain)
                    .disabled(locked)
                    .opacity(included ? 1 : 0.68)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.vertical, 2)

        SettingsRow(
            title: "账号与用量管理",
            detail: "登录 Codex、Claude、Antigravity 或 Grok 账号并查看明细"
        ) {
            Button(L("管理 AI 账号…"), action: openAIUsage)
                .buttonStyle(SettingsActionStyle())
        }
    }
}
