import Foundation

/// All tunable game values live here so balancing never touches engine code.
struct PlanetRules: Sendable {
    var millilitersPerXP = 20
    var dailyXPCap = 60
    var rewardVersion = 4
    var rarityWeights: [FishRarity: Double] = [.common: 0.65, .rare: 0.25, .epic: 0.09, .legendary: 0.01]
    var rarePity = 10
    var legendaryPity = 30
    var maxInstancesPerSpecies = 3
    /// One egg on each level-up starting from Lv.3 so the first week has steady fish growth.
    var eggOnLevelUpFromLevel = 3
    var sandboxDrinkML = 1_000
    var sandboxXPGrant = 500
    /// Safe upper cap for totalXP to prevent integer overflow during infinite sandbox growth.
    var maxSafeXP = 1_000_000_000
    /// Minimum interval between consecutive normal-mode drink records (3 minutes) to prevent accidental spam.
    var drinkCooldownSeconds: TimeInterval = 180
    static let standard = PlanetRules()
}

enum PlanetCatalog {
    static let containers: [ContainerDefinition] = [
        ("glass", "玻璃杯", 0, 3), ("ceramic-cup", "陶瓷杯", 15, 4), ("ceramic-bowl", "陶瓷碗", 120, 5),
        ("clear-jar", "透明水罐", 240, 6), ("nano-cube", "纳米方缸", 420, 7), ("desk-tank", "桌面鱼缸", 600, 8),
        ("small-eco", "小型生态缸", 840, 10), ("medium-eco", "中型生态缸", 1080, 14), ("large-tank", "大型鱼缸", 1320, 16),
        ("aquascape", "造景鱼缸", 1620, 20), ("theme-eco", "主题生态缸", 1920, 24), ("multi-tank", "多缸组合", 2220, 28),
        ("panorama-wall", "全景水族墙", 2520, 32)
    ].enumerated().map { index, entry in
        ContainerDefinition(containerID: entry.0, level: index + 1, name: entry.1, requiredXP: entry.2, fishCapacity: entry.3,
                            assetID: "container." + entry.0, biomeCompatibility: ["freshwater", "coral", "deep", "fantasy"])
    }

    static func container(level: Int) -> ContainerDefinition {
        containers[max(0, min(containers.count - 1, level - 1))]
    }

    /// Highest base container reached; beyond level 13 growth continues as ecosystem expansion.
    static func level(forXP xp: Int) -> Int {
        containers.last { xp >= $0.requiredXP }?.level ?? 1
    }

    // MARK: - 48 Real-World Fish Species (4 Biomes × 12, including Predatory & Ancient Species)

    static let species: [FishSpeciesDefinition] = [
        // Freshwater (12 real-world freshwater fish)
        fish("blue-dot-tetra", "霓虹灯鱼", "freshwater", .common, .schooling, 0.055...0.09, .middle, group: "tetra", lore: "亚马逊流域经典小型灯鱼，体侧闪耀电光蓝与朱红荧光条纹。"),
        fish("orange-moonfish", "孔雀鱼", "freshwater", .common, .surface, 0.04...0.07, .upper, lore: "优雅绚丽的扇形大尾在水面下轻盈摆动，是最受欢迎的观赏鱼之一。"),
        fish("glass-fin", "玻璃拉拉鱼", "freshwater", .common, .slow, 0.025...0.045, .middle, lore: "通体如水晶般半透明，隐约可见脊骨与银亮内脏。"),
        fish("gold-bubble", "兰寿金鱼", "freshwater", .common, .slow, 0.02...0.036, .full, lore: "无背鳍、圆润饱满的传统红白金鱼，摆尾憨态可掬。"),
        fish("cyan-carplet", "虎皮鱼", "freshwater", .common, .schooling, 0.055...0.085, .middle, group: "tigerbarb", lore: "金黄躯干印有四道醒目黑虎纹与赤红鱼鳍，活泼好动。"),
        fish("silver-dart", "斑马鱼", "freshwater", .common, .fast, 0.075...0.12, .upper, group: "zebra", lore: "修长流线身躯布满蓝银纵纹，成群疾游极具节奏感。"),
        fish("violet-butterfly", "七彩神仙鱼", "freshwater", .rare, .longFin, 0.022...0.04, .middle, lore: "有「热带鱼之王」美誉，圆盘体型绘满松石蓝波纹。"),
        fish("red-crown", "红腹食人鱼", "freshwater", .rare, .dart, 0.05...0.09, .middle, lore: "南美著名食肉鱼，银灰脊背配炽红腹部，下颚强健有力、牙齿锋利。"),
        fish("moon-betta", "半月斗鱼", "freshwater", .rare, .solitary, 0.022...0.042, .upper, lore: "靛蓝与绯红交织的 180 度超大扇尾，领地意识极强的独行侠。"),
        fish("silver-koi", "红白锦鲤", "freshwater", .epic, .cruise, 0.025...0.042, .middle, lore: "雪白底色配鲜明朱红大斑，嘴角生须，从容巡游的吉祥象征。"),
        fish("glaze-guppy", "鳄雀鳝", "freshwater", .epic, .cruise, 0.03...0.055, .upper, lore: "北美远古食肉巨鱼，拥有鳄鱼般修长利吻与坚硬菱形硬鳞。"),
        fish("aurora-ray", "巨骨舌鱼", "freshwater", .legendary, .cruise, 0.02...0.036, .middle, lore: "亚马逊河顶级远古食肉霸主，青铜巨身尾部绽放绯红鳞甲。"),

        // Coral Reef (12 real-world coral reef fish)
        fish("coral-clownfish", "眼斑小丑鱼", "coral", .common, .schooling, 0.045...0.075, .middle, group: "clown", lore: "橘红身躯嵌有三道黑边白环，与海葵共生的珊瑚礁明星。"),
        fish("blue-damselfish", "蓝魔鬼雀鲷", "coral", .common, .fast, 0.07...0.11, .upper, lore: "电光钴蓝色娇小身躯在珊瑚枝间飞速穿梭。"),
        fish("yellow-butterfly", "黄火箭蝶鱼", "coral", .common, .surface, 0.04...0.065, .upper, lore: "明黄身躯、修长尖吻与黑白眼带，擅长在礁缝间觅食。"),
        fish("pearl-cardinal", "泗水玫瑰鱼", "coral", .common, .schooling, 0.028...0.05, .middle, group: "cardinal", lore: "银白体侧映着三道墨黑竖带与优雅飘逸的长丝背鳍。"),
        fish("green-parrotfish", "翠绿鹦嘴鱼", "coral", .common, .slow, 0.025...0.045, .middle, lore: "翠绿与粉红鳞片交相辉映，拥有坚硬如鹦鹉喙的齿板。"),
        fish("redspot-goby", "雷达虾虎鱼", "coral", .common, .bottom, 0.03...0.05, .lower, lore: "象牙白渐变炽红尾鳍，高竖天线状第一背鳍警惕四周。"),
        fish("flame-angelfish", "火焰神仙鱼", "coral", .rare, .cruise, 0.03...0.05, .middle, lore: "烈焰橘红躯干刻有黑虎纹，背臀鳍缘泛着深邃钴蓝。"),
        fish("purple-anthias", "刺河豚", "coral", .rare, .slow, 0.02...0.036, .middle, lore: "圆鼓鼓的斑点身躯与水灵大眼，遇惊时会鼓成带刺圆球。"),
        fish("spotted-lionfish", "狮子鱼（魔鬼蓑鲉）", "coral", .rare, .longFin, 0.018...0.032, .middle, lore: "红白斑马纹配放射状毒棘长鳍，华丽而危险的礁区伏击掠食者。"),
        fish("moonlight-butterfly", "蓝吊（拟刺尾鲷）", "coral", .epic, .fast, 0.055...0.09, .upper, lore: "宝蓝身躯、黑色调色盘纹路配亮黄尾鳍，敏捷优雅。"),
        fish("sapphire-tang", "绿裸胸鳝（大海鳗）", "coral", .epic, .cruise, 0.028...0.05, .lower, lore: "潜伏于珊瑚岩洞的翠绿食肉巨鳗，张口露齿极具威慑力。"),
        fish("coral-crownfish", "黑鳍礁鲨", "coral", .legendary, .glide, 0.035...0.06, .upper, lore: "珊瑚礁水域顶级食肉猎手，流线灰身配醒目墨黑尖鳍。"),

        // Deep Sea (12 real-world deep-sea fish — backed by AI-generated 16-bit sprites!)
        fish("silver-lanternfish", "灯笼鱼", "deep", .common, .schooling, 0.04...0.07, .middle, group: "lantern", lore: "腹侧排列整排蓝白生物发光器，夜晚成群上浮如深海银河。"),
        fish("crystal-fish", "深海斧头鱼", "deep", .common, .slow, 0.02...0.038, .upper, lore: "薄如银刃的奇特斧形身躯，依靠腹面微光在深海隐身。"),
        fish("deep-chimaera", "银鲛（幽灵鲨）", "deep", .common, .cruise, 0.028...0.048, .lower, lore: "与鲨鱼同源的四亿年深海古鱼，展翼如幽灵般无声滑行。"),
        fish("slender-abyss", "带鱼", "deep", .common, .fast, 0.06...0.095, .full, lore: "闪耀金属银光的细长带状猎手，背鳍如丝带般波浪起伏。"),
        fish("blueflame-goby", "水滴鱼", "deep", .common, .bottom, 0.015...0.028, .lower, lore: "栖息于千米深海的粉红软萌居民，自带一张忧郁表情。"),
        fish("blacksand-ray", "蓝点鳐", "deep", .common, .glide, 0.025...0.042, .lower, lore: "橄榄灰圆盘翼面撒满电光蓝斑，紧贴海底沙床优雅滑翔。"),
        fish("redlip-angler", "深海鮟鱇", "deep", .rare, .slow, 0.015...0.028, .lower, lore: "漆黑深渊伏击食肉鱼，挥舞头顶青蓝发光钓竿诱捕猎物。"),
        fish("barreleye", "管眼鱼（桶眼鱼）", "deep", .rare, .cruise, 0.018...0.032, .middle, lore: "头顶透明穹顶包裹一对翠绿管状眼，可透过头骨仰望上方。"),
        fish("striped-viperfish", "蝰鱼", "deep", .rare, .dart, 0.05...0.088, .middle, lore: "深海凶猛食肉鱼，细长黑身生有超长针状獠牙与体侧光点。"),
        fish("abyss-gulper", "吞噬鳗（宽咽鱼）", "deep", .epic, .cruise, 0.022...0.038, .lower, lore: "拥有鹈鹕般巨大弹性咽囊的深海食肉怪鱼，尾端闪烁红光。"),
        fish("starlight-eel", "皱鳃鲨", "deep", .epic, .cruise, 0.024...0.042, .lower, lore: "保留史前特征的深海活化石鲨鱼，鳗形暗褐躯干带六道皱鳃。"),
        fish("abyss-emperor", "皇带鱼（地震鱼）", "deep", .legendary, .cruise, 0.022...0.038, .middle, lore: "世界最长硬骨鱼，银白长带身躯配火焰般朱红冠羽背鳍。"),

        // Legendary Waters (12 real-world rare, ancient & predatory icons)
        fish("stardust-minnow", "蓝眼灯鱼", "fantasy", .common, .schooling, 0.05...0.085, .upper, group: "blueeye", lore: "半透明淡金小鱼，双眸闪耀宝石般璀璨电光蓝。"),
        fish("cloudtail-fish", "蝴蝶锦鲤", "fantasy", .common, .cruise, 0.028...0.048, .upper, lore: "白金鳞甲配如云纱般飘逸的超长龙凤尾鳍。"),
        fish("glaze-bubble", "木瓜箱鲀", "fantasy", .common, .slow, 0.02...0.036, .middle, lore: "明黄正方体小身躯点缀黑色圆斑，游动时像水中漂浮的骰子。"),
        fish("laurel-fin", "叶海龙", "fantasy", .common, .slow, 0.018...0.032, .middle, lore: "澳洲海域奇幻真实生灵，周身长满宛如海藻叶片的精巧附肢。"),
        fish("mistlight-tetra", "七彩麒麟鱼", "fantasy", .common, .bottom, 0.022...0.04, .lower, lore: "蓝橘翠绿迷幻花纹浑然天成，是大自然最华丽的真实像素艺术。"),
        fish("prism-carplet", "地图鱼", "fantasy", .common, .solitary, 0.035...0.058, .middle, lore: "南美高智商食肉慈鲷，墨黑体侧绘有炽红云纹与醒目尾眼斑。"),
        fish("starring-butterfly", "红尾鸭嘴鲶", "fantasy", .rare, .cruise, 0.028...0.048, .lower, lore: "亚马逊大型底栖食肉鲶鱼，黑背白腹、六根长须配鲜红尾鳍。"),
        fish("aurora-tail", "过背金龙鱼", "fantasy", .rare, .cruise, 0.03...0.052, .upper, lore: "远古骨舌鱼科珍稀食肉鱼，全身披覆耀眼黄金鳞甲与龙须。"),
        fish("dream-betta", "翻车鱼", "fantasy", .rare, .slow, 0.016...0.03, .middle, lore: "海洋中最重硬骨鱼，圆盘巨身与上下对称高鳍辨识度拉满。"),
        fish("galaxy-arowana", "腔棘鱼（矛尾鱼）", "fantasy", .epic, .cruise, 0.022...0.038, .lower, lore: "跨越四亿年时光的深海活化石，靛蓝装甲鳞片配叶状肉鳍。"),
        fish("eclipse-ray", "双髻鲨", "fantasy", .epic, .glide, 0.036...0.062, .upper, lore: "标志性 T 形锤头赋予 360 度立体视野，海洋顶级食肉猎手。"),
        fish("star-dragon-king", "鲸鲨", "fantasy", .legendary, .glide, 0.018...0.032, .middle, lore: "地球上最大的鱼类，深蓝宽背满布宛如星空的白色棋盘斑点。")
    ]

    static func species(_ id: String) -> FishSpeciesDefinition? { species.first { $0.speciesID == id } }
    static func species(in biomeID: String) -> [FishSpeciesDefinition] { species.filter { $0.biomeTags.contains(biomeID) } }

    static let starterSpecies = species(in: "freshwater").filter {
        ["blue-dot-tetra", "orange-moonfish", "gold-bubble", "violet-butterfly",
         "red-crown", "silver-koi"].contains($0.speciesID)
    }

    // MARK: - 4 Full Ecosystems

    static let panoramaXP = containers.last!.requiredXP
    static let growthEggInterval = 180

    static let biomes: [BiomeDefinition] = [
        .init(biomeID: "freshwater", name: "淡水世界", summary: "清澈溪流、沉木水草与淡水观赏／食肉鱼群。", requiredXP: 0, phase: 1, available: true),
        .init(biomeID: "coral", name: "珊瑚世界", summary: "暖色热带珊瑚礁、海葵岩洞与礁区掠食者。", requiredXP: panoramaXP, phase: 2, available: true),
        .init(biomeID: "deep", name: "深海世界", summary: "幽蓝深渊、发光生物与奇异深海猛兽。", requiredXP: panoramaXP + 480, phase: 3, available: true),
        .init(biomeID: "fantasy", name: "传奇秘境", summary: "极光水幕、古老活化石与海洋顶级巨兽。", requiredXP: panoramaXP + 960, phase: 3, available: true)
    ]

    static func biome(_ id: String) -> BiomeDefinition? { biomes.first { $0.biomeID == id } }

    // MARK: - 32 Original Decorations (4 Biomes × 8)

    static let decorations: [DecorationDefinition] = [
        // Freshwater
        deco("fw-vallisneria", "苦草丛", "freshwater", 0, 1),
        deco("fw-anubias", "水榕石", "freshwater", 5, 5),
        deco("fw-moss-rock", "青苔溪石", "freshwater", 6, 5),
        deco("fw-driftwood", "沉木枝", "freshwater", 8, 6),
        deco("fw-bamboo", "水竹林", "freshwater", 10, 6),
        deco("fw-stone-cave", "溪石洞穴", "freshwater", 12, 7),
        deco("fw-lotus-pad", "睡莲叶", "freshwater", 15, 8),
        deco("fw-lantern-stone", "石灯笼", "freshwater", 20, 9),
        // Coral
        deco("co-staghorn", "鹿角珊瑚", "coral", 0, 10),
        deco("co-kelp", "黄金海藻", "coral", 6, 10),
        deco("co-brain", "脑纹珊瑚", "coral", 8, 10),
        deco("co-sea-fan", "紫海扇", "coral", 10, 10),
        deco("co-anemone", "海葵花", "coral", 12, 11),
        deco("co-starfish-rock", "海星礁石", "coral", 12, 11),
        deco("co-giant-clam", "珍珠巨蚌", "coral", 15, 11),
        deco("co-reef-arch", "珊瑚礁拱门", "coral", 18, 12),
        // Deep Sea
        deco("dp-glow-kelp", "荧光海带", "deep", 0, 13),
        deco("dp-tube-worms", "发光管虫", "deep", 10, 13),
        deco("dp-vent", "深海热泉", "deep", 12, 13),
        deco("dp-glow-mushroom", "荧光海菌", "deep", 12, 13),
        deco("dp-basalt-cave", "玄武岩洞", "deep", 14, 13),
        deco("dp-jelly-bell", "灯笼水母柱", "deep", 15, 13),
        deco("dp-abyss-crystal", "深渊蓝晶", "deep", 16, 13),
        deco("dp-sunken-anchor", "沉船铁锚", "deep", 18, 13),
        // Fantasy
        deco("fn-aurora-crystal", "极光晶簇", "fantasy", 0, 13),
        deco("fn-cloud-kelp", "云雾水草", "fantasy", 10, 13),
        deco("fn-star-lotus", "星辉睡莲", "fantasy", 14, 13),
        deco("fn-rune-stone", "星纹符石", "fantasy", 15, 13),
        deco("fn-prism-coral", "棱镜珊瑚", "fantasy", 16, 13),
        deco("fn-moon-arch", "新月之门", "fantasy", 18, 13),
        deco("fn-float-lantern", "星海浮灯", "fantasy", 20, 13),
        deco("fn-nebula-shell", "星云螺壳", "fantasy", 22, 13)
    ]

    static func decoration(_ id: String) -> DecorationDefinition? { decorations.first { $0.decorationID == id } }
    static func decorations(in biomeID: String) -> [DecorationDefinition] { decorations.filter { $0.biomeID == biomeID } }

    // MARK: - 24 Persistent Achievements (4 Categories)

    static let firstDrinkAchievementID = "first-drop"

    static let achievements: [AchievementDefinition] = [
        // Hydration (5)
        ach(firstDrinkAchievementID, "第一滴水", "完成第一次饮水记录", .hydration, scales: 2, eggs: 1),
        ach("records-10", "细水长流", "累计记录 10 次饮水", .hydration, scales: 5, eggs: 0),
        ach("records-50", "滴水穿石", "累计记录 50 次饮水", .hydration, scales: 12, eggs: 1),
        ach("days-3", "三日同行", "累计 3 天有饮水记录", .hydration, scales: 6, eggs: 0),
        ach("goal-7", "七日同行", "累计 7 天有饮水记录", .hydration, scales: 15, eggs: 1),
        // Growth (6)
        ach("first-upgrade", "初见蜕变", "完成第一次容器升级", .growth, scales: 3, eggs: 0),
        ach("nano-tank", "鱼缸诞生", "容器升级到 Lv.05 纳米方缸", .growth, scales: 5, eggs: 0),
        ach("large-tank", "宽广水域", "容器升级到 Lv.09 大型鱼缸", .growth, scales: 10, eggs: 1),
        ach("unlock-coral", "珊瑚之门", "解锁珊瑚世界生态", .growth, scales: 12, eggs: 1),
        ach("panorama-wall", "全景水族墙", "完成全部 13 个基础容器", .growth, scales: 25, eggs: 1),
        ach("all-biomes", "四海巡礼", "解锁全部 4 个生态世界", .growth, scales: 30, eggs: 2),
        // Collection (8)
        ach("first-hatch", "初次孵化", "孵化第一枚鱼蛋", .collection, scales: 3, eggs: 0),
        ach("first-rare", "稀有来客", "获得一条稀有及以上的鱼", .collection, scales: 6, eggs: 0),
        ach("dex-12", "十二鳞光", "图鉴发现 12 种鱼类", .collection, scales: 12, eggs: 1),
        ach("dex-24", "半星图鉴", "图鉴发现 24 种鱼类", .collection, scales: 20, eggs: 1),
        ach("dex-48", "水滴星球博物家", "图鉴集齐全部 48 种鱼类", .collection, scales: 60, eggs: 3),
        ach("biome-freshwater-full", "淡水图鉴大师", "集齐淡水世界全部 12 种鱼", .collection, scales: 15, eggs: 1),
        ach("first-legendary", "传说之影", "获得任意一条传说鱼", .collection, scales: 20, eggs: 0),
        ach("all-legendary", "四海传说", "集齐全部 4 种传说鱼", .collection, scales: 50, eggs: 2),
        // Aquascape (5)
        ach("first-deco", "初次造景", "在鱼缸中放置第一件装饰", .aquascape, scales: 4, eggs: 0),
        ach("deco-5", "生态设计师", "单个鱼缸放置至少 5 件装饰", .aquascape, scales: 10, eggs: 1),
        ach("multi-tank-2", "双缸并立", "拥有至少 2 个生态鱼缸", .aquascape, scales: 10, eggs: 0),
        ach("multi-tank-4", "水族馆长", "拥有至少 4 个生态鱼缸", .aquascape, scales: 20, eggs: 1),
        ach("expansion-1", "星球扩张", "开启全景水族墙之后的星球扩建", .aquascape, scales: 25, eggs: 1)
    ]

    private static func fish(_ id: String, _ name: String, _ biome: String, _ rarity: FishRarity, _ behavior: FishBehavior,
                             _ speed: ClosedRange<Double>, _ zone: ActivityZone, group: String? = nil, lore: String = "") -> FishSpeciesDefinition {
        .init(speciesID: id, name: name, rarity: rarity, biomeTags: [biome], behaviorType: behavior,
              spriteAssetID: "fish." + id, animationAssetIDs: ["swim", "turn", "idle", "special"].map { "fish.\(id).\($0)" },
              swimSpeedRange: speed, activityZone: zone, schoolingGroup: group, unlockCondition: nil, lore: lore)
    }

    private static func deco(_ id: String, _ name: String, _ biome: String, _ cost: Int, _ level: Int) -> DecorationDefinition {
        .init(decorationID: id, name: name, biomeID: biome, scaleCost: cost, requiredLevel: level, assetID: "deco." + id)
    }

    private static func ach(_ id: String, _ title: String, _ detail: String, _ category: AchievementCategory, scales: Int, eggs: Int) -> AchievementDefinition {
        .init(achievementID: id, title: title, detail: detail, category: category, rewardScales: scales, rewardEggs: eggs)
    }
}
