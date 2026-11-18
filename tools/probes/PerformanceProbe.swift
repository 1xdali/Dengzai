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
        var realtimeUpdates = 0
        let subscription = model.objectWillChange.sink { realtimeUpdates += 1 }
        let base = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 9, minute: 1, second: 0))!
        model.sessionStart = base
        realtimeUpdates = 0
        for second in 0..<60 { engine.tick(at: base.addingTimeInterval(Double(second))) }
        print("60 simulated seconds: clock publications=\(realtimeUpdates)")
        withExtendedLifetime(subscription) {}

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
        let sessions = (0..<2_000).map { index in
            let start = base.addingTimeInterval(Double(index * 15))
            let bundle = "test.app.\(index % 12)"
            return HissorySession(app: bundle, bundle: bundle, start: start, end: start.addingTimeInterval(15))
        }
        let board = HissoryBoardCache()
        let bundle = "test.app.0"
        let count = 80
        let capacity = max(28_800, sessions.reduce(0) { $0 + $1.duration } * 1.15)
        var checksum = 0
        let fresh = measure {
            for _ in 0..<300 {
                checksum += hissoryDominantCellOwners(sessions: sessions, capacity: capacity, boardCount: count).count
                checksum += hissoryDominantCellOwners(sessions: sessions, capacity: capacity, boardCount: count, bundle: bundle).count
            }
        }
        _ = board.projection(sessions: sessions, count: count, bundle: bundle)
        let reused = measure {
            for _ in 0..<300 {
                let projection = board.projection(sessions: sessions, count: count, bundle: bundle)
                checksum += projection.owners.count + projection.matches.count
            }
        }
        print(String(format: "Hissory 2000 sessions, 300 reads: fresh %.2f ms, cached %.2f ms (checksum %d)", fresh, reused, checksum))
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
