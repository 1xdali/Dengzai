import AppKit
import SwiftUI
@main struct MusicMenuProbe {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let music = AppleMusicStore(executor: SlowOptions(), openMusic: {})
        music.connect()
        for _ in 0..<100 {
            if music.connected && !music.busy { break }
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        precondition(music.connected && !music.busy)
        let coordinator = MusicPlaylistButton.Coordinator(music: music)
        coordinator.rebuild()
        let index = coordinator.menu.items.firstIndex { $0.title == "列表循环" }!
        let window = NSWindow(contentRect: NSRect(x:200,y:200,width:80,height:40),styleMask:[.borderless],backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        let button = NSButton(frame:NSRect(x:0,y:0,width:30,height:30))
        window.contentView = button; window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        var actionMilliseconds = 0.0
        let timer = Timer(timeInterval:0.2,repeats:false) { _ in
            MainActor.assumeIsolated {
                let single = coordinator.menu.items.first { $0.title == "单曲循环" }!
                precondition(single.state == .on, "Open menu must refresh external Music state while tracking")
                let start = ProcessInfo.processInfo.systemUptime
                coordinator.menu.performActionForItem(at:index)
                actionMilliseconds = (ProcessInfo.processInfo.systemUptime-start)*1000
                precondition(music.snapshot.repeatMode == "all")
                precondition(coordinator.menu.items[index].state == .on)
            }
        }
        RunLoop.main.add(timer,forMode:.common)
        let start = ProcessInfo.processInfo.systemUptime
        coordinator.menu.popUp(positioning:nil,at:NSPoint(x:0,y:0),in:button)
        let elapsed = ProcessInfo.processInfo.systemUptime-start
        precondition(actionMilliseconds < 50)
        precondition(elapsed < 1, "Menu must close before the 2-second automation finishes")
        window.orderOut(nil)
        print(String(format:"PASS: external state syncs while tracking; native menu closes in %.0fms, action/check update %.2fms despite 2s automation",elapsed*1000,actionMilliseconds))
    }
}
private actor SlowOptions: MusicExecuting {
    func execute(_ command:MusicCommand) async throws -> Data {
        switch command {
        case .playlists: return Data("[]".utf8)
        case .options: return try JSONEncoder().encode(MusicSnapshot(shuffle:true,repeatMode:"one"))
        case .status: return try JSONEncoder().encode(MusicSnapshot(running:true,shuffle:false,repeatMode:"off"))
        case .repeatMode(let mode):
            try await Task.sleep(nanoseconds:2_000_000_000)
            return try JSONEncoder().encode(MusicSnapshot(shuffle:false,repeatMode:mode.rawValue))
        default: return Data("{}".utf8)
        }
    }
}
