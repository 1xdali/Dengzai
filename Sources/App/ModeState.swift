import SwiftUI
enum WindowMode { case clock, text }
enum CreationSubmode: String, Equatable { case note, table }
@MainActor final class ModeState: ObservableObject {
    @Published var mode: WindowMode = .clock
    @Published var creationSubmode: CreationSubmode = .note
    var preferencesHandler: ((PreferencesPage) -> Void)?
    func showText() { mode = .text }
    func showCreation(_ submode: CreationSubmode = .note) {
        creationSubmode = submode
        mode = .text
    }
    func toggleCreationSubmode() {
        creationSubmode = creationSubmode == .note ? .table : .note
    }
    func showClock(_ store: NoteStore) { store.flush()
        mode = .clock }
    func openPreferences(_ page: PreferencesPage) { preferencesHandler?(page) } }
