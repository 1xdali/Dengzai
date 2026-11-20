import Foundation

/// Shared between the host and the `answer-book` worker, which owns the answer library.
struct BookAnswer: Codable, Equatable, Sendable {
    let id: String
    let page: Int
    let text: String
    let english: String

    init(id: String, page: Int, text: String, english: String = "") {
        self.id = id; self.page = page; self.text = text; self.english = english
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        page = try values.decode(Int.self, forKey: .page)
        text = try values.decode(String.self, forKey: .text)
        english = try values.decodeIfPresent(String.self, forKey: .english) ?? ""
    }
}

struct AnswerBookPluginReply: Codable, Sendable {
    static let pageCount = 704
    let answers: [BookAnswer]

    /// Rejects anything a worker could hand back that the book cannot lay out.
    var valid: Bool {
        !answers.isEmpty && answers.count <= Self.pageCount / 2 && Set(answers.map(\.id)).count == answers.count
            && answers.allSatisfy { !$0.id.isEmpty && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (1...Self.pageCount).contains($0.page) }
    }
}
