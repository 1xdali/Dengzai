import SwiftUI

enum WindowMode { case clock, text }
enum SettingsTab: String, CaseIterable {
    case text = "创作", clock = "时钟", companion = "陪伴"
    func palette(text: ThemePalette, clock: ClockTheme) -> ThemePalette {
        self != .text ? .glint(clock) : text
    }
}

@MainActor final class ModeState: ObservableObject {
    let tabIndicator = SettingsTabIndicator()
    @Published var mode: WindowMode = .clock
    @Published var settingsTab: SettingsTab = .text
    var settingsHandler:((SettingsTab)->Void)?
    var beforeSurfaceChange: (() -> Void)?
    func showText(_ store: NoteStore) {
        if mode != .text || store.showSettings { beforeSurfaceChange?() }
        store.showSettings = false
        mode = .text
    }
    func showClock(_ store: NoteStore) {
        if mode != .clock || store.showSettings { beforeSurfaceChange?() }
        store.flush()
        store.showSettings = false
        mode = .clock
    }
    func openSettings(_ store: NoteStore, tab: SettingsTab) {
        if let settingsHandler { settingsHandler(tab); return }
        if !store.showSettings || settingsTab != tab { beforeSurfaceChange?() }
        tabIndicator.snap(to: tab)
        settingsTab = tab
        mode = .text
        store.showSettings = true
    }
    func closeSettings(_ store: NoteStore) {
        guard store.showSettings else { return }
        beforeSurfaceChange?()
        tabIndicator.snap(to: settingsTab)
        store.showSettings = false
        mode = settingsTab == .text ? .text : .clock
    }
}
