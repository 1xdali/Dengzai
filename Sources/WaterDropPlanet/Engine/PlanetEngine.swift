import Foundation

/// Deterministic generator for tests and per-fish motion seeds.
struct SplitMix64: RandomNumberGenerator, Sendable {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

enum PlanetEvent: Equatable, Sendable {
    case drink(volumeML: Int, type: DrinkType)
    case xp(Int)
    case levelUp(Int)
    case egg(FishEgg)
    case hatched(FishEgg, FishInstance?)
    case biomeUnlocked(String)
    case achievementUnlocked(AchievementDefinition)
}

// MARK: - Growth

enum GrowthEngine {
    /// Sum the weighted volume before rounding so split entries earn the same XP.
    static func dailyTotals(on dateKey: String, records: [DrinkRecord], rules: PlanetRules = .standard)
        -> (volumeML: Int, targetXP: Int) {
        var volumeML = 0
        var weightedHundredths = 0
        for record in records where record.localDateKey == dateKey && record.volumeML > 0 {
            volumeML += record.volumeML
            weightedHundredths += record.volumeML * record.drinkType.experiencePercent
        }
        let xp = min(rules.dailyXPCap, weightedHundredths / (100 * rules.millilitersPerXP))
        return (volumeML, xp)
    }

    /// Re-evaluates one day and grants only the difference to what was already granted.
    /// Granted XP is never taken back when history is edited or deleted.
    static func settle(dateKey: String, archive: inout PlanetArchive, rules: PlanetRules = .standard,
                       now: Date, rng: inout some RandomNumberGenerator) -> [PlanetEvent] {
        let totals = dailyTotals(on: dateKey, records: archive.records, rules: rules)
        var entry = archive.ledger.first { $0.dateKey == dateKey }
            ?? GrowthLedgerEntry(dateKey: dateKey, targetXP: 0, grantedXP: 0, rewardVersion: rules.rewardVersion)
        entry.targetXP = totals.targetXP
        entry.rewardVersion = rules.rewardVersion
        let delta = max(0, entry.targetXP - entry.grantedXP)
        entry.grantedXP += delta
        if let index = archive.ledger.firstIndex(where: { $0.dateKey == dateKey }) { archive.ledger[index] = entry }
        else { archive.ledger.append(entry) }
        return addXP(delta, to: &archive.world, rules: rules, now: now, rng: &rng)
    }

    /// Adds XP (safely clamped), upgrades containers (never downgrades), unlocks biomes and grants level-up eggs.
    static func addXP(_ amount: Int, to world: inout AquariumWorldState, rules: PlanetRules = .standard,
                      now: Date, rng: inout some RandomNumberGenerator) -> [PlanetEvent] {
        guard amount > 0 else { return [] }
        let previousXP = world.totalXP
        let sum = Int64(world.totalXP) + Int64(amount)
        world.totalXP = Int(min(Int64(rules.maxSafeXP), sum))
        world.lastUpdatedAt = now
        guard world.totalXP > previousXP else { return [] }
        var events = [.xp(world.totalXP - previousXP)] + syncProgression(in: &world, rules: rules, now: now, rng: &rng)
        if world.mode == .normal {
            let count = growthEggMilestones(at: world.totalXP) - growthEggMilestones(at: previousXP)
            for _ in 0..<count {
                events.append(.egg(RewardEngine.makeEgg(in: &world, source: .xpMilestone, rules: rules, now: now, rng: &rng)))
            }
        }
        return events
    }

    static func syncProgression(in world: inout AquariumWorldState, rules: PlanetRules = .standard,
                                now: Date, rng: inout some RandomNumberGenerator) -> [PlanetEvent] {
        world.expansionLevel = expansionTier(xp: world.totalXP)
        var events = unlockReachedBiomes(in: &world, rules: rules, now: now, rng: &rng)
        let reached = PlanetCatalog.level(forXP: world.totalXP)
        while world.containerLevel < reached {
            world.containerLevel += 1
            for idx in world.aquariums.indices {
                world.aquariums[idx].containerLevel = max(world.aquariums[idx].containerLevel, world.containerLevel)
            }
            events.append(.levelUp(world.containerLevel))
            if world.containerLevel >= rules.eggOnLevelUpFromLevel {
                events.append(.egg(RewardEngine.makeEgg(in: &world, source: .levelUp, rules: rules, now: now, rng: &rng)))
            }
        }
        DisplayArrangement.fill(&world)
        return events
    }

    private static func unlockReachedBiomes(in world: inout AquariumWorldState, rules: PlanetRules,
                                           now: Date, rng: inout some RandomNumberGenerator) -> [PlanetEvent] {
        guard world.mode == .normal else { return [] }
        var events: [PlanetEvent] = []
        for biome in PlanetCatalog.biomes where world.totalXP >= biome.requiredXP && !world.unlockedBiomes.contains(biome.biomeID) {
            world.unlockedBiomes.append(biome.biomeID)
            if biome.requiredXP > 0 {
                events.append(.biomeUnlocked(biome.biomeID))
                events.append(.egg(RewardEngine.makeEgg(in: &world, source: .biomeUnlock, biomeID: biome.biomeID,
                                                        rules: rules, now: now, rng: &rng)))
            }
        }
        return events
    }

    private static func growthEggMilestones(at xp: Int) -> Int {
        max(0, xp - PlanetCatalog.panoramaXP) / PlanetCatalog.growthEggInterval
    }

    static func nextEggXP(after xp: Int) -> Int {
        PlanetCatalog.panoramaXP + (growthEggMilestones(at: xp) + 1) * PlanetCatalog.growthEggInterval
    }

    static func nextLevelEggContainer(after xp: Int, rules: PlanetRules = .standard) -> ContainerDefinition? {
        PlanetCatalog.containers.first { $0.level >= rules.eggOnLevelUpFromLevel && $0.requiredXP > xp }
    }

    static func hasUncollectedSpecies(in biomeID: String, world: AquariumWorldState) -> Bool {
        let reserved = Set(world.discoveredSpecies)
            .union(world.eggs.lazy.filter { $0.state != .hatched }.map(\.predeterminedSpeciesID))
        return PlanetCatalog.species(in: biomeID).contains { !reserved.contains($0.speciesID) }
    }

    static func eggBiome(in world: AquariumWorldState) -> BiomeDefinition? {
        let unlocked = PlanetCatalog.biomes.filter { world.unlockedBiomes.contains($0.biomeID) }
        let incomplete = unlocked.filter { hasUncollectedSpecies(in: $0.biomeID, world: world) }
        if let preferred = incomplete.first(where: { $0.biomeID == world.preferredEggBiomeID }) { return preferred }
        if let fallback = incomplete.last { return fallback }
        if let preferred = unlocked.first(where: { $0.biomeID == world.preferredEggBiomeID }) { return preferred }
        return unlocked.last
    }

    /// Growth beyond the 13 base containers continues as ecosystem expansion tiers (2,000 XP per tier).
    static func expansionTier(xp: Int) -> Int {
        let last = PlanetCatalog.containers.last!.requiredXP
        return xp < last + 2_000 ? 0 : (xp - last) / 2_000
    }

    static func progress(xp: Int) -> (current: ContainerDefinition, next: ContainerDefinition?, fraction: Double) {
        let current = PlanetCatalog.container(level: PlanetCatalog.level(forXP: xp))
        guard current.level < PlanetCatalog.containers.count else {
            let tierStart = PlanetCatalog.containers.last!.requiredXP + expansionTier(xp: xp) * 2_000
            return (current, nil, Double(xp - tierStart) / 2_000)
        }
        let next = PlanetCatalog.container(level: current.level + 1)
        return (current, next, Double(xp - current.requiredXP) / Double(max(1, next.requiredXP - current.requiredXP)))
    }
}

// MARK: - Rewards

enum RewardEngine {
    /// Legendary pity takes precedence over rare pity; both counters are persisted with the world.
    static func drawRarity(pity: inout RewardPityState, rules: PlanetRules = .standard, rng: inout some RandomNumberGenerator, eligible: [FishRarity] = FishRarity.allCases) -> FishRarity {
        pity.drawCount += 1
        let rarity: FishRarity
        if pity.legendaryMissCount >= rules.legendaryPity && eligible.contains(.legendary) {
            rarity = .legendary
        } else if pity.rareMissCount >= rules.rarePity && eligible.contains(where: { $0 >= .rare }) {
            rarity = roll(from: eligible.filter { $0 >= .rare }, rules: rules, rng: &rng)
        } else {
            rarity = roll(from: eligible, rules: rules, rng: &rng)
        }
        if rarity == .legendary { pity.legendaryMissCount = 0; pity.rareMissCount = 0 }
        else {
            pity.legendaryMissCount += 1
            pity.rareMissCount = rarity >= .rare ? 0 : pity.rareMissCount + 1
        }
        return rarity
    }

    private static func roll(from pool: [FishRarity], rules: PlanetRules, rng: inout some RandomNumberGenerator) -> FishRarity {
        let total = pool.reduce(0) { $0 + (rules.rarityWeights[$1] ?? 0) }
        var pick = Double.random(in: 0..<max(total, .leastNonzeroMagnitude), using: &rng)
        for rarity in pool {
            pick -= rules.rarityWeights[rarity] ?? 0
            if pick < 0 { return rarity }
        }
        return pool.last!
    }

    /// The species, individual ID and motion seed are fixed at creation, never re-rolled during hatch.
    @discardableResult
    static func makeEgg(in world: inout AquariumWorldState, source: EggSource, biomeID: String? = nil,
                        rules: PlanetRules = .standard, now: Date, rng: inout some RandomNumberGenerator) -> FishEgg {
        let selected = biomeID.flatMap { world.unlockedBiomes.contains($0) ? PlanetCatalog.biome($0) : nil }
        let pool: [FishSpeciesDefinition]
        if let selected { pool = PlanetCatalog.species(in: selected.biomeID) }
        else if world.mode == .sandbox { pool = PlanetCatalog.species }
        else if let biome = GrowthEngine.eggBiome(in: world), source != .welcome {
            pool = PlanetCatalog.species(in: biome.biomeID)
        } else { pool = PlanetCatalog.starterSpecies }
        let reserved = Set(world.discoveredSpecies).union(world.eggs.lazy.filter { $0.state != .hatched }.map(\.predeterminedSpeciesID))
        let missing = pool.filter { !reserved.contains($0.speciesID) }
        let candidates = missing.isEmpty ? pool : missing
        let eligible = FishRarity.allCases.filter { rarity in candidates.contains { $0.rarity == rarity } }
        let rarity = drawRarity(pity: &world.pity, rules: rules, rng: &rng, eligible: eligible)
        let species = candidates.filter { $0.rarity == rarity }.randomElement(using: &rng)!
        let egg = FishEgg(eggID: UUID(), predeterminedSpeciesID: species.speciesID, predeterminedInstanceID: UUID(),
                          predeterminedSeed: rng.next(), state: .pending, source: source, createdAt: now, hatchedAt: nil,
                          biomeID: species.biomeTags.first)
        world.eggs.append(egg)
        world.lastUpdatedAt = now
        return egg
    }

    /// Persists the hatch result. Repeated calls for the same egg return the stored result.
    static func hatch(eggID: UUID, in world: inout AquariumWorldState, rules: PlanetRules = .standard, now: Date) -> (FishEgg, FishInstance?)? {
        guard let index = world.eggs.firstIndex(where: { $0.eggID == eggID }) else { return nil }
        var egg = world.eggs[index]
        if egg.state == .hatched {
            return (egg, world.fishCollection.first { $0.instanceID == egg.predeterminedInstanceID })
        }
        let owned = world.fishCollection.filter { $0.speciesID == egg.predeterminedSpeciesID }.count
        var instance: FishInstance?
        if owned >= rules.maxInstancesPerSpecies {
            let value = PlanetCatalog.species(egg.predeterminedSpeciesID)?.rarity.scaleValue ?? 1
            world.scales += value
            egg.convertedToScales = value
        } else {
            let fish = FishInstance(instanceID: egg.predeterminedInstanceID, speciesID: egg.predeterminedSpeciesID, acquiredAt: now,
                                    variantID: "base", randomSeed: egg.predeterminedSeed, assignedAquariumID: nil)
            world.fishCollection.append(fish)
            instance = fish
        }
        if !world.discoveredSpecies.contains(egg.predeterminedSpeciesID) { world.discoveredSpecies.append(egg.predeterminedSpeciesID) }
        egg.state = .hatched
        egg.hatchedAt = now
        world.eggs[index] = egg
        world.lastUpdatedAt = now
        DisplayArrangement.fill(&world)
        return (egg, instance.map { fish in world.fishCollection.first { $0.instanceID == fish.instanceID } ?? fish })
    }
}

// MARK: - Display arrangement

enum DisplayArrangement {
    static func capacity(_ world: AquariumWorldState) -> Int { PlanetCatalog.container(level: world.activeAquarium.containerLevel).fishCapacity }

    /// Fills free display slots in acquisition order. Never deletes fish or steals fish assigned to other tanks.
    static func fill(_ world: inout AquariumWorldState) {
        var aquarium = world.activeAquarium
        let owned = Set(world.fishCollection.map(\.instanceID))
        let inOtherTanks = Set(world.aquariums.filter { $0.aquariumID != aquarium.aquariumID }.flatMap(\.displayedInstanceIDs))
        aquarium.displayedInstanceIDs = aquarium.displayedInstanceIDs.filter { owned.contains($0) && !inOtherTanks.contains($0) }
        let limit = PlanetCatalog.container(level: aquarium.containerLevel).fishCapacity
        if aquarium.displayedInstanceIDs.count > limit { aquarium.displayedInstanceIDs = Array(aquarium.displayedInstanceIDs.prefix(limit)) }
        for fish in world.fishCollection.sorted(by: { $0.acquiredAt < $1.acquiredAt }) where aquarium.displayedInstanceIDs.count < limit {
            if !aquarium.displayedInstanceIDs.contains(fish.instanceID)
                && !inOtherTanks.contains(fish.instanceID)
                && (fish.assignedAquariumID == nil || fish.assignedAquariumID == aquarium.aquariumID) {
                aquarium.displayedInstanceIDs.append(fish.instanceID)
            }
        }
        world.activeAquarium = aquarium
        let shown = Set(aquarium.displayedInstanceIDs)
        for index in world.fishCollection.indices {
            let id = world.fishCollection[index].instanceID
            if shown.contains(id) { world.fishCollection[index].assignedAquariumID = aquarium.aquariumID }
            else if world.fishCollection[index].assignedAquariumID == aquarium.aquariumID { world.fishCollection[index].assignedAquariumID = nil }
        }
    }

    /// User toggle: a hidden fish stays in the collection and is skipped by auto-fill.
    @discardableResult
    static func setDisplayed(_ id: UUID, _ displayed: Bool, in world: inout AquariumWorldState) -> Bool {
        guard let index = world.fishCollection.firstIndex(where: { $0.instanceID == id }) else { return false }
        var aquarium = world.activeAquarium
        if displayed {
            guard !aquarium.displayedInstanceIDs.contains(id) else { return true }
            guard aquarium.displayedInstanceIDs.count < capacity(world) else { return false }
            aquarium.displayedInstanceIDs.append(id)
            world.fishCollection[index].assignedAquariumID = aquarium.aquariumID
        } else {
            aquarium.displayedInstanceIDs.removeAll { $0 == id }
            world.fishCollection[index].assignedAquariumID = "collection"
        }
        world.activeAquarium = aquarium
        return true
    }
}

// MARK: - Hydration statistics

struct HydrationSummary: Equatable {
    var totalML = 0
    var waterML = 0
    var byType: [DrinkType: Int] = [:]
    var count = 0
}

enum HydrationStats {
    static func summary(_ records: [DrinkRecord], dateKeys: Set<String>) -> HydrationSummary {
        var result = HydrationSummary()
        for record in records where dateKeys.contains(record.localDateKey) {
            result.totalML += record.volumeML
            result.count += 1
            result.byType[record.drinkType, default: 0] += record.volumeML
            if record.drinkType == .water { result.waterML += record.volumeML }
        }
        return result
    }

    static func lastDays(_ count: Int, ending date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let start = calendar.startOfDay(for: date)
        return (0..<count).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: start) }.map { PlanetDate.key($0, timeZone: timeZone) }
    }

    static func monthKeys(containing date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let interval = calendar.dateInterval(of: .month, for: date) else { return [] }
        var keys: [String] = []
        var day = interval.start
        while day < interval.end { keys.append(PlanetDate.key(day, timeZone: timeZone)); day = calendar.date(byAdding: .day, value: 1, to: day)! }
        return keys
    }
}

// MARK: - Sandbox

enum SandboxEngine {
    static let cheatCode = "DROPLET_INFINITY"
    static func verify(_ code: String) -> Bool {
        code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == cheatCode
    }

    /// Virtual water never enters real records; XP flows straight into the sandbox world.
    static func pour(_ sandbox: inout SandboxProfile, volumeML: Int, rules: PlanetRules = .standard,
                     now: Date, rng: inout some RandomNumberGenerator) -> [PlanetEvent] {
        sandbox.virtualWaterML += volumeML
        let xp = max(1, volumeML / 10)
        return [.drink(volumeML: volumeML, type: .water)] + GrowthEngine.addXP(xp, to: &sandbox.world, rules: rules, now: now, rng: &rng)
    }

    /// Development-only: grants one individual of every species without touching pity counters.
    static func unlockAllForTesting(_ world: inout AquariumWorldState, now: Date) {
        for species in PlanetCatalog.species where !world.fishCollection.contains(where: { $0.speciesID == species.speciesID }) {
            world.fishCollection.append(.init(instanceID: UUID(), speciesID: species.speciesID, acquiredAt: now, variantID: "base",
                                              randomSeed: UInt64.random(in: 0...UInt64.max), assignedAquariumID: nil))
            if !world.discoveredSpecies.contains(species.speciesID) { world.discoveredSpecies.append(species.speciesID) }
        }
        DisplayArrangement.fill(&world)
    }
}

// MARK: - Multi-Aquarium Management

enum AquariumManager {
    @discardableResult
    static func create(name: String, biomeID: String, in world: inout AquariumWorldState, now: Date) -> AquariumState? {
        guard world.mode == .sandbox || world.unlockedBiomes.contains(biomeID) else { return nil }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = clean.isEmpty ? LF("%@鱼缸 %d", PlanetCatalog.biome(biomeID)?.localizedName ?? L("生态"), world.aquariums.count + 1) : String(clean.prefix(16))
        let tank = AquariumState(aquariumID: "tank-" + UUID().uuidString.prefix(8).lowercased(),
                                 name: title, biomeID: biomeID, containerLevel: max(5, world.containerLevel),
                                 displayedInstanceIDs: [])
        world.aquariums.append(tank)
        world.activeAquariumID = tank.aquariumID
        world.lastUpdatedAt = now
        return tank
    }

    static func rename(_ aquariumID: String, to name: String, in world: inout AquariumWorldState) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let i = world.aquariums.firstIndex(where: { $0.aquariumID == aquariumID }) else { return }
        world.aquariums[i].name = String(clean.prefix(16))
    }

    /// Deleting a tank returns all of its fish safely to the collection (never deletes fish).
    @discardableResult
    static func delete(_ aquariumID: String, in world: inout AquariumWorldState) -> Bool {
        guard world.aquariums.count > 1, aquariumID != "main",
              let i = world.aquariums.firstIndex(where: { $0.aquariumID == aquariumID }) else { return false }
        let removedIDs = Set(world.aquariums[i].displayedInstanceIDs)
        for idx in world.fishCollection.indices where removedIDs.contains(world.fishCollection[idx].instanceID) {
            world.fishCollection[idx].assignedAquariumID = nil
        }
        world.aquariums.remove(at: i)
        if world.activeAquariumID == aquariumID { world.activeAquariumID = world.aquariums[0].aquariumID }
        return true
    }

    @discardableResult
    static func setBiome(_ biomeID: String, for aquariumID: String, in world: inout AquariumWorldState) -> Bool {
        guard world.mode == .sandbox || world.unlockedBiomes.contains(biomeID),
              let i = world.aquariums.firstIndex(where: { $0.aquariumID == aquariumID }) else { return false }
        world.aquariums[i].biomeID = biomeID
        return true
    }

    /// Moves a fish individual from its current tank (or collection) into target tank if capacity allows.
    @discardableResult
    static func transfer(fishID: UUID, to aquariumID: String, in world: inout AquariumWorldState) -> Bool {
        guard let fishIdx = world.fishCollection.firstIndex(where: { $0.instanceID == fishID }),
              let destIdx = world.aquariums.firstIndex(where: { $0.aquariumID == aquariumID }) else { return false }
        let limit = PlanetCatalog.container(level: world.aquariums[destIdx].containerLevel).fishCapacity
        if !world.aquariums[destIdx].displayedInstanceIDs.contains(fishID) {
            guard world.aquariums[destIdx].displayedInstanceIDs.count < limit else { return false }
        }
        for i in world.aquariums.indices { world.aquariums[i].displayedInstanceIDs.removeAll { $0 == fishID } }
        world.aquariums[destIdx].displayedInstanceIDs.append(fishID)
        world.fishCollection[fishIdx].assignedAquariumID = aquariumID
        return true
    }
}

// MARK: - Aquascape Decorations

enum AquascapeEngine {
    static func isUnlocked(_ decorationID: String, in world: AquariumWorldState) -> Bool {
        world.mode == .sandbox || world.unlockedDecorations.contains(decorationID)
    }

    @discardableResult
    static func unlock(_ decorationID: String, in world: inout AquariumWorldState) -> Bool {
        guard let def = PlanetCatalog.decoration(decorationID) else { return false }
        if isUnlocked(decorationID, in: world) { return true }
        guard world.containerLevel >= def.requiredLevel, world.scales >= def.scaleCost else { return false }
        world.scales -= def.scaleCost
        world.unlockedDecorations.append(decorationID)
        return true
    }

    @discardableResult
    static func place(_ decorationID: String, x: Double = 0.5, y: Double = 0.08, foreground: Bool = false,
                      in world: inout AquariumWorldState) -> DecorationPlacement? {
        guard isUnlocked(decorationID, in: world) else { return nil }
        var tank = world.activeAquarium
        let placed = DecorationPlacement(id: UUID(), decorationID: decorationID,
                                         x: min(0.94, max(0.06, x)), y: min(0.75, max(0.0, y)),
                                         foreground: foreground, scale: 1.0)
        tank.placedDecorations.append(placed)
        world.activeAquarium = tank
        return placed
    }

    static func move(_ placementID: UUID, x: Double, y: Double, in world: inout AquariumWorldState) {
        var tank = world.activeAquarium
        guard let i = tank.placedDecorations.firstIndex(where: { $0.id == placementID }) else { return }
        tank.placedDecorations[i].x = min(0.94, max(0.06, x))
        tank.placedDecorations[i].y = min(0.75, max(0.0, y))
        world.activeAquarium = tank
    }

    static func toggleLayer(_ placementID: UUID, in world: inout AquariumWorldState) {
        var tank = world.activeAquarium
        guard let i = tank.placedDecorations.firstIndex(where: { $0.id == placementID }) else { return }
        tank.placedDecorations[i].foreground.toggle()
        world.activeAquarium = tank
    }

    static func remove(_ placementID: UUID, in world: inout AquariumWorldState) {
        var tank = world.activeAquarium
        tank.placedDecorations.removeAll { $0.id == placementID }
        world.activeAquarium = tank
    }
}

// MARK: - Persistent Achievements (24)

enum AchievementEngine {
    /// Evaluates all 24 achievements for either normal or sandbox world independently,
    /// persisting unlock dates and granting scale/egg rewards once.
    @discardableResult
    static func evaluate(world: inout AquariumWorldState, records: [DrinkRecord],
                         virtualWaterML: Int = 0, now: Date, rng: inout some RandomNumberGenerator) -> [PlanetEvent] {
        var events: [PlanetEvent] = []
        let unlocked = Set(world.achievements.map(\.achievementID))
        let hatchedCount = world.eggs.filter { $0.state == .hatched }.count
        let rareCount = world.fishCollection.filter { (PlanetCatalog.species($0.speciesID)?.rarity ?? .common) >= .rare }.count
        let legendarySpecies = Set(world.fishCollection.compactMap { fish -> String? in
            let sp = PlanetCatalog.species(fish.speciesID)
            return sp?.rarity == .legendary ? sp?.speciesID : nil
        })
        let freshwaterFull = PlanetCatalog.species(in: "freshwater").allSatisfy { world.discoveredSpecies.contains($0.speciesID) }
        let uniqueDays = Set(records.map(\.localDateKey)).count
        let totalDecos = world.aquariums.reduce(0) { $0 + $1.placedDecorations.count }
        let maxTankDecos = world.aquariums.map(\.placedDecorations.count).max() ?? 0
        let isSandbox = world.mode == .sandbox

        func satisfied(_ id: String) -> Bool {
            switch id {
            case PlanetCatalog.firstDrinkAchievementID: return isSandbox ? virtualWaterML > 0 : !records.isEmpty
            case "records-10": return isSandbox ? virtualWaterML >= 2_500 : records.count >= 10
            case "records-50": return isSandbox ? virtualWaterML >= 10_000 : records.count >= 50
            case "days-3": return isSandbox ? virtualWaterML >= 5_000 : uniqueDays >= 3
            case "goal-7": return isSandbox ? hatchedCount >= 7 : uniqueDays >= 7
            case "first-upgrade": return world.containerLevel >= 2
            case "nano-tank": return world.containerLevel >= 5
            case "large-tank": return world.containerLevel >= 9
            case "unlock-coral": return world.unlockedBiomes.contains("coral")
            case "panorama-wall": return world.containerLevel >= 13
            case "all-biomes": return world.unlockedBiomes.count >= 4
            case "first-hatch": return hatchedCount >= 1
            case "first-rare": return rareCount >= 1
            case "dex-12": return world.discoveredSpecies.count >= 12
            case "dex-24": return world.discoveredSpecies.count >= 24
            case "dex-48": return world.discoveredSpecies.count >= 48
            case "biome-freshwater-full": return freshwaterFull
            case "first-legendary": return !legendarySpecies.isEmpty
            case "all-legendary": return legendarySpecies.count >= 4
            case "first-deco": return totalDecos >= 1
            case "deco-5": return maxTankDecos >= 5
            case "multi-tank-2": return world.aquariums.count >= 2
            case "multi-tank-4": return world.aquariums.count >= 4
            case "expansion-1": return GrowthEngine.expansionTier(xp: world.totalXP) >= 1
            default: return false
            }
        }

        for def in PlanetCatalog.achievements where !unlocked.contains(def.achievementID) && satisfied(def.achievementID) {
            world.achievements.append(.init(achievementID: def.achievementID, unlockedAt: now))
            world.scales += def.rewardScales
            let source: EggSource = def.achievementID == PlanetCatalog.firstDrinkAchievementID && !isSandbox ? .welcome : .achievement
            for _ in 0..<def.rewardEggs {
                events.append(.egg(RewardEngine.makeEgg(in: &world, source: source, now: now, rng: &rng)))
            }
            events.append(.achievementUnlocked(def))
        }
        return events
    }
}
