import Foundation

// MARK: - Hydration

enum DrinkType: String, Codable, CaseIterable, Identifiable, Sendable {
    case water, tea, coffee, milkTea, milk, juice, other
    var id: String { rawValue }
    var name: String {
        switch self {
        case .water: return L("白水")
        case .tea: return L("茶")
        case .coffee: return L("咖啡")
        case .milkTea: return L("奶茶")
        case .milk: return L("牛奶")
        case .juice: return L("果汁")
        case .other: return L("其他饮品")
        }
    }
    /// Game reward tuning. The hydration log always uses the actual volume.
    var experiencePercent: Int {
        switch self {
        case .water: return 100
        case .tea: return 90
        case .coffee, .milk: return 80
        case .juice, .other: return 70
        case .milkTea: return 60
        }
    }

    /// Pixel droplet tint per category.
    var tint: UInt32 {
        switch self {
        case .water: return 0x6FD3F5
        case .tea: return 0x9BC46A
        case .coffee: return 0xA87449
        case .milkTea: return 0xD6A877
        case .milk: return 0xF1EEE4
        case .juice: return 0xF6A33C
        case .other: return 0xB59BEA
        }
    }
}

enum DrinkSource: String, Codable, Sendable { case quick, custom, notification, edit }

struct DrinkRecord: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var timestamp: Date
    var volumeML: Int
    var drinkType: DrinkType
    var source: DrinkSource
    var localDateKey: String
    var timeZoneIdentifier: String
}

struct QuickAmount: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var volumeML: Int
    var drinkType: DrinkType
    var custom = false
    var localizedName: String { custom ? name : L(name) }

    static let defaults: [QuickAmount] = [
        .init(id: "sip", name: "一小口", volumeML: 15, drinkType: .water),
        .init(id: "mouthful", name: "一口", volumeML: 20, drinkType: .water),
        .init(id: "gulp", name: "一大口", volumeML: 30, drinkType: .water),
        .init(id: "half-cup", name: "半杯", volumeML: 125, drinkType: .water),
        .init(id: "cup", name: "一杯", volumeML: 250, drinkType: .water),
        .init(id: "large-cup", name: "大杯", volumeML: 500, drinkType: .water),
        .init(id: "tea", name: "一杯茶", volumeML: 350, drinkType: .tea),
        .init(id: "coffee", name: "一杯咖啡", volumeML: 250, drinkType: .coffee),
        .init(id: "milk-tea", name: "一杯奶茶", volumeML: 500, drinkType: .milkTea)
    ]
    /// The compact Notch view shows these three by default.
    static let compactIDs = ["sip", "mouthful", "cup"]
}

struct HydrationProfile: Codable, Equatable, Sendable {
    /// nil disables the daily goal egg. XP always comes from recorded volume.
    var dailyGoalML: Int?
    var quickAmounts: [QuickAmount] = QuickAmount.defaults
    var compactQuickIDs: [String] = QuickAmount.compactIDs
    var worldQuickIDs: [String]?
    var defaultDrinkType: DrinkType = .water
    var trackingEnabled = true

    func favorites(for surface: HydrationShortcutSurface) -> [QuickAmount] {
        let ids = switch surface {
        case .compact: compactQuickIDs
        case .world: worldQuickIDs ?? Array(quickAmounts.prefix(surface.limit).map(\.id))
        }
        var seen = Set<String>()
        let selected = ids.compactMap { id in
            seen.insert(id).inserted ? quickAmounts.first { $0.id == id } : nil
        }
        return Array(selected.prefix(surface.limit))
    }
}

enum HydrationShortcutSurface {
    case compact, world

    var limit: Int { self == .compact ? 3 : 5 }
}

struct GrowthLedgerEntry: Codable, Equatable, Sendable {
    var dateKey: String
    var targetXP: Int
    var grantedXP: Int
    var rewardVersion: Int
    /// Historical award flag, retained when reading older saves.
    var goalEggGranted = false
}

// MARK: - World definitions

struct ContainerDefinition: Codable, Equatable, Identifiable, Sendable {
    var containerID: String
    var level: Int
    var name: String
    var requiredXP: Int
    var fishCapacity: Int
    var assetID: String
    var biomeCompatibility: [String]
    var id: String { containerID }
    var localizedName: String { L(name) }
}

enum FishRarity: String, Codable, CaseIterable, Comparable, Sendable {
    case common, rare, epic, legendary
    var name: String {
        switch self { case .common: return L("普通"); case .rare: return L("稀有"); case .epic: return L("史诗"); case .legendary: return L("传说") }
    }
    var rank: Int { FishRarity.allCases.firstIndex(of: self)! }
    static func < (a: Self, b: Self) -> Bool { a.rank < b.rank }
    var color: UInt32 {
        switch self { case .common: return 0xB9C6D2; case .rare: return 0x5EB4FF; case .epic: return 0xC27CFF; case .legendary: return 0xFFC94D }
    }
    /// Scales awarded when a duplicate beyond the per-species limit is converted.
    var scaleValue: Int {
        switch self { case .common: return 1; case .rare: return 3; case .epic: return 8; case .legendary: return 20 }
    }
}

enum FishBehavior: String, Codable, Sendable {
    case schooling, surface, slow, solitary, fast, longFin, dart, cruise, glide, bottom
    var name: String {
        switch self {
        case .schooling: return L("群游")
        case .surface: return L("上层游动")
        case .slow: return L("慢游")
        case .solitary: return L("独游")
        case .fast: return L("快游")
        case .longFin: return L("长鳍游动")
        case .dart: return L("冲刺")
        case .cruise: return L("优雅巡游")
        case .glide: return L("滑翔")
        case .bottom: return L("底层活动")
        }
    }
}

enum ActivityZone: String, Codable, Sendable {
    case full, upper, middle, lower
    /// Normalized vertical band (0 = bottom, 1 = surface) inside the tank interior.
    var band: ClosedRange<Double> {
        switch self { case .full: return 0.12...0.86; case .upper: return 0.58...0.9; case .middle: return 0.3...0.75; case .lower: return 0.08...0.4 }
    }
}

struct FishSpeciesDefinition: Codable, Equatable, Identifiable, Sendable {
    var speciesID: String
    var name: String
    var rarity: FishRarity
    var biomeTags: [String]
    var behaviorType: FishBehavior
    var spriteAssetID: String
    var animationAssetIDs: [String]
    /// Normalized tank widths per second.
    var swimSpeedRange: ClosedRange<Double>
    var activityZone: ActivityZone
    var schoolingGroup: String?
    var unlockCondition: String?
    var lore: String = ""
    var id: String { speciesID }
    var localizedName: String { L(name) }
    var localizedLore: String { L(lore) }
}

struct BiomeDefinition: Codable, Equatable, Identifiable, Sendable {
    var biomeID: String
    var name: String
    var summary: String
    var requiredXP: Int
    var xpAfterPanorama: Int { max(0, requiredXP - PlanetCatalog.panoramaXP) }
    var phase: Int
    var available: Bool
    var id: String { biomeID }
    var localizedName: String { L(name) }
    var localizedSummary: String { L(summary) }
    var localizedShortName: String {
        switch biomeID {
        case "freshwater": return L("淡水")
        case "coral": return L("珊瑚")
        case "deep": return L("深海")
        case "fantasy": return L("传奇")
        default: return L(name)
        }
    }
}

struct DecorationDefinition: Codable, Equatable, Identifiable, Sendable {
    var decorationID: String
    var name: String
    var biomeID: String
    var scaleCost: Int
    var requiredLevel: Int
    var assetID: String
    var id: String { decorationID }
    var localizedName: String { L(name) }
}

struct DecorationPlacement: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var decorationID: String
    /// Normalized position inside tank (0.06...0.94 horizontal, 0.0...0.85 vertical from sand).
    var x: Double
    var y: Double
    /// true = renders in front of fish; false = renders behind fish.
    var foreground: Bool
    var scale: Double = 1.0
}

enum AchievementCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case hydration, growth, collection, aquascape
    var id: String { rawValue }
    var name: String {
        switch self {
        case .hydration: return L("饮水")
        case .growth: return L("成长")
        case .collection: return L("收藏")
        case .aquascape: return L("造景")
        }
    }
}

struct AchievementDefinition: Codable, Equatable, Identifiable, Sendable {
    var achievementID: String
    var title: String
    var detail: String
    var category: AchievementCategory
    var rewardScales: Int
    var rewardEggs: Int
    var id: String { achievementID }
    var localizedTitle: String { L(title) }
    var localizedDetail: String { L(detail) }
}

struct UnlockedAchievement: Codable, Equatable, Identifiable, Sendable {
    var achievementID: String
    var unlockedAt: Date
    var id: String { achievementID }
}

// MARK: - Owned state

struct FishInstance: Codable, Equatable, Identifiable, Sendable {
    var instanceID: UUID
    var speciesID: String
    var acquiredAt: Date
    var variantID: String
    var randomSeed: UInt64
    var assignedAquariumID: String?
    var id: UUID { instanceID }
}

enum EggState: String, Codable, Sendable { case pending, hatching, hatched }

enum EggSource: String, Codable, Sendable {
    case dailyGoal, levelUp, sandbox, welcome, achievement, xpMilestone, biomeUnlock

    var label: String {
        switch self {
        case .dailyGoal: L("每日目标")
        case .levelUp: L("容器升级")
        case .sandbox: L("沙盒")
        case .welcome: L("第一口水")
        case .achievement: L("成就")
        case .xpMilestone: L("全景成长")
        case .biomeUnlock: L("生态解锁")
        }
    }
}

struct FishEgg: Codable, Equatable, Identifiable, Sendable {
    var eggID: UUID
    /// Decided when the egg is created so quitting mid-animation never re-rolls.
    var predeterminedSpeciesID: String
    var predeterminedInstanceID: UUID
    var predeterminedSeed: UInt64
    var state: EggState
    var source: EggSource
    var createdAt: Date
    var hatchedAt: Date?
    /// Set at hatch: whether the result became a collection individual or scales.
    var convertedToScales: Int?
    var biomeID: String?
    var id: UUID { eggID }
    var rarity: FishRarity { PlanetCatalog.species(predeterminedSpeciesID)?.rarity ?? .common }
}

struct RewardPityState: Codable, Equatable, Sendable {
    var rareMissCount = 0
    var legendaryMissCount = 0
    var drawCount = 0
}

struct AquariumState: Codable, Equatable, Identifiable, Sendable {
    var aquariumID: String
    var name: String
    var biomeID: String
    var containerLevel: Int
    /// Individuals the user arranged in this tank; the rest stay in the collection.
    var displayedInstanceIDs: [UUID]
    var decorations: [String]
    var placedDecorations: [DecorationPlacement]
    var environmentSettings: [String: String]
    var id: String { aquariumID }
    var localizedName: String { L(name) }

    init(aquariumID: String, name: String = "主鱼缸", biomeID: String, containerLevel: Int,
         displayedInstanceIDs: [UUID], decorations: [String] = [], placedDecorations: [DecorationPlacement] = [],
         environmentSettings: [String: String] = [:]) {
        self.aquariumID = aquariumID; self.name = name; self.biomeID = biomeID; self.containerLevel = containerLevel
        self.displayedInstanceIDs = displayedInstanceIDs; self.decorations = decorations
        self.placedDecorations = placedDecorations; self.environmentSettings = environmentSettings
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        aquariumID = try c.decode(String.self, forKey: .aquariumID)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? (aquariumID == "main" ? "主鱼缸" : "生态鱼缸")
        biomeID = try c.decode(String.self, forKey: .biomeID)
        containerLevel = try c.decode(Int.self, forKey: .containerLevel)
        displayedInstanceIDs = try c.decodeIfPresent([UUID].self, forKey: .displayedInstanceIDs) ?? []
        decorations = try c.decodeIfPresent([String].self, forKey: .decorations) ?? []
        placedDecorations = try c.decodeIfPresent([DecorationPlacement].self, forKey: .placedDecorations) ?? []
        environmentSettings = try c.decodeIfPresent([String: String].self, forKey: .environmentSettings) ?? [:]
    }
}

enum WorldMode: String, Codable, Sendable { case normal, sandbox }

struct AquariumWorldState: Codable, Equatable, Sendable {
    var worldID: UUID
    var mode: WorldMode
    var totalXP: Int
    var containerLevel: Int
    var unlockedBiomes: [String]
    var preferredEggBiomeID: String?
    var activeAquariumID: String
    var aquariums: [AquariumState]
    var fishCollection: [FishInstance]
    var eggs: [FishEgg]
    var discoveredSpecies: [String]
    var scales: Int
    var pity: RewardPityState
    var unlockedDecorations: [String]
    var achievements: [UnlockedAchievement]
    var expansionLevel: Int
    var lastUpdatedAt: Date

    init(worldID: UUID, mode: WorldMode, totalXP: Int, containerLevel: Int, unlockedBiomes: [String],
         activeAquariumID: String, aquariums: [AquariumState], fishCollection: [FishInstance],
         eggs: [FishEgg], discoveredSpecies: [String], scales: Int, pity: RewardPityState,
         unlockedDecorations: [String] = [], achievements: [UnlockedAchievement] = [],
         expansionLevel: Int = 0, lastUpdatedAt: Date) {
        self.worldID = worldID; self.mode = mode; self.totalXP = totalXP; self.containerLevel = containerLevel
        self.unlockedBiomes = unlockedBiomes; self.activeAquariumID = activeAquariumID; self.aquariums = aquariums
        self.fishCollection = fishCollection; self.eggs = eggs; self.discoveredSpecies = discoveredSpecies
        self.scales = scales; self.pity = pity; self.unlockedDecorations = unlockedDecorations
        self.achievements = achievements; self.expansionLevel = expansionLevel; self.lastUpdatedAt = lastUpdatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        worldID = try c.decode(UUID.self, forKey: .worldID)
        mode = try c.decode(WorldMode.self, forKey: .mode)
        totalXP = try c.decode(Int.self, forKey: .totalXP)
        containerLevel = try c.decode(Int.self, forKey: .containerLevel)
        unlockedBiomes = try c.decodeIfPresent([String].self, forKey: .unlockedBiomes) ?? []
        preferredEggBiomeID = try c.decodeIfPresent(String.self, forKey: .preferredEggBiomeID)
        activeAquariumID = try c.decode(String.self, forKey: .activeAquariumID)
        aquariums = try c.decode([AquariumState].self, forKey: .aquariums)
        fishCollection = try c.decodeIfPresent([FishInstance].self, forKey: .fishCollection) ?? []
        eggs = try c.decodeIfPresent([FishEgg].self, forKey: .eggs) ?? []
        discoveredSpecies = try c.decodeIfPresent([String].self, forKey: .discoveredSpecies) ?? []
        scales = try c.decodeIfPresent(Int.self, forKey: .scales) ?? 0
        pity = try c.decodeIfPresent(RewardPityState.self, forKey: .pity) ?? .init()
        unlockedDecorations = try c.decodeIfPresent([String].self, forKey: .unlockedDecorations) ?? []
        achievements = try c.decodeIfPresent([UnlockedAchievement].self, forKey: .achievements) ?? []
        expansionLevel = try c.decodeIfPresent(Int.self, forKey: .expansionLevel) ?? 0
        lastUpdatedAt = try c.decode(Date.self, forKey: .lastUpdatedAt)
    }

    static func fresh(mode: WorldMode, now: Date) -> Self {
        let biomes = mode == .sandbox ? PlanetCatalog.biomes.map(\.biomeID) : ["freshwater"]
        let defaultDecos = ["fw-vallisneria", "co-staghorn", "dp-glow-kelp", "fn-aurora-crystal"]
        return .init(worldID: UUID(), mode: mode, totalXP: 0, containerLevel: 1, unlockedBiomes: biomes,
                     activeAquariumID: "main",
                     aquariums: [.init(aquariumID: "main", name: "淡水主缸", biomeID: "freshwater", containerLevel: 1, displayedInstanceIDs: [])],
                     fishCollection: [], eggs: [], discoveredSpecies: [], scales: 0, pity: .init(),
                     unlockedDecorations: mode == .sandbox ? PlanetCatalog.decorations.map(\.decorationID) : defaultDecos,
                     achievements: [], expansionLevel: 0, lastUpdatedAt: now)
    }
    var activeAquarium: AquariumState {
        get { aquariums.first { $0.aquariumID == activeAquariumID } ?? aquariums[0] }
        set { if let i = aquariums.firstIndex(where: { $0.aquariumID == newValue.aquariumID }) { aquariums[i] = newValue } }
    }
    var pendingEggs: [FishEgg] { eggs.filter { $0.state != .hatched } }
    var displayedFish: [FishInstance] {
        let ids = activeAquarium.displayedInstanceIDs
        return ids.compactMap { id in fishCollection.first { $0.instanceID == id } }
    }
}

// MARK: - Archives

struct PlanetArchive: Codable, Equatable, Sendable {
    static let currentSchema = 4
    var schemaVersion = PlanetArchive.currentSchema
    var profile = HydrationProfile()
    var records: [DrinkRecord] = []
    var ledger: [GrowthLedgerEntry] = []
    var world: AquariumWorldState
    var welcomed = false

    init(now: Date = Date()) { world = .fresh(mode: .normal, now: now) }
}

struct SandboxProfile: Codable, Equatable, Sendable {
    static let currentSchema = 4
    var schemaVersion = SandboxProfile.currentSchema
    var sandboxWorldID: UUID
    var virtualWaterML: Int
    var infiniteWaterEnabled: Bool = false
    var autoHatchEnabled: Bool = false
    var sandboxXP: Int { world.totalXP }
    var world: AquariumWorldState
    var createdAt: Date

    init(sandboxWorldID: UUID, virtualWaterML: Int, infiniteWaterEnabled: Bool = false, autoHatchEnabled: Bool = false, world: AquariumWorldState, createdAt: Date) {
        self.sandboxWorldID = sandboxWorldID; self.virtualWaterML = virtualWaterML
        self.infiniteWaterEnabled = infiniteWaterEnabled; self.autoHatchEnabled = autoHatchEnabled
        self.world = world; self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        sandboxWorldID = try c.decode(UUID.self, forKey: .sandboxWorldID)
        virtualWaterML = try c.decodeIfPresent(Int.self, forKey: .virtualWaterML) ?? 0
        infiniteWaterEnabled = try c.decodeIfPresent(Bool.self, forKey: .infiniteWaterEnabled) ?? false
        autoHatchEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoHatchEnabled) ?? false
        world = try c.decode(AquariumWorldState.self, forKey: .world)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
    }

    /// The first sandbox may start as a copy of the normal world; afterwards the two never sync.
    static func copying(_ normal: AquariumWorldState?, now: Date) -> Self {
        var world = normal ?? .fresh(mode: .sandbox, now: now)
        world.worldID = UUID(); world.mode = .sandbox; world.lastUpdatedAt = now
        world.unlockedBiomes = PlanetCatalog.biomes.map(\.biomeID)
        world.unlockedDecorations = PlanetCatalog.decorations.map(\.decorationID)
        return .init(sandboxWorldID: world.worldID, virtualWaterML: 0, world: world, createdAt: now)
    }
}

enum PlanetDate {
    static func key(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
