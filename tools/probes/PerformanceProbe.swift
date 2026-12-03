import AppKit
import Combine

/// Local, optimized microbenchmarks. No user drafts, network or audio output.
@main struct PerformanceProbe {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let domain = "dengzai-perf-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let model = ClockModel(defaults: defaults)
        let engine = GlintController(model: model)
        let base = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 9, minute: 1, second: 0))!
        model.sessionStart = base
        engine.tick(at: base)
        var sharedUpdates = 0
        var glowUpdates = 0
        let subscription = model.objectWillChange.sink { sharedUpdates += 1 }
        let glow = model.clockAnticipation.dropFirst().sink { _ in glowUpdates += 1 }
        for second in 1...60 { model.date = base.addingTimeInterval(Double(second)) }
        print("60 simulated timestamp changes: shared clock publications=\(sharedUpdates), desktop-only glow publications=\(glowUpdates)")
        withExtendedLifetime((subscription, glow)) {}

        func measure(_ action: () -> Void) -> Double {
            let start = ProcessInfo.processInfo.systemUptime
            action()
            return (ProcessInfo.processInfo.systemUptime - start) * 1000
        }
        // Mixed markdown, realistic line lengths. This excludes visible window
        // compositing and IME latency; it measures the editor edit/style path.
        let line = "普通中文 **强调**、[链接](https://example.com) 和 `code`。\n"
        for length in [1_000, 10_000, 50_000, 100_000] {
            let text = String(repeating: line, count: length / line.count)
            let editor = PaperTextView.make()
            editor.frame = NSRect(x: 0, y: 0, width: 360, height: 420)
            let initial = measure { editor.string = text; editor.applyBodyTypography(ink: .black) }
            var timings: [Double] = []
            for _ in 0..<100 {
                editor.setSelectedRange(NSRange(location: (editor.string as NSString).length / 2, length: 0))
                timings.append(measure { editor.insertText("中", replacementRange: editor.selectedRange()) })
                editor.deleteBackward(nil)
            }
            timings.sort()
            print(String(format: "Editor %d chars: initial styling %.2f ms; insertion p50 %.2f ms, p95 %.2f ms", text.count, initial, timings[50], timings[95]))
        }
        // CPU-side native drawing only; not window compositing or displayed FPS.
        let bitmap = CGContext(data: nil, width: 40, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        bitmap.scaleBy(x: 2, y: 2)
        for activity in [0.0, 1.0] {
            var timings: [Double] = []
            for i in 0..<1000 {
                timings.append(measure {
                    bitmap.clear(CGRect(x: 0, y: 0, width: 20, height: 20))
                    CompanionDrawing.draw(in: bitmap, bounds: CGRect(x: 0, y: 0, width: 20, height: 20),
                                          time: Double(i) / 60, ink: .systemPurple, eyes: .white, activity: activity)
                })
            }
            timings.sort()
            print(String(format: "Companion activity %.0f: CPU draw p50 %.3f ms, p95 %.3f ms", activity, timings[500], timings[950]))
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dengzai-io-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = DraftDisk(directory: directory)
        let bytes = Data(repeating: 1, count: MediaFiles.maximumBytes)
        let start = ProcessInfo.processInfo.systemUptime
        let path = try disk.saveImage(bytes, type: .png)
        let write = (ProcessInfo.processInfo.systemUptime - start) * 1000
        let readStart = ProcessInfo.processInfo.systemUptime
        _ = try MediaFiles.readImage(path, directory: directory)
        print(String(format: "20MiB file IO only (not image decode): atomic write %.2f ms, bounded read %.2f ms", write,
                     (ProcessInfo.processInfo.systemUptime - readStart) * 1000))
    }
}
