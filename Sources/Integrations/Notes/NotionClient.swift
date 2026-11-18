import Foundation

struct APIError: LocalizedError {
    let status: Int
    var retryBlocked = false
    var definitelyRejected: Bool { [400, 401, 403, 404, 413, 422, 429, 529].contains(status) }
    var errorDescription: String? {
        switch status {
        case 401: return "Notion 密钥无效，请在连接设置中更新。"
        case 403, 404: return "无法访问目标库。请在 Notion 数据库的「连接」中添加你的集成。"
        case 429: return retryBlocked ? "Notion API 访问被限制，请检查集成的状态。草稿已保留。" : "Notion 暂时限流，请稍后再点击保存。草稿已保留。"
        case 529: return "Notion 暂时繁忙，请稍后再保存。草稿已保留。"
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
    func destination() async throws -> NotionTarget
    func targeting(_ target: NotionTarget) -> any NotionSaving
    func find(_ id: String) async throws -> NotionPage?
    func create(_ payload: Data) async throws -> NotionPage
    /// 页面已有的顶层子块数；续写时据此跳过已写入的部分，超时重试也不会重复。
    func childCount(_ pageID: String) async throws -> Int
    func append(_ pageID: String, children payload: Data) async throws
    func uploadFile(name: String, mime: String, data: Data) async throws -> String
}

extension NotionSaving {
    func destination() async throws -> NotionTarget { .legacy }
    func targeting(_ target: NotionTarget) -> any NotionSaving { self }
}

struct NotionClient: NotionSaving {
    let token: String
    var session: URLSession = .shared
    var target: NotionTarget = .legacy
    let version = "2025-09-03"
    /// Retry only explicit 429/529 rejection/overload responses, not ambiguous write failures.
    var rateLimitRetries = 2
    var waitForRetry: (TimeInterval) async throws -> Void = HTTPRetryAfter.wait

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
        func blocked(_ data: Data) -> Bool {
            let error = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            return (error?["additional_data"] as? [String: Any])?["rate_limit_reason"] as? String == "public_api_request_blocked"
        }
        // 读取类请求可安全重放，额外重试临时 5xx；写入遇到 5xx 结果不明，仍交给保存检查点核对。
        let readOnly = method == "GET" || path == "search" || path.hasSuffix("/query")
        func retryable(_ status: Int) -> Bool {
            [429, 529].contains(status) || (readOnly && [500, 502, 503, 504].contains(status))
        }
        while let http = response as? HTTPURLResponse, retryable(http.statusCode),
              !blocked(data), attempt < rateLimitRetries {
            attempt += 1
            let wait = HTTPRetryAfter.delay(http.value(forHTTPHeaderField: "Retry-After"), fallback: pow(2, Double(attempt - 1)))
            try await waitForRetry(max(0.5, wait))
            (data, response) = try await session.data(for: request)
        }
        guard let http = response as? HTTPURLResponse else { throw NoteError(message: "未收到 Notion 响应，请稍后确认保存结果。") }
        guard (200..<300).contains(http.statusCode) else { throw APIError(status: http.statusCode, retryBlocked: blocked(data)) }
        if data.isEmpty { return [:] }
        guard let result = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw NoteError(message: "Notion 响应无法识别。") }
        return result
    }

    func targeting(_ target: NotionTarget) -> any NotionSaving {
        var copy = self; copy.target = target; return copy
    }

    func destination() async throws -> NotionTarget {
        if target.legacyMetadata { return target }
        return try NotionTarget.schema(await request("data_sources/" + target.dataSource))
    }

    func availableTargets() async throws -> [NotionTargetChoice] {
        var choices: [NotionTargetChoice] = []
        var ids = Set<String>(), cursors = Set<String>()
        var cursor: String?
        repeat {
            try Task.checkCancellation()
            var body: [String: Any] = ["filter": ["property": "object", "value": "data_source"], "page_size": 100]
            if let cursor { body["start_cursor"] = cursor }
            let result = try await request("search", method: "POST", body: JSONSerialization.data(withJSONObject: body))
            guard let rows = result["results"] as? [[String: Any]], let more = result["has_more"] as? Bool else {
                throw NoteError(message: "无法完整读取目标库列表，请重试。")
            }
            for row in rows {
                guard row["object"] as? String == "data_source",
                      row["archived"] as? Bool != true, row["in_trash"] as? Bool != true,
                      let id = row["id"] as? String, ids.insert(id).inserted else { continue }
                let name = (row["title"] as? [[String: Any]] ?? []).map {
                    $0["plain_text"] as? String ?? (($0["text"] as? [String: Any])?["content"] as? String ?? "")
                }.joined()
                let parent = (row["parent"] as? [String: Any])?["database_id"] as? String
                let url = row["url"] as? String ?? parent.map { "https://www.notion.so/" + $0.replacingOccurrences(of: "-", with: "") }
                choices.append(NotionTargetChoice(id: id, name: name.isEmpty ? "未命名数据库" : name, url: url))
            }
            if more {
                guard let next = result["next_cursor"] as? String, !next.isEmpty, cursors.insert(next).inserted else {
                    throw NoteError(message: "目标库列表分页异常，请重试。")
                }
                cursor = next
            } else { cursor = nil }
        } while cursor != nil
        return choices.sorted { $0.name == $1.name ? $0.id < $1.id : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func resolveTarget(_ input: String) async throws -> NotionTarget {
        let id = try NotionTarget.identifier(input)
        let database: [String: Any]
        do { database = try await request("databases/" + id) }
        catch let error as APIError where error.status == 404 {
            return try NotionTarget.schema(await request("data_sources/" + id))
        }
        guard let sources = database["data_sources"] as? [[String: Any]], !sources.isEmpty else {
            throw NoteError(message: "目标库没有可用的数据源。")
        }
        guard sources.count == 1, let source = sources.first?["id"] as? String else {
            throw NoteError(message: "这个库有多个数据源，请粘贴要使用的数据源 ID。")
        }
        return try NotionTarget.schema(await request("data_sources/" + source))
    }

    func checkConnection() async throws { _ = try NotionTarget.schema(await request("data_sources/" + target.dataSource)) }

    func find(_ id: String) async throws -> NotionPage? {
        guard target.legacyMetadata else { return nil }
        let body = try JSONSerialization.data(withJSONObject: ["filter": ["property": "草稿标识", "rich_text": ["equals": id]], "page_size": 2])
        let result = try await request("data_sources/\(target.dataSource)/query", method: "POST", body: body)
        guard let rows = result["results"] as? [[String: Any]] else { throw NoteError(message: "无法确认 Notion 中的保存记录。") }
        guard rows.count <= 1 else { throw NoteError(message: "Notion 中存在多篇相同草稿标识的笔记，请先核对。原文已保留。") }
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
        var seen = Set<String>()
        repeat {
            var path = "blocks/\(pageID)/children?page_size=100"
            if let cursor { path += "&start_cursor=" + cursor }
            let result = try await request(path)
            guard let rows = result["results"] as? [[String: Any]], let more = result["has_more"] as? Bool else {
                throw NoteError(message: "无法完整核对 Notion 中的内容，原文已保留。")
            }
            count += rows.count
            if more {
                guard let next = result["next_cursor"] as? String, !next.isEmpty, seen.insert(next).inserted else {
                    throw NoteError(message: "Notion 分页响应不完整，已暂停续写。原文已保留。")
                }
                cursor = next
            } else { cursor = nil }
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
        try MediaFiles.validateSize(data.count)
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
