import AppKit
import SwiftUI
import Carbon
import Combine

struct AppShortcut:Codable,Equatable {
    let key:UInt32
    let modifiers:UInt32
    let character:String
    var label:String {
        (modifiers & UInt32(controlKey) != 0 ? "⌃" : "") +
        (modifiers & UInt32(optionKey) != 0 ? "⌥" : "") +
        (modifiers & UInt32(shiftKey) != 0 ? "⇧" : "") +
        (modifiers & UInt32(cmdKey) != 0 ? "⌘" : "") + keyName
    }
    /// Keys whose character is invisible or unclear get the names macOS menus use.
    private var keyName:String {
        switch key {
        case 49:return "Space"
        case 36,76:return "↩"
        case 48:return "⇥"
        case 51:return "⌫"
        case 117:return "⌦"
        case 123:return "←"
        case 124:return "→"
        case 125:return "↓"
        case 126:return "↑"
        default:return character.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? "Key \(key)" : character
        }
    }
    static func from(_ event:NSEvent)->AppShortcut? {
        let flags=event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard !flags.intersection([.command,.control,.option]).isEmpty,
              let character=event.charactersIgnoringModifiers, !character.isEmpty,
              event.keyCode != 53 else { return nil }
        let mods:UInt32 = (flags.contains(.command) ? UInt32(cmdKey) : 0) |
            (flags.contains(.control) ? UInt32(controlKey) : 0) |
            (flags.contains(.option) ? UInt32(optionKey) : 0) |
            (flags.contains(.shift) ? UInt32(shiftKey) : 0)
        return AppShortcut(key:UInt32(event.keyCode),modifiers:mods,character:character.uppercased())
    }
}
@MainActor final class AppShortcutStore:ObservableObject {
    static let shared=AppShortcutStore()
    static let dispatch=AppShortcutStore(key:"Dengzai.DispatchShortcut.v1")
    nonisolated static let key="Dengzai.CreationShortcut.v1"
    @Published private(set) var shortcut:AppShortcut?
    @Published var recording=false
    @Published var message:String?
    private let defaults:UserDefaults
    private let key:String
    init(key:String=AppShortcutStore.key,defaults:UserDefaults = .standard) {
        self.defaults=defaults;self.key=key
        if let data=defaults.data(forKey:key),let value=try? JSONDecoder().decode(AppShortcut.self,from:data),value.key<128,
           value.modifiers & UInt32(cmdKey | controlKey | optionKey) != 0 { shortcut=value }
    }
    func set(_ value:AppShortcut?) {
        recording=false; message=nil
        if let value,let data=try? JSONEncoder().encode(value) { defaults.set(data,forKey:key) }
        else { defaults.removeObject(forKey:key) }
        shortcut=value
    }
}
struct AppShortcutControl:View {
    let palette:ThemePalette
    @ObservedObject var store:AppShortcutStore = .shared
    var title="创作快捷键"
    var detail="在任意 App 中按下即可打开创作"
    @State private var monitor:Any?
    var body:some View {
        VStack(alignment:.leading,spacing:5) {
            HStack(spacing:8) {
                VStack(alignment:.leading,spacing:3) {
                    Text(title).font(SettingsMetrics.body)
                    if !detail.isEmpty { Text(detail).font(SettingsMetrics.caption).foregroundStyle(palette.muted) }
                }
                Spacer(minLength:0)
                Button(store.recording ? "请按组合键…" : store.shortcut?.label ?? "未设置") { begin() }
                    .buttonStyle(.plain).font(.system(size:13,weight:.medium)).foregroundStyle(palette.accent)
                    .padding(.horizontal,10).frame(minHeight:28).background(Color.white,in:RoundedRectangle(cornerRadius:7)).overlay(RoundedRectangle(cornerRadius:7).stroke(palette.ink.opacity(0.12),lineWidth:0.5))
                if store.shortcut != nil || store.recording {
                    Button { stop();store.set(nil) } label:{Image(systemName:"xmark.circle").font(.system(size:12))}.buttonStyle(.plain).accessibilityLabel("清除"+title)
                }
            }.frame(minHeight:SettingsMetrics.rowHeight)
            if let message=store.message { Text(message).font(.system(size:12)).foregroundStyle(palette.muted).fixedSize(horizontal:false,vertical:true) }
        }
        .onDisappear { stop() }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didResignActiveNotification)) { _ in stop() }
    }
    private func begin() {
        stop();store.recording=true;store.message="按住 ⌘、⌃ 或 ⌥ 录入组合键；Esc 取消。"
        monitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown) { event in
            let consumed=MainActor.assumeIsolated {
                guard store.recording else { return false }
                if event.keyCode == 53 { stop();return true }
                guard !event.isARepeat else { return true }
                guard let shortcut=AppShortcut.from(event) else { store.message="请同时按住 ⌘、⌃ 或 ⌥。";return true }
                let other=store === AppShortcutStore.shared ? AppShortcutStore.dispatch : AppShortcutStore.shared
                guard other.shortcut != shortcut else { store.message="这个组合键已用于另一项功能，请换一个。";return true }
                stop();store.set(shortcut);return true
            }
            return consumed ? nil : event
        }
    }
    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor);self.monitor=nil }
        store.recording=false;store.message=nil
    }
}
