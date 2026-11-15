import AppKit
import SwiftUI

/// Offscreen screenshots of each onboarding step to .build/previews/onboarding/.
@main struct OnboardingPreviewProbe {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews/onboarding")
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for step in 0..<OnboardingController.stepCount {
            let controller = OnboardingController(finish: {})
            controller.show(startingAt: step)
            guard let window = NSApp.windows.first(where: { $0.title == "欢迎使用灯仔" && $0.isVisible }) else { fatalError("no window") }
            for _ in 0..<15 { RunLoop.main.run(until: Date().addingTimeInterval(0.1)); window.displayIfNeeded() }
            guard let frameView = window.contentView?.superview else { fatalError("no frame view") }
            let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds)!
            frameView.cacheDisplay(in: frameView.bounds, to: rep)
            let url = out.appendingPathComponent("step\(step).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print(url.path)
            window.orderOut(nil)
        }
    }
}
