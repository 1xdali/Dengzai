import CryptoKit
import Foundation

struct OnlinePluginCatalog: Codable, Sendable {
    struct Envelope: Codable, Sendable { let payload: Data; let signature: Data }
    struct Entry: Codable, Sendable {
        let listing: PluginListing
        let api: Int
        let minimumBuild: Int
    }
    let sequence: Int
    let entries: [Entry]

    static let filename = "plugins.json"
    static let limit = 512 * 1024
    static let domain = Data("dengzai-plugin-catalog-v1\n".utf8)

    struct Source: Sendable {
        let url: URL
        let key: Curve25519.Signing.PublicKey
        let hostBuild: Int

        init?(url: URL, publicKey: String, hostBuild: Int) {
            guard Self.isHTTPS(url), url.lastPathComponent == OnlinePluginCatalog.filename, hostBuild > 0,
                  let data = Data(base64Encoded: publicKey), let key = try? Curve25519.Signing.PublicKey(rawRepresentation: data) else { return nil }
            self.url = url
            self.key = key
            self.hostBuild = hostBuild
        }

        static var bundled: Source? {
            let info = Bundle.main
            guard let address = info.object(forInfoDictionaryKey: "DengzaiPluginCatalogURL") as? String,
                  let url = URL(string: address), let key = info.object(forInfoDictionaryKey: "DengzaiPluginPublicKey") as? String,
                  let build = info.object(forInfoDictionaryKey: "CFBundleVersion") as? String, let number = Int(build) else { return nil }
            return Source(url: url, publicKey: key, hostBuild: number)
        }

        func verify(_ data: Data) throws -> OnlinePluginCatalog {
            let decoder = JSONDecoder()
            guard data.count <= OnlinePluginCatalog.limit,
                  let envelope = try? decoder.decode(Envelope.self, from: data),
                  key.isValidSignature(envelope.signature, for: OnlinePluginCatalog.domain + envelope.payload),
                  let catalog = try? decoder.decode(OnlinePluginCatalog.self, from: envelope.payload),
                  catalog.sequence > 0, catalog.entries.count <= 128,
                  Set(catalog.entries.map(\.listing.id)).count == catalog.entries.count,
                  catalog.entries.allSatisfy({ entry in
                      let item = entry.listing
                      return PluginFiles.isValidID(item.id) && PluginFiles.version(item.version) != nil &&
                          item.sha256.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil &&
                          entry.api > 0 && entry.minimumBuild > 0 && Self.isHTTPS(item.url) && item.url.lastPathComponent == Self.assetName(item)
                  }) else { throw NoteError(message: "在线插件目录签名或格式无效。") }
            return catalog
        }

        func supports(_ entry: Entry) -> Bool { entry.api == PluginFiles.api && entry.minimumBuild <= hostBuild }
        static func assetName(_ listing: PluginListing) -> String { "\(listing.id)-\(listing.version)-\(listing.sha256).dzplugin" }
        static func isHTTPS(_ url: URL) -> Bool {
            url.scheme == "https" && url.host != nil && url.user == nil && url.password == nil && url.query == nil && url.fragment == nil
        }
    }

    static func download(_ url: URL, limit: Int) async throws -> Data {
        let (file, response) = try await URLSession.shared.download(for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 45))
        defer { try? FileManager.default.removeItem(at: file) }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url?.scheme == "https" else {
            throw NoteError(message: "无法从发布仓库下载（HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)）。")
        }
        return try read(file, limit: limit)
    }

    static func read(_ file: URL, limit: Int) throws -> Data {
        let attributes = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard attributes.isRegularFile == true, attributes.isSymbolicLink != true, (attributes.fileSize ?? Int.max) <= limit else {
            throw NoteError(message: "插件文件无效或过大。")
        }
        return try Data(contentsOf: file)
    }
}
