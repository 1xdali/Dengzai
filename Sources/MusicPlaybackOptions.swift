import SwiftUI
import AppKit
import Combine

/// Keep menu state in AppKit, where tracking and item actions run synchronously.
struct MusicPlaylistButton: NSViewRepresentable {
    let music: AppleMusicStore
    var iconSize: CGFloat = 17
    func makeCoordinator() -> Coordinator { Coordinator(music: music) }
    func makeNSView(context: Context) -> NSButton {
        let button = MusicMenuButton()
        button.isBordered = false
        button.setButtonType(.momentaryChange)
        button.imagePosition = .imageOnly
        button.focusRingType = .none
        button.contentTintColor = .white.withAlphaComponent(0.85)
        button.setAccessibilityLabel("更换播放列表与播放模式")
        button.target = context.coordinator
        button.action = #selector(Coordinator.open(_:))
        return button
    }
    func updateNSView(_ button: NSButton, context: Context) {
        let icon = PhosphorIcon.image("playlist", size: iconSize)
        icon.isTemplate = true
        button.image = icon
    }
    static func dismantleNSView(_ view: NSButton, coordinator: Coordinator) { coordinator.stop() }
    @MainActor final class Coordinator: NSObject, NSMenuDelegate {
        let music: AppleMusicStore
        let menu = NSMenu()
        private var subscription: AnyCancellable?
        private var listSubscriptions = Set<AnyCancellable>()
        private var tracking = false
        private var options: [NSMenuItem] = []
        private var trackingTimer: Timer?
        init(music: AppleMusicStore) {
            self.music = music
            super.init()
            menu.autoenablesItems = false
            menu.delegate = self
            music.$playlists.sink { [weak self] _ in self?.scheduleRebuild() }.store(in:&listSubscriptions)
            music.$connected.sink { [weak self] _ in self?.scheduleRebuild() }.store(in:&listSubscriptions)
            music.$busy.sink { [weak self] _ in self?.scheduleRebuild() }.store(in:&listSubscriptions)
            music.$message.sink { [weak self] _ in self?.scheduleRebuild() }.store(in:&listSubscriptions)
            subscription = music.$snapshot.sink { [weak self] snapshot in
                MainActor.assumeIsolated { self?.updateChecks(snapshot) }
            }
        }
        private func scheduleRebuild() {
            // Published values arrive before storage changes. Refresh on the next
            // menu-tracking turn so the open menu reads the completed result.
            RunLoop.main.perform(inModes:[.common,.eventTracking]) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.tracking else { return }
                    self.rebuild()
                }
            }
        }
        @objc func open(_ sender: NSButton) {
            rebuild()
            menu.popUp(positioning: nil, at: NSPoint(x: sender.bounds.maxX - menu.size.width, y: -4), in: sender)
        }
        func menuWillOpen(_ menu: NSMenu) {
            tracking = true
            music.refreshPlaylists()
            music.refreshPlaybackOptions()
            trackingTimer?.invalidate()
            let timer = Timer(timeInterval:0.5,repeats:true) { [weak self] _ in
                MainActor.assumeIsolated { self?.music.refreshPlaybackOptions() }
            }
            trackingTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        func menuDidClose(_ menu: NSMenu) { tracking = false; trackingTimer?.invalidate(); trackingTimer = nil }
        func stop() {
            trackingTimer?.invalidate(); trackingTimer = nil
            tracking = false
            subscription?.cancel(); subscription = nil
            listSubscriptions.removeAll()
            menu.cancelTrackingWithoutAnimation(); menu.delegate = nil
        }
        func rebuild() {
            menu.removeAllItems(); options = []
            if music.busy && music.playlists.isEmpty {
                add("正在加载播放列表…",action:nil).isEnabled = false
            }
            if let message = music.message {
                add(message,action:nil).isEnabled = false
            }
            if !music.connected {
                if !music.busy { add("连接 Apple Music", action: #selector(connect)) }
                return
            }
            if music.playlists.isEmpty && !music.busy && music.message == nil {
                add("资料库中暂无播放列表", action: nil).isEnabled = false
            }
            for playlist in music.playlists {
                add(playlist.name, action: #selector(selectPlaylist(_:))).representedObject = playlist.id
            }
            menu.addItem(.separator())
            add("刷新列表", action: #selector(refresh))
            menu.addItem(.separator())
            for (index, title) in ["列表循环", "随机播放", "单曲循环"].enumerated() {
                let item = add(title, action: #selector(selectOption(_:)))
                item.tag = index; options.append(item)
            }
            updateChecks(music.snapshot)
        }
        @discardableResult private func add(_ title: String, action: Selector?) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self; menu.addItem(item); return item
        }
        func updateChecks(_ snapshot: MusicSnapshot) {
            guard options.count == 3 else { return }
            options[0].state = snapshot.repeatMode == "all" ? .on : .off
            options[1].state = snapshot.shuffle == true ? .on : .off
            options[2].state = snapshot.repeatMode == "one" ? .on : .off
        }
        @objc func selectOption(_ item: NSMenuItem) {
            // Close tracking immediately; no SwiftUI menu diff or automation result is needed.
            menu.cancelTrackingWithoutAnimation()
            switch item.tag {
            case 0: music.perform(.repeatMode(music.snapshot.repeatMode == "all" ? .off : .all))
            case 1: music.perform(.shuffle(music.snapshot.shuffle != true))
            default: music.perform(.repeatMode(music.snapshot.repeatMode == "one" ? .off : .one))
            }
        }
        @objc private func selectPlaylist(_ item: NSMenuItem) {
            menu.cancelTrackingWithoutAnimation()
            if let id = item.representedObject as? String { music.perform(.playlist(id)) }
        }
        @objc private func refresh() { music.refreshPlaylists() }
        @objc private func connect() { music.connect() }
    }
}
private final class MusicMenuButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
