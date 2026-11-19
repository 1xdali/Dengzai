import AppKit
import ApplicationServices
import CryptoKit
import SwiftUI

private actor PluginFeedFixture {
    var files: [URL: Data] = [:]
    func serve(_ catalog: Data, at url: URL, package: Data, at asset: URL) {
        files[url] = catalog
        files[asset] = package
    }
    func load(_ url: URL, limit: Int) throws -> Data {
        guard let data = files[url], data.count <= limit else { throw URLError(.resourceUnavailable) }
        return data
    }
}

@main struct OnlinePluginProbe {
    @MainActor static func main() async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dz-plugin-preview-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = URL(string: "https://example.invalid/plugins.json")!
        let key = Curve25519.Signing.PrivateKey(), feed = PluginFeedFixture()
        let source = OnlinePluginCatalog.Source(url: url, publicKey: key.publicKey.rawRepresentation.base64EncodedString(), hostBuild: 602)!
        let legacyDispatch = PluginListing(id: "agent-dispatch", name: "随手投递", summary: "旧目录未标注实验状态", version: "0.2.0", url: URL(string: "dengzai-bundled:/agent-dispatch-0.2.0.dzplugin")!, sha256: String(repeating: "0", count: 64))
        let manager = PluginManager(root: directory, catalog: [legacyDispatch], bundledPackages: nil, onlineSource: source, download: { try await feed.load($0,limit:$1) })
        func publish(_ sequence: Int, _ version: String) async throws {
            let encoder = JSONEncoder()
            let package = try encoder.encode(PluginPackage(id: "flight", version: version, api: 1, executable: Data("fixture-\(version)".utf8)))
            let sha = PluginFiles.digest(package)
            let asset = URL(string: "https://example.invalid/flight-\(version)-\(sha).dzplugin")!
            let listing = PluginListing(id: "flight", name: "探针插件", summary: "隔离预览", version: version, url: asset, sha256: sha)
            let payload = try encoder.encode(OnlinePluginCatalog(sequence: sequence, entries: [.init(listing: listing, api: 1, minimumBuild: 602)]))
            let signature = try key.signature(for: OnlinePluginCatalog.domain + payload)
            let catalog = try encoder.encode(OnlinePluginCatalog.Envelope(payload: payload, signature: signature))
            await feed.serve(catalog, at: url, package: package, at: asset)
        }
        try await publish(1, "1.0.0")
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 650, height: 480), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: PluginCenterView(plugins: manager).frame(width: 650, height: 480))
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        func nodes(_ object: NSObject) -> [NSObject] {
            [object] + ((object.responds(to:NSSelectorFromString("accessibilityChildren")) ? object.value(forKey:"accessibilityChildren") : nil) as? [NSObject] ?? []).flatMap(nodes)
        }
        func attribute(_ object: NSObject, _ name: String) -> String? {
            object.responds(to:NSSelectorFromString(name)) ? object.value(forKey:name) as? String : nil
        }
        func buttons() -> [NSObject] { nodes(window).filter { attribute($0,"accessibilityRole") == "AXButton" } }
        func label(_ object:NSObject) -> String { attribute(object,"accessibilityLabel") ?? attribute(object,"accessibilityTitle") ?? "" }
        func wait(_ name: String, until condition: () -> Bool) async throws {
            for _ in 0..<100 {
                if condition() { return }
                try await Task.sleep(nanoseconds: 35_000_000)
                window.displayIfNeeded()
            }
            fatalError("Timed out waiting for \(name); buttons: \(buttons().map(label))")
        }
        func press(_ name: String) async throws {
            try await wait(name) { buttons().contains(where: { label($0) == name }) }
            let button = buttons().first(where: { label($0) == name })!
            let selector = NSSelectorFromString("accessibilityPerformPress")
            typealias Press = @convention(c) (AnyObject, Selector) -> Bool
            let perform = unsafeBitCast(button.method(for: selector), to: Press.self)
            precondition(perform(button, selector), "Failed to press \(name)")
        }
        func texts() -> [String] {
            nodes(window).flatMap { object in [label(object),attribute(object,"accessibilityValue") ?? ""] }.filter { !$0.isEmpty }
        }
        try await wait("formal and lab plugin groups") {
            let visible = texts()
            guard let formal = visible.firstIndex(of:"正式"), let flight = visible.firstIndex(of:"探针插件"),
                  let laboratory = visible.firstIndex(of:"实验室"), let dispatch = visible.firstIndex(of:"随手投递") else { return false }
            return formal < flight && flight < laboratory && laboratory < dispatch && visible.dropFirst(dispatch + 1).contains("实验室")
        }
        print("PASS: formal plugins precede the lab section; legacy dispatch has a lab badge")
        try await press("下载并安装")
        try await wait("installed v1") { manager.installedVersion("flight") == "1.0.0" }
        try await publish(2, "1.0.1")
        try await press("检查插件更新")
        try await press("更新")
        try await wait("updated v2") { manager.installedVersion("flight") == "1.0.1" && !manager.busy.contains("flight") }
        precondition(buttons().contains { label($0) == "卸载" })
        print("PASS: native Settings buttons discovered, installed and updated just one signed plugin")
    }
}
