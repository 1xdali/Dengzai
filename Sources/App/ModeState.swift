import SwiftUI

enum WindowMode { case clock, text }
@MainActor final class ModeState: ObservableObject {
    @Published var mode: WindowMode = .clock
    var preferencesHandler: ((PreferencesPage) -> Void)?
    func showText() { mode = .text }
    func showClock(_ store: NoteStore) {
        store.flush()
        mode = .clock
    }
    func openPreferences(_ page: PreferencesPage) { preferencesHandler?(page) }
}
