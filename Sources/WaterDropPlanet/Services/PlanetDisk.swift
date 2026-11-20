import Foundation

/// Versioned JSON files written atomically on one serial queue.
/// Normal and sandbox worlds live in separate files so they can never overwrite each other.
final class PlanetDisk: @unchecked Sendable {
    let root: URL
    private let queue = DispatchQueue(label: "local.dali.dengzai.water-drop-planet", qos: .utility)
    var planetFile: URL { root.appendingPathComponent("planet.json") }
    var sandboxFile: URL { root.appendingPathComponent("sandbox.json") }

    init(root: URL) { self.root = root }

    static var defaultRoot: URL {
        if let override = ProcessInfo.processInfo.environment["DENGZAI_WATER_DROP_ROOT"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return DengzaiData.current.directory(.waterDrop)
    }

    struct Loaded: Sendable {
        var archive: PlanetArchive
        var sandbox: SandboxProfile?
        /// Set when an unreadable file was moved aside instead of being overwritten.
        var recoveredFrom: [String]
        var blockedFiles: [String]
    }

    func load() async -> Loaded {
        await withCheckedContinuation { continuation in
            queue.async { [self] in continuation.resume(returning: loadSync()) }
        }
    }

    func loadSync() -> Loaded {
        var recovered: [String] = [], blocked: [String] = []
        var archive: PlanetArchive = read(planetFile, recovered: &recovered, blocked: &blocked, migrate: Self.migrateArchive) ?? PlanetArchive()
        if Self.removeUnusedStarterFish(from: &archive) {
            _ = writeSync(archive: archive, sandbox: nil)
        }
        let sandbox: SandboxProfile? = read(sandboxFile, recovered: &recovered, blocked: &blocked, migrate: Self.migrateSandbox)
        return .init(archive: archive, sandbox: sandbox, recoveredFrom: recovered, blockedFiles: blocked)
    }

    private func read<T: Decodable>(_ file: URL, recovered: inout [String], blocked: inout [String], migrate: (Data) throws -> T) -> T? {
        let data: Data
        do { data = try Data(contentsOf: file) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile { return nil }
        catch { blocked.append(file.lastPathComponent); return nil }
        do { return try migrate(data) }
        catch let error as CocoaError where error.code == .fileReadUnsupportedScheme {
            blocked.append(file.lastPathComponent)
            return nil
        }
        catch {
            let backup = file.deletingPathExtension().appendingPathExtension("unreadable-\(UUID().uuidString).json")
            do {
                try FileManager.default.moveItem(at: file, to: backup)
                recovered.append(backup.lastPathComponent)
            } catch { blocked.append(file.lastPathComponent) }
            return nil
        }
    }

    private struct SchemaProbe: Decodable { var schemaVersion: Int? }

    static func migrateArchive(_ data: Data) throws -> PlanetArchive {
        let version = (try? JSONDecoder.planet.decode(SchemaProbe.self, from: data).schemaVersion) ?? 1
        guard version <= PlanetArchive.currentSchema else { throw CocoaError(.fileReadUnsupportedScheme) }
        var archive = try JSONDecoder.planet.decode(PlanetArchive.self, from: data)
        if version < 2 {
            let defaults = ["fw-vallisneria", "co-staghorn", "dp-glow-kelp", "fn-aurora-crystal"]
            for id in defaults where !archive.world.unlockedDecorations.contains(id) {
                archive.world.unlockedDecorations.append(id)
            }
            archive.world.expansionLevel = GrowthEngine.expansionTier(xp: archive.world.totalXP)
            _ = GrowthEngine.syncBiomeUnlocks(&archive.world)
        }
        archive.schemaVersion = PlanetArchive.currentSchema
        return archive
    }

    private static func removeUnusedStarterFish(from archive: inout PlanetArchive) -> Bool {
        // Earlier builds populated an untouched archive with one deterministic starter fish.
        // Keep all fish in worlds with gameplay history, including those obtained from eggs.
        guard archive.records.isEmpty, archive.ledger.isEmpty, archive.world.totalXP == 0,
              archive.world.eggs.isEmpty, archive.world.fishCollection.count == 1,
              let fish = archive.world.fishCollection.first,
              fish.speciesID == "blue-dot-tetra", fish.variantID == "base", fish.randomSeed == 42 else { return false }
        archive.world.fishCollection.removeAll()
        archive.world.discoveredSpecies.removeAll { $0 == fish.speciesID }
        for index in archive.world.aquariums.indices {
            archive.world.aquariums[index].displayedInstanceIDs.removeAll { $0 == fish.instanceID }
        }
        return true
    }

    static func migrateSandbox(_ data: Data) throws -> SandboxProfile {
        let version = (try? JSONDecoder.planet.decode(SchemaProbe.self, from: data).schemaVersion) ?? 1
        guard version <= SandboxProfile.currentSchema else { throw CocoaError(.fileReadUnsupportedScheme) }
        var sandbox = try JSONDecoder.planet.decode(SandboxProfile.self, from: data)
        if version < 2 {
            sandbox.world.unlockedBiomes = PlanetCatalog.biomes.map(\.biomeID)
            sandbox.world.unlockedDecorations = PlanetCatalog.decorations.map(\.decorationID)
            sandbox.world.expansionLevel = GrowthEngine.expansionTier(xp: sandbox.world.totalXP)
        }
        sandbox.schemaVersion = SandboxProfile.currentSchema
        return sandbox
    }

    func write(archive: PlanetArchive? = nil, sandbox: SandboxProfile? = nil, completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        queue.async { [self] in
            let saved = writeSync(archive: archive, sandbox: sandbox)
            if let completion { DispatchQueue.main.async { completion(saved) } }
        }
    }

    @discardableResult
    func writeSync(archive: PlanetArchive?, sandbox: SandboxProfile?) -> Bool {
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            if let archive { try JSONEncoder.planet.encode(archive).write(to: planetFile, options: .atomic) }
            if let sandbox { try JSONEncoder.planet.encode(sandbox).write(to: sandboxFile, options: .atomic) }
            return true
        } catch { return false }
    }

    func flush() async {
        await withCheckedContinuation { continuation in queue.async { continuation.resume() } }
    }
}

extension JSONEncoder {
    static var planet: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}

extension JSONDecoder {
    static var planet: JSONDecoder {
        let decoder = JSONDecoder()
        return decoder
    }
}
