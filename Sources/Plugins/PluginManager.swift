import Foundation
import Combine
import CryptoKit

struct PluginListing: Codable, Identifiable, Sendable {
    let id: String
    let name: String
    let summary: String
    let version: String
    let url: URL
    let sha256: String
    var experimental: Bool? = nil
    var isExperimental: Bool { experimental ?? false }
}

struct PluginPackage: Codable, Sendable {
    let id: String
    let version: String
    let api: Int
    let executable: Data
}

enum PluginFiles {
    static let api = 1
    static let limit = 20 * 1024 * 1024

    static func isValidID(_ id: String) -> Bool {
        id.range(of: "^[a-z][a-z0-9-]{1,31}$", options: .regularExpression) != nil
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func validate(_ data: Data, listing: PluginListing) throws -> PluginPackage {
        guard data.count <= limit, digest(data) == listing.sha256 else { throw NoteError(message: L("插件校验失败，未安装。")) }
        let package = try JSONDecoder().decode(PluginPackage.self, from: data)
        guard package.id == listing.id, package.version == listing.version, package.api == api, !package.executable.isEmpty else {
            throw NoteError(message: L("插件与灯仔版本不兼容。"))
        }
        return package
    }

    static func verifiedWorker(listing: PluginListing, root: URL) throws -> URL {
        let directory = root.appendingPathComponent(listing.id, isDirectory: true)
        let package = try validate(readPackage(directory.appendingPathComponent("package.dzplugin")), listing: listing)
        let worker = directory.appendingPathComponent("worker")
        let attributes = try worker.resourceValues(forKeys: [.isSymbolicLinkKey, .fileSizeKey])
        guard attributes.isSymbolicLink != true, attributes.fileSize == package.executable.count,
              try Data(contentsOf: worker) == package.executable else { throw NoteError(message: L("插件文件已改变，请重新安装。")) }
        return worker
    }

    static func readPackage(_ file: URL) throws -> Data {
        guard (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max) <= limit else { throw NoteError(message: L("插件包过大。")) }
        return try Data(contentsOf: file)
    }

    static func bundledPackage(for listing: PluginListing, directory: URL?) throws -> Data {
        let bundled = directory?.appendingPathComponent("\(listing.id)-\(listing.version).dzplugin")
        let file = listing.url.isFileURL ? listing.url : bundled
        guard let file, FileManager.default.fileExists(atPath: file.path) else { throw NoteError(message: L("未找到插件安装包。")) }
        return try readPackage(file)
    }

    static func writePackage(_ data: Data, listing: PluginListing, root: URL) throws {
        let package = try validate(data, listing: listing)
        let files = FileManager.default
        let staging = root.appendingPathComponent("stage-" + UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: staging) }
        try data.write(to: staging.appendingPathComponent("package.dzplugin"), options: .atomic)
        let worker = staging.appendingPathComponent("worker")
        try package.executable.write(to: worker, options: .atomic)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: worker.path)
        let target = root.appendingPathComponent(listing.id, isDirectory: true)
        if files.fileExists(atPath: target.path) { _ = try files.replaceItemAt(target, withItemAt: staging) }
        else { try files.moveItem(at: staging, to: target) }
    }
}

@MainActor final class PluginManager: ObservableObject {
    static let shared = PluginManager()
    @Published private(set) var installed = Set<String>()
    @Published private(set) var busy = Set<String>()
    @Published private(set) var scanning = true
    @Published var runtime: [String: String] = [:]
    @Published private(set) var messages: [String: String] = [:]
    private var prepareRemoval: [String: @MainActor () async throws -> Void] = [:]

    func registerRemoval(for id: String, _ prepare: @escaping @MainActor () async throws -> Void) {
        prepareRemoval[id] = prepare
    }
    func registerRemoval(for id: FeaturePluginID, _ prepare: @escaping @MainActor () async throws -> Void) {
        registerRemoval(for: id.rawValue, prepare)
    }
    func isInstalled(_ id: FeaturePluginID) -> Bool { installed.contains(id.rawValue) }
    func isBusy(_ id: FeaturePluginID) -> Bool { busy.contains(id.rawValue) }
    func installedListing(_ id: FeaturePluginID) -> PluginListing? { installedListing(id.rawValue) }
    func location(of id: FeaturePluginID, missing: String) throws -> (PluginListing, URL) {
        try location(of: id.rawValue, missing: missing)
    }
    func runtimeStatus(for id: FeaturePluginID) -> String? { runtime[id.rawValue] }
    func setRuntimeStatus(_ status: String?, for id: FeaturePluginID) {
        if runtime[id.rawValue] != status { runtime[id.rawValue] = status }
    }
    let catalog: [PluginListing]
    let root: URL
    private let bundledPackages: URL?

    init(root: URL? = nil, catalog: [PluginListing]? = nil, bundledPackages: URL? = Bundle.main.resourceURL?.appendingPathComponent("Plugins")) {
        self.root = root ?? DengzaiData.current.directory(.plugins)
        self.bundledPackages = bundledPackages
        self.catalog = (catalog ?? Bundle.main.url(forResource: "PluginCatalog", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([PluginListing].self, from: $0) } ?? [])
            .filter { PluginFiles.isValidID($0.id) && $0.sha256.count == 64 && ($0.url.scheme == "dengzai-bundled" || $0.url.isFileURL) }
        let listings = self.catalog, directory = self.root
        let existing = listings.filter { FileManager.default.fileExists(atPath: directory.appendingPathComponent("\($0.id)/package.dzplugin").path) }
        guard !existing.isEmpty else { scanning = false; return }
        busy = Set(existing.map(\.id))
        Task { [weak self] in
            let (valid, failures) = await Task.detached(priority: .utility) {
                var valid = Set<String>(), failures: [String: String] = [:]
                for entry in existing {
                    do {
                        if (try? PluginFiles.verifiedWorker(listing: entry, root: directory)) == nil {
                            let data = try PluginFiles.bundledPackage(for: entry, directory: bundledPackages)
                            try PluginFiles.writePackage(data, listing: entry, root: directory)
                        }
                        valid.insert(entry.id)
                    } catch { failures[entry.id] = LF("无法载入内置插件：%@", error.localizedDescription) }
                }
                return (valid, failures)
            }.value
            guard let self else { return }
            self.messages.merge(failures) { _, next in next }
            self.busy.subtract(existing.map(\.id))
            self.installed.formUnion(valid)
            self.scanning = false
        }
    }

    func installedListing(_ id: String) -> PluginListing? {
        guard installed.contains(id), !busy.contains(id) else { return nil }
        return catalog.first { $0.id == id }
    }

    func install(_ requested: PluginListing) async {
        let id = requested.id
        guard !busy.contains(id), let listing = catalog.first(where: { $0.id == id && $0.sha256 == requested.sha256 }) else { return }
        let wasInstalled = installed.contains(id)
        busy.insert(id); messages[id] = nil
        defer { busy.remove(id) }
        do {
            let root = self.root, bundledPackages = self.bundledPackages
            let data = try await Task.detached(priority: .utility) {
                let data = try PluginFiles.bundledPackage(for: listing, directory: bundledPackages)
                _ = try PluginFiles.validate(data, listing: listing)
                return data
            }.value
            if wasInstalled { try await prepareRemoval[id]?() }
            try await Task.detached(priority: .utility) { try PluginFiles.writePackage(data, listing: listing, root: root) }.value
            busy.remove(id)
            installed.insert(id)
        } catch {
            messages[id] = error.localizedDescription
            if wasInstalled { busy.remove(id); installed = Set(installed) }
        }
    }

    func uninstall(_ id: String) async {
        guard installed.contains(id), !busy.contains(id) else { return }
        busy.insert(id)
        defer { busy.remove(id) }
        do {
            try await prepareRemoval[id]?()
            let location = root.appendingPathComponent(id, isDirectory: true)
            try await Task.detached(priority: .utility) { try FileManager.default.removeItem(at: location) }.value
            installed.remove(id); runtime[id] = nil; messages[id] = nil
        } catch {
            messages[id] = error.localizedDescription
            busy.remove(id); installed = Set(installed)
        }
    }

    func location(of id: String, missing: String) throws -> (PluginListing, URL) {
        guard let listing = installedListing(id) else { throw NoteError(message: missing) }
        return (listing, root)
    }
}
