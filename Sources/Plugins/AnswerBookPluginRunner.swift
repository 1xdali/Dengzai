import Foundation

/// Reads the answer library from the installed `answer-book` worker. The package is verified on
/// every read, the worker runs once and exits; nothing stays resident.
enum AnswerBookPluginRunner {
    private static let deadline: TimeInterval = 10

    static func answers() async throws -> [BookAnswer] {
        let (listing, root) = try await MainActor.run { try PluginManager.shared.location(of: "answer-book", missing: L("请先在「设置 → 插件」安装答案之书。")) }
        let worker = try await Task.detached(priority: .userInitiated) { try PluginFiles.verifiedWorker(listing: listing, root: root) }.value
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process(), output = Pipe()
                process.executableURL = worker; process.standardOutput = output; process.standardError = FileHandle.nullDevice
                do {
                    try process.run()
                    let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + deadline, execute: timeout)
                    defer { timeout.cancel() }
                    let data = output.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    guard process.terminationStatus == 0, data.count < 1 << 20 else { throw NoteError(message: L("答案之书插件未正常响应。")) }
                    let reply = try JSONDecoder().decode(AnswerBookPluginReply.self, from: data)
                    guard reply.valid else { throw NoteError(message: L("答案之书插件返回的答案无效。")) }
                    continuation.resume(returning: reply.answers)
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
}
