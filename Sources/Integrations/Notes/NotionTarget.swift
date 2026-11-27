import Foundation

struct NotionTarget: Codable, Equatable {
    var dataSource: String
    var name: String
    var titleProperty: String
    var linkProperty: String?
    // Only old, already pending drafts use the original metadata protocol.
    var legacyMetadata = false

    static let legacy = NotionTarget(dataSource: Notebook.dataSource, name: "学习笔记", titleProperty: "标题", linkProperty: "来源链接", legacyMetadata: true)
    static let preferenceKey = "Dengzai.NotionTarget"
    static func load(defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: preferenceKey), let target = try? JSONDecoder().decode(Self.self, from: data) else {
            return NotionTarget(dataSource: Notebook.dataSource, name: "学习笔记", titleProperty: "标题", linkProperty: nil)
        }
        return target
    }
    func persist(defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.preferenceKey) }
    }
    var url: String { "https://www.notion.so/" + dataSource.replacingOccurrences(of: "-", with: "") }

    static func identifier(_ input: String) throws -> String {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let path: String
        if let url = URLComponents(string: value), let scheme = url.scheme {
            guard ["https", "http"].contains(scheme.lowercased()), let host = url.host,
                  host == "notion.so" || host.hasSuffix(".notion.so") || host.hasSuffix(".notion.site") else {
                throw NoteError(message: L("请粘贴 Notion 数据库链接或 ID。"))
            }
            path = url.path
        } else { path = value }
        let pattern = "([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}|[0-9a-fA-F]{32})$"
        guard let range = path.range(of: pattern, options: .regularExpression) else { throw NoteError(message: L("无法识别数据库 ID，请复制数据库链接。")) }
        let raw = String(path[range]).replacingOccurrences(of: "-", with: "")
        let chunks = [8, 4, 4, 4, 12]
        var offset = raw.startIndex
        return chunks.map { length in
            let end = raw.index(offset, offsetBy: length)
            defer { offset = end }
            return String(raw[offset..<end]).lowercased()
        }.joined(separator: "-")
    }
    static func schema(_ object: [String: Any]) throws -> Self {
        guard let id = object["id"] as? String,
              let properties = object["properties"] as? [String: [String: Any]],
              let title = properties.first(where: { $0.value["type"] as? String == "title" }) else {
            throw NoteError(message: L("无法读取目标库的标题列，请确认这是数据库。"))
        }
        let name = (object["title"] as? [[String: Any]] ?? []).map { ($0["plain_text"] as? String) ?? (($0["text"] as? [String: Any])?["content"] as? String ?? "") }.joined()
        // Notion calls link-valued properties `url`; names are user-defined.
        // Stable property IDs keep the destination deterministic if there are several.
        let link = properties.compactMap { name, field -> String? in
            guard field["type"] as? String == "url" else { return nil }
            return field["id"] as? String ?? name
        }.sorted().first
        return Self(dataSource: id, name: name.isEmpty ? L("Notion 数据库") : name,
                    titleProperty: title.value["id"] as? String ?? title.key,
                    linkProperty: link)
    }
}

/// Search results contain display names; the full schema is fetched only on selection.
struct NotionTargetChoice: Identifiable, Equatable {
    let id: String
    let name: String
    let url: String?
}
