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
        var resetLegacySave: Bool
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
        var sandbox: SandboxProfile? = read(sandboxFile, recovered: &recovered, blocked: &blocked, migrate: Self.migrateSandbox)
        let upgradedArchive = archive.schemaVersion < PlanetArchive.currentSchema
        let upgradedSandbox = sandbox.map { $0.schemaVersion < SandboxProfile.currentSchema } ?? false
        if blocked.isEmpty {
            var repaired = archive
            let removedStarter = Self.removeUnusedStarterFish(from: &repaired)
            let restoredEgg = Self.restoreMissingFirstDrinkEgg(in: &repaired)
            let advanced = Self.applyContainerThresholds(to: &repaired.world)
            repaired.schemaVersion = PlanetArchive.currentSchema
            if removedStarter || restoredEgg || advanced || upgradedArchive {
                if writeSync(archive: repaired, sandbox: nil) { archive = repaired }
                else { blocked.append(planetFile.lastPathComponent) }
            }
            if blocked.isEmpty, var updatedSandbox = sandbox {
                let advancedSandbox = Self.applyContainerThresholds(to: &updatedSandbox.world)
                if upgradedSandbox || advancedSandbox {
                    updatedSandbox.schemaVersion = SandboxProfile.currentSchema
                    if writeSync(archive: nil, sandbox: updatedSandbox) { sandbox = updatedSandbox }
                    else { blocked.append(sandboxFile.lastPathComponent) }
                }
            }
        }
        return .init(archive: archive, sandbox: sandbox, resetLegacySave: upgradedArchive || upgradedSandbox,
                     recoveredFrom: recovered, blockedFiles: blocked)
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
        let decoded = try JSONDecoder.planet.decode(PlanetArchive.self, from: data)
        if version < PlanetArchive.currentSchema {
            // Reset legacy progression directly under the new rules while retaining hydration preferences.
            var reset = PlanetArchive()
            reset.profile = decoded.profile
            reset.schemaVersion = version
            return reset
        }
        var archive = decoded
        archive.schemaVersion = version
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

    private static func restoreMissingFirstDrinkEgg(in archive: inout PlanetArchive) -> Bool {
        // Older builds unlocked First Drop without awarding an egg.
        guard archive.world.mode == .normal,
              archive.world.fishCollection.isEmpty, archive.world.discoveredSpecies.isEmpty,
              !archive.world.eggs.contains(where: { $0.source == .welcome || $0.state == .hatched }),
              archive.world.achievements.contains(where: { $0.achievementID == PlanetCatalog.firstDrinkAchievementID }),
              !archive.world.achievements.contains(where: { $0.achievementID == "first-hatch" })
        else { return false }
        var rng = SystemRandomNumberGenerator()
        RewardEngine.makeEgg(in: &archive.world, source: .welcome, now: Date(), rng: &rng)
        return true
    }

    private static func applyContainerThresholds(to world: inout AquariumWorldState) -> Bool {
        guard world.containerLevel < PlanetCatalog.level(forXP: world.totalXP) ||
                world.expansionLevel < GrowthEngine.expansionTier(xp: world.totalXP) ||
                (world.mode == .normal && PlanetCatalog.biomes.contains { world.totalXP >= $0.requiredXP && !world.unlockedBiomes.contains($0.biomeID) })
        else { return false }
        var rng = SystemRandomNumberGenerator()
        _ = GrowthEngine.syncProgression(in: &world, now: Date(), rng: &rng)
        return true
    }

    static func migrateSandbox(_ data: Data) throws -> SandboxProfile {
        let version = (try? JSONDecoder.planet.decode(SchemaProbe.self, from: data).schemaVersion) ?? 1
        guard version <= SandboxProfile.currentSchema else { throw CocoaError(.fileReadUnsupportedScheme) }
        var sandbox = try JSONDecoder.planet.decode(SandboxProfile.self, from: data)
        if version < SandboxProfile.currentSchema {
            sandbox = SandboxProfile.copying(nil, now: Date())
        }
        sandbox.schemaVersion = version
        return sandbox
    }

    func write(archive: PlanetArchive? = nil, sandbox: SandboxProfile? = nil, completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        queue.async { [self] in
            let saved = writeSync(archive: archive, sandbox: sandbox)
            if let completion { DispatchQueue.main.async { completion(saved) } }
        }
    }

    enum ResetResult { case saved, failed, sandboxRestoreFailed }

    func reset(archive: PlanetArchive, completion: @escaping @MainActor @Sendable (ResetResult) -> Void) {
        queue.async { [self] in
            let result = resetSync(archive: archive)
            DispatchQueue.main.async { completion(result) }
        }
    }

    private func resetSync(archive: PlanetArchive) -> ResetResult {
        let sandboxData: Data?
        do { sandboxData = try Data(contentsOf: sandboxFile) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            sandboxData = nil
        } catch { return .failed }
        if sandboxData != nil {
            do { try FileManager.default.removeItem(at: sandboxFile) }
            catch { return .failed }
        }
        if writeSync(archive: archive, sandbox: nil) { return .saved }
        if let sandboxData {
            do { try sandboxData.write(to: sandboxFile, options: .atomic) }
            catch { return .sandboxRestoreFailed }
        }
        return .failed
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
