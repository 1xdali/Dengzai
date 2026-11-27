import Foundation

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
    /// Notion 按 UTF-16 计 2000 上限；留余量，并按字形簇切分，避免拆坏 emoji 组合。
    static let chunkLimit = 1600
    static func chunks(_ text: String, limit: Int = chunkLimit) -> [String] {
        var parts = [String](), part = "", size = 0
        for character in text {
            let value = String(character)
            if size + value.utf16.count > limit, !part.isEmpty { parts.append(part); part = ""; size = 0 }
            part += value; size += value.utf16.count
        }
        if !part.isEmpty { parts.append(part) }
        return parts
    }
    /// Notion 单次请求最多 100 个子块；体积再留余量，避免 500KB 上限。
    static let maxBlocksPerRequest = 100
    static let maxBytesPerRequest = 400_000

    /// 校验标题与链接，生成页面属性。
    static func properties(_ draft: Draft, target: NotionTarget = .legacy) throws -> [String: Any] {
        guard !draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw NoteError(message: L("先写下一点感想，再保存。")) }
        let title = resolvedTitle(draft)
        guard !title.isEmpty, title.utf16.count <= 2000 else { throw NoteError(message: L("标题不能超过 2,000 字符。")) }
        let link = target.linkProperty == nil ? "" : draft.link.trimmingCharacters(in: .whitespacesAndNewlines)
        if !link.isEmpty {
            guard link.utf16.count <= 2000, let url = URLComponents(string: link), ["https", "http"].contains(url.scheme?.lowercased() ?? ""), let host = url.host, !host.isEmpty else { throw NoteError(message: L("请填写完整的 http 或 https 链接，或将链接留空。")) }
        }
        var result: [String: Any] = [target.titleProperty: ["title": rich(title)]]
        if let property = target.linkProperty { result[property] = ["url": link.isEmpty ? NSNull() : link as Any] }
        if target.legacyMetadata {
            result["创建时间"] = ["date": ["start": ISO8601DateFormatter().string(from: draft.created)]]
            result["草稿标识"] = ["rich_text": rich(draft.id)]
        }
        return result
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
    static func page(_ draft: Draft, children: [[String: Any]], target: NotionTarget = .legacy) throws -> Data {
        let data = try JSONSerialization.data(withJSONObject: [
            "parent": ["type": "data_source_id", "data_source_id": target.dataSource],
            "properties": try properties(draft, target: target),
            "children": children
        ])
        guard data.count < 490_000 else { throw NoteError(message: L("单段内容超过 Notion 单次保存容量，请适当缩短。草稿已保留。")) }
        return data
    }

    /// 追加请求：`PATCH blocks/{id}/children`。
    static func append(_ children: [[String: Any]]) throws -> Data {
        let data = try JSONSerialization.data(withJSONObject: ["children": children])
        guard data.count < 490_000 else { throw NoteError(message: L("单段内容超过 Notion 单次保存容量，请适当缩短。草稿已保留。")) }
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
