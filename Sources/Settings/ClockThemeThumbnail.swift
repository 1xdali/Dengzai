import SwiftUI

struct ClockThemeCatalog: View {
    @Binding var selection: Int
    let palette: ThemePalette
    private let tileShape = RoundedRectangle(cornerRadius: 10, style: .continuous)

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10), count: 3), spacing: 10) {
            ForEach(clockThemes.indices, id: \.self) { index in
                let theme = clockThemes[index]
                let selected = selection == index
                Button {
                    if !selected { selection = index }
                } label: {
                    VStack(spacing: 3) {
                        ClockThemeThumbnail(theme: theme)
                        HStack(spacing: 4) {
                            Text(L(theme.name)).font(SettingsMetrics.caption.weight(selected ? .semibold : .regular))
                                .foregroundStyle(selected ? palette.ink : palette.muted)
                            Spacer(minLength: 0)
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.accent)
                                .opacity(selected ? 1 : 0).accessibilityHidden(true)
                        }.padding(.horizontal, 3)
                    }
                    .padding(7)
                    .background(selected ? palette.accent.opacity(0.08) : palette.ink.opacity(0.035), in: tileShape)
                    .overlay(tileShape.strokeBorder(selected ? palette.accent.opacity(0.8) : palette.ink.opacity(0.08), lineWidth: 1))
                    .contentShape(tileShape)
                }
                .buttonStyle(ClockThemeTileButtonStyle())
                .accessibilityLabel(LF("时钟主题：%@", L(theme.name)))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.frame(maxWidth: 720)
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
                Image(decorative: image, scale: displayScale).resizable()
                    .aspectRatio(Self.width / Self.height, contentMode: .fit)
            } else {
                GeometryReader { geometry in
                    Self.instrument(theme: theme)
                        .scaleEffect(geometry.size.width / Self.width)
                        .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                }.aspectRatio(Self.width / Self.height, contentMode: .fit)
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
                ClockFlightDisplay(scale: 1, status: L("巡航中"), readout: "18:24", route: L("上海 → 东京"), staticArtwork: true)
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
