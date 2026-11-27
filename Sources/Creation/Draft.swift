import Foundation
import UniformTypeIdentifiers

struct AppleNotesImportCheckpoint: Codable, Equatable {
    let id: UUID
    let startedAt: Date
    let folderID: String?
}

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
    var pendingService:NoteService?
    var obsidianPendingDirectory: URL?
    var appleNoteID:String?
    var appleImagesSaved:Int?
    var appleAttachmentPending:Bool?
    var appleImport: AppleNotesImportCheckpoint?
    var textCount: Int { body.count }

    init(now: Date = Date(), datedTitle: Bool = Draft.titleIncludesDate, dateFormat: String = Draft.titleDateFormat) {
        created = now
        title = datedTitle ? Self.datePrefix(now, pattern: dateFormat) : ""
    }

    static let titleDateKey = "Dengzai.TitleIncludesDate"
    static let titleDateFormatKey = "Dengzai.TitleDateFormat"
    static let defaultDateFormat = "yyyy-MM-dd · "

    /// 设置项：新篇标题是否自动带日期（默认开启）
    static var titleIncludesDate: Bool {
        UserDefaults.standard.object(forKey: titleDateKey) as? Bool ?? true
    }

    /// 设置项：新篇标题日期格式（默认 yyyy-MM-dd · ）
    static var titleDateFormat: String {
        let saved = UserDefaults.standard.string(forKey: titleDateFormatKey)
        if let saved, !saved.isEmpty {
            if saved == "yyyy-MM-dd" || saved == "YYYY-MM-DD" {
                return defaultDateFormat
            }
            return saved
        }
        return defaultDateFormat
    }

    /// 规整日期格式，兼容常见的 YYYY 与 DD 输入，保留用户自定义分隔符与后缀
    static func normalizeDateFormat(_ pattern: String) -> String {
        var s = pattern
        if s.isEmpty { s = defaultDateFormat }
        s = s.replacingOccurrences(of: "YYYY", with: "yyyy")
        s = s.replacingOccurrences(of: "DD", with: "dd")
        // 容错：日期分隔符中间的 mm 通常是用户误输入的月份，转为大写 MM，避免 DateFormatter 输出为分钟
        if let regex = TitlePatterns.minuteAsMonth {
            let ns = s as NSString
            s = regex.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: ns.length), withTemplate: "$1MM$2")
        }
        return s
    }

    static func formatTitleDate(_ date: Date, pattern: String = Draft.titleDateFormat) -> String {
        TitlePatterns.formatter(for: pattern).string(from: date)
    }

    static func datePrefix(_ date: Date, pattern: String = Draft.titleDateFormat) -> String {
        formatTitleDate(date, pattern: pattern)
    }

    /// 标题占位提示文案，若自定义格式末尾未自带空格则自动补空格分隔，避免提示文案贴在前缀后
    static func titlePlaceholder(date: Date = Date(), pattern: String = Draft.titleDateFormat) -> String {
        let prefix = datePrefix(date, pattern: pattern)
        let spacer = (prefix.hasSuffix(" ") || prefix.hasSuffix("　")) ? "" : " "
        return prefix + spacer + L("想给它起个什么标题？")
    }

    /// 从标题中提取日期前缀部分（若匹配到已有日期前缀则返回该前缀字符串，否则返回 nil）
    static func extractTitlePrefix(from title: String, expected: String? = nil) -> String? {
        if let expected, !expected.isEmpty, title.hasPrefix(expected) {
            return expected
        }
        if let regex = TitlePatterns.datePrefix,
           let match = regex.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)),
           let range = Range(match.range, in: title) {
            return String(title[range])
        }
        return nil
    }


    /// 从已有标题中提取紧随日期前缀之后的自定义文字。
    /// 若标题以日期格式或模板开头，返回后续自定义文字（无后续文字则返回 ""）；若完全不含日期前缀，返回 nil。
    static func extractTitleSuffix(from title: String) -> String? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "" }
        // 匹配标题开头连续的日期块、格式模板（如 YYYY-MM-DD）及连接符号
        if let regex = TitlePatterns.datePrefix,
           let match = regex.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)),
           let range = Range(match.range, in: title) {
            var suffix = String(title[range.upperBound...])
            if let leadingPunct = TitlePatterns.leadingSeparator,
               let m = leadingPunct.firstMatch(in: suffix, range: NSRange(suffix.startIndex..., in: suffix)),
               let r = Range(m.range, in: suffix) {
                suffix = String(suffix[r.upperBound...])
            }
            return suffix
        }
        return nil
    }
}

/// Title placeholders are recomputed on every editor render; compiled regexes and formatters are reused.
private enum TitlePatterns {
    static let minuteAsMonth = try? NSRegularExpression(pattern: #"(^|[-/.年\s])mm([-/.月\s]|$)"#)
    static let datePrefix: NSRegularExpression? = {
        let dateOrTemplate = #"(?:\[?(?:[Yy]{2,4}|\d{2,4})[-/.年](?:[Mm]{1,2}|\d{1,2})(?:[-/.月](?:[Dd]{1,2}|\d{1,2})日?)?\]?|\b\d{8}\b|\b\d{4}\b)"#
        let separator = #"(?:\s*[-—·•._/:]\s*|\s+)"#
        return try? NSRegularExpression(pattern: #"^(?:"# + dateOrTemplate + separator + #"?)+"#)
    }()
    static let leadingSeparator = try? NSRegularExpression(pattern: #"^\s*[-—·•._/:]\s*"#)
    private static let lock = NSLock()
    private static var formatters: [String: DateFormatter] = [:]
    static func formatter(for pattern: String) -> DateFormatter {
        lock.lock(); defer { lock.unlock() }
        if let cached = formatters[pattern] { return cached }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = Draft.normalizeDateFormat(pattern)
        if formatters.count >= 16 { formatters.removeAll() }
        formatters[pattern] = formatter
        return formatter
    }
}

struct DraftDisk {
    let directory: URL
    var file: URL { directory.appendingPathComponent("draft.json") }
    var media: URL { directory.appendingPathComponent("media", isDirectory: true) }
    var appleNotesImport: URL { directory.appendingPathComponent(".notes-import.enex") }
    var legacyAppleNotesImport: URL { directory.appendingPathComponent(".notes-import.rtfd", isDirectory: true) }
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
        for item in [directory.appendingPathComponent("Saved", isDirectory: true), media, appleNotesImport, legacyAppleNotesImport] {
            guard FileManager.default.fileExists(atPath: item.path) else { continue }
            try FileManager.default.removeItem(at: item)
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
