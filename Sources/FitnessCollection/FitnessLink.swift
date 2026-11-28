import Foundation

enum FitnessLink: LocalizedError {
    case invalid, unresolved

    var errorDescription: String? {
        switch self {
        case .invalid: return L("请粘贴包含抖音 HTTPS 作品链接的分享文案。")
        case .unresolved: return L("无法解析这条抖音作品链接，请检查链接或稍后再试。")
        }
    }

    private static let pattern = try! NSRegularExpression(pattern: #"https?://[^\s，。！？、；：）】》〉」』<>"]+"#, options: .caseInsensitive)
    private static let playHost = "open.douyin.com"
    private static let shortHost = "v.douyin.com"
    private static let shareHost = "www.iesdouyin.com"
    private static let videoHosts = ["www.douyin.com", "douyin.com"]
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 22
        return URLSession(configuration: config)
    }()

    static func resolve(_ text: String) async throws -> String {
        guard let link = shareURL(text) else { throw FitnessLink.invalid }
        do {
            let id: String
            if let directID = videoID(link) { id = directID } else { id = try await followShortLink(link) }
            try await confirmPublicVideo(id)
            return id
        } catch {
            try Task.checkCancellation()
            throw (error as? FitnessLink) ?? FitnessLink.unresolved
        }
    }

    private static func followShortLink(_ link: URL) async throws -> String {
        guard link.host?.lowercased() == shortHost else { throw FitnessLink.invalid }
        var request = URLRequest(url: link)
        request.httpMethod = "HEAD"
        let redirects = Redirects()
        let (_, response) = try await session.data(for: request, delegate: redirects)
        try Task.checkCancellation()
        if let id = redirects.videoID { return id }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let url = http.url, let id = videoID(url) else { throw FitnessLink.unresolved }
        return id
    }

    private static func confirmPublicVideo(_ id: String) async throws {
        struct Reply: Decodable {
            struct Payload: Decodable { let iframe_code: String? }
            let err_no: Int
            let data: Payload?
        }
        let url = URL(string: "https://\(playHost)/api/douyin/v1/video/get_iframe_by_video?video_id=\(id)")!
        let (data, response) = try await session.data(for: URLRequest(url: url), delegate: Redirects())
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url == url,
              let reply = try? JSONDecoder().decode(Reply.self, from: data), reply.err_no == 0,
              let iframe = reply.data?.iframe_code, let embedded = shareURL(iframe), videoID(embedded) == id else {
            throw FitnessLink.unresolved
        }
    }

    static func shareURL(_ text: String) -> URL? {
        pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).lazy.compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let trimmed = text[range].trimmingCharacters(in: CharacterSet(charactersIn: ".,!?;:)]}"))
            guard let url = URL(string: trimmed), allowed(url),
                  url.host?.lowercased() == shortHost || videoID(url) != nil else { return nil }
            return url
        }.first
    }

    static func videoID(_ url: URL) -> String? {
        guard allowed(url), let host = url.host?.lowercased() else { return nil }
        let id: String?
        let parts = url.path.split(separator: "/")
        if videoHosts.contains(host), parts.count == 2, parts[0] == "video" {
            id = String(parts[1])
        } else if host == playHost, url.path == "/player/video" {
            id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "vid" }?.value
        } else {
            return nil
        }
        return id.flatMap { isVideoID($0) ? $0 : nil }
    }

    static func isVideoID(_ id: String) -> Bool {
        (1...24).contains(id.utf8.count) && id.utf8.allSatisfy { (48...57).contains($0) }
    }

    static func playerURL(_ id: String) -> URL? {
        guard isVideoID(id) else { return nil }
        return URL(string: "https://\(playHost)/player/video?vid=\(id)&autoplay=0&mode=pc")
    }

    private static func allowed(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443, let host = url.host?.lowercased() else { return false }
        return videoHosts.contains(host) || host == shortHost || host == playHost ||
            (host == shareHost && url.path.hasPrefix("/share/video/"))
    }

    private final class Redirects: NSObject, URLSessionTaskDelegate {
        private let lock = NSLock()
        private var resolvedID: String?
        var videoID: String? { lock.withLock { resolvedID } }

        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            guard let url = request.url, FitnessLink.allowed(url) else { completionHandler(nil); return }
            if let id = FitnessLink.videoID(url) {
                lock.withLock { resolvedID = id }
                completionHandler(nil)
                return
            }
            var redirected = request
            redirected.httpMethod = "HEAD"
            completionHandler(redirected)
        }
    }
}
