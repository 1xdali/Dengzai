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
    /// 收好后清掉本机留存：历史归档（旧版本留下的 Saved/）与粘贴的图片。
    func purgeLocalCopies() throws {
        for folder in [directory.appendingPathComponent("Saved", isDirectory: true), media] {
            guard FileManager.default.fileExists(atPath: folder.path) else { continue }
            try FileManager.default.removeItem(at: folder)
        }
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

    /// 本地图片在 `deferLocalImages` 时先占位（`localImageKey`），等真正要发送那一批再上传。
    static let localImageKey = "__local_image"

    static func children(_ blocks: [NoteBlock], uploads: [String: String] = [:], deferLocalImages: Bool = false) throws -> [[String: Any]] {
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
                    result.append(uploadedImage(upload))
                } else if deferLocalImages {
                    result.append(["object": "block", "type": "image", localImageKey: path])
                } else {
                    throw NoteError(message: "找不到本地图片 \(path)，请重新粘贴后再保存。")
                }
            }
        }
        return result
    }

    static func uploadedImage(_ uploadID: String) -> [String: Any] {
        ["object": "block", "type": "image", "image": ["type": "file_upload", "file_upload": ["id": uploadID]]]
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
    /// Notion 单次请求最多 100 个子块；体积再留余量，避免 500KB 上限。
    static let maxBlocksPerRequest = 100
    static let maxBytesPerRequest = 400_000

    /// 校验标题与链接，生成页面属性。
    static func properties(_ draft: Draft) throws -> [String: Any] {
        guard !draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw NoteError(message: "先写下一点感想，再保存。") }
        let title = resolvedTitle(draft)
        guard !title.isEmpty, title.utf16.count <= 2000 else { throw NoteError(message: "标题不能超过 2,000 字符。") }
        let link = draft.link.trimmingCharacters(in: .whitespacesAndNewlines)
        if !link.isEmpty {
            guard link.utf16.count <= 2000, let url = URLComponents(string: link), ["https", "http"].contains(url.scheme?.lowercased() ?? ""), let host = url.host, !host.isEmpty else { throw NoteError(message: "请填写完整的 http 或 https 链接，或将链接留空。") }
        }
        return [
            "标题": ["title": rich(title)],
            "来源链接": ["url": link.isEmpty ? NSNull() : link as Any],
            "创建时间": ["date": ["start": ISO8601DateFormatter().string(from: draft.created)]],
            "草稿标识": ["rich_text": rich(draft.id)]
        ]
    }

    /// 标题留空时取正文第一行（去掉 # > - 等标记，最多 60 字）。
    static func resolvedTitle(_ draft: Draft) -> String {
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { return title }
        let first = draft.body.split(separator: "\n").lazy
            .map { $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#>-*+` ")) }
            .first { !$0.isEmpty } ?? ""
        return String(first.prefix(60))
    }

    /// 建页请求：属性 + 第一批子块。
    static func page(_ draft: Draft, children: [[String: Any]]) throws -> Data {
        let data = try JSONSerialization.data(withJSONObject: [
            "parent": ["type": "data_source_id", "data_source_id": Notebook.dataSource],
            "properties": try properties(draft),
            "children": children
        ])
        guard data.count < 490_000 else { throw NoteError(message: "单段内容超过 Notion 单次保存容量，请适当缩短。草稿已保留。") }
        return data
    }

    /// 追加请求：`PATCH blocks/{id}/children`。
    static func append(_ children: [[String: Any]]) throws -> Data {
        let data = try JSONSerialization.data(withJSONObject: ["children": children])
        guard data.count < 490_000 else { throw NoteError(message: "单段内容超过 Notion 单次保存容量，请适当缩短。草稿已保留。") }
        return data
    }

    /// 从 `start` 开始切出下一批：不超过 100 块，也不超过体积上限（至少 1 块）。
    static func nextBatch(_ children: [[String: Any]], from start: Int) -> Range<Int> {
        var end = start, bytes = 0
        while end < children.count, end - start < maxBlocksPerRequest {
            let size = (try? JSONSerialization.data(withJSONObject: children[end]).count) ?? 0
            if end > start, bytes + size > maxBytesPerRequest { break }
            bytes += size
            end += 1
        }
        return start..<end
    }

    /// 测试与小篇幅用：整篇正文一次成页（只取第一批）。
    static func make(_ draft: Draft, uploads: [String: String] = [:]) throws -> Data {
        _ = try properties(draft)
        let children = try NoteMarkup.children(NoteMarkup.parse(draft.body), uploads: uploads)
        return try page(draft, children: Array(children[nextBatch(children, from: 0)]))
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

struct NotionPage: Equatable {
    let id: String
    let url: String
}

protocol NotionSaving {
    func find(_ id: String) async throws -> NotionPage?
    func create(_ payload: Data) async throws -> NotionPage
    /// 页面已有的顶层子块数；续写时据此跳过已写入的部分，超时重试也不会重复。
    func childCount(_ pageID: String) async throws -> Int
    func append(_ pageID: String, children payload: Data) async throws
    func uploadFile(name: String, mime: String, data: Data) async throws -> String
}

struct NotionClient: NotionSaving {
    let token: String
    var session: URLSession = .shared
    let version = "2025-09-03"
    /// 429 限流时按 Retry-After 等待后重发的次数；429 表示请求未被处理，重发不会重复写入。
    var rateLimitRetries = 2

    func request(_ path: String, method: String = "GET", body: Data? = nil, contentType: String = "application/json") async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "https://api.notion.com/v1/" + path)!)
        request.httpMethod = method
        request.timeoutInterval = 60
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(version, forHTTPHeaderField: "Notion-Version")
        if body != nil { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        request.httpBody = body
        var attempt = 0
        var (data, response) = try await session.data(for: request)
        while let http = response as? HTTPURLResponse, http.statusCode == 429, attempt < rateLimitRetries {
            attempt += 1
            let wait = Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? Double(attempt)
            try await Task.sleep(nanoseconds: UInt64(min(10, max(0.5, wait)) * 1_000_000_000))
            (data, response) = try await session.data(for: request)
        }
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

    func find(_ id: String) async throws -> NotionPage? {
        let body = try JSONSerialization.data(withJSONObject: ["filter": ["property": "草稿标识", "rich_text": ["equals": id]], "page_size": 2])
        let result = try await request("data_sources/\(Notebook.dataSource)/query", method: "POST", body: body)
        guard let rows = result["results"] as? [[String: Any]] else { throw NoteError(message: "无法确认 Notion 中的保存记录。") }
        guard let row = rows.first else { return nil }
        guard let page = Self.page(row) else { throw NoteError(message: "已找到记录，但无法读取其地址。") }
        return page
    }

    func create(_ payload: Data) async throws -> NotionPage {
        let result = try await request("pages", method: "POST", body: payload)
        guard let page = Self.page(result) else { throw NoteError(message: "保存响应不完整，请确认保存结果。") }
        return page
    }

    func childCount(_ pageID: String) async throws -> Int {
        var count = 0
        var cursor: String?
        repeat {
            var path = "blocks/\(pageID)/children?page_size=100"
            if let cursor { path += "&start_cursor=" + cursor }
            let result = try await request(path)
            count += (result["results"] as? [Any])?.count ?? 0
            cursor = (result["has_more"] as? Bool == true) ? result["next_cursor"] as? String : nil
        } while cursor != nil
        return count
    }

    func append(_ pageID: String, children payload: Data) async throws {
        _ = try await request("blocks/\(pageID)/children", method: "PATCH", body: payload)
    }

    private static func page(_ object: [String: Any]) -> NotionPage? {
        guard let id = object["id"] as? String, let url = object["url"] as? String else { return nil }
        return NotionPage(id: id, url: url)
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
