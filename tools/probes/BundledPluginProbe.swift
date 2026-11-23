import Foundation

@main struct BundledPluginProbe {
    @MainActor static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let manager = PluginManager(root: root)
        let expected: Set<String> = ["exchange", "flight", "hissory", "answer-book", "water-drop", "agent-dispatch", "calc-pad"]
        let resources = try FileManager.default.contentsOfDirectory(
            atPath: Bundle.main.resourceURL!.appendingPathComponent("Plugins").path
        )
        let names = manager.catalog.map { "\($0.id)-\($0.version).dzplugin" }
        precondition(manager.catalog.count == expected.count && Set(manager.catalog.map(\.id)) == expected)
        precondition(Set(resources) == Set(names), "App should contain exactly the catalog packages")
        precondition(manager.catalog.first { $0.id == "calc-pad" }?.isExperimental == false,
                     "CalcPad belongs in the formal plugin group")

        for listing in manager.catalog {
            precondition(listing.url.scheme == "dengzai-bundled", "Offline catalog must not depend on the build machine")
            await manager.install(listing)
            precondition(manager.installed.contains(listing.id), manager.messages[listing.id] ?? listing.id)
            let worker = try PluginFiles.verifiedWorker(listing: listing, root: root)
            let verify = Process()
            verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            verify.arguments = ["--verify", "--strict", worker.path]
            try verify.run()
            verify.waitUntilExit()
            precondition(verify.terminationStatus == 0, "Invalid worker signature: \(listing.id)")
            print("PASS: \(listing.id) installed from bundled resources; worker digest and signature verified")
        }
    }
}
