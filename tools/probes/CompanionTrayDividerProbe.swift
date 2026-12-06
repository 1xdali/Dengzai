import AppKit
import SwiftUI

/// Renders the expanded companion row with the music controls on the left and icons on the right,
/// then measures the visible gaps around the tray divider from pixels.
@main struct CompanionTrayDividerProbe {
    @MainActor static func main() throws {
        setvbuf(stdout, nil, _IONBF, 0)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let domain = "dengzai.tray-divider-probe.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let preferences = NotchPreferences(defaults: defaults)
        // The pixel scan expects the classic tray's solid black background.
        preferences.appearanceStyle = .classic
        preferences.setLayout(CompanionLayout(left: [.market], right: [.time], trayLeft: [.nowPlaying, .musicControls],
                                              trayRight: [.sound, .notionForm, .cardToaster, .clock, .write, .settings]))
        let music = AppleMusicStore(executor: ProbeMusicExecutor(), openMusic: {}, defaults: defaults)
        let model = ClockModel(defaults: defaults)
        let window = NSWindow(contentRect: NSRect(x: 80, y: 200, width: 460, height: 32), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.orderOut(nil) }
        func settle(_ seconds: TimeInterval = 0.3) {
            RunLoop.main.run(until: Date().addingTimeInterval(seconds))
            window.contentView?.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
        }
        music.connect()
        for _ in 0..<80 where !music.connected { settle(0.025) }
        precondition(music.connected, "Fake Apple Music did not connect")

        let output = URL(fileURLWithPath: ".build/previews/companion-tray", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        struct Gaps { var left: CGFloat; var right: CGFloat; var divider: CGFloat; var lastInk: CGFloat }
        func measure(width: CGFloat, fraction: CGFloat?, name: String) -> Gaps {
            if let fraction { preferences.setTrayDividerFraction(fraction) }
            else { precondition(preferences.trayDividerFraction == nil, "Default must be measured before any position is saved") }
            window.setContentSize(NSSize(width: width, height: 32))
            window.contentView = NSHostingView(rootView: NotchExpandedPanel(model: model, preferences: preferences, music: music, market: nil,
                width: width, write: {}, settings: {}, close: {}))
            window.orderFront(nil)
            settle()
            settle()
            let view = window.contentView!
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: output.appendingPathComponent("\(name).png"))
            let scale = CGFloat(rep.pixelsWide) / view.bounds.width
            let band = Int(5 * scale)..<Int(21 * scale)
            var peak = [CGFloat](repeating: 0, count: rep.pixelsWide)
            for x in 0..<rep.pixelsWide {
                for y in band {
                    guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                    peak[x] = max(peak[x], color.redComponent, color.greenComponent, color.blueComponent)
                }
            }
            var runs: [(start: Int, end: Int, peak: CGFloat)] = []
            for x in 0..<peak.count where peak[x] > 0.1 {
                if let last = runs.last, last.end == x - 1 { runs[runs.count - 1] = (last.start, x, max(last.peak, peak[x])) }
                else { runs.append((x, x, peak[x])) }
            }
            guard let index = runs.firstIndex(where: { $0.peak < 0.4 && CGFloat($0.end - $0.start + 1) <= 2 * scale }),
                  index > 0, index < runs.count - 1 else { fatalError("\(name): divider not found in \(runs)") }
            let divider = runs[index]
            return Gaps(left: CGFloat(divider.start - runs[index - 1].end - 1) / scale,
                        right: CGFloat(runs[index + 1].start - divider.end - 1) / scale,
                        divider: CGFloat(divider.start) / scale,
                        lastInk: CGFloat(runs.last!.end + 1) / scale)
        }

        let width: CGFloat = 460
        let initial = measure(width: width, fraction: nil, name: "default")
        let saved = measure(width: width, fraction: 0.5642857142857143, name: "saved")
        let farRight = measure(width: width, fraction: 1, name: "far-right")
        let middle = measure(width: width, fraction: 0.4, name: "middle")
        for (name, gaps) in [("default", initial), ("saved", saved), ("far-right", farRight), ("middle", middle)] {
            print(String(format: "%@: divider %.1f, left gap %.1f, right gap %.1f, right icons end %.1f", name, gaps.divider, gaps.left, gaps.right, gaps.lastInk))
        }
        precondition(abs(farRight.left - farRight.right) <= 1, "At the right limit both gaps must match")
        precondition(abs(initial.divider - farRight.divider) <= 0.5, "Without a saved position the divider sits at the right limit")
        for gaps in [saved, middle] {
            precondition(abs(gaps.left - farRight.left) <= 0.5, "The divider must hug the left group")
            precondition(gaps.right >= farRight.right - 0.5, "The divider must not move past its right limit")
        }
        precondition(abs(saved.lastInk - farRight.lastInk) <= 0.5 && abs(middle.lastInk - farRight.lastInk) <= 0.5,
                     "Right icons must stay against the outer edge")
        print("PASS: divider hugs the left group, stops with equal gaps at its right limit, right icons stay at the edge")

    }
}

@MainActor private final class ProbeMusicExecutor: MusicExecuting {
    func execute(_ command: MusicCommand) async throws -> Data {
        switch command {
        case .playlists: return Data("[]".utf8)
        case .status: return try JSONEncoder().encode(MusicSnapshot(running: true, playing: true, title: "星航", artist: "灯仔"))
        default: return Data()
        }
    }
}
