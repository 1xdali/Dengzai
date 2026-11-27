import Foundation
import Combine

/// Concrete box avoiding existential inout opening in generic engine calls.
private struct BoxedRNG: RandomNumberGenerator {
    var base: any RandomNumberGenerator
    mutating func next() -> UInt64 { base.next() }
}

/// The single source of truth shared by the Notch tank and the full world window.
@MainActor final class PlanetStore: ObservableObject {
    static let shared = PlanetStore(disk: PlanetDisk(root: PlanetDisk.defaultRoot), preferences: .shared)

    @Published private(set) var loaded = false
    @Published private(set) var storageError: String?
    @Published private(set) var resetting = false
    @Published private(set) var archive = PlanetArchive()
    @Published private(set) var sandbox: SandboxProfile?
    @Published private(set) var notice: String?
    @Published private(set) var today = PlanetDate.key(Date())
    let events = PassthroughSubject<PlanetEvent, Never>()
    let preferences: WaterDropPlanetPreferences
    let disk: PlanetDisk
    var rules = PlanetRules.standard
    private let now: () -> Date
    private var rng: BoxedRNG
    private var loadTask: Task<Void, Never>?
    private var pending: [(PlanetStore) -> Void] = []
    private var subscriptions = Set<AnyCancellable>()
    private var cachedTodaySummary: (day: String, value: HydrationSummary)?
    private var lastDrink: Date?

    init(disk: PlanetDisk, preferences: WaterDropPlanetPreferences, now: @escaping () -> Date = Date.init,
         rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.disk = disk; self.preferences = preferences; self.now = now; self.rng = BoxedRNG(base: rng)
        preferences.$sandboxActive.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.objectWillChange.send() } }.store(in: &subscriptions)
    }

    // MARK: Loading

    func prepare() {
        guard !loaded, loadTask == nil else { return }
        loadTask = Task { [weak self, disk] in
            let result = await disk.load()
            guard let self else { return }
            apply(result)
        }
    }

    /// Synchronous load for probes and tests that need state before the run loop spins.
    func prepareNow() { guard !loaded, loadTask == nil else { return }; apply(disk.loadSync()) }

    private func apply(_ result: PlanetDisk.Loaded) {
        loadTask = nil
        if result.resetLegacySave, result.blockedFiles.isEmpty, preferences.sandboxActive {
            preferences.sandboxActive = false
        }
        setArchive(result.archive, recordsChanged: true)
        sandbox = result.sandbox
        if !result.recoveredFrom.isEmpty { notice = LF("部分存档无法读取，原文件已另存为 %@。", result.recoveredFrom.joined(separator: "、")) }
        if !result.blockedFiles.isEmpty {
            storageError = LF("无法安全读取存档（%@），原文件已保留，本次打开暂不保存改动。", result.blockedFiles.joined(separator: "、"))
        }
        loaded = true
        refreshDay()
        let queued = pending; pending = []
        if storageError == nil { queued.forEach { $0(self) } }
    }

    private func whenLoaded(_ action: @escaping (PlanetStore) -> Void) {
        guard storageError == nil, !resetting else { return }
        if loaded { action(self) } else { pending.append(action); prepare() }
    }

    var canEdit: Bool { loaded && storageError == nil && !resetting }

    func refreshDay() {
        let key = PlanetDate.key(now())
        if key != today { today = key }
    }

    // MARK: Derived state

    var sandboxActive: Bool { preferences.sandboxActive && sandbox != nil }
    var world: AquariumWorldState { sandboxActive ? sandbox!.world : archive.world }
    var todaySummary: HydrationSummary {
        if let cachedTodaySummary, cachedTodaySummary.day == today { return cachedTodaySummary.value }
        let summary = HydrationStats.summary(archive.records, dateKeys: [today])
        cachedTodaySummary = (today, summary)
        return summary
    }
    var todayLedger: GrowthLedgerEntry? { archive.ledger.first { $0.dateKey == today } }
    var container: ContainerDefinition { PlanetCatalog.container(level: world.containerLevel) }

    var lastDrinkTimestamp: Date? { lastDrink }

    /// Remaining cooldown seconds before the next normal-mode drink record is allowed (0 in sandbox or when ready).
    func drinkCooldownRemaining(at date: Date? = nil) -> Int {
        guard !sandboxActive, let last = lastDrinkTimestamp else { return 0 }
        let elapsed = (date ?? now()).timeIntervalSince(last)
        guard elapsed >= 0 else { return 0 }
        let rem = rules.drinkCooldownSeconds - elapsed
        return rem > 0 ? Int(ceil(rem)) : 0
    }

    /// Gentle human-readable description of time since last drink for mindful hydration cues.
    func sinceLastDrinkText(at date: Date? = nil) -> String? {
        guard !sandboxActive, let last = lastDrinkTimestamp else { return nil }
        let mins = max(0, Int((date ?? now()).timeIntervalSince(last) / 60))
        if mins < 1 { return L("刚刚喝过") }
        if mins < 60 { return LF("%d 分钟前喝过", mins) }
        let hours = mins / 60
        let rem = mins % 60
        return rem == 0 ? LF("%d 小时前喝过", hours) : LF("%d 小时 %d 分钟前喝过", hours, rem)
    }

    // MARK: Hydration

    /// Data is saved before any reward event is published, so animations can never lose a record.
    /// In normal mode, rejects consecutive drinks within `rules.drinkCooldownSeconds` (3 minutes).
    @discardableResult
    func record(volumeML: Int, type: DrinkType, source: DrinkSource = .quick) -> Bool {
        guard storageError == nil, !resetting, volumeML > 0, volumeML <= 5_000 else { return false }
        if loaded && !sandboxActive {
            let rem = drinkCooldownRemaining()
            if rem > 0 {
                let m = rem / 60, s = rem % 60
                let waitStr = m > 0 ? LF("%d 分 %d 秒", m, s) : LF("%d 秒", s)
                notice = LF("刚刚喝过水啦，%@后再记下一口（避免短时间连续过量饮水）", waitStr)
                return false
            }
        }
        whenLoaded { store in
            store.refreshDay()
            if store.sandboxActive { store.pourSandbox(volumeML); return }
            let date = store.now()
            let rem = store.drinkCooldownRemaining(at: date)
            if rem > 0 {
                let m = rem / 60, s = rem % 60
                let waitStr = m > 0 ? LF("%d 分 %d 秒", m, s) : LF("%d 秒", s)
                store.notice = LF("刚刚喝过水啦，%@后再记下一口（避免短时间连续过量饮水）", waitStr)
                return
            }
            if store.notice != nil { store.notice = nil }
            let zone = TimeZone.autoupdatingCurrent
            let record = DrinkRecord(id: UUID(), timestamp: date, volumeML: volumeML, drinkType: type, source: source,
                                     localDateKey: PlanetDate.key(date, timeZone: zone), timeZoneIdentifier: zone.identifier)
            var next = store.archive
            next.records.append(record)
            var events = GrowthEngine.settle(dateKey: record.localDateKey, archive: &next, rules: store.rules, now: date, rng: &store.rng)
            events += AchievementEngine.evaluate(world: &next.world, records: next.records, now: date, rng: &store.rng)
            store.commit(next, recordsChanged: true)
            store.publishEvents([.drink(volumeML: volumeML, type: type)] + events)
        }
        return true
    }

    @discardableResult
    func record(_ quick: QuickAmount) -> Bool { record(volumeML: quick.volumeML, type: quick.drinkType, source: quick.custom ? .custom : .quick) }

    /// Edits never re-grant XP for past days and never take back granted XP.
    func updateRecord(_ id: UUID, volumeML: Int, type: DrinkType) {
        guard canEdit else { return }
        guard volumeML > 0, volumeML <= 5_000, let index = archive.records.firstIndex(where: { $0.id == id }) else { return }
        var next = archive
        next.records[index].volumeML = volumeML
        next.records[index].drinkType = type
        let key = next.records[index].localDateKey
        var events: [PlanetEvent] = []
        if key == today {
            events = GrowthEngine.settle(dateKey: key, archive: &next, rules: rules, now: now(), rng: &rng)
            events += AchievementEngine.evaluate(world: &next.world, records: next.records, now: now(), rng: &rng)
        }
        else if let entry = next.ledger.firstIndex(where: { $0.dateKey == key }) {
            next.ledger[entry].targetXP = GrowthEngine.dailyTotals(on: key, records: next.records, rules: rules).targetXP
            next.ledger[entry].rewardVersion = rules.rewardVersion
        }
        commit(next, recordsChanged: true)
        events.forEach(self.events.send)
    }

    func deleteRecord(_ id: UUID) {
        guard canEdit else { return }
        guard archive.records.contains(where: { $0.id == id }) else { return }
        var next = archive
        next.records.removeAll { $0.id == id }
        commit(next, recordsChanged: true)
    }

    func setGoal(_ goal: Int?) {
        whenLoaded { store in
            var next = store.archive
            next.profile.dailyGoalML = goal.map { max(100, min(10_000, $0)) }
            store.commit(next)
        }
    }

    func addQuickAmount(_ amount: QuickAmount) {
        guard amount.volumeML > 0, amount.volumeML <= 5_000, !amount.name.isEmpty else { return }
        whenLoaded { store in
            var next = store.archive
            guard !next.profile.quickAmounts.contains(where: { $0.id == amount.id }) else { return }
            next.profile.quickAmounts.append(amount)
            store.commit(next)
        }
    }

    func setFavorite(_ id: String, selected: Bool, for surface: HydrationShortcutSurface) {
        whenLoaded { store in
            var next = store.archive
            var ids = next.profile.favorites(for: surface).map(\.id)
            if selected {
                guard ids.count < surface.limit, !ids.contains(id), next.profile.quickAmounts.contains(where: { $0.id == id }) else { return }
                ids.append(id)
            } else {
                guard ids.contains(id) else { return }
                ids.removeAll { $0 == id }
            }
            switch surface {
            case .compact: next.profile.compactQuickIDs = ids
            case .world: next.profile.worldQuickIDs = ids
            }
            store.commit(next)
        }
    }

    func setDefaultDrink(_ type: DrinkType) {
        whenLoaded { store in
            var next = store.archive
            next.profile.defaultDrinkType = type
            store.commit(next)
        }
    }

    func markWelcomed() {
        whenLoaded { store in
            guard !store.archive.welcomed else { return }
            var next = store.archive
            next.welcomed = true
            store.commit(next)
        }
    }

    // MARK: Fish

    /// The hatch result is persisted before the caller plays the hatching animation.
    @discardableResult
    func hatch(_ eggID: UUID) -> (FishEgg, FishInstance?)? {
        guard canEdit else { return nil }
        var target = world
        guard let result = RewardEngine.hatch(eggID: eggID, in: &target, rules: rules, now: now()) else { return nil }
        let extra = evaluateAchievements(in: &target)
        commitWorld(target)
        publishEvents([.hatched(result.0, result.1)] + extra)
        return result
    }

    func selectEggBiome(_ id: String) {
        guard canEdit, !sandboxActive, archive.world.unlockedBiomes.contains(id),
              archive.world.preferredEggBiomeID != id else { return }
        var next = archive
        next.world.preferredEggBiomeID = id
        commit(next)
    }

    func setDisplayed(_ id: UUID, _ displayed: Bool) -> Bool {
        guard canEdit else { return false }
        var target = world
        guard DisplayArrangement.setDisplayed(id, displayed, in: &target) else { return false }
        commitWorld(target)
        return true
    }

    // MARK: Multi-Aquarium & Aquascape

    @discardableResult
    func createAquarium(name: String, biomeID: String) -> AquariumState? {
        guard canEdit else { return nil }
        var target = world
        guard let created = AquariumManager.create(name: name, biomeID: biomeID, in: &target, now: now()) else { return nil }
        let extra = evaluateAchievements(in: &target)
        commitWorld(target)
        publishEvents(extra)
        return created
    }

    func renameAquarium(_ aquariumID: String, to name: String) {
        guard canEdit else { return }
        var target = world
        AquariumManager.rename(aquariumID, to: name, in: &target)
        commitWorld(target)
    }

    @discardableResult
    func deleteAquarium(_ aquariumID: String) -> Bool {
        guard canEdit else { return false }
        var target = world
        guard AquariumManager.delete(aquariumID, in: &target) else { return false }
        commitWorld(target)
        return true
    }

    func selectAquarium(_ aquariumID: String) {
        guard canEdit else { return }
        var target = world
        guard target.aquariums.contains(where: { $0.aquariumID == aquariumID }) else { return }
        target.activeAquariumID = aquariumID
        commitWorld(target)
    }

    @discardableResult
    func setAquariumBiome(_ biomeID: String, for aquariumID: String? = nil) -> Bool {
        guard canEdit else { return false }
        var target = world
        let id = aquariumID ?? target.activeAquariumID
        guard AquariumManager.setBiome(biomeID, for: id, in: &target) else { return false }
        commitWorld(target)
        PlanetAudio.shared.play(.biome)
        return true
    }

    @discardableResult
    func transferFish(_ fishID: UUID, to aquariumID: String) -> Bool {
        guard canEdit else { return false }
        var target = world
        guard AquariumManager.transfer(fishID: fishID, to: aquariumID, in: &target) else { return false }
        commitWorld(target)
        return true
    }

    @discardableResult
    func unlockDecoration(_ decorationID: String) -> Bool {
        guard canEdit else { return false }
        var target = world
        guard AquascapeEngine.unlock(decorationID, in: &target) else { return false }
        commitWorld(target)
        return true
    }

    @discardableResult
    func placeDecoration(_ decorationID: String, x: Double = 0.5, y: Double = 0.08, foreground: Bool = false) -> DecorationPlacement? {
        guard canEdit else { return nil }
        var target = world
        guard let placed = AquascapeEngine.place(decorationID, x: x, y: y, foreground: foreground, in: &target) else { return nil }
        let extra = evaluateAchievements(in: &target)
        commitWorld(target)
        publishEvents(extra)
        PlanetAudio.shared.play(.bubble)
        return placed
    }

    func moveDecoration(_ placementID: UUID, x: Double, y: Double) {
        guard canEdit else { return }
        var target = world
        AquascapeEngine.move(placementID, x: x, y: y, in: &target)
        commitWorld(target)
    }

    func toggleDecorationLayer(_ placementID: UUID) {
        guard canEdit else { return }
        var target = world
        AquascapeEngine.toggleLayer(placementID, in: &target)
        commitWorld(target)
    }

    func removeDecoration(_ placementID: UUID) {
        guard canEdit else { return }
        var target = world
        AquascapeEngine.remove(placementID, in: &target)
        commitWorld(target)
    }

    // MARK: Sandbox

    func unlockSandbox(code: String) -> Bool {
        guard SandboxEngine.verify(code) else { return false }
        preferences.sandboxUnlocked = true
        return true
    }

    func setSandboxActive(_ active: Bool, copyNormalWorld: Bool = true) {
        whenLoaded { store in
            if active && !store.preferences.sandboxUnlocked { store.preferences.sandboxUnlocked = true }
            if active && store.sandbox == nil {
                let profile = SandboxProfile.copying(copyNormalWorld ? store.archive.world : nil, now: store.now())
                store.commitSandbox(profile)
            }
            store.preferences.sandboxActive = active
            store.objectWillChange.send()
        }
    }

    func resetSandbox(copyNormalWorld: Bool) {
        guard canEdit else { return }
        guard sandbox != nil else { return }
        let profile = SandboxProfile.copying(copyNormalWorld ? archive.world : nil, now: now())
        commitSandbox(profile)
    }

    func setSandboxInfiniteWater(_ enabled: Bool) {
        guard canEdit else { return }
        guard var profile = sandbox, sandboxActive else { return }
        profile.infiniteWaterEnabled = enabled
        commitSandbox(profile)
    }

    func setSandboxAutoHatch(_ enabled: Bool) {
        guard canEdit else { return }
        guard var profile = sandbox, sandboxActive else { return }
        profile.autoHatchEnabled = enabled
        commitSandbox(profile)
    }

    func pourSandbox(_ volumeML: Int) {
        guard canEdit else { return }
        guard var profile = sandbox, sandboxActive, volumeML > 0 else { return }
        var events = SandboxEngine.pour(&profile, volumeML: volumeML, rules: rules, now: now(), rng: &rng)
        events += AchievementEngine.evaluate(world: &profile.world, records: [], virtualWaterML: profile.virtualWaterML, now: now(), rng: &rng)
        commitSandbox(profile)
        publishEvents(events)
    }

    func sandboxGrantXP(_ amount: Int) {
        guard canEdit else { return }
        guard var profile = sandbox, sandboxActive, amount > 0 else { return }
        var events = GrowthEngine.addXP(amount, to: &profile.world, rules: rules, now: now(), rng: &rng)
        events += AchievementEngine.evaluate(world: &profile.world, records: [], virtualWaterML: profile.virtualWaterML, now: now(), rng: &rng)
        commitSandbox(profile)
        publishEvents(events)
    }

    func sandboxDrawEgg(biomeID: String? = nil) {
        sandboxDrawEggs(count: 1, biomeID: biomeID, autoHatch: sandbox?.autoHatchEnabled ?? false)
    }

    func sandboxDrawEggs(count: Int, biomeID: String? = nil, autoHatch: Bool = false) {
        guard canEdit else { return }
        guard var profile = sandbox, sandboxActive, count > 0 else { return }
        let clamped = min(100, count)
        var events: [PlanetEvent] = []
        for _ in 0..<clamped {
            let egg = RewardEngine.makeEgg(in: &profile.world, source: .sandbox, biomeID: biomeID, rules: rules, now: now(), rng: &rng)
            events.append(.egg(egg))
            if autoHatch, let res = RewardEngine.hatch(eggID: egg.eggID, in: &profile.world, rules: rules, now: now()) {
                events.append(.hatched(res.0, res.1))
            }
        }
        events += AchievementEngine.evaluate(world: &profile.world, records: [], virtualWaterML: profile.virtualWaterML, now: now(), rng: &rng)
        commitSandbox(profile)
        publishEvents(events)
    }

    /// Development entry, kept apart from sandbox gameplay.
    func sandboxUnlockAllForTesting() {
        guard canEdit else { return }
        guard var profile = sandbox, sandboxActive else { return }
        SandboxEngine.unlockAllForTesting(&profile.world, now: now())
        _ = AchievementEngine.evaluate(world: &profile.world, records: [], virtualWaterML: profile.virtualWaterML, now: now(), rng: &rng)
        commitSandbox(profile)
    }

    private func evaluateAchievements(in target: inout AquariumWorldState) -> [PlanetEvent] {
        if target.mode == .sandbox {
            return AchievementEngine.evaluate(world: &target, records: [], virtualWaterML: sandbox?.virtualWaterML ?? 0, now: now(), rng: &rng)
        }
        return AchievementEngine.evaluate(world: &target, records: archive.records, now: now(), rng: &rng)
    }

    private func publishEvents(_ list: [PlanetEvent]) {
        var bestSound: (priority: Int, sound: PlanetAudio.Sound)?
        func consider(_ priority: Int, _ sound: PlanetAudio.Sound) {
            if bestSound == nil || priority > bestSound!.priority { bestSound = (priority, sound) }
        }
        for event in list {
            events.send(event)
            switch event {
            case .drink: consider(1, .drop)
            case .hatched(let egg, _):
                switch egg.rarity {
                case .legendary: consider(6, .legendary)
                case .epic, .rare: consider(5, .rare)
                case .common: consider(2, .hatch)
                }
            case .biomeUnlocked: consider(4, .biome)
            case .levelUp: consider(3, .levelup)
            default: break
            }
        }
        if let bestSound { PlanetAudio.shared.play(bestSound.sound) }
    }

    // MARK: Persistence

    func resetData(completion: @escaping (String?) -> Void) {
        guard canEdit else { return }
        var fresh = PlanetArchive(now: now())
        fresh.profile = archive.profile
        let resetArchive = fresh
        resetting = true
        disk.reset(archive: resetArchive) { [weak self] result in
            guard let self else { return }
            resetting = false
            switch result {
            case .saved:
                setArchive(resetArchive, recordsChanged: true)
                sandbox = nil
                preferences.sandboxActive = false
                notice = nil
                refreshDay()
                completion(nil)
            case .failed:
                completion(L("无法保存重置结果，原有进度已保留。请检查磁盘空间和文件权限。"))
            case .sandboxRestoreFailed:
                sandbox = nil
                preferences.sandboxActive = false
                completion(L("饮水记录和正常进度已保留，沙盒存档未能恢复。请检查磁盘空间和文件权限。"))
            }
        }
    }

    private func setArchive(_ next: PlanetArchive, recordsChanged: Bool) {
        if recordsChanged {
            cachedTodaySummary = nil
            lastDrink = next.records.lazy.map(\.timestamp).max()
        }
        archive = next
    }

    private func commit(_ next: PlanetArchive, recordsChanged: Bool = false) {
        setArchive(next, recordsChanged: recordsChanged)
        disk.write(archive: next) { [weak self] saved in if !saved { self?.notice = L("未能保存水滴星球存档，请检查磁盘空间。") } }
    }

    private func commitSandbox(_ next: SandboxProfile) {
        sandbox = next
        disk.write(sandbox: next) { [weak self] saved in if !saved { self?.notice = L("未能保存沙盒存档。") } }
    }

    private func commitWorld(_ world: AquariumWorldState) {
        if sandboxActive, var profile = sandbox { profile.world = world; commitSandbox(profile) }
        else { var next = archive; next.world = world; commit(next) }
    }

    func dismissNotice() { notice = nil }

    func finish() async {
        await loadTask?.value
        await disk.flush()
    }
}
