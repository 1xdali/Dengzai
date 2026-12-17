import SwiftUI

struct ClockThemeCatalog: View {
    @Binding var selection: Int
    let palette: ThemePalette
    private let tileShape = RoundedRectangle(cornerRadius: 11, style: .continuous)

    var body: some View {
        let count = clockThemes.count
        let rowCount = (count + 2) / 3
        VStack(spacing: 10) {
            ForEach(0..<rowCount, id: \.self) { row in
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { col in
                        let index = row * 3 + col
                        if index < count {
                            themeTile(index: index)
                        } else {
                            Color.clear.frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: 720)
    }

    private func themeTile(index: Int) -> some View {
        let theme = clockThemes[index]
        let selected = selection == index
        return Button {
            if !selected { selection = index }
        } label: {
            VStack(spacing: 6) {
                ClockThemeThumbnail(theme: theme)
                    .shadow(color: .black.opacity(0.08), radius: 3, y: 1.5)
                HStack(spacing: 4) {
                    Text(L(theme.name))
                        .font(.system(size: 12, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? palette.ink : palette.muted)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(Color(hex: 0x0A72F5))
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 2)
            }
            .padding(8)
            .background(
                SettingsMetrics.raised.opacity(selected ? 1 : 0.72),
                in: tileShape
            )
            .overlay(
                tileShape.strokeBorder(
                    selected ? Color(hex: 0x0A72F5).opacity(0.6) : Color.black.opacity(0.065),
                    lineWidth: selected ? 1.2 : 0.7
                )
            )
            .contentShape(tileShape)
        }
        .buttonStyle(ClockThemeTileButtonStyle())
        .accessibilityLabel(LF("时钟主题：%@", L(theme.name)))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct ClockThemeTileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.78 : 1)
    }
}

struct ClockThemeThumbnail: View {
    let theme: ClockTheme
    @Environment(\.displayScale) private var displayScale
    @ObservedObject private var languageStore = AppLanguageStore.shared
    private static let width = ClockInstrumentLayout.contentWidth + 2 * ClockInstrumentLayout.horizontalInset + ClockCabinet.outerWidth
    private static let height = ClockInstrumentLayout.screenSide + ClockInstrumentLayout.rowGap + ClockControlDeck.height
        + ClockInstrumentLayout.topInset + ClockInstrumentLayout.bottomInset + ClockCabinet.outerHeight

    @MainActor var body: some View {
        Group {
            if let image = Self.image(for: theme, scale: displayScale, language: languageStore.effective) {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .aspectRatio(Self.width / Self.height, contentMode: .fit)
            } else {
                GeometryReader { geometry in
                    Self.instrument(theme: theme)
                        .scaleEffect(geometry.size.width / Self.width)
                        .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                }
                .aspectRatio(Self.width / Self.height, contentMode: .fit)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @MainActor private static let images: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()

    @MainActor static func image(for theme: ClockTheme, scale: CGFloat, language: AppLanguage = AppLocalization.shared.current) -> CGImage? {
        let key = "\(theme.id)@\(scale)@\(language.rawValue)" as NSString
        if let image = images.object(forKey: key) { return image }
        let renderer = ImageRenderer(content: instrument(theme: theme))
        renderer.scale = scale
        guard let image = renderer.cgImage else { return nil }
        images.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    private static func instrument(theme: ClockTheme) -> some View {
        VStack(spacing: ClockInstrumentLayout.rowGap) {
            HStack(spacing: ClockInstrumentLayout.screenGap) {
                ClockWeatherThumbnailScreen()
                ClockTimeText(text: "12:30", style: theme.instrument, size: theme.instrument.timeSize)
                    .foregroundStyle(Color(hex: theme.instrument.screenInk))
                    .shadow(color: Color(hex: theme.instrument.screenHighlight).opacity(theme.instrument.glowOpacity), radius: theme.instrument.glowRadius)
                    .frame(width: ClockInstrumentLayout.mainWidth - 4, height: ClockInstrumentLayout.screenSide - 4)
                    .background(theme.mainScreenFill, in: RoundedRectangle(cornerRadius: theme.mainScreenRadius, style: .continuous))
                    .modifier(ClockRecessedScreen(radius: theme.mainScreenRadius))
            }
            ClockControlDeck()
        }
        .frame(width: ClockInstrumentLayout.contentWidth)
        .fixedSize()
        .modifier(ClockCabinet(scale: 1, showsBorder: true))
        .environment(\.clockInstrumentStyle, theme.instrument)
    }
}

private struct ClockWeatherThumbnailScreen: View {
    @Environment(\.clockInstrumentStyle) private var style
    private var ink: Color { Color(hex: style.flightInk) }

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: "sun.max.fill").font(.system(size: 16, weight: .medium))
            Text("22°").font(style.font(size: 12)).monospacedDigit()
            Text(L("晴")).font(style.font(size: 7.5)).lineLimit(1)
        }
        .padding(3)
        .frame(width: ClockInstrumentLayout.screenSide - 4, height: ClockInstrumentLayout.screenSide - 4)
        .foregroundStyle(ink)
        .background(LinearGradient(colors: style.colors(style.flightGlass), startPoint: .topLeading, endPoint: .bottomTrailing))
        .modifier(ClockScreenChrome(enabled: true, radius: 5))
    }
}
