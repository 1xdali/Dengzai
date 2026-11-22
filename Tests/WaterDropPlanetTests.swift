import Foundation

private struct ZeroRNG: RandomNumberGenerator { mutating func next() -> UInt64 { 0 } }

private func planetTempDisk() -> PlanetDisk {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("water-drop-test-\(UUID().uuidString)", isDirectory: true)
    return PlanetDisk(root: root)
}

private func record(_ ml: Int, _ day: String, _ type: DrinkType = .water) -> DrinkRecord {
    DrinkRecord(id: UUID(), timestamp: Date(), volumeML: ml, drinkType: type, source: .quick, localDateKey: day, timeZoneIdentifier: "UTC")
}

func testPlanetXPCurve() {
    let day = "2026-11-19"
    func xp(_ volumeML: Int, _ type: DrinkType = .water) -> Int {
        GrowthEngine.dailyTotals(on: day, records: [record(volumeML, day, type)]).targetXP
    }
    XCTAssertEqual(xp(0), 0)
    XCTAssertEqual(xp(19), 0)
    XCTAssertEqual(xp(20), 1)
    XCTAssertEqual(xp(1199), 59)
    XCTAssertEqual(xp(1200), 60)
    XCTAssertEqual(xp(9000), 60)
    XCTAssertEqual(DrinkType.allCases.map { xp(200, $0) }, [10, 9, 8, 6, 8, 7, 7])

    let entries = [record(30, day), record(5, day, .milkTea), record(5, day, .milkTea),
                   record(5, day, .milkTea), record(5, day, .milkTea), record(500, "2026-11-20")]
    let totals = GrowthEngine.dailyTotals(on: day, records: entries)
    XCTAssertEqual(totals.volumeML, 50)
    XCTAssertEqual(totals.targetXP, 2)
    XCTAssertEqual(totals.targetXP, GrowthEngine.dailyTotals(on: day, records: [record(30, day), record(20, day, .milkTea)]).targetXP)
}

func testPlanetLedgerCannotBeFarmed() {
    var rng = SplitMix64(seed: 1)
    var archive = PlanetArchive()
    archive.profile.dailyGoalML = 1000
    let day = "2026-11-19"
    // One split day earns the same XP as the day's aggregate volume.
    var granted = 0
    for _ in 0..<20 {
        archive.records.append(record(60, day))
        for case .xp(let xp) in GrowthEngine.settle(dateKey: day, archive: &archive, now: Date(), rng: &rng) { granted += xp }
    }
    XCTAssertEqual(granted, 60)
    XCTAssertEqual(archive.world.totalXP, 60)
    archive.records.append(record(2000, day))
    XCTAssertTrue(GrowthEngine.settle(dateKey: day, archive: &archive, now: Date(), rng: &rng).isEmpty)
    XCTAssertEqual(archive.ledger.first { $0.dateKey == day }?.grantedXP, 60)
    XCTAssertTrue(archive.world.eggs.isEmpty)
    // Deleting history never takes XP back, and re-adding cannot re-grant.
    archive.records.removeAll()
    _ = GrowthEngine.settle(dateKey: day, archive: &archive, now: Date(), rng: &rng)
    archive.records.append(record(1200, day))
    XCTAssertTrue(GrowthEngine.settle(dateKey: day, archive: &archive, now: Date(), rng: &rng).isEmpty)
    XCTAssertEqual(archive.world.totalXP, 60)
    XCTAssertTrue(archive.world.eggs.isEmpty)

    var noGoal = PlanetArchive()
    noGoal.records = [record(30, day)]
    _ = GrowthEngine.settle(dateKey: day, archive: &noGoal, now: Date(), rng: &rng)
    XCTAssertEqual(noGoal.world.totalXP, 1)
    noGoal.records.append(record(30, day))
    _ = GrowthEngine.settle(dateKey: day, archive: &noGoal, now: Date(), rng: &rng)
    XCTAssertEqual(noGoal.world.totalXP, 3)
    XCTAssertTrue(noGoal.world.eggs.isEmpty)

    // An existing same-day award above the new cap is kept, with no duplicate award.
    archive.ledger[0].grantedXP = 80
    archive.ledger[0].rewardVersion = 2
    archive.world.totalXP = 80
    XCTAssertTrue(GrowthEngine.settle(dateKey: day, archive: &archive, now: Date(), rng: &rng).isEmpty)
    XCTAssertEqual(archive.world.totalXP, 80)
    XCTAssertEqual(archive.ledger[0].grantedXP, 80)

}

func testPlanetContainerProgression() {
    var rng = SplitMix64(seed: 2)
    var world = AquariumWorldState.fresh(mode: .normal, now: Date())
    let events = GrowthEngine.addXP(420, to: &world, now: Date(), rng: &rng)
    XCTAssertEqual(world.containerLevel, 5)
    XCTAssertEqual(world.activeAquarium.containerLevel, 5)
    XCTAssertEqual(events.filter { if case .levelUp = $0 { return true }; return false }.count, 4)
    XCTAssertEqual(world.eggs.filter { $0.source == .levelUp }.count, 3)
    XCTAssertEqual(PlanetCatalog.level(forXP: 14), 1)
    XCTAssertEqual(PlanetCatalog.level(forXP: 15), 2)
    XCTAssertEqual(PlanetCatalog.level(forXP: 2520), 13)
    XCTAssertEqual(PlanetCatalog.level(forXP: 999_999), 13)
    XCTAssertEqual(PlanetCatalog.containers.map(\.fishCapacity), [3, 4, 5, 6, 7, 8, 10, 14, 16, 20, 24, 28, 32])
    _ = GrowthEngine.addXP(4_200, to: &world, now: Date(), rng: &rng)
    XCTAssertEqual(world.containerLevel, 13)
    XCTAssertEqual(GrowthEngine.expansionTier(xp: 2520), 0)
    XCTAssertEqual(GrowthEngine.expansionTier(xp: 4519), 0)
    XCTAssertEqual(GrowthEngine.expansionTier(xp: 4520), 1)
    XCTAssertEqual(GrowthEngine.expansionTier(xp: world.totalXP), 1)

    var sixWeeks = PlanetArchive()
    let start = Date(timeIntervalSince1970: 0)
    let utc = TimeZone(secondsFromGMT: 0)!
    for day in 1...42 {
        let date = start.addingTimeInterval(Double(day) * 86_400)
        let key = PlanetDate.key(date, timeZone: utc)
        sixWeeks.records.append(record(1200, key))
        _ = GrowthEngine.settle(dateKey: key, archive: &sixWeeks, now: date, rng: &rng)
        if day < 42 {
            XCTAssertTrue(sixWeeks.world.containerLevel < 13)
            XCTAssertEqual(sixWeeks.world.unlockedBiomes, ["freshwater"])
        }
    }
    XCTAssertEqual(sixWeeks.world.totalXP, 2520)
    XCTAssertEqual(sixWeeks.world.activeAquarium.containerLevel, 13)
    XCTAssertEqual(sixWeeks.world.unlockedBiomes, ["freshwater", "coral"])
    XCTAssertEqual(sixWeeks.world.eggs.filter { $0.source == .biomeUnlock }.compactMap(\.biomeID), ["coral"])
    XCTAssertEqual(sixWeeks.world.eggs.last?.biomeID, "coral")
}

func testPlanetPityAndRarity() {
    var zero = ZeroRNG()
    var rules = PlanetRules.standard
    var pity = RewardPityState()
    // Rolls always pick the first pool entry, so only pity can raise rarity.
    let draws = (0..<31).map { _ in RewardEngine.drawRarity(pity: &pity, rules: rules, rng: &zero) }
    XCTAssertEqual(Array(draws[0..<10]), Array(repeating: FishRarity.common, count: 10))
    XCTAssertEqual(draws[10], .rare)
    XCTAssertEqual(draws[21], .rare)
    XCTAssertEqual(draws[30], .legendary)
    XCTAssertEqual(pity.legendaryMissCount, 0)
    XCTAssertEqual(pity.drawCount, 31)
    // Legendary pity wins when both thresholds are due.
    rules.legendaryPity = 10
    var both = RewardPityState()
    for _ in 0..<10 { XCTAssertEqual(RewardEngine.drawRarity(pity: &both, rules: rules, rng: &zero), .common) }
    XCTAssertEqual(both.rareMissCount, 10)
    XCTAssertEqual(RewardEngine.drawRarity(pity: &both, rules: rules, rng: &zero), .legendary)
    // Natural distribution stays close to 65/25/9/1 (pity nudges it slightly).
    var rng = SplitMix64(seed: 42)
    var counts: [FishRarity: Int] = [:]
    var natural = RewardPityState()
    for _ in 0..<20_000 { counts[RewardEngine.drawRarity(pity: &natural, rng: &rng), default: 0] += 1 }
    let common = Double(counts[.common] ?? 0) / 20_000, legendary = Double(counts[.legendary] ?? 0) / 20_000
    XCTAssertTrue(common > 0.58 && common < 0.68)
    XCTAssertTrue(legendary > 0.008 && legendary < 0.04)
    XCTAssertTrue((counts[.rare] ?? 0) > (counts[.epic] ?? 0))
}

func testPlanetEggsPersistAndHatchOnce() throws {
    let disk = planetTempDisk()
    defer { try? FileManager.default.removeItem(at: disk.root) }
    var rng = SplitMix64(seed: 3)
    var archive = PlanetArchive()
    let egg = RewardEngine.makeEgg(in: &archive.world, source: .dailyGoal, now: Date(), rng: &rng)
    XCTAssertTrue(disk.writeSync(archive: archive, sandbox: nil))
    var reloaded = disk.loadSync().archive
    XCTAssertEqual(reloaded.world.eggs, [egg])
    XCTAssertEqual(reloaded.world.pity, archive.world.pity)
    let hatched = try XCTUnwrap(RewardEngine.hatch(eggID: egg.eggID, in: &reloaded.world, now: Date()))
    XCTAssertEqual(hatched.1?.instanceID, egg.predeterminedInstanceID)
    XCTAssertEqual(hatched.1?.speciesID, egg.predeterminedSpeciesID)
    XCTAssertEqual(hatched.1?.randomSeed, egg.predeterminedSeed)
    let again = try XCTUnwrap(RewardEngine.hatch(eggID: egg.eggID, in: &reloaded.world, now: Date()))
    XCTAssertEqual(again.1?.instanceID, egg.predeterminedInstanceID)
    XCTAssertEqual(reloaded.world.fishCollection.count, 1)
    XCTAssertTrue(disk.writeSync(archive: reloaded, sandbox: nil))
    let final = disk.loadSync().archive.world
    XCTAssertEqual(final.fishCollection.count, 1)
    XCTAssertEqual(final.eggs.first?.state, .hatched)
    XCTAssertTrue(final.discoveredSpecies.contains(egg.predeterminedSpeciesID))
}

func testPlanetDuplicatesAndDisplay() {
    var world = AquariumWorldState.fresh(mode: .normal, now: Date())  // Lv.1 glass, capacity 3
    var rng = SplitMix64(seed: 4)
    world.eggs.removeAll()
    func egg(_ species: String) -> FishEgg {
        FishEgg(eggID: UUID(), predeterminedSpeciesID: species, predeterminedInstanceID: UUID(), predeterminedSeed: rng.next(),
                state: .pending, source: .sandbox, createdAt: Date(), hatchedAt: nil)
    }
    let eggs = (0..<4).map { _ in egg("silver-koi") } + [egg("blue-dot-tetra"), egg("glass-fin")]
    world.eggs = eggs
    for e in eggs { _ = RewardEngine.hatch(eggID: e.eggID, in: &world, now: Date()) }
    XCTAssertEqual(world.fishCollection.filter { $0.speciesID == "silver-koi" }.count, 3)
    XCTAssertEqual(world.scales, FishRarity.epic.scaleValue)
    XCTAssertEqual(world.eggs.filter { $0.convertedToScales != nil }.count, 1)
    XCTAssertEqual(world.fishCollection.count, 5)
    XCTAssertEqual(world.displayedFish.count, 3)
    // Full tank: adding is refused, nothing is deleted.
    let hidden = world.fishCollection.first { !world.activeAquarium.displayedInstanceIDs.contains($0.instanceID) }!
    XCTAssertFalse(DisplayArrangement.setDisplayed(hidden.instanceID, true, in: &world))
    XCTAssertEqual(world.fishCollection.count, 5)
    // Moving one back frees a slot; auto-fill respects the user's choice.
    let shown = world.displayedFish[0]
    XCTAssertTrue(DisplayArrangement.setDisplayed(shown.instanceID, false, in: &world))
    DisplayArrangement.fill(&world)
    XCTAssertFalse(world.activeAquarium.displayedInstanceIDs.contains(shown.instanceID))
    XCTAssertEqual(world.displayedFish.count, 3)
    // Upgrading never removes fish and fills new space.
    _ = GrowthEngine.addXP(80, to: &world, now: Date(), rng: &rng)
    XCTAssertEqual(world.containerLevel, 2)
    XCTAssertEqual(world.displayedFish.count, 4)
    XCTAssertEqual(world.fishCollection.count, 5)
}

@MainActor func testPlanetStoreSandboxIsolationAndDays() async throws {
    let disk = planetTempDisk()
    defer { try? FileManager.default.removeItem(at: disk.root) }
    let suite = "water-drop-test-" + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = WaterDropPlanetPreferences(defaults: defaults)
    XCTAssertFalse(preferences.enabled)
    var now = ISO8601DateFormatter().date(from: "2026-11-19T10:00:00Z")!
    let store = PlanetStore(disk: disk, preferences: preferences, now: { now }, rng: SplitMix64(seed: 9))
    store.prepareNow()
    store.setGoal(1000)
    XCTAssertTrue(store.record(volumeML: 15, type: .water))
    // 3-minute cooldown rejects immediate consecutive drink in normal mode.
    XCTAssertFalse(store.record(volumeML: 250, type: .tea))
    XCTAssertTrue(store.drinkCooldownRemaining() > 0)
    now = now.addingTimeInterval(181)
    XCTAssertEqual(store.drinkCooldownRemaining(), 0)
    XCTAssertTrue(store.record(volumeML: 250, type: .tea))
    now = now.addingTimeInterval(181)
    XCTAssertTrue(store.record(volumeML: 500, type: .coffee))
    XCTAssertEqual(store.todaySummary.totalML, 765)
    XCTAssertEqual(store.todaySummary.waterML, 15)
    XCTAssertEqual(store.todaySummary.byType[.tea], 250)
    XCTAssertEqual(store.world.totalXP, 32)
    // Editing today's record can earn XP; reaching the goal does not issue an egg.
    let coffee = store.archive.records.last!.id
    store.updateRecord(coffee, volumeML: 800, type: .coffee)
    XCTAssertEqual(store.world.totalXP, 44)
    XCTAssertTrue(store.todayLedger?.goalEggGranted == false)
    XCTAssertFalse(store.world.eggs.contains { $0.source == .dailyGoal })
    store.updateRecord(coffee, volumeML: 100, type: .milk)
    XCTAssertEqual(store.world.totalXP, 44)
    XCTAssertEqual(store.todaySummary.byType[.milk], 100)
    // Next day: editing yesterday never grants XP.
    now = now.addingTimeInterval(86_400)
    store.refreshDay()
    XCTAssertEqual(store.todaySummary.totalML, 0)
    store.updateRecord(coffee, volumeML: 4000, type: .coffee)
    XCTAssertEqual(store.world.totalXP, 44)
    store.record(volumeML: 500, type: .water)
    XCTAssertEqual(store.world.totalXP, 69)
    let normalWorld = store.archive.world
    let normalRecords = store.archive.records
    // Sandbox: wrong code refused, right code unlocks; worlds stay separate.
    XCTAssertFalse(store.unlockSandbox(code: "droplet"))
    XCTAssertTrue(store.unlockSandbox(code: " droplet_infinity "))
    store.setSandboxActive(true)
    XCTAssertTrue(store.sandboxActive)
    XCTAssertEqual(store.world.totalXP, normalWorld.totalXP)
    XCTAssertNotEqual(store.world.worldID, normalWorld.worldID)
    store.record(volumeML: 1000, type: .water)          // virtual water in sandbox
    store.sandboxGrantXP(20_000)
    for _ in 0..<40 { store.sandboxDrawEgg() }
    XCTAssertEqual(store.world.containerLevel, 13)
    XCTAssertTrue(store.world.eggs.count >= 40)
    XCTAssertTrue(store.world.pity.drawCount > normalWorld.pity.drawCount)
    XCTAssertEqual(store.sandbox?.virtualWaterML, 1000)
    XCTAssertEqual(store.archive.records, normalRecords)
    XCTAssertEqual(store.archive.world, normalWorld)
    store.setSandboxActive(false)
    XCTAssertEqual(store.world, normalWorld)
    // Both files persist independently.
    await store.finish()
    let reload = PlanetStore(disk: disk, preferences: preferences, now: { now })
    reload.prepareNow()
    XCTAssertEqual(reload.archive.world.totalXP, normalWorld.totalXP)
    XCTAssertEqual(reload.archive.records.count, normalRecords.count)
    XCTAssertEqual(reload.sandbox?.world.containerLevel, 13)
    XCTAssertFalse(reload.sandboxActive)
    XCTAssertEqual(reload.todaySummary.totalML, 500)
    XCTAssertTrue(reload.drinkCooldownRemaining() > 0)
    reload.deleteRecord(normalRecords.last!.id)
    XCTAssertEqual(reload.todaySummary.totalML, 0)
    XCTAssertEqual(reload.drinkCooldownRemaining(), 0)
    await reload.finish()
}

@MainActor func testPlanetFreshStartHasNoGiftFish() throws {
    let disk = planetTempDisk()
    defer { try? FileManager.default.removeItem(at: disk.root) }
    let suite = "planet-fresh-test-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = WaterDropPlanetPreferences(defaults: defaults)
    let fresh = PlanetStore(disk: disk, preferences: preferences)
    fresh.prepareNow()
    XCTAssertTrue(fresh.world.fishCollection.isEmpty)
    XCTAssertTrue(fresh.world.displayedFish.isEmpty)

    var archive = PlanetArchive()
    let oldGift = FishInstance(instanceID: UUID(), speciesID: "blue-dot-tetra", acquiredAt: Date(), variantID: "base", randomSeed: 42, assignedAquariumID: "main")
    archive.profile.dailyGoalML = 1800
    archive.world.fishCollection = [oldGift]
    archive.world.discoveredSpecies = [oldGift.speciesID]
    DisplayArrangement.fill(&archive.world)
    XCTAssertTrue(disk.writeSync(archive: archive, sandbox: nil))
    let migrated = disk.loadSync().archive
    XCTAssertTrue(migrated.world.fishCollection.isEmpty)
    XCTAssertTrue(migrated.world.displayedFish.isEmpty)
    XCTAssertEqual(migrated.profile.dailyGoalML, 1800)
    let persisted = try JSONDecoder.planet.decode(PlanetArchive.self, from: Data(contentsOf: disk.planetFile))
    XCTAssertTrue(persisted.world.fishCollection.isEmpty)

    archive.records.append(record(250, "2026-11-19"))
    XCTAssertTrue(disk.writeSync(archive: archive, sandbox: nil))
    XCTAssertEqual(disk.loadSync().archive.world.fishCollection.map(\.instanceID), [oldGift.instanceID])
}

func testPlanetRestoresMissingFirstDrinkEggOnce() throws {
    let disk = planetTempDisk()
    defer { try? FileManager.default.removeItem(at: disk.root) }
    var archive = PlanetArchive()
    archive.records = [record(30, "2026-11-20")]
    archive.world.totalXP = 30
    archive.world.scales = 8
    archive.world.achievements = [.init(achievementID: PlanetCatalog.firstDrinkAchievementID, unlockedAt: Date())]
    XCTAssertTrue(disk.writeSync(archive: archive, sandbox: nil))

    var repaired = disk.loadSync().archive
    XCTAssertEqual(repaired.records, archive.records)
    XCTAssertEqual(repaired.world.totalXP, 30)
    XCTAssertEqual(repaired.world.containerLevel, 2)
    XCTAssertEqual(repaired.world.activeAquarium.containerLevel, 2)
    XCTAssertEqual(repaired.world.scales, 8)
    XCTAssertEqual(repaired.world.pendingEggs.map(\.source), [.welcome])
    XCTAssertEqual(disk.loadSync().archive.world.eggs.map(\.eggID), repaired.world.eggs.map(\.eggID))
    let egg = try XCTUnwrap(repaired.world.pendingEggs.first)
    let hatch = RewardEngine.hatch(eggID: egg.eggID, in: &repaired.world, now: Date())
    XCTAssertTrue(hatch?.1 != nil)
    XCTAssertTrue(disk.writeSync(archive: repaired, sandbox: nil))
    XCTAssertEqual(disk.loadSync().archive.world.eggs.map(\.state), [.hatched])
}

@MainActor func testPlanetEditsBeforeLoadAndReadOnlyRecovery() async throws {
    let disk = planetTempDisk()
    defer { try? FileManager.default.removeItem(at: disk.root) }
    let suite = "planet-load-test-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferences = WaterDropPlanetPreferences(defaults: defaults)
    let existing = QuickAmount(id: "existing", name: "旧快捷项", volumeML: 125, drinkType: .water, custom: true)
    let added = QuickAmount(id: "added", name: "新快捷项", volumeML: 150, drinkType: .tea, custom: true)
    var original = PlanetArchive()
    original.profile.dailyGoalML = 1700
    original.profile.quickAmounts.append(existing)
    original.records.append(record(250, "2026-11-19"))
    XCTAssertTrue(disk.writeSync(archive: original, sandbox: nil))
    let store = PlanetStore(disk: disk, preferences: preferences)
    store.prepare()
    XCTAssertFalse(store.loaded)
    store.setDefaultDrink(.tea)
    store.addQuickAmount(added)
    store.markWelcomed()
    await store.finish()
    let saved = disk.loadSync().archive
    XCTAssertEqual(saved.profile.dailyGoalML, 1700)
    XCTAssertEqual(saved.records, original.records)
    XCTAssertEqual(saved.profile.defaultDrinkType, .tea)
    XCTAssertEqual(saved.profile.quickAmounts.suffix(2).map(\.id), [existing.id, added.id])
    XCTAssertTrue(saved.welcomed)

    var future = original
    future.schemaVersion = 99
    let bytes = try JSONEncoder.planet.encode(future)
    try bytes.write(to: disk.planetFile)
    let blocked = PlanetStore(disk: disk, preferences: preferences)
    blocked.setGoal(2200)
    await blocked.finish()
    XCTAssertTrue(blocked.storageError != nil)
    XCTAssertFalse(blocked.record(volumeML: 150, type: .water))
    let preserved = try Data(contentsOf: disk.planetFile)
    XCTAssertEqual(preserved, bytes)

    // A directory at the data path is a read error, not a missing archive or a corrupt JSON file.
    try FileManager.default.removeItem(at: disk.planetFile)
    try FileManager.default.createDirectory(at: disk.planetFile, withIntermediateDirectories: false)
    let failed = disk.loadSync()
    XCTAssertEqual(failed.blockedFiles, [disk.planetFile.lastPathComponent])
    XCTAssertTrue(failed.recoveredFrom.isEmpty)
}

func testPlanetDiskRecoveryAndSchema() throws {
    let disk = planetTempDisk()
    defer { try? FileManager.default.removeItem(at: disk.root) }
    try FileManager.default.createDirectory(at: disk.root, withIntermediateDirectories: true)
    try Data("not json".utf8).write(to: disk.planetFile)
    let loaded = disk.loadSync()
    XCTAssertEqual(loaded.recoveredFrom.count, 1)
    XCTAssertEqual(loaded.archive.world.totalXP, 0)
    let files = try FileManager.default.contentsOfDirectory(atPath: disk.root.path)
    XCTAssertTrue(files.contains { $0.hasPrefix("planet.unreadable-") })
    // A newer schema stays in place so reopening the newer app can read it.
    var future = PlanetArchive(); future.schemaVersion = 99
    try JSONEncoder.planet.encode(future).write(to: disk.planetFile)
    XCTAssertEqual(disk.loadSync().blockedFiles, [disk.planetFile.lastPathComponent])
    // Round trip keeps schema version and exact dates.
    var archive = PlanetArchive()
    archive.records.append(record(250, "2026-11-19"))
    XCTAssertTrue(disk.writeSync(archive: archive, sandbox: nil))
    let back = disk.loadSync().archive
    XCTAssertEqual(back, archive)
    XCTAssertEqual(back.schemaVersion, PlanetArchive.currentSchema)
    XCTAssertTrue(SandboxEngine.verify("DROPLET_INFINITY"))
    XCTAssertFalse(SandboxEngine.verify("DROPLET"))
}

func testPlanetReminderPlan() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
    let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 19, hour: 8))!
    let plan = HydrationReminderScheduler.plan(from: now, interval: 60, start: 9 * 60, end: 15 * 60, skipLunch: true, pausedUntil: nil, calendar: calendar)
    let hours = plan.prefix(5).map { calendar.component(.hour, from: $0) * 60 + calendar.component(.minute, from: $0) }
    XCTAssertEqual(hours, [600, 660, 720, 840, 900])   // 10:00…12:00, lunch skipped, 14:00, 15:00
    let paused = HydrationReminderScheduler.plan(from: now, interval: 60, start: 9 * 60, end: 15 * 60, skipLunch: false, pausedUntil: calendar.date(byAdding: .hour, value: 5, to: now), calendar: calendar)
    XCTAssertEqual(calendar.component(.hour, from: paused[0]), 14)
    XCTAssertTrue(HydrationReminderScheduler.plan(from: now, interval: 60, start: 20 * 60, end: 9 * 60, skipLunch: false, pausedUntil: nil, calendar: calendar).isEmpty)
}

func testPlanetSimulationAndArt() {
    let simulation = AquariumSimulation()
    let fish = PlanetCatalog.species.map { FishInstance(instanceID: UUID(), speciesID: $0.speciesID, acquiredAt: Date(), variantID: "base", randomSeed: 7, assignedAquariumID: "main") }
    simulation.sync(with: fish)
    XCTAssertEqual(simulation.agents.count, 48)
    let start = simulation.agents.map(\.position)
    for _ in 0..<600 { simulation.step(1.0 / 30) }
    XCTAssertTrue(simulation.agents.allSatisfy { (0...1).contains($0.position.x) && (0...1).contains($0.position.y) })
    XCTAssertTrue(zip(start, simulation.agents.map(\.position)).contains { $0 != $1 })
    // Two renderers asking for the same frame advance the shared simulation once.
    simulation.lastTick = 0
    simulation.advance(to: 10)
    let ticks = simulation.tickCount
    simulation.advance(to: 10.02); simulation.advance(to: 10.02)
    XCTAssertEqual(simulation.tickCount, ticks + 1)
    simulation.sync(with: Array(fish.prefix(3)))
    XCTAssertEqual(simulation.agents.count, 3)
    for species in PlanetCatalog.species {
        for pose in [FishArt.Pose.swim(0), .swim(1), .turn, .dart] {
            let art = FishArt.draw(species.speciesID, pose: pose)
            XCTAssertTrue(art.pixels.contains { $0 >> 24 > 0 })
        }
        let width = FishArt.draw(species.speciesID, pose: .swim(0)).width
        XCTAssertTrue(width >= 20 && width <= 64)
    }
    for level in 1...13 {
        let layout = TankLayout(level: level, width: 330, height: 72)
        XCTAssertTrue(layout.swimRect.width > 4 && layout.swimRect.height > 1)
        XCTAssertTrue(TankArt.background(layout).pixels.contains { $0 >> 24 > 0 })
    }
}

func testPlanetV2CatalogMultiTankAquascapeAndAchievements() throws {
    // 48 species = 4 biomes × 12, each 6 common / 3 rare / 2 epic / 1 legendary.
    XCTAssertEqual(PlanetCatalog.species.count, 48)
    XCTAssertEqual(PlanetCatalog.biomes.count, 4)
    XCTAssertTrue(PlanetCatalog.biomes.allSatisfy(\.available))
    for biome in PlanetCatalog.biomes {
        let list = PlanetCatalog.species(in: biome.biomeID)
        XCTAssertEqual(list.count, 12)
        XCTAssertEqual(list.filter { $0.rarity == .common }.count, 6)
        XCTAssertEqual(list.filter { $0.rarity == .rare }.count, 3)
        XCTAssertEqual(list.filter { $0.rarity == .epic }.count, 2)
        XCTAssertEqual(list.filter { $0.rarity == .legendary }.count, 1)
        XCTAssertEqual(PlanetCatalog.decorations(in: biome.biomeID).count, 8)
    }
    XCTAssertEqual(PlanetCatalog.decorations.count, 32)
    XCTAssertEqual(PlanetCatalog.achievements.count, 24)

    // Biome progression unlocks, multi-aquarium CRUD, fish transfer, and safe delete.
    var rng = SplitMix64(seed: 77)
    var world = AquariumWorldState.fresh(mode: .normal, now: Date())
    _ = GrowthEngine.addXP(3_420, to: &world, now: Date(), rng: &rng)
    XCTAssertEqual(world.unlockedBiomes, ["freshwater", "coral", "deep"])
    let second = try XCTUnwrap(AquariumManager.create(name: "珊瑚副缸", biomeID: "coral", in: &world, now: Date()))
    XCTAssertEqual(world.aquariums.count, 2)
    AquariumManager.rename(second.aquariumID, to: "珊瑚礁窗", in: &world)
    XCTAssertEqual(world.aquariums.first { $0.aquariumID == second.aquariumID }?.name, "珊瑚礁窗")

    // Place, move, toggle layer, remove decorations.
    let placed = try XCTUnwrap(AquascapeEngine.place("fw-vallisneria", x: 0.3, y: 0.1, foreground: false, in: &world))
    AquascapeEngine.move(placed.id, x: 0.7, y: 0.2, in: &world)
    AquascapeEngine.toggleLayer(placed.id, in: &world)
    XCTAssertEqual(world.activeAquarium.placedDecorations.first?.foreground, true)

    // Hatch fish, transfer to second tank, verify tank 1 cannot steal it on fill, delete second tank -> fish stays in collection!
    let egg = RewardEngine.makeEgg(in: &world, source: .dailyGoal, biomeID: "coral", now: Date(), rng: &rng)
    let hatched = try XCTUnwrap(RewardEngine.hatch(eggID: egg.eggID, in: &world, now: Date()))
    let fishID = try XCTUnwrap(hatched.1?.instanceID)
    XCTAssertTrue(AquariumManager.transfer(fishID: fishID, to: second.aquariumID, in: &world))
    world.activeAquariumID = "main"
    DisplayArrangement.fill(&world)
    XCTAssertFalse(world.activeAquarium.displayedInstanceIDs.contains(fishID))
    XCTAssertTrue(world.aquariums.first { $0.aquariumID == second.aquariumID }?.displayedInstanceIDs.contains(fishID) == true)
    XCTAssertTrue(AquariumManager.delete(second.aquariumID, in: &world))
    XCTAssertEqual(world.aquariums.count, 1)
    XCTAssertTrue(world.fishCollection.contains { $0.instanceID == fishID })

    // Achievements persist and grant rewards once.
    let unlockedEvents = AchievementEngine.evaluate(world: &world, records: [record(250, "2026-11-19")], now: Date(), rng: &rng)
    XCTAssertFalse(unlockedEvents.isEmpty)
    XCTAssertEqual(world.eggs.filter { $0.source == .welcome }.count, 1)
    let countAfter = world.achievements.count
    let repeatEvents = AchievementEngine.evaluate(world: &world, records: [record(250, "2026-11-19")], now: Date(), rng: &rng)
    XCTAssertTrue(repeatEvents.isEmpty)
    XCTAssertEqual(world.achievements.count, countAfter)
    XCTAssertEqual(world.eggs.filter { $0.source == .welcome }.count, 1)
}

func testPlanetEcologyCollectionCompletesWithoutGoal() throws {
    let disk = planetTempDisk()
    defer { try? FileManager.default.removeItem(at: disk.root) }
    var rng = SplitMix64(seed: 13)
    let start = Date(timeIntervalSince1970: 0)
    var archive = PlanetArchive(now: start)
    let expectedDays = [1, 42, 50, 58]
    let allSpecies = Set(PlanetCatalog.species.map(\.speciesID))
    let starter = Set(PlanetCatalog.starterSpecies.map(\.speciesID))
    let freshwater = Set(PlanetCatalog.species(in: "freshwater").map(\.speciesID))
    var completedDay: Int?
    var decorations = Set<String>()
    for day in 1...500 {
        let date = start.addingTimeInterval(Double(day) * 86_400)
        let key = PlanetDate.key(date, timeZone: TimeZone(secondsFromGMT: 0)!)
        archive.records.append(record(1200, key))
        let existing = Set(archive.world.eggs.map(\.eggID))
        let targetBefore = GrowthEngine.eggBiome(in: archive.world)?.biomeID
        let events = GrowthEngine.settle(dateKey: key, archive: &archive, now: date, rng: &rng)
        let expectedBiomes = zip(expectedDays, PlanetCatalog.biomes).filter { $0.0 <= day }.map { $0.1.biomeID }
        XCTAssertEqual(archive.world.unlockedBiomes, expectedBiomes)
        for case .biomeUnlocked(let id) in events {
            let gifts = archive.world.eggs.filter { !existing.contains($0.eggID) && $0.source == .biomeUnlock }
            XCTAssertEqual(gifts.map(\.biomeID), [id])
        }
        if day < 42 {
            XCTAssertTrue(archive.world.eggs.allSatisfy { freshwater.contains($0.predeterminedSpeciesID) })
            XCTAssertTrue(archive.world.eggs.filter { $0.source == .welcome }.allSatisfy { starter.contains($0.predeterminedSpeciesID) })
        }
        let growthEggs = archive.world.eggs.filter { !existing.contains($0.eggID) && $0.source == .xpMilestone }
        XCTAssertEqual(growthEggs.count, day > 42 && (day - 42).isMultiple(of: 3) ? 1 : 0)
        for egg in growthEggs {
            if !expectedDays.contains(day) { XCTAssertEqual(egg.biomeID, targetBefore) }
            if let biome = egg.biomeID {
                let missing = Set(PlanetCatalog.species(in: biome).map(\.speciesID)).subtracting(archive.world.discoveredSpecies)
                if !missing.isEmpty { XCTAssertTrue(missing.contains(egg.predeterminedSpeciesID)) }
            }
        }
        _ = AchievementEngine.evaluate(world: &archive.world, records: archive.records, now: date, rng: &rng)
        for egg in archive.world.pendingEggs { _ = RewardEngine.hatch(eggID: egg.eggID, in: &archive.world, now: date) }
        _ = AchievementEngine.evaluate(world: &archive.world, records: archive.records, now: date, rng: &rng)
        if day == 58 {
            XCTAssertTrue(disk.writeSync(archive: archive, sandbox: nil))
            XCTAssertEqual(disk.loadSync().archive, archive)
        }
        if Set(archive.world.discoveredSpecies) == allSpecies {
            if completedDay == nil {
                completedDay = day
                // Once all species are found, repeated eggs supply scales for every decoration.
                for biome in PlanetCatalog.biomes.dropFirst() {
                    XCTAssertTrue(AquariumManager.create(name: "", biomeID: biome.biomeID, in: &archive.world, now: date) != nil)
                }
            }
            for decoration in PlanetCatalog.decorations where !decorations.contains(decoration.decorationID) {
                if AquascapeEngine.unlock(decoration.decorationID, in: &archive.world) { decorations.insert(decoration.decorationID) }
            }
            if decorations.count == PlanetCatalog.decorations.count {
                for decoration in PlanetCatalog.decorations(in: "freshwater").prefix(5) {
                    _ = AquascapeEngine.place(decoration.decorationID, in: &archive.world)
                }
                _ = AchievementEngine.evaluate(world: &archive.world, records: archive.records, now: date, rng: &rng)
                break
            }
        }
    }
    XCTAssertTrue(try XCTUnwrap(completedDay) <= 150)
    XCTAssertEqual(archive.world.discoveredSpecies.count, 48)
    XCTAssertEqual(decorations.count, 32)
    XCTAssertEqual(Set(archive.world.achievements.map(\.achievementID)), Set(PlanetCatalog.achievements.map(\.achievementID)))
    XCTAssertFalse(archive.world.eggs.contains { $0.source == .dailyGoal })
}

@MainActor func testPlanetLegacyEcologySaveResetsProgress() async throws {
    let disk = planetTempDisk()
    defer { try? FileManager.default.removeItem(at: disk.root) }
    let date = Date()
    var rng = SplitMix64(seed: 39)
    var old = PlanetArchive(now: date)
    old.schemaVersion = 3
    old.profile.dailyGoalML = 1800
    old.profile.defaultDrinkType = .tea
    old.world.totalXP = 3_000
    old.world.containerLevel = 13
    old.world.expansionLevel = 1
    old.world.unlockedBiomes = PlanetCatalog.biomes.map(\.biomeID)
    _ = try XCTUnwrap(AquariumManager.create(name: "旧深海缸", biomeID: "deep", in: &old.world, now: date))
    _ = RewardEngine.makeEgg(in: &old.world, source: .dailyGoal, biomeID: "deep", now: date, rng: &rng)
    var oldSandbox = SandboxProfile.copying(old.world, now: date)
    oldSandbox.schemaVersion = 3
    oldSandbox.virtualWaterML = 900
    XCTAssertTrue(disk.writeSync(archive: old, sandbox: oldSandbox))

    let suite = "water-drop-migration-test-" + UUID().uuidString
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(true, forKey: "sandboxUnlocked")
    defaults.set(true, forKey: "sandboxActive")
    let store = PlanetStore(disk: disk, preferences: WaterDropPlanetPreferences(defaults: defaults), now: { date })
    store.prepareNow()

    // Legacy archives reset progression cleanly while preserving hydration profile preferences.
    let reset = store.archive
    XCTAssertEqual(reset.schemaVersion, PlanetArchive.currentSchema)
    XCTAssertEqual(reset.profile, old.profile)
    XCTAssertEqual(reset.world.totalXP, 0)
    XCTAssertEqual(reset.world.containerLevel, 1)
    XCTAssertEqual(reset.world.unlockedBiomes, ["freshwater"])
    XCTAssertTrue(reset.world.eggs.isEmpty)
    XCTAssertTrue(reset.records.isEmpty)
    let sandbox = try XCTUnwrap(store.sandbox)
    XCTAssertEqual(sandbox.schemaVersion, SandboxProfile.currentSchema)
    XCTAssertEqual(sandbox.virtualWaterML, 0)
    XCTAssertEqual(sandbox.world.totalXP, 0)
    XCTAssertTrue(sandbox.world.eggs.isEmpty)
    let reloaded = disk.loadSync()
    XCTAssertEqual(reloaded.archive, reset)
    XCTAssertEqual(reloaded.sandbox, sandbox)
    XCTAssertFalse(reloaded.resetLegacySave)
    XCTAssertFalse(store.sandboxActive)
    XCTAssertFalse(defaults.bool(forKey: "sandboxActive"))
    XCTAssertTrue(store.record(volumeML: 250, type: .water))
    await disk.flush()
    let afterDrink = disk.loadSync()
    XCTAssertEqual(afterDrink.archive.records.map(\.volumeML), [250])
    XCTAssertEqual(afterDrink.archive.world.eggs.map(\.source), [.welcome])
    XCTAssertEqual(afterDrink.sandbox, sandbox)

    // Expansion achievement evaluates strictly from current XP (4,520 XP), ignoring stale expansionLevel.
    var checkWorld = AquariumWorldState.fresh(mode: .normal, now: date)
    _ = GrowthEngine.addXP(2_520, to: &checkWorld, now: date, rng: &rng)
    checkWorld.expansionLevel = 1
    _ = AchievementEngine.evaluate(world: &checkWorld, records: [], now: date, rng: &rng)
    XCTAssertFalse(checkWorld.achievements.contains { $0.achievementID == "expansion-1" })
    _ = GrowthEngine.addXP(2_000, to: &checkWorld, now: date, rng: &rng)
    _ = AchievementEngine.evaluate(world: &checkWorld, records: [], now: date, rng: &rng)
    XCTAssertTrue(checkWorld.achievements.contains { $0.achievementID == "expansion-1" })

    // Preferred egg biome routes growth eggs and auto-switches away once completed (including pending eggs).
    checkWorld.preferredEggBiomeID = "freshwater"
    _ = GrowthEngine.addXP(180, to: &checkWorld, now: date, rng: &rng)
    XCTAssertEqual(checkWorld.eggs.last?.source, .xpMilestone)
    XCTAssertEqual(checkWorld.eggs.last?.biomeID, "freshwater")
    // Auto-switches away from freshwater (12/12 discovered) and fantasy (all 12 already in pending eggs) to deep.
    checkWorld.discoveredSpecies = PlanetCatalog.species(in: "freshwater").map(\.speciesID)
    XCTAssertEqual(GrowthEngine.eggBiome(in: checkWorld)?.biomeID, "deep")
}
