import AppKit
import Combine

@MainActor final class WorkerHost {
    var tokens = Set<AnyCancellable>()
    private var pending = false
    private let publish: () -> Void

    init(publish: @escaping () -> Void) { self.publish = publish }

    static var dataRoot: URL? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--data-root"), index + 1 < arguments.count else { return nil }
        return URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
    }

    func schedule() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.async { [weak self] in
            self?.pending = false
            self?.publish()
        }
    }

    static func emit<State: Encodable>(_ state: State) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        FileHandle.standardOutput.write(data + Data([10]))
    }

    func run(stop: @escaping () -> Void, handle: @escaping (FeatureCommand) -> Void = { _ in }) {
        NSApplication.shared.setActivationPolicy(.prohibited)
        func receive(_ command: FeatureCommand) {
            if command.action == "stop" { stop(); exit(0) }
            handle(command)
            schedule()
        }
        schedule()
        DispatchQueue.global(qos: .utility).async {
            while let line = readLine() {
                if let command = try? JSONDecoder().decode(FeatureCommand.self, from: Data(line.utf8)) {
                    DispatchQueue.main.async { receive(command) }
                }
            }
            DispatchQueue.main.async { receive(FeatureCommand(action: "stop")) }
        }
        withExtendedLifetime(self) { NSApplication.shared.run() }
    }
}
