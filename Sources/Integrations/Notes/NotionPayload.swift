import Foundation
enum Payload { static func rich(_ value: String) -> [[String: Any]] { plainText(value) }
    static func plainText(_ value: String) -> [[String: Any]] { [textToken(value)] }
    static func textToken(_ value: String, bold: Bool = false, italic: Bool = false, strike: Bool = false, code: Bool = false, link: String? = nil
    ) -> [String: Any] { var text: [String: Any] = ["content": value]
        if let link, !link.isEmpty { text["link"] = ["url": link] }
        return ["type": "text", "text": text, "annotations": ["bold": bold, "italic": italic, "strikethrough": strike, "underline": false, "code": code, "color": "default"]] }
    static let chunkLimit = 1600
    static func chunks(_ text: String, limit: Int = chunkLimit) -> [String] { var parts = [String](), part = "", size = 0
        for character in text { let value = String(character)
            if size + value.utf16.count > limit, !part.isEmpty { parts.append(part); part = ""; size = 0 }
            part += value; size += value.utf16.count }
        if !part.isEmpty { parts.append(part) }
        return parts }
    static let maxBlocksPerRequest = 100
    static let maxBytesPerRequest = 400_000
    private static let isoDateFormatter = ISO8601DateFormatter()
    static func properties(_ draft: Draft, target: NotionTarget = .legacy) throws -> [String: Any] { guard !draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw NoteError(message: L("先写下一点感想，再保存。")) }
        let title = resolvedTitle(draft); guard !title.isEmpty, title.utf16.count <= 2000 else { throw NoteError(message: L("标题不能超过 2,000 字符。")) }
        let link = target.linkProperty == nil ? "" : draft.link.trimmingCharacters(in: .whitespacesAndNewlines)
        if !link.isEmpty {
            guard link.utf16.count <= 2000, let url = URLComponents(string: link), ["https", "http"].contains(url.scheme?.lowercased() ?? ""), let host = url.host, !host.isEmpty else { throw NoteError(message: L("请填写完整的 http 或 https 链接，或将链接留空。")) }
        }
        var result: [String: Any] = [target.titleProperty: ["title": rich(title)]]
        if let property = target.linkProperty { result[property] = ["url": link.isEmpty ? NSNull() : link as Any] }
        if target.legacyMetadata { result["创建时间"] = ["date": ["start": Self.isoDateFormatter.string(from: draft.created)]]
            result["草稿标识"] = ["rich_text": rich(draft.id)] }
        return result }
    static func resolvedTitle(_ draft: Draft) -> String { let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { return title }
        let first = draft.body.split(separator: "\n").lazy.map { $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#>-*+` ")) }.first { !$0.isEmpty } ?? ""
        return String(first.prefix(60)) }
    static func page(_ draft: Draft, children: [[String: Any]], target: NotionTarget = .legacy) throws -> Data {
        let data = try JSONSerialization.data(withJSONObject: ["parent": ["type": "data_source_id", "data_source_id": target.dataSource], "properties": try properties(draft, target: target), "children": children])
        guard data.count < 490_000 else { throw NoteError(message: L("单段内容超过 Notion 单次保存容量，请适当缩短。草稿已保留。")) }
        return data }
    static func append(_ children: [[String: Any]]) throws -> Data { let data = try JSONSerialization.data(withJSONObject: ["children": children])
        guard data.count < 490_000 else { throw NoteError(message: L("单段内容超过 Notion 单次保存容量，请适当缩短。草稿已保留。")) }
        return data }
    static func nextBatch(_ children: [[String: Any]], from start: Int) -> Range<Int> { var end = start, bytes = 0
        while end < children.count, end - start < maxBlocksPerRequest { let size = (try? JSONSerialization.data(withJSONObject: children[end]).count) ?? 0
            if end > start, bytes + size > maxBytesPerRequest { break }
            bytes += size
            end += 1 }
        return start..<end }
    static func make(_ draft: Draft, uploads: [String: String] = [:]) throws -> Data { _ = try properties(draft)
        let children = try NoteMarkup.children(NoteMarkup.parse(draft.body), uploads: uploads)
        return try page(draft, children: Array(children[nextBatch(children, from: 0)])) } }
