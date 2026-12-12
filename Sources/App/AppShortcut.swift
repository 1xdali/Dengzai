import AppKit
import SwiftUI
import Carbon
import Combine

struct AppShortcut: Codable, Equatable {
    private static let supportedModifiers: [(NSEvent.ModifierFlags, UInt32)] = [
        (.command, UInt32(cmdKey)),
        (.control, UInt32(controlKey)),
        (.option, UInt32(optionKey)),
        (.shift, UInt32(shiftKey))
    ]
    private static let modifierMask = supportedModifiers.reduce(UInt32(0)) { $0 | $1.1 }
    let key: UInt32
    let modifiers: UInt32
    let character: String
    var isValid: Bool { key < 128 && key != 53 && modifiers != 0 && modifiers & Self.modifierMask == modifiers }
    func usesSameKeys(as other: AppShortcut?) -> Bool {
        guard let other else { return false }
        return key == other.key && modifiers == other.modifiers
    }
    var label: String {
        (modifiers & UInt32(controlKey) != 0 ? "⌃" : "") +
        (modifiers & UInt32(optionKey) != 0 ? "⌥" : "") +
        (modifiers & UInt32(shiftKey) != 0 ? "⇧" : "") +
        (modifiers & UInt32(cmdKey) != 0 ? "⌘" : "") + keyName
    }
    private var keyName: String {
        switch key {
        case 49: return "Space"
        case 36, 76: return "↩"
        case 48: return "⇥"
        case 51: return "⌫"
        case 117: return "⌦"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        default: return character.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Key \(key)" : character
        }
    }
    static func from(_ event: NSEvent) -> AppShortcut? {
        guard let character = event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers, !character.isEmpty else { return nil }
        let modifiers = supportedModifiers.reduce(UInt32(0)) { mask, modifier in
            event.modifierFlags.contains(modifier.0) ? mask | modifier.1 : mask
        }
        let shortcut = AppShortcut(key: UInt32(event.keyCode), modifiers: modifiers, character: character.uppercased())
        return shortcut.isValid ? shortcut : nil
    }
}

@MainActor final class AppShortcutStore: ObservableObject {
    static let creation = AppShortcutStore(key: "Dengzai.CreationShortcut.v1")
    static let notionForm = AppShortcutStore(key: "Dengzai.NotionFormShortcut.v1")
    static let cardToaster = AppShortcutStore(key: "Dengzai.CardToasterShortcut.v1")
    static var all: [AppShortcutStore] { [.creation, .notionForm, .cardToaster] }
    @Published private(set) var shortcut: AppShortcut?
    @Published var recording = false
    @Published var message: String?
    private let defaults: UserDefaults
    private let key: String
    init(key: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.key = key
        if let data = defaults.data(forKey: key), let value = try? JSONDecoder().decode(AppShortcut.self, from: data), value.isValid {
            shortcut = value
        }
    }
    func set(_ value: AppShortcut?) {
        recording = false
        message = nil
        if let value, let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
        shortcut = value
    }
}

struct AppShortcutControl: View {
    let palette: ThemePalette
    @ObservedObject var store: AppShortcutStore
    var title: String
    var detail: String
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L(title)).font(SettingsMetrics.body)
                    if !detail.isEmpty {
                        Text(L(detail)).font(SettingsMetrics.caption).foregroundStyle(palette.muted)
                    }
                }
                Spacer(minLength: 0)
                Button(store.recording ? L("请按组合键…") : store.shortcut?.label ?? L("未设置")) { begin() }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SettingsMetrics.link)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 28)
                    .background(SettingsMetrics.raised, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(palette.ink.opacity(0.12), lineWidth: 0.5))
                if store.shortcut != nil || store.recording {
                    Button { stop(); store.set(nil) } label: {
                        Image(systemName: "xmark.circle").font(.system(size: 12))
                    }.buttonStyle(.plain).accessibilityLabel(LF("清除%@", L(title)))
                }
            }.frame(minHeight: SettingsMetrics.rowHeight)
            if let message = store.message {
                Text(message).font(.system(size: 12)).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onDisappear { stop() }
        .onChange(of: store.recording) { recording in if !recording { removeMonitor() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in stop() }
    }

    private func begin() {
        for other in AppShortcutStore.all where other !== store && other.recording {
            other.recording = false
            other.message = nil
        }
        stop()
        store.recording = true
        store.message = L("按住 ⌘、⌃、⌥ 或 ⇧，再按一个键。按 Esc 取消。")
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let consumed = MainActor.assumeIsolated {
                guard store.recording else { return false }
                if event.keyCode == 53 { stop(); return true }
                guard !event.isARepeat else { return true }
                guard let shortcut = AppShortcut.from(event) else {
                    store.message = L("请同时按住 ⌘、⌃、⌥ 或 ⇧。")
                    return true
                }
                guard !AppShortcutStore.all.contains(where: { $0 !== store && shortcut.usesSameKeys(as: $0.shortcut) }) else {
                    store.message = L("这个组合键已用于另一项功能，请换一个。")
                    return true
                }
                removeMonitor()
                store.set(shortcut)
                return true
            }
            return consumed ? nil : event
        }
    }

    private func removeMonitor() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
    }

    private func stop() {
        removeMonitor()
        if store.recording {
            store.recording = false
            store.message = nil
        }
    }
}
