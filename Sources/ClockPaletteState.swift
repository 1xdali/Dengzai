import Combine

/// Text surfaces need the clock palette, never its per-second timer updates.
final class ClockPaletteState: ObservableObject {
    @Published private(set) var themeIndex: Int
    private var subscription: AnyCancellable?
    var theme: ClockTheme { clockThemes[themeIndex] }

    init(model: ClockModel) {
        themeIndex = min(max(0, model.themeIndex), clockThemes.count - 1)
        subscription = model.$themeIndex
            .map { min(max(0, $0), clockThemes.count - 1) }
            .removeDuplicates().dropFirst()
            .sink { [weak self] in self?.themeIndex = $0 }
    }
}
