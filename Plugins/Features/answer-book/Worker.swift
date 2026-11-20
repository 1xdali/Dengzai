import Foundation

/// Short-lived: prints the answer library as one JSON reply, then exits.
@main struct AnswerBookWorker {
    static func main() {
        guard let data = try? JSONEncoder().encode(AnswerBookPluginReply(answers: AnswerBookLibrary.answers)) else { exit(1) }
        FileHandle.standardOutput.write(data)
    }
}
