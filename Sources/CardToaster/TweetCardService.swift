import AppKit
import Foundation

enum TweetCardTheme: String, Codable, CaseIterable, Equatable, Identifiable {
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .light: return L("纯白")
        case .dark: return L("纯黑")
        }
    }

    var toggled: TweetCardTheme { self == .light ? .dark : .light }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? "light"
        self = TweetCardTheme(rawValue: raw) ?? .light
    }

    static let lastSelectedKey = "Dengzai.CardToaster.LastTweetTheme"
    static var lastSelected: TweetCardTheme {
        get { UserDefaults.standard.string(forKey: lastSelectedKey).flatMap(TweetCardTheme.init) ?? .light }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: lastSelectedKey) }
    }
}

struct TweetQuotedPayload: Codable, Equatable {
    let authorName: String
    let authorHandle: String
    let avatarFilename: String?
    let verifiedType: String?
    let text: String
    let mediaFilenames: [String]
}

struct TweetCardPayload: Codable, Equatable {
    let tweetID: String
    let sourceURL: String
    let authorName: String
    let authorHandle: String
    let avatarFilename: String?
    let verifiedType: String?
    let publishedAt: Date?
    let text: String
    let replies: Int
    let retweets: Int
    let likes: Int
    let views: Int?
    let bookmarks: Int?
    let theme: TweetCardTheme
    let quoted: TweetQuotedPayload?

    func withTheme(_ next: TweetCardTheme) -> TweetCardPayload {
        TweetCardPayload(
            tweetID: tweetID,
            sourceURL: sourceURL,
            authorName: authorName,
            authorHandle: authorHandle,
            avatarFilename: avatarFilename,
            verifiedType: verifiedType,
            publishedAt: publishedAt,
            text: text,
            replies: replies,
            retweets: retweets,
            likes: likes,
            views: views,
            bookmarks: bookmarks,
            theme: next,
            quoted: quoted
        )
    }
}

struct FetchedTweetQuoted: Equatable {
    let authorName: String
    let authorHandle: String
    let avatarImage: NSImage?
    let verifiedType: String?
    let text: String
    let mediaImages: [NSImage]
}

struct FetchedTweetProfile: Equatable {
    let authorName: String
    let authorHandle: String
    let avatarImage: NSImage?
    let verifiedType: String?
}

struct FetchedTweetCard: Equatable {
    let tweetID: String
    let sourceURL: String
    let authorName: String
    let authorHandle: String
    let avatarImage: NSImage?
    let verifiedType: String?
    let publishedAt: Date?
    let text: String
    let replies: Int
    let retweets: Int
    let likes: Int
    let views: Int?
    let bookmarks: Int?
    let mediaImages: [NSImage]
    let quoted: FetchedTweetQuoted?

    static func manual(
        sourceURL: String,
        authorName: String,
        authorHandle: String,
        text: String,
        avatarImage: NSImage? = nil,
        verifiedType: String? = nil,
        mediaImages: [NSImage] = []
    ) -> FetchedTweetCard {
        let trimmedURL = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsedID = TweetURLParser.extractTweetID(from: trimmedURL)
        let cleanedHandle = authorHandle
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        let cleanedName = authorName.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedHandle = cleanedHandle.isEmpty ? "x" : cleanedHandle
        let resolvedName = cleanedName.isEmpty ? resolvedHandle : cleanedName
        let resolvedURL: String = {
            if !trimmedURL.isEmpty { return trimmedURL }
            if let parsedID { return "https://x.com/\(resolvedHandle)/status/\(parsedID)" }
            return "https://x.com/\(resolvedHandle)"
        }()
        return FetchedTweetCard(
            tweetID: parsedID ?? "manual-\(UUID().uuidString.prefix(8))",
            sourceURL: resolvedURL,
            authorName: resolvedName,
            authorHandle: resolvedHandle,
            avatarImage: avatarImage,
            verifiedType: verifiedType,
            publishedAt: Date(),
            text: text.trimmingCharacters(in: .whitespacesAndNewlines),
            replies: 0,
            retweets: 0,
            likes: 0,
            views: nil,
            bookmarks: nil,
            mediaImages: mediaImages,
            quoted: nil
        )
    }
}

struct TweetCardAssetBundle {
    let avatar: NSImage?
    let media: [NSImage]
    let quotedAvatar: NSImage?
    let quotedMedia: [NSImage]

    static let empty = TweetCardAssetBundle(avatar: nil, media: [], quotedAvatar: nil, quotedMedia: [])
}

enum TweetFetchError: LocalizedError, Equatable {
    case invalidURL
    case notFound
    case networkFailure(String)
    case emptyContent

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return L("请输入有效的 X / Twitter 推文链接")
        case .notFound:
            return L("未找到该推文，可能是私密账号、已删除或受限内容")
        case .networkFailure(let detail):
            return detail.isEmpty ? L("获取推文失败，请检查网络连接后重试") : detail
        case .emptyContent:
            return L("该推文没有可展示的正文或图片内容")
        }
    }
}

enum TweetURLParser {
    private static let supportedHosts: Set<String> = [
        "x.com", "www.x.com", "mobile.x.com",
        "twitter.com", "www.twitter.com", "mobile.twitter.com",
        "fxtwitter.com", "www.fxtwitter.com",
        "vxtwitter.com", "www.vxtwitter.com",
        "fixupx.com", "www.fixupx.com",
        "fixvx.com", "www.fixvx.com"
    ]

    /// Extracts a numeric Tweet ID from a pasted X/Twitter URL or text containing one.
    static func extractTweetID(from rawInput: String) -> String? {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let direct = parseURL(trimmed) { return direct }
        // Allow text that includes a URL (e.g. shared text + link)
        for token in trimmed.components(separatedBy: .whitespacesAndNewlines) {
            if let found = parseURL(token) { return found }
        }
        return nil
    }

    /// Extracts the @handle (without leading @) from a pasted X/Twitter status URL when present.
    static func extractHandle(from rawInput: String) -> String? {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let direct = parseHandle(trimmed) { return direct }
        for token in trimmed.components(separatedBy: .whitespacesAndNewlines) {
            if let found = parseHandle(token) { return found }
        }
        return nil
    }

    private static let reservedPathSegments: Set<String> = ["i", "web", "intent", "home", "search", "explore", "status", "statuses"]

    private static func parseHandle(_ candidate: String) -> String? {
        let normalized = candidate.hasPrefix("http://") || candidate.hasPrefix("https://")
            ? candidate
            : "https://\(candidate)"
        guard let url = URL(string: normalized),
              let host = url.host?.lowercased(),
              supportedHosts.contains(host) else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        guard let statusIdx = parts.firstIndex(where: { $0.lowercased() == "status" || $0.lowercased() == "statuses" }),
              statusIdx >= 1 else { return nil }
        let handle = parts[statusIdx - 1].trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        guard !handle.isEmpty, handle.count <= 30, !reservedPathSegments.contains(handle.lowercased()) else { return nil }
        return handle
    }

    private static func parseURL(_ candidate: String) -> String? {
        let normalized = candidate.hasPrefix("http://") || candidate.hasPrefix("https://")
            ? candidate
            : "https://\(candidate)"
        guard let url = URL(string: normalized),
              let host = url.host?.lowercased(),
              supportedHosts.contains(host) else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        guard let statusIdx = parts.firstIndex(where: { $0.lowercased() == "status" || $0.lowercased() == "statuses" }),
              statusIdx + 1 < parts.count else { return nil }
        let id = parts[statusIdx + 1]
        guard (5...25).contains(id.count), id.allSatisfy(\.isASCII), id.allSatisfy(\.isNumber) else { return nil }
        return id
    }
}

enum TweetCardFetcher {
    static let primaryHost = "api.fxtwitter.com"
    static let fallbackHost = "cdn.syndication.twimg.com"
    static let mediaHosts = ["pbs.twimg.com", "abs.twimg.com"]

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 14
        config.timeoutIntervalForResource = 25
        config.httpAdditionalHeaders = [
            "User-Agent": "Dengzai-macOS/1.0 (TweetCard)",
            "Accept": "application/json"
        ]
        return URLSession(configuration: config)
    }()

    static func fetch(from rawURL: String) async throws -> FetchedTweetCard {
        guard let tweetID = TweetURLParser.extractTweetID(from: rawURL) else {
            throw TweetFetchError.invalidURL
        }
        let parsed: ParsedTweetData
        do {
            parsed = try await fetchFromFxTwitter(tweetID: tweetID)
        } catch let error as TweetFetchError where error == .notFound {
            // Try syndication fallback before giving up
            if let fallback = try? await fetchFromSyndication(tweetID: tweetID) {
                parsed = fallback
            } else {
                throw error
            }
        } catch {
            if let fallback = try? await fetchFromSyndication(tweetID: tweetID) {
                parsed = fallback
            } else if let fetchError = error as? TweetFetchError {
                throw fetchError
            } else {
                throw TweetFetchError.networkFailure(L("获取推文失败，请检查网络或代理后重试"))
            }
        }

        let cleanText = cleanTweetText(parsed.text, hasMedia: !parsed.mediaURLs.isEmpty, hasQuote: parsed.quoted != nil)
        guard !cleanText.isEmpty || !parsed.mediaURLs.isEmpty || parsed.quoted != nil else {
            throw TweetFetchError.emptyContent
        }

        async let avatarImage = downloadImage(urlString: parsed.avatarURL)
        async let mediaImages = downloadImages(urlStrings: Array(parsed.mediaURLs.prefix(4)))
        async let quotedAvatar = downloadImage(urlString: parsed.quoted?.avatarURL)
        async let quotedMedia = downloadImages(urlStrings: Array((parsed.quoted?.mediaURLs ?? []).prefix(2)))

        let quoted: FetchedTweetQuoted?
        if let q = parsed.quoted {
            let qAvatar = await quotedAvatar
            let qMedia = await quotedMedia
            let qText = cleanTweetText(q.text, hasMedia: !qMedia.isEmpty, hasQuote: false)
            quoted = FetchedTweetQuoted(
                authorName: q.authorName,
                authorHandle: q.authorHandle,
                avatarImage: qAvatar,
                verifiedType: q.verifiedType,
                text: qText,
                mediaImages: qMedia
            )
        } else {
            quoted = nil
        }

        return FetchedTweetCard(
            tweetID: tweetID,
            sourceURL: parsed.sourceURL ?? "https://x.com/i/status/\(tweetID)",
            authorName: parsed.authorName,
            authorHandle: parsed.authorHandle,
            avatarImage: await avatarImage,
            verifiedType: parsed.verifiedType,
            publishedAt: parsed.publishedAt,
            text: cleanText,
            replies: max(0, parsed.replies),
            retweets: max(0, parsed.retweets),
            likes: max(0, parsed.likes),
            views: parsed.views,
            bookmarks: parsed.bookmarks,
            mediaImages: await mediaImages,
            quoted: quoted
        )
    }

    // MARK: - Structured intermediate model (internal for unit tests)

    struct ParsedQuotedData: Equatable {
        let authorName: String
        let authorHandle: String
        let avatarURL: String?
        let verifiedType: String?
        let text: String
        let mediaURLs: [String]
    }

    struct ParsedTweetData: Equatable {
        let tweetID: String
        let sourceURL: String?
        let authorName: String
        let authorHandle: String
        let avatarURL: String?
        let verifiedType: String?
        let publishedAt: Date?
        let text: String
        let replies: Int
        let retweets: Int
        let likes: Int
        let views: Int?
        let bookmarks: Int?
        let mediaURLs: [String]
        let quoted: ParsedQuotedData?
    }

    // MARK: - Public profile lookup (works for protected accounts too)

    struct ParsedProfileData: Equatable {
        let authorName: String
        let authorHandle: String
        let avatarURL: String?
        let verifiedType: String?
    }

    static func parseFxUserJSON(_ data: Data, fallbackHandle: String) -> ParsedProfileData? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let user = root["user"] as? [String: Any] else { return nil }
        let handle = ((user["screen_name"] as? String) ?? fallbackHandle).trimmingCharacters(in: .whitespacesAndNewlines)
        let name = ((user["name"] as? String) ?? handle).trimmingCharacters(in: .whitespacesAndNewlines)
        let avatarURL = upgradeAvatarURL(user["avatar_url"] as? String)
        let verifiedType = extractVerification(from: user)
        return ParsedProfileData(
            authorName: name.isEmpty ? handle : name,
            authorHandle: handle.isEmpty ? fallbackHandle : handle,
            avatarURL: avatarURL,
            verifiedType: verifiedType
        )
    }

    static func fetchProfile(handle rawHandle: String) async -> FetchedTweetProfile? {
        let cleaned = rawHandle
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        guard (1...30).contains(cleaned.count),
              cleaned.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }),
              let url = URL(string: "https://\(primaryHost)/\(cleaned)") else { return nil }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let parsed = parseFxUserJSON(data, fallbackHandle: cleaned) else { return nil }
            let avatar = await downloadImage(urlString: parsed.avatarURL)
            return FetchedTweetProfile(
                authorName: parsed.authorName,
                authorHandle: parsed.authorHandle,
                avatarImage: avatar,
                verifiedType: parsed.verifiedType
            )
        } catch {
            return nil
        }
    }

    // MARK: - Primary source: api.fxtwitter.com

    private static func fetchFromFxTwitter(tweetID: String) async throws -> ParsedTweetData {
        guard let url = URL(string: "https://\(primaryHost)/status/\(tweetID)") else {
            throw TweetFetchError.invalidURL
        }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse else {
            throw TweetFetchError.networkFailure(L("获取推文失败，请重试"))
        }
        if http.statusCode == 404 || http.statusCode == 401 {
            throw TweetFetchError.notFound
        }
        guard (200..<300).contains(http.statusCode) else {
            throw TweetFetchError.networkFailure(LF("推文服务返回状态码 %d", http.statusCode))
        }
        return try parseFxTwitterJSON(data, fallbackID: tweetID)
    }

    static func parseFxTwitterJSON(_ data: Data, fallbackID: String) throws -> ParsedTweetData {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tweet = root["tweet"] as? [String: Any] else {
            throw TweetFetchError.notFound
        }
        return try parseFxTweetObject(tweet, fallbackID: fallbackID)
    }

    private static func parseFxTweetObject(_ tweet: [String: Any], fallbackID: String) throws -> ParsedTweetData {
        let id = (tweet["id"] as? String) ?? fallbackID
        let author = tweet["author"] as? [String: Any] ?? [:]
        let authorName = (author["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "X User"
        let handle = ((author["screen_name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawAvatar = author["avatar_url"] as? String
        let avatarURL = upgradeAvatarURL(rawAvatar)
        let verifiedType = extractVerification(from: author)

        var text = (tweet["text"] as? String) ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let article = tweet["article"] as? [String: Any] {
            let title = (article["title"] as? String) ?? ""
            let preview = (article["preview_text"] as? String) ?? ""
            text = [title, preview].filter { !$0.isEmpty }.joined(separator: "\n\n")
        }

        let publishedAt: Date?
        if let ts = tweet["created_timestamp"] as? TimeInterval {
            publishedAt = Date(timeIntervalSince1970: ts)
        } else if let tsInt = tweet["created_timestamp"] as? Int {
            publishedAt = Date(timeIntervalSince1970: TimeInterval(tsInt))
        } else if let dateStr = tweet["created_at"] as? String {
            publishedAt = parseTwitterDate(dateStr)
        } else {
            publishedAt = nil
        }

        let mediaURLs = extractFxMediaURLs(from: tweet["media"] as? [String: Any])
        var quoted: ParsedQuotedData?
        if let quoteObj = tweet["quote"] as? [String: Any] {
            let qAuthor = quoteObj["author"] as? [String: Any] ?? [:]
            let qName = (qAuthor["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "X User"
            let qHandle = ((qAuthor["screen_name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let qAvatar = upgradeAvatarURL(qAuthor["avatar_url"] as? String)
            let qVerified = extractVerification(from: qAuthor)
            let qText = (quoteObj["text"] as? String) ?? ""
            let qMedia = extractFxMediaURLs(from: quoteObj["media"] as? [String: Any])
            quoted = ParsedQuotedData(
                authorName: qName,
                authorHandle: qHandle,
                avatarURL: qAvatar,
                verifiedType: qVerified,
                text: qText,
                mediaURLs: qMedia
            )
        }

        return ParsedTweetData(
            tweetID: id,
            sourceURL: tweet["url"] as? String,
            authorName: authorName,
            authorHandle: handle,
            avatarURL: avatarURL,
            verifiedType: verifiedType,
            publishedAt: publishedAt,
            text: text,
            replies: intValue(tweet["replies"]) ?? 0,
            retweets: intValue(tweet["retweets"]) ?? 0,
            likes: intValue(tweet["likes"]) ?? 0,
            views: intValue(tweet["views"]),
            bookmarks: intValue(tweet["bookmarks"]),
            mediaURLs: mediaURLs,
            quoted: quoted
        )
    }

    private static func extractFxMediaURLs(from media: [String: Any]?) -> [String] {
        guard let media else { return [] }
        var urls: [String] = []
        if let photos = media["photos"] as? [[String: Any]] {
            for photo in photos {
                if let u = photo["url"] as? String, !u.isEmpty { urls.append(u) }
            }
        }
        if urls.isEmpty, let videos = media["videos"] as? [[String: Any]] {
            for video in videos {
                if let thumb = video["thumbnail_url"] as? String, !thumb.isEmpty { urls.append(thumb) }
            }
        }
        if urls.isEmpty, let all = media["all"] as? [[String: Any]] {
            for item in all {
                if let u = (item["url"] as? String) ?? (item["thumbnail_url"] as? String),
                   u.contains("pbs.twimg.com") {
                    urls.append(u)
                }
            }
        }
        return urls
    }

    private static func extractVerification(from author: [String: Any]) -> String? {
        if let v = author["verification"] as? [String: Any] {
            if (v["verified"] as? Bool) == true {
                let raw = (v["type"] as? String)?.lowercased()
                return (raw == nil || raw == "individual") ? "blue" : raw
            }
        }
        if let verified = author["verified"] as? Bool, verified {
            return (author["verified_type"] as? String)?.lowercased() ?? "blue"
        }
        if let isBlue = author["is_blue_verified"] as? Bool, isBlue {
            return "blue"
        }
        return nil
    }

    // MARK: - Fallback source: cdn.syndication.twimg.com

    private static func fetchFromSyndication(tweetID: String) async throws -> ParsedTweetData {
        let token = syndicationToken(for: tweetID)
        guard let url = URL(string: "https://\(fallbackHost)/tweet-result?id=\(tweetID)&lang=zh-cn&token=\(token)") else {
            throw TweetFetchError.invalidURL
        }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw TweetFetchError.notFound
        }
        return try parseSyndicationJSON(data, fallbackID: tweetID)
    }

    static func parseSyndicationJSON(_ data: Data, fallbackID: String) throws -> ParsedTweetData {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = obj["text"] as? String else {
            throw TweetFetchError.notFound
        }
        let user = obj["user"] as? [String: Any] ?? [:]
        let name = (user["name"] as? String) ?? "X User"
        let handle = (user["screen_name"] as? String) ?? ""
        let avatar = upgradeAvatarURL(user["profile_image_url_https"] as? String)
        let verified = extractVerification(from: user)

        var mediaURLs: [String] = []
        if let mediaDetails = obj["mediaDetails"] as? [[String: Any]] {
            for item in mediaDetails {
                if let u = item["media_url_https"] as? String, !u.isEmpty { mediaURLs.append(u) }
            }
        }
        if mediaURLs.isEmpty, let photos = obj["photos"] as? [[String: Any]] {
            for item in photos {
                if let u = item["url"] as? String, !u.isEmpty { mediaURLs.append(u) }
            }
        }

        let publishedAt: Date? = (obj["created_at"] as? String).flatMap(parseISOOrTwitterDate)
        var quoted: ParsedQuotedData?
        if let qObj = obj["quoted_tweet"] as? [String: Any] {
            let qUser = qObj["user"] as? [String: Any] ?? [:]
            var qMedia: [String] = []
            if let qDetails = qObj["mediaDetails"] as? [[String: Any]] {
                qMedia = qDetails.compactMap { $0["media_url_https"] as? String }
            }
            quoted = ParsedQuotedData(
                authorName: (qUser["name"] as? String) ?? "X User",
                authorHandle: (qUser["screen_name"] as? String) ?? "",
                avatarURL: upgradeAvatarURL(qUser["profile_image_url_https"] as? String),
                verifiedType: extractVerification(from: qUser),
                text: (qObj["text"] as? String) ?? "",
                mediaURLs: qMedia
            )
        }

        return ParsedTweetData(
            tweetID: (obj["id_str"] as? String) ?? fallbackID,
            sourceURL: "https://x.com/\(handle.isEmpty ? "i" : handle)/status/\(fallbackID)",
            authorName: name,
            authorHandle: handle,
            avatarURL: avatar,
            verifiedType: verified,
            publishedAt: publishedAt,
            text: text,
            replies: intValue(obj["conversation_count"]) ?? 0,
            retweets: intValue(obj["retweet_count"]) ?? 0,
            likes: intValue(obj["favorite_count"]) ?? 0,
            views: nil,
            bookmarks: nil,
            mediaURLs: mediaURLs,
            quoted: quoted
        )
    }

    private static func syndicationToken(for id: String) -> String {
        guard let numeric = Double(id) else { return "0" }
        let value = (numeric / 1e15) * Double.pi
        return String(format: "%.6f", value).replacingOccurrences(of: ".", with: "").replacingOccurrences(of: "0", with: "")
    }

    // MARK: - Helpers

    private static func intValue(_ any: Any?) -> Int? {
        if let i = any as? Int { return i }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s) }
        return nil
    }

    private static func upgradeAvatarURL(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        return raw.replacingOccurrences(of: "_normal.", with: "_400x400.")
    }

    private static func parseTwitterDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE MMM dd HH:mm:ss Z yyyy"
        return formatter.date(from: value)
    }

    private static func parseISOOrTwitterDate(_ value: String) -> Date? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: value) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: value) { return d }
        return parseTwitterDate(value)
    }

    static func cleanTweetText(_ raw: String, hasMedia: Bool, hasQuote: Bool) -> String {
        var decoded = raw
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
        // Strip trailing t.co link when media or quote is attached
        if hasMedia || hasQuote {
            if let regex = try? NSRegularExpression(pattern: #"\s*https://t\.co/[A-Za-z0-9]+\s*$"#) {
                let range = NSRange(decoded.startIndex..<decoded.endIndex, in: decoded)
                decoded = regex.stringByReplacingMatches(in: decoded, range: range, withTemplate: "")
            }
        }
        return decoded.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isAllowedMediaURL(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return mediaHosts.contains(host) || host.hasSuffix(".twimg.com")
    }

    private static func downloadImageData(urlString: String?) async -> Data? {
        guard let urlString, let url = URL(string: urlString), isAllowedMediaURL(url) else { return nil }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  data.count <= 8 * 1024 * 1024 else { return nil }
            return data
        } catch {
            return nil
        }
    }

    private static func downloadImage(urlString: String?) async -> NSImage? {
        guard let data = await downloadImageData(urlString: urlString) else { return nil }
        return NSImage(data: data)
    }

    private static func downloadImages(urlStrings: [String]) async -> [NSImage] {
        guard !urlStrings.isEmpty else { return [] }
        let indexedData = await withTaskGroup(of: (Int, Data?).self, returning: [(Int, Data)].self) { group in
            for (idx, urlStr) in urlStrings.enumerated() {
                group.addTask { (idx, await downloadImageData(urlString: urlStr)) }
            }
            var out: [(Int, Data)] = []
            for await (idx, data) in group {
                if let data { out.append((idx, data)) }
            }
            return out
        }
        return indexedData.sorted { $0.0 < $1.0 }.compactMap { NSImage(data: $0.1) }
    }
}
