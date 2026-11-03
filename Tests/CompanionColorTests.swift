import AppKit

@MainActor
func testCompanionColorModes() {
    let suite = "test.companion-colors.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let theme = ThemeStore(defaults: defaults)
    precondition(theme.companionColorMode == .contrast)
    theme.setCompanionColorMode(.theme)
    for preset in ThemePresets.all {
        theme.applyPreset(preset)
        precondition(theme.companionColorMode == .theme)
        for dark in [false, true] {
            let palette = preset.palette(dark: dark)
            let colors = CompanionColors(palette: palette, mode: .theme)
            precondition(ThemePalette.contrast(colors.body, palette.nsPaper) >= 3.2)
            precondition(ThemePalette.contrast(colors.body, colors.eyes) >= 4.5)
            let expected = ThemePalette.contrast(palette.nsAccent, palette.nsPaper) >= 3.2
                ? palette.nsAccent : palette.nsInk
            precondition(colors.body == expected)
        }
    }
    precondition(ThemeStore(defaults: defaults).companionColorMode == .theme)
    theme.setCompanionColorMode(.contrast)
    precondition(ThemeStore(defaults: defaults).companionColorMode == .contrast)
}
