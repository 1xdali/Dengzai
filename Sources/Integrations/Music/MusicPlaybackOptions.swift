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
        button.setAccessibilityLabel(L("更换播放列表与播放模式"))
        button.target = context.coordinator
        button.action = #selector(Coordinator.open(_:))
        return button
    }
    func updateNSView(_ button: NSButton, context: Context) {
        let icon = PhosphorIcon.image("playlist", size: iconSize)
        icon.isTemplate = true
        button.image = icon
        button.setAccessibilityLabel(L("更换播放列表与播放模式"))
    }
    static func dismantleNSView(_ view: NSButton, coordinator: Coordinator) { coordinator.stop() }
    @MainActor final class Coordinator:NSObject {
        let music:AppleMusicStore
        private let popover = NSPopover()
        init(music:AppleMusicStore) {
            self.music = music
            super.init()
            popover.behavior = .transient
            popover.animates = false
            let controller = NSHostingController(rootView:MusicPlaylistPopover(music:music,dismiss:{ [weak self] in self?.popover.performClose(nil) }))
            controller.sizingOptions = [.preferredContentSize]
            popover.contentViewController = controller
        }
        @objc func open(_ sender:NSButton) {
            if popover.isShown { popover.performClose(nil); return }
            if !music.connected { music.connect() }
            popover.show(relativeTo:sender.bounds,of:sender,preferredEdge:.minY)
        }
        func stop() { popover.performClose(nil) }
    }
}
private struct MusicPlaylistPopover:View {
    @ObservedObject var music:AppleMusicStore
    let dismiss:()->Void
    private var listHeight:CGFloat { min(240,max(36,CGFloat(music.playlists.count)*32-2)) }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(L("播放列表")).font(.system(size:12,weight:.semibold))
                Spacer()
                if music.busy { ProgressView().controlSize(.small) }
                Button { music.refreshPlaylists() } label: { Image(systemName:"arrow.clockwise") }
                    .buttonStyle(.plain).disabled(music.busy).accessibilityLabel(L("刷新播放列表"))
            }
            if let message = music.message {
                Text(message).font(.system(size:10)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if !music.connected && !music.busy {
                Button(L("连接 Apple Music")) { music.connect() }
            }
            ScrollView {
                LazyVStack(alignment:.leading,spacing:2) {
                    if music.playlists.isEmpty {
                        Text(music.busy ? L("正在加载播放列表…") : L("资料库中暂无播放列表"))
                            .font(.system(size:11)).foregroundStyle(.secondary).padding(.vertical,10)
                    }
                    ForEach(music.playlists) { playlist in
                        Button {
                            music.perform(.playlist(playlist.id)); dismiss()
                        } label: {
                            HStack { Image(systemName:"music.note.list"); Text(playlist.name).lineLimit(1); Spacer(minLength:0) }
                                .font(.system(size:12)).padding(.horizontal,6).frame(maxWidth:.infinity,alignment:.leading).frame(height:30).contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(music.busy)
                    }
                }
            }.frame(height:listHeight)
            Divider()
            HStack(spacing:8) {
                option(L("列表循环"),on:music.snapshot.repeatMode == "all",command:.repeatMode(music.snapshot.repeatMode == "all" ? .off : .all))
                option(L("随机"),on:music.snapshot.shuffle == true,command:.shuffle(music.snapshot.shuffle != true))
                option(L("单曲"),on:music.snapshot.repeatMode == "one",command:.repeatMode(music.snapshot.repeatMode == "one" ? .off : .one))
            }.disabled(!music.connected)
        }.padding(12).frame(width:240).fixedSize(horizontal:false,vertical:true).preferredColorScheme(.dark)
    }
    private func option(_ title:String,on:Bool,command:MusicCommand)->some View {
        Button { music.perform(command) } label: {
            Text(title).font(.system(size:10)).padding(5).background(on ? Color.accentColor.opacity(0.3) : Color.white.opacity(0.06),in:RoundedRectangle(cornerRadius:4))
        }.buttonStyle(.plain).accessibilityValue(on ? L("已开启") : L("已关闭"))
    }
}

private final class MusicMenuButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
