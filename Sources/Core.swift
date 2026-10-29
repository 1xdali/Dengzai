import Foundation
import UniformTypeIdentifiers

enum Notebook {
    static let dataSource = "4080e43c-7bb0-8090-886b-000be261c45e"
    static let databaseURL = "https://www.notion.so/4080e43c7bb080589571e6031802abdd"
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

    init(now: Date = Date()) {
        created = now
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        title = formatter.string(from: now) + " · "
    }
}

struct NoteError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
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
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(draft).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
    func archive(_ draft: Draft) throws {
        let folder = directory.appendingPathComponent("Saved")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(draft.id + ".json")
        try JSONEncoder().encode(draft).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    func ensureMedia() throws {
        try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
    }
    func saveImage(_ data: Data, type: UTType) throws -> String {
        try ensureMedia()
        let ext = type.preferredFilenameExtension ?? "png"
        let name = UUID().uuidString + "." + ext
        let url = media.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return "media/" + name
    }
}

enum NoteBlock: Equatable {
    case paragraph(String)
    case heading(Int, String)
    case bullet(String)
    case numbered(String)
    case quote(String)
    case code(String)
    case divider
    case image(String)
}

enum NoteMarkup {
    static func parse(_ body: String) -> [NoteBlock] {
        let lines = body.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var blocks: [NoteBlock] = []
        var plain: [String] = []
        var index = 0

        /// 每个非空行单独成 Notion paragraph；空行只作分段，不并进同一块。
        func flushPlain() {
            guard !plain.isEmpty else { return }
            let pending = plain
            plain = []
            for line in pending {
                guard !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                for chunk in Payload.chunks(line) where !chunk.isEmpty {
                    blocks.append(.paragraph(chunk))
                }
            }
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                flushPlain()
                index += 1
                continue
            }
            if trimmed.hasPrefix("```") {
                flushPlain()
                index += 1
                var codeLines: [String] = []
                while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[index]); index += 1
                }
                if index < lines.count { index += 1 }
                blocks.append(.code(codeLines.joined(separator: "\n")))
                continue
            }
            if let image = imagePath(trimmed) {
                flushPlain(); blocks.append(.image(image)); index += 1; continue
            }
            if isDividerMarker(trimmed) {
                flushPlain(); blocks.append(.divider); index += 1; continue
            }
            if let heading = heading(trimmed) {
                flushPlain(); blocks.append(heading); index += 1; continue
            }
            if trimmed.hasPrefix("> ") || trimmed == ">" {
                flushPlain()
                let text = trimmed.hasPrefix("> ") ? String(trimmed.dropFirst(2)) : ""
                blocks.append(.quote(text)); index += 1; continue
            }
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                flushPlain()
                blocks.append(.bullet(String(trimmed.dropFirst(2)))); index += 1; continue
            }
            if let numbered = numberedItem(trimmed) {
                flushPlain(); blocks.append(numbered); index += 1; continue
            }
            plain.append(line)
            index += 1
        }
        flushPlain()
        return blocks
    }

    static func children(_ blocks: [NoteBlock], uploads: [String: String] = [:]) throws -> [[String: Any]] {
        var result: [[String: Any]] = []
        for block in blocks {
            switch block {
            case .paragraph(let text):
                result.append(richBlock("paragraph", text))
            case .heading(let level, let text):
                let key = "heading_\(min(3, max(1, level)))"
                result.append(richBlock(key, text))
            case .bullet(let text):
                result.append(richBlock("bulleted_list_item", text))
            case .numbered(let text):
                result.append(richBlock("numbered_list_item", text))
            case .quote(let text):
                result.append(richBlock("quote", text))
            case .code(let text):
                for chunk in Payload.chunks(text.isEmpty ? " " : text) {
                    result.append([
                        "object": "block", "type": "code",
                        "code": ["rich_text": Payload.rich(chunk), "language": "plain text"]
                    ])
                }
            case .divider:
                result.append(["object": "block", "type": "divider", "divider": [:] as [String: Any]])
            case .image(let path):
                if path.hasPrefix("http://") || path.hasPrefix("https://") {
                    result.append([
                        "object": "block", "type": "image",
                        "image": ["type": "external", "external": ["url": path]]
                    ])
                } else if let upload = uploads[path] {
                    result.append([
                        "object": "block", "type": "image",
                        "image": ["type": "file_upload", "file_upload": ["id": upload]]
                    ])
                } else {
                    throw NoteError(message: "找不到本地图片 \(path)，请重新粘贴后再保存。")
                }
            }
        }
        guard result.count <= 100 else { throw NoteError(message: "这篇笔记块太多了（超过 100 个）。请缩短或合并段落后再保存。原文仍在本地。") }
        return result
    }

    static func localImagePaths(_ blocks: [NoteBlock]) -> [String] {
        blocks.compactMap {
            if case .image(let path) = $0, !path.hasPrefix("http://"), !path.hasPrefix("https://") { return path }
            return nil
        }
    }

    static func inlineRich(_ text: String) -> [[String: Any]] {
        var result: [[String: Any]] = []
        var remaining = text
        while !remaining.isEmpty {
            if let match = firstInline(remaining) {
                if match.lower > remaining.startIndex {
                    result.append(contentsOf: Payload.chunks(String(remaining[remaining.startIndex..<match.lower])).map { Payload.plainText($0) }.flatMap { $0 })
                }
                result.append(match.token)
                remaining = String(remaining[match.upper...])
            } else {
                result.append(contentsOf: Payload.chunks(remaining).map { Payload.plainText($0) }.flatMap { $0 })
                break
            }
        }
        return result.isEmpty ? Payload.rich("") : result
    }

    private static func richBlock(_ type: String, _ text: String) -> [String: Any] {
        ["object": "block", "type": type, type: ["rich_text": inlineRich(text)]]
    }

    /// Notion / CommonMark：整行仅有 3 个及以上的 `-` / `*` / `_` 即为分割线。
    static func isDividerMarker(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else { return false }
        let first = trimmed[trimmed.startIndex]
        guard "-*_".contains(first), trimmed.allSatisfy({ $0 == first }) else { return false }
        return true
    }

    private static func heading(_ line: String) -> NoteBlock? {
        if line.hasPrefix("### ") { return .heading(3, String(line.dropFirst(4))) }
        if line.hasPrefix("## ") { return .heading(2, String(line.dropFirst(3))) }
        if line.hasPrefix("# ") { return .heading(1, String(line.dropFirst(2))) }
        return nil
    }

    private static func numberedItem(_ line: String) -> NoteBlock? {
        guard let dot = line.firstIndex(of: "."), dot > line.startIndex else { return nil }
        let number = line[line.startIndex..<dot]
        guard number.allSatisfy(\.isNumber), line[dot...].hasPrefix(". ") else { return nil }
        return .numbered(String(line[line.index(dot, offsetBy: 2)...]))
    }

    private static func imagePath(_ line: String) -> String? {
        guard line.hasPrefix("![") , let close = line.firstIndex(of: "]"), line[close...].hasPrefix("]("), line.hasSuffix(")") else { return nil }
        let start = line.index(close, offsetBy: 2)
        let end = line.index(before: line.endIndex)
        let path = String(line[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : path
    }

    private struct InlineMatch {
        let lower: String.Index
        let upper: String.Index
        let token: [String: Any]
    }

    private static func firstInline(_ text: String) -> InlineMatch? {
        var best: InlineMatch?
        func consider(_ match: InlineMatch?) {
            guard let match else { return }
            if best == nil || match.lower < best!.lower { best = match }
        }
        consider(findWrapped(text, open: "***", close: "***", bold: true, italic: true))
        consider(findWrapped(text, open: "**", close: "**", bold: true, italic: false))
        consider(findWrapped(text, open: "*", close: "*", bold: false, italic: true))
        consider(findWrapped(text, open: "~~", close: "~~", strike: true))
        consider(findWrapped(text, open: "`", close: "`", code: true))
        consider(findLink(text))
        return best
    }

    private static func findWrapped(
        _ text: String, open: String, close: String,
        bold: Bool = false, italic: Bool = false, strike: Bool = false, code: Bool = false
    ) -> InlineMatch? {
        guard let start = text.range(of: open) else { return nil }
        let after = start.upperBound
        guard after < text.endIndex, let end = text.range(of: close, range: after..<text.endIndex), end.lowerBound > after else { return nil }
        let content = String(text[after..<end.lowerBound])
        guard !content.isEmpty else { return nil }
        return InlineMatch(
            lower: start.lowerBound,
            upper: end.upperBound,
            token: Payload.textToken(content, bold: bold, italic: italic, strike: strike, code: code)
        )
    }

    private static func findLink(_ text: String) -> InlineMatch? {
        guard let labelStart = text.firstIndex(of: "["),
              let labelEnd = text[labelStart...].firstIndex(of: "]"),
              labelEnd > text.index(after: labelStart),
              labelEnd < text.endIndex,
              text[labelEnd...].hasPrefix("]("),
              let urlEnd = text[text.index(labelEnd, offsetBy: 2)...].firstIndex(of: ")")
        else { return nil }
        let label = String(text[text.index(after: labelStart)..<labelEnd])
        let urlStart = text.index(labelEnd, offsetBy: 2)
        let url = String(text[urlStart..<urlEnd]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty, !url.isEmpty else { return nil }
        return InlineMatch(lower: labelStart, upper: text.index(after: urlEnd), token: Payload.textToken(label, link: url))
    }
}

enum Payload {
    static func rich(_ value: String) -> [[String: Any]] { plainText(value) }
    static func plainText(_ value: String) -> [[String: Any]] { [textToken(value)] }
    static func textToken(
        _ value: String,
        bold: Bool = false,
        italic: Bool = false,
        strike: Bool = false,
        code: Bool = false,
        link: String? = nil
    ) -> [String: Any] {
        var text: [String: Any] = ["content": value]
        if let link, !link.isEmpty { text["link"] = ["url": link] }
        return [
            "type": "text",
            "text": text,
            "annotations": [
                "bold": bold,
                "italic": italic,
                "strikethrough": strike,
                "underline": false,
                "code": code,
                "color": "default"
            ]
        ]
    }
    static func chunks(_ text: String, limit: Int = 1600) -> [String] {
        var parts = [String](), part = "", size = 0
        for scalar in text.unicodeScalars {
            let value = String(scalar)
            if size + value.utf16.count > limit { parts.append(part); part = ""; size = 0 }
            part += value; size += value.utf16.count
        }
        if !part.isEmpty { parts.append(part) }
        return parts
    }
    static func make(_ draft: Draft, uploads: [String: String] = [:]) throws -> Data {
        guard !draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw NoteError(message: "先写下一点感想，再保存。") }
        guard !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, draft.title.utf16.count <= 2000 else { throw NoteError(message: "标题不能为空，且不能超过 2,000 字符。") }
        let link = draft.link.trimmingCharacters(in: .whitespacesAndNewlines)
        if !link.isEmpty {
            guard link.utf16.count <= 2000, let url = URLComponents(string: link), ["https", "http"].contains(url.scheme?.lowercased() ?? ""), let host = url.host, !host.isEmpty else { throw NoteError(message: "请填写完整的 http 或 https 链接，或将链接留空。") }
        }
        let blocks = NoteMarkup.parse(draft.body)
        let children = try NoteMarkup.children(blocks, uploads: uploads)
        let properties: [String: Any] = [
            "标题": ["title": rich(draft.title)],
            "来源链接": ["url": link.isEmpty ? NSNull() : link as Any],
            "创建时间": ["date": ["start": ISO8601DateFormatter().string(from: draft.created)]],
            "草稿标识": ["rich_text": rich(draft.id)]
        ]
        let data = try JSONSerialization.data(withJSONObject: ["parent": ["type": "data_source_id", "data_source_id": Notebook.dataSource], "properties": properties, "children": children])
        guard data.count < 490_000 else { throw NoteError(message: "正文超过 Notion 单次保存容量，请适当缩短。草稿已保留。") }
        return data
    }
}

struct APIError: LocalizedError {
    let status: Int
    var definitelyRejected: Bool { [400, 401, 403, 404, 413, 422, 429].contains(status) }
    var errorDescription: String? {
        switch status {
        case 401: return "Notion 密钥无效，请在连接设置中更新。"
        case 403, 404: return "无法访问「学习笔记」。请在 Notion 数据库的「连接」中添加你的集成。"
        case 429: return "Notion 暂时限流，请稍后再点击保存。草稿已保留。"
        case 400, 413, 422: return "Notion 未接受这篇笔记，请检查数据库字段和内容长度。草稿已保留。"
        default: return "Notion 暂时无法确认结果（\(status)）。草稿已保留，请点击「确认保存结果」。"
        }
    }
}

protocol NotionSaving {
    func find(_ id: String) async throws -> String?
    func create(_ payload: Data) async throws -> String
    func uploadFile(name: String, mime: String, data: Data) async throws -> String
}

struct NotionClient: NotionSaving {
    let token: String
    var session: URLSession = .shared
    let version = "2025-09-03"

    func request(_ path: String, method: String = "GET", body: Data? = nil, contentType: String = "application/json") async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "https://api.notion.com/v1/" + path)!)
        request.httpMethod = method
        request.timeoutInterval = 60
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(version, forHTTPHeaderField: "Notion-Version")
        if body != nil { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        request.httpBody = body
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw NoteError(message: "未收到 Notion 响应，请稍后确认保存结果。") }
        guard (200..<300).contains(http.statusCode) else { throw APIError(status: http.statusCode) }
        if data.isEmpty { return [:] }
        guard let result = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw NoteError(message: "Notion 响应无法识别。") }
        return result
    }

    func checkConnection() async throws {
        let result = try await request("data_sources/" + Notebook.dataSource)
        let properties = result["properties"] as? [String: [String: Any]] ?? [:]
        for (name, type) in ["标题": "title", "来源链接": "url", "创建时间": "date", "草稿标识": "rich_text"] {
            guard properties[name]?["type"] as? String == type else { throw NoteError(message: "数据库缺少「\(name)」字段或类型不匹配。") }
        }
    }

    func find(_ id: String) async throws -> String? {
        let body = try JSONSerialization.data(withJSONObject: ["filter": ["property": "草稿标识", "rich_text": ["equals": id]], "page_size": 2])
        let result = try await request("data_sources/\(Notebook.dataSource)/query", method: "POST", body: body)
        guard let rows = result["results"] as? [[String: Any]] else { throw NoteError(message: "无法确认 Notion 中的保存记录。") }
        guard let row = rows.first else { return nil }
        guard let url = row["url"] as? String else { throw NoteError(message: "已找到记录，但无法读取其地址。") }
        return url
    }

    func create(_ payload: Data) async throws -> String {
        let result = try await request("pages", method: "POST", body: payload)
        guard let url = result["url"] as? String else { throw NoteError(message: "保存响应不完整，请确认保存结果。") }
        return url
    }

    func uploadFile(name: String, mime: String, data: Data) async throws -> String {
        guard data.count <= 20 * 1024 * 1024 else { throw NoteError(message: "图片超过 20MB，请压缩后再粘贴。") }
        let created = try await request(
            "file_uploads",
            method: "POST",
            body: try JSONSerialization.data(withJSONObject: ["filename": name, "content_type": mime])
        )
        guard let id = created["id"] as? String else { throw NoteError(message: "无法创建 Notion 文件上传。") }
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(name)\"\r\n")
        append("Content-Type: \(mime)\r\n\r\n")
        body.append(data)
        append("\r\n--\(boundary)--\r\n")
        let sent = try await request(
            "file_uploads/\(id)/send",
            method: "POST",
            body: body,
            contentType: "multipart/form-data; boundary=\(boundary)"
        )
        if let status = sent["status"] as? String, status != "uploaded" {
            throw NoteError(message: "图片上传未完成（\(status)）。请稍后重试。")
        }
        return id
    }
}
