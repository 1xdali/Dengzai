import Foundation

enum FlomoError: LocalizedError {
    case rejected, unconfirmed

    var errorDescription: String? {
        switch self {
        case .rejected: return L("flomo 拒绝了保存。请检查记录 API 地址、会员状态或稍后重试。草稿已保留。")
        case .unconfirmed: return L("无法确认 flomo 是否已保存。请到 flomo 核对；灯仔不会自动重发。")
        }
    }
}

struct FlomoClient {
    static let home = URL(string: "https://v.flomoapp.com/")!
    static let setup = URL(string: "https://flomoapp.com/mine?source=incoming_webhook")!
    private let session: URLSession

    init(session: URLSession = URLSession(configuration: .ephemeral)) { self.session = session }

    static func endpoint(_ input: String) -> URL? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: value), parts.scheme == "https", parts.host == "flomoapp.com",
              parts.user == nil, parts.password == nil, parts.port == nil, parts.query == nil, parts.fragment == nil,
              parts.percentEncodedPath.range(of: #"^/iwh/[A-Za-z0-9_-]+/[A-Za-z0-9_-]+/$"#, options: .regularExpression) != nil,
              !value.contains(where: \.isWhitespace) else { return nil }
        return parts.url
    }

    static func content(for draft: Draft) throws -> String {
        let body = NoteMarkup.normalizedLines(draft.body).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { throw NoteError(message: L("请先填写正文。")) }
        guard NoteMarkup.localImagePaths(NoteMarkup.parse(body)).isEmpty else {
            throw NoteError(message: L("flomo 记录 API 不支持本地图片。原稿和图片已保留；请移除图片标记，或切换到 Apple 备忘录、Notion 或 Obsidian。"))
        }
        return body
    }

    func create(endpoint: URL, content: String) async throws {
        var request = URLRequest(url: endpoint, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["content": content])
        let (data, response): (Data, URLResponse)
        do { (data, response) = try await session.data(for: request, delegate: FlomoRedirectBlocker()) }
        catch { throw FlomoError.unconfirmed }
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw FlomoError.unconfirmed }
        let reply = try? JSONDecoder().decode(Reply.self, from: data)
        if (200..<300).contains(status), let reply {
            guard reply.code == 0 else { throw FlomoError.rejected }
        } else if [400, 401, 403, 404, 405, 410, 413, 415, 422, 429].contains(status) {
            throw FlomoError.rejected
        } else { throw FlomoError.unconfirmed }
    }

    private struct Reply: Decodable { let code: Int }
}

private final class FlomoRedirectBlocker: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
