import Foundation
import UniformTypeIdentifiers

struct Draft: Codable, Equatable {
    var id = UUID().uuidString
    var created = Date()
    var title: String
    var body = ""
    var link = ""
    // Persist before a write: a lost response must never silently duplicate a page.
    var awaitingConfirmation = false
    var savedURL: String? = nil
    var notionTarget: NotionTarget?
    var remotePageID: String?
    var remotePageURL: String?
    var textCount: Int { body.count }

    init(now: Date = Date(), datedTitle: Bool = Draft.titleIncludesDate) {
        created = now
        title = datedTitle ? Self.datePrefix(now) : ""
    }

    static let titleDateKey = "LearningNotes.TitleIncludesDate"
    /// 设置项：新篇标题是否自动带日期（默认开启）
    static var titleIncludesDate: Bool {
        UserDefaults.standard.object(forKey: titleDateKey) as? Bool ?? true
    }
    static func datePrefix(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date) + " · "
    }
}

struct DraftDisk {
    let directory: URL
    var file: URL { directory.appendingPathComponent("draft.json") }
    var media: URL { directory.appendingPathComponent("media", isDirectory: true) }
    func load() throws -> Draft {
        guard FileManager.default.fileExists(atPath: file.path) else { return Draft() }
        return try JSONDecoder().decode(Draft.self, from: Data(contentsOf: file))
    }
    func save(_ draft: Draft) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(draft).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
    /// 收好后清掉本机留存：历史归档（旧版本留下的 Saved/）与粘贴的图片。
    func purgeLocalCopies() throws {
        for folder in [directory.appendingPathComponent("Saved", isDirectory: true), media] {
            guard FileManager.default.fileExists(atPath: folder.path) else { continue }
            try FileManager.default.removeItem(at: folder)
        }
    }
    func ensureMedia() throws {
        try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    func saveImage(_ data: Data, type: UTType) throws -> String {
        try MediaFiles.validateSize(data.count)
        let ext = type.preferredFilenameExtension ?? "png"
        let name = UUID().uuidString + "." + ext
        let url = try MediaFiles.imageURL("media/" + name, directory: directory, existing: false)
        try ensureMedia()
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return "media/" + name
    }
}
