import Foundation
import Combine

struct BookReading: Equatable {
    let answer: BookAnswer
    let revealedAt: Date
}

struct BookQuestion: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let question: String
    let answer: BookAnswer
    let revealedAt: Date
}

struct AnswerBookArchive: Codable, Sendable {
    var day = ""
    var reads = 0
    var questions: [BookQuestion] = []

    static func dayKey(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    func count(on day: String) -> Int { self.day == day ? reads : 0 }

    mutating func reveal(on day: String) {
        reads = count(on: day) + 1
        self.day = day
    }
}

final class AnswerBookDisk: @unchecked Sendable {
    private let file: URL
    private let queue = DispatchQueue(label: "local.dali.dengzai.answer-book", qos: .utility)

    init(file: URL) { self.file = file }

    func read() async throws -> AnswerBookArchive {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [file] in
                continuation.resume(with: Result {
                    let archive: AnswerBookArchive
                    do { archive = try JSONDecoder().decode(AnswerBookArchive.self, from: Data(contentsOf: file)) }
                    catch let error as CocoaError where error.code == .fileReadNoSuchFile { archive = AnswerBookArchive() }
                    guard archive.reads >= 0 else { throw CocoaError(.fileReadCorruptFile) }
                    return archive
                })
            }
        }
    }

    func write(_ archive: AnswerBookArchive, completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        queue.async { [file] in
            let result = Result {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                        attributes: [.posixPermissions: 0o700])
                try JSONEncoder().encode(archive).write(to: file, options: .atomic)
            }
            let saved = (try? result.get()) != nil
            DispatchQueue.main.async { completion(saved) }
        }
    }

    func flush() async {
        await withCheckedContinuation { continuation in queue.async { continuation.resume() } }
    }
}

enum BookScript: String, CaseIterable, Identifiable {
    case simplified, traditional

    var id: Self { self }
    var label: String { self == .simplified ? "简体" : "繁體" }
    var locale: Locale { Locale(identifier: self == .simplified ? "zh_CN" : "zh_TW") }

    func display(_ text: String) -> String {
        guard self == .traditional else { return text }
        return text.applyingTransform(StringTransform("Hans-Hant"), reverse: false) ?? text
    }
}

@MainActor final class AnswerBookModel: ObservableObject {
    enum Face: Equatable {
        case closed, turning(UUID, opening: Bool, target: BookAnswer), revealed(BookReading), closing(UUID)
    }

    /// Which way the reader pushed the pages; the next answer is drawn from that side of the book.
    enum Direction { case any, forward, backward }

    @Published private(set) var face = Face.closed
    @Published private(set) var ready = false
    @Published private(set) var count = 0
    @Published private(set) var questions: [BookQuestion] = []
    @Published private(set) var needsConfirmation = false
    @Published private(set) var offerRecord = false
    @Published private(set) var writing = false
    @Published private(set) var error: String?
    @Published private(set) var archiveError: String?
    @Published private(set) var archiveLoaded = false
    @Published var script: BookScript { didSet { defaults.set(script.rawValue, forKey: Self.scriptKey) } }
    private static let scriptKey = "answerBook.script"
    private let defaults: UserDefaults
    private let disk: AnswerBookDisk
    private let catalog: @Sendable () async throws -> [BookAnswer]
    private let now: () -> Date
    private var archive = AnswerBookArchive()
    private var answers: [BookAnswer] = []
    private var retryCountWrite = false
    private var archiveTask: Task<Void, Never>?
    private var loadTask: Task<Void, Never>?
    private var countWrite = 0

    init(disk: AnswerBookDisk, now: @escaping () -> Date = Date.init, defaults: UserDefaults = .standard,
         catalog: @escaping @Sendable () async throws -> [BookAnswer]) {
        self.disk = disk; self.catalog = catalog; self.now = now
        self.defaults = defaults
        script = defaults.string(forKey: Self.scriptKey).flatMap(BookScript.init(rawValue:)) ?? .simplified
    }

    func open() {
        refreshDate()
        if retryCountWrite, !writing { persistCount() }
        guard !ready, loadTask == nil else { return }
        error = nil
        loadTask = Task { [weak self, catalog] in
            await self?.loadArchive()
            guard !Task.isCancelled, let self else { return }
            defer { if !Task.isCancelled { loadTask = nil } }
            guard archiveLoaded else {
                error = archiveError
                return
            }
            do {
                let entries = try await catalog()
                guard !Task.isCancelled else { return }
                guard !entries.isEmpty else {
                    error = L("答案库为空。请重新打开窗口重试。")
                    return
                }
                answers = entries; ready = true
            } catch {
                guard !Task.isCancelled else { return }
                let detail = (error as? LocalizedError)?.errorDescription ?? L("答案库暂时无法读取。")
                self.error = LF("%@ 请重新打开窗口重试。", detail)
            }
        }
    }

    func loadArchive() async {
        guard !archiveLoaded else { return }
        if archiveTask == nil {
            archiveTask = Task { [weak self, disk] in
                let data = try? await disk.read()
                guard let self else { return }
                archiveTask = nil
                guard let data else {
                    archiveError = L("无法读取本机记录，原有数据未改动。")
                    return
                }
                archive = data; archiveLoaded = true; archiveError = nil
                questions = data.questions.sorted { $0.revealedAt > $1.revealedAt }
                refreshDate()
            }
        }
        await archiveTask?.value
    }

    func refreshDate() {
        let updated = archive.count(on: AnswerBookArchive.dayKey(now()))
        if count != updated { count = updated }
    }

    private var pendingDirection = Direction.any

    func turn() { turn(.any) }

    func turn(_ direction: Direction) {
        guard canTurnPage(direction) else { return }
        refreshDate()
        pendingDirection = direction
        if count == 3 { needsConfirmation = true } else { beginTurn() }
    }

    func confirm(_ proceed: Bool) {
        guard needsConfirmation else { return }
        needsConfirmation = false
        if proceed && canTurn { beginTurn() }
    }

    private var canTurn: Bool {
        switch face { case .closed, .revealed: return true; default: return false }
    }

    var canChangeScript: Bool { canTurn && !writing }

    var canClearQuestions: Bool { canChangeScript && !needsConfirmation && !questions.isEmpty }

    func canTurnPage(_ direction: Direction) -> Bool {
        ready && !needsConfirmation && !writing && canTurn && !turnPool(direction).isEmpty
    }

    private func turnPool(_ direction: Direction) -> [BookAnswer] {
        guard case .revealed(let reading) = face else { return answers }
        let page = reading.answer.page
        switch direction {
        case .forward: return answers.filter { $0.page > page }
        case .backward: return answers.filter { $0.page < page }
        case .any:
            let others = answers.filter { $0.page != page }
            return others.isEmpty ? answers : others
        }
    }

    private func beginTurn() {
        let opening = face == .closed
        guard let target = turnPool(pendingDirection).randomElement() else { return }
        offerRecord = false
        face = .turning(UUID(), opening: opening, target: target)
    }

    func animationFinished(_ token: UUID) {
        switch face {
        case .turning(let current, _, let answer) where current == token:
            let date = now()
            archive.reveal(on: AnswerBookArchive.dayKey(date))
            count = archive.reads
            face = .revealed(BookReading(answer: answer, revealedAt: date))
            offerRecord = true
            persistCount()
        case .closing(let current) where current == token: face = .closed
        default: break
        }
    }

    func closeBook() {
        guard case .revealed = face, !writing else { return }
        offerRecord = false
        face = .closing(UUID())
    }

    func saveQuestion(_ text: String, completion: @escaping @MainActor (Bool) -> Void) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ready, offerRecord, !writing, !question.isEmpty, case .revealed(let reading) = face else { return }
        var updated = archive
        updated.questions.append(.init(id: UUID(), question: question, answer: reading.answer, revealedAt: reading.revealedAt))
        writeQuestions(updated) { [weak self] success in
            if success, self?.face == .revealed(reading) { self?.offerRecord = false }
            completion(success)
        }
    }

    func deleteQuestion(_ id: UUID, completion: @escaping @MainActor (Bool) -> Void) {
        guard ready, !writing, questions.contains(where: { $0.id == id }) else { return }
        var updated = archive
        updated.questions.removeAll { $0.id == id }
        writeQuestions(updated, completion: completion)
    }

    func clearQuestions(completion: @escaping @MainActor (Bool) -> Void) {
        guard canClearQuestions else { completion(questions.isEmpty); return }
        var updated = archive
        updated.questions.removeAll()
        writeQuestions(updated, completion: completion)
    }

    private func writeQuestions(_ updated: AnswerBookArchive, completion: @escaping @MainActor (Bool) -> Void) {
        writing = true
        disk.write(updated) { [weak self] success in
            guard let self else { return }
            if success {
                archive = updated
                questions = updated.questions.sorted { $0.revealedAt > $1.revealedAt }
                retryCountWrite = false; error = nil
            } else { error = L("未能保存记录，请重试。") }
            writing = false
            completion(success)
        }
    }

    private func persistCount() {
        countWrite += 1
        let revision = countWrite
        disk.write(archive) { [weak self] success in
            guard let self, countWrite == revision else { return }
            retryCountWrite = !success
            error = success ? nil : L("未能保存今日次数，将在重新打开时重试。")
        }
    }

    func dismiss() {
        loadTask?.cancel(); loadTask = nil
        needsConfirmation = false; offerRecord = false; face = .closed
    }

    func finish() async {
        dismiss()
        if retryCountWrite, !writing { persistCount() }
        await disk.flush()
    }

    func resetCatalog() {
        ready = false
        answers.removeAll()
    }
}
