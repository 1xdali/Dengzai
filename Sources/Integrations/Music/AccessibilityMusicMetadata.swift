import Foundation
import ImageIO
import SQLite3

struct MyGoTrack: Decodable {
    struct Artist: Decodable { let name: String }
    struct Album: Decodable { let imageUrl: String? }
    let id: String
    let source: String?
    let name: String
    let artists: [Artist]?
    let album: Album?

    var identity: String { (source ?? "") + "\u{0}" + id }
    var artist: String { (artists ?? []).map(\.name).joined(separator: ", ") }
    var cover: URL? {
        guard let image = album?.imageUrl else { return nil }
        let sized = image.replacingOccurrences(of: "{size}", with: "120")
            .replacingOccurrences(of: "%7Bsize%7D", with: "120", options: .caseInsensitive)
        return AccessibleMusicCover.webURL(sized)
    }

    private struct Session: Decodable {
        let queue: [MyGoTrack]
        let order: [Int]
        let at: Int
    }

    static let sessionURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/MyGo Music/session.json")

    static func current(in url: URL = sessionURL) -> Self? {
        let limit = 8 * 1024 * 1024
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        guard let data = try? file.read(upToCount: limit + 1), data.count <= limit else { return nil }
        return current(in: data)
    }

    static func current(in data: Data) -> Self? {
        guard let session = try? JSONDecoder().decode(Session.self, from: data),
              session.order.indices.contains(session.at) else { return nil }
        let index = session.order[session.at]
        return session.queue.indices.contains(index) ? session.queue[index] : nil
    }
}

/// MyGo replaces session.json atomically, so watch its directory rather than the old inode.
@MainActor final class MyGoSessionWatcher {
    private struct Stamp: Equatable {
        let inode: NSNumber
        let modified: Date

        init?(url: URL) {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let inode = attributes[.systemFileNumber] as? NSNumber,
                  let modified = attributes[.modificationDate] as? Date else { return nil }
            self.inode = inode
            self.modified = modified
        }
    }

    private let source: DispatchSourceFileSystemObject
    private var stamp: Stamp?

    init?(url: URL = MyGoTrack.sessionURL, onChange: @escaping @MainActor () -> Void) {
        let descriptor = open(url.deletingLastPathComponent().path, O_EVTONLY | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        stamp = Stamp(url: url)
        source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setCancelHandler { close(descriptor) }
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let next = Stamp(url: url)
                guard next != self.stamp else { return }
                self.stamp = next
                onChange()
            }
        }
        source.activate()
    }

    deinit { source.cancel() }
}

enum PodcastArtwork {
    static let libraryURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Group Containers/243LU875E5.groups.com.apple.podcasts/Documents/MTLibrary.sqlite")

    // The mini-player subtitle can be a duration rather than a show name.
    // Use an exact episode title only if it is unambiguous or the show also matches.
    static func covers(title: String, subtitle: String, in url: URL = libraryURL) -> [URL] {
        guard !title.isEmpty else { return [] }
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return [] }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        let sql = """
            SELECT P.ZTITLE, E.ZARTWORKTEMPLATEURL, P.ZARTWORKTEMPLATEURL, P.ZIMAGEURL
            FROM ZMTEPISODE E LEFT JOIN ZMTPODCAST P ON P.Z_PK = E.ZPODCAST
            WHERE E.ZTITLE = ?1 OR E.ZCLEANEDTITLE = ?1
            """
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_bind_text(statement, 1, title, -1, transient) == SQLITE_OK else { return [] }
        var matches = UniqueCovers()
        var showMatches = UniqueCovers()
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { break }
            guard result == SQLITE_ROW else { return [] }
            let show = sqlite3_column_text(statement, 0).map { String(cString: $0) }
            var covers: [URL] = []
            for column: Int32 in 1...3 {
                if let value = sqlite3_column_text(statement, column),
                   let cover = imageURL(String(cString: value)), !covers.contains(cover) {
                    covers.append(cover)
                }
            }
            matches.insert(covers)
            if !subtitle.isEmpty, show == subtitle { showMatches.insert(covers) }
        }
        let candidates = showMatches.first == nil ? matches : showMatches
        return candidates.ambiguous ? [] : candidates.first ?? []
    }

    private struct UniqueCovers {
        var first: [URL]?
        var ambiguous = false

        mutating func insert(_ covers: [URL]) {
            if let first { ambiguous = ambiguous || first != covers }
            else { first = covers }
        }
    }

    private static func imageURL(_ template: String) -> URL? {
        let sized = [("w", "120"), ("h", "120"), ("f", "jpg")].reduce(template) { url, entry in
            url.replacingOccurrences(of: "{\(entry.0)}", with: entry.1)
                .replacingOccurrences(of: "%7B\(entry.0)%7D", with: entry.1, options: .caseInsensitive)
        }
        guard !sized.contains("{"), !sized.lowercased().contains("%7b"),
              let url = AccessibleMusicCover.webURL(sized), let host = url.host,
              host.hasSuffix(".mzstatic.com") else { return nil }
        return url
    }
}

enum AccessibleMusicCover {
    static func webURL(_ raw: String) -> URL? {
        guard let url = URL(string: raw), url.scheme == "https", url.user == nil,
              url.password == nil, url.port == nil, let host = url.host?.lowercased(),
              host.range(of: #"\.[a-z][a-z0-9-]*$"#, options: .regularExpression) != nil,
              ![".local", ".localhost", ".internal", ".lan", ".home", ".test"].contains(where: host.hasSuffix)
        else { return nil }
        return url
    }

    private final class Redirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            guard let url = request.url, let next = AccessibleMusicCover.webURL(url.absoluteString),
                  next.host == task.originalRequest?.url?.host else { completionHandler(nil); return }
            completionHandler(request)
        }
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 5
        configuration.timeoutIntervalForResource = 5
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        return URLSession(configuration: configuration)
    }()

    static func download(_ urls: [URL]) async throws -> Data {
        let limit = 2 * 1024 * 1024
        for url in urls {
            try Task.checkCancellation()
            do {
                let (bytes, response) = try await session.bytes(from: url, delegate: Redirects())
                guard let response = response as? HTTPURLResponse, response.statusCode == 200,
                      response.expectedContentLength <= limit else { continue }
                var data = Data()
                for try await byte in bytes {
                    data.append(byte)
                    if data.count > limit { break }
                }
                if data.count <= limit, CGImageSourceCreateWithData(data as CFData, nil) != nil { return data }
            } catch {
                try Task.checkCancellation()
            }
        }
        return Data()
    }
}
