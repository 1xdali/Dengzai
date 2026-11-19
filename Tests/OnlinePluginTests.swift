import CryptoKit
import Foundation

private actor PluginDownloadFixture {
    var files: [URL: Data] = [:]
    var requests: [URL] = []
    func set(_ url: URL, _ data: Data) { files[url] = data }
    func fetch(_ url: URL, limit: Int) throws -> Data {
        requests.append(url)
        guard let data = files[url], data.count <= limit else { throw URLError(.cannotConnectToHost) }
        return data
    }
}

final class OnlinePluginTests: XCTestCase {
    @MainActor func testSignedPluginsInstallUpdateAndRunOffline() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("online-plugin-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = URL(string: "https://github.com/example/releases/releases/download/plugin-catalog/plugins.json")!
        let key = Curve25519.Signing.PrivateKey()
        let source = OnlinePluginCatalog.Source(url: url, publicKey: key.publicKey.rawRepresentation.base64EncodedString(), hostBuild: 602)!
        let network = PluginDownloadFixture()
        let manager = PluginManager(root: root, catalog: [], bundledPackages: nil, onlineSource: source) { try await network.fetch($0, limit: $1) }
        while manager.scanning { await Task.yield() }
        func revision(_ version: String, minimumBuild: Int = 602) throws -> (OnlinePluginCatalog.Entry, Data) {
            let package = PluginPackage(id: "flight", version: version, api: 1, executable: Data("#!/bin/sh\necho \(version)\n".utf8))
            let data = try JSONEncoder().encode(package), digest = PluginFiles.digest(data)
            let asset = url.deletingLastPathComponent().appendingPathComponent("flight-\(version)-\(digest).dzplugin")
            let listing = PluginListing(id: "flight", name: "专注航程", summary: "Fixture", version: version, url: asset, sha256: digest)
            return (.init(listing: listing, api: 1, minimumBuild: minimumBuild), data)
        }
        func sign(_ sequence: Int, _ entry: OnlinePluginCatalog.Entry, signer: Curve25519.Signing.PrivateKey = key) throws -> Data {
            let payload = try JSONEncoder().encode(OnlinePluginCatalog(sequence: sequence, entries: [entry]))
            return try JSONEncoder().encode(OnlinePluginCatalog.Envelope(payload: payload, signature: signer.signature(for: OnlinePluginCatalog.domain + payload)))
        }
        let (first, firstPackage) = try revision("1.0.0")
        let firstCatalog = try sign(1, first)
        await network.set(url, try sign(1, first, signer: Curve25519.Signing.PrivateKey()))
        await manager.refreshOnlineCatalog()
        XCTAssertTrue(manager.catalog.isEmpty)
        await network.set(url, firstCatalog)
        await network.set(first.listing.url, firstPackage)
        await manager.refreshOnlineCatalog()
        let requests = await network.requests
        XCTAssertEqual(requests, [url,url])
        await manager.install(manager.catalog[0])
        XCTAssertEqual(manager.installedVersion("flight"), "1.0.0")
        var stopped = 0
        manager.beforeUninstall = { _ in stopped += 1 }
        let (second, secondPackage) = try revision("1.0.1")
        let secondCatalog = try sign(2, second)
        await network.set(url, secondCatalog)
        await manager.refreshOnlineCatalog()
        XCTAssertTrue(manager.canUpdate(manager.catalog[0]))
        XCTAssertEqual(manager.installedListing("flight")?.sha256, first.listing.sha256)
        await network.set(second.listing.url, Data("tampered".utf8))
        await manager.install(second.listing)
        XCTAssertEqual(stopped, 0)
        XCTAssertEqual(manager.installedVersion("flight"), "1.0.0")
        await network.set(second.listing.url, secondPackage)
        await manager.install(second.listing)
        XCTAssertEqual(stopped, 1)
        XCTAssertEqual(manager.installedVersion("flight"), "1.0.1")
        _ = try PluginFiles.verifiedWorker(listing: second.listing, root: root)
        let (future, _) = try revision("2.0.0", minimumBuild: 900)
        await network.set(url, try sign(3, future))
        await manager.refreshOnlineCatalog()
        XCTAssertTrue(manager.requiresHostUpdate("flight"))
        XCTAssertFalse(manager.canUpdate(manager.catalog[0]))
        await network.set(url, firstCatalog)
        await manager.refreshOnlineCatalog()
        XCTAssertTrue(manager.catalogMessage?.contains("较旧") == true)
        let offline = PluginManager(root: root, catalog: [], bundledPackages: nil, onlineSource: source) { _,_ in throw URLError(.notConnectedToInternet) }
        while offline.scanning { await Task.yield() }
        await offline.refreshOnlineCatalog()
        XCTAssertEqual(offline.installedVersion("flight"), "1.0.1")
        XCTAssertTrue(offline.requiresHostUpdate("flight"))
        _ = try PluginFiles.verifiedWorker(listing: offline.installedListing("flight")!, root: root)
        await offline.uninstall("flight")
        XCTAssertTrue(offline.installed.isEmpty)
        XCTAssertEqual(offline.unavailableOnlinePlugins.map(\.listing.id), ["flight"])
    }
}
