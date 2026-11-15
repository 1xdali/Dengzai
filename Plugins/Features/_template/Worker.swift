import Foundation

// Minimal feature plugin worker. Copy this directory to Plugins/Features/<id>/ and rename the types.
// Protocol: one JSON command per stdin line, one JSON state per stdout line. stdout is reserved for state.

struct TemplateCommand: Codable {
    let action: String
    var value: String? = nil
    var number: Int? = nil
    var date: Date? = nil
    var flag: Bool? = nil
}

struct TemplateState: Codable {
    var count: Int
    var now: Date
    var loading: Bool
    var error: String?
}

@MainActor final class TemplateWorker {
    private var state = TemplateState(count: 0, now: Date(), loading: true, error: nil)
    private let file: URL?
    private var timer: Timer?

    init() {
        let args = CommandLine.arguments
        let root = args.firstIndex(of: "--data-root").flatMap { $0 + 1 < args.count ? URL(fileURLWithPath: args[$0 + 1]) : nil }
        file = root?.appendingPathComponent("template.json")
        if let file, let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(TemplateState.self, from: data) {
            state.count = saved.count
        }
        state.loading = false
        publish()
        // Keep periodic work coarse and tolerant; the host only needs a fresh snapshot when something visible changes.
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.state.now = Date(); self?.publish() }
        }
        timer?.tolerance = 5
    }

    func handle(_ command: TemplateCommand) {
        switch command.action {
        case "stop": save(); exit(0)
        case "increment": state.count += command.number ?? 1; save()
        default: break
        }
        publish()
    }

    private func save() {
        guard let file else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(state).write(to: file, options: .atomic)
            state.error = nil
        } catch { state.error = "无法保存插件数据。" }
    }

    private func publish() {
        state.now = Date()
        if let data = try? JSONEncoder().encode(state) { FileHandle.standardOutput.write(data + Data([10])) }
    }
}

@main struct TemplatePluginMain {
    @MainActor static func main() {
        let worker = TemplateWorker()
        DispatchQueue.global(qos: .utility).async {
            while let line = readLine() {
                if let data = line.data(using: .utf8), let command = try? JSONDecoder().decode(TemplateCommand.self, from: data) {
                    DispatchQueue.main.async { MainActor.assumeIsolated { worker.handle(command) } }
                }
            }
            // stdin closes when the host quits or crashes; save and leave instead of running orphaned.
            DispatchQueue.main.async { MainActor.assumeIsolated { worker.handle(TemplateCommand(action: "stop")) } }
        }
        withExtendedLifetime(worker) { RunLoop.main.run() }
    }
}
