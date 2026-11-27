import SwiftUI

// MARK: - Hatching

/// The result is saved before the first frame; quitting mid-animation keeps the same fish.
struct EggHatchingView: View {
    let egg: FishEgg
    let visible: Bool
    let done: () -> Void
    @ObservedObject var store: PlanetStore = .shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = 0
    @State private var shake = false
    @State private var result: (FishEgg, FishInstance?)?

    var body: some View {
        let species = PlanetCatalog.species(egg.predeterminedSpeciesID)
        let rarity = species?.rarity ?? egg.rarity
        let rarityColor = PlanetPalette.rarity(rarity)
        ZStack {
            Color.black.opacity(0.76).ignoresSafeArea().onTapGesture { if stage >= 5 { done() } }
            VStack(spacing: 16) {
                Text(stage >= 5 ? L("★ 孵化成功 ★") : LF("%@鱼蛋正在孵化…", rarity.name))
                    .font(PlanetFont.pixel(14))
                    .foregroundStyle(stage >= 5 ? rarityColor : PlanetPalette.gold)
                ZStack {
                    PixelNotchShape(notch: 4)
                        .fill(RadialGradient(colors: [(stage >= 5 ? rarityColor : PlanetPalette.water).opacity(0.28), PlanetPalette.recess],
                                             center: .center, startRadius: 8, endRadius: 115))
                        .frame(width: 268, height: 176)
                        .overlay(PixelNotchShape(notch: 4).strokeBorder((stage >= 5 ? rarityColor : PlanetPalette.bevelLight).opacity(0.6), lineWidth: 1.5))
                    if stage < 5 {
                        formalEggThumb(rarity: rarity, crack: max(0, min(3, stage - 1)), size: 112)
                            .rotationEffect(.degrees(shake ? 7 : -7), anchor: .bottom)
                            .animation(stage == 1 ? .easeInOut(duration: 0.09).repeatForever(autoreverses: true) : .default, value: shake)
                    }
                    if stage == 5 { burst(color: rarityColor, count: rarity == .legendary ? 22 : (rarity >= .rare ? 16 : 12)) }
                    if stage >= 5, let species {
                        formalFishThumb(speciesID: species.speciesID, silhouette: false, maxHeight: 110)
                            .transition(.scale.combined(with: .opacity))
                    }
                }.frame(height: 180)
                if stage >= 5, let species {
                    VStack(spacing: 6) {
                        HStack(spacing: 8) {
                            Text(species.localizedName).font(PlanetFont.pixel(20))
                            PixelTag(text: species.rarity.name, tint: rarityColor, filled: true)
                        }
                        Text("\(PlanetCatalog.biome(species.biomeTags.first ?? "freshwater")?.localizedName ?? L("淡水世界")) · \(species.behaviorType.name)")
                            .font(PlanetFont.body(12, weight: .medium)).foregroundStyle(rarityColor)
                        if !species.lore.isEmpty {
                            Text(species.localizedLore).font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.ink.opacity(0.85)).multilineTextAlignment(.center)
                        }
                        if let scales = result?.0.convertedToScales {
                            Text(LF("已拥有 %d 条同种个体，已化为 %d 枚鱼鳞。", store.rules.maxInstancesPerSpecies, scales))
                                .font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.gold)
                        } else {
                            Text(store.world.displayedFish.contains { $0.instanceID == egg.predeterminedInstanceID } ? L("已游入当前鱼缸！") : L("鱼缸已满，已安全收入收藏。"))
                                .font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.muted)
                        }
                    }
                    Button(L("收入水世界")) { done() }
                        .buttonStyle(PixelArcadeButtonStyle(tint: rarityColor, prominent: true))
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button(L("跳过动画")) { withAnimation { stage = 5 } }
                        .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.muted))
                }
            }
            .padding(24)
            .frame(width: 360)
            .pixelPanel(fill: PlanetPalette.panel, accent: stage >= 5 ? rarityColor : PlanetPalette.gold, notch: 5, rivets: true)
        }
        .onAppear { result = store.hatch(egg.eggID) }
        .task(id: visible) {
            guard visible, !reduceMotion else { stage = 5; shake = false; return }
            let steps: [(Duration, Int)] = [(.milliseconds(250), 1), (.milliseconds(750), 2),
                                           (.milliseconds(400), 3), (.milliseconds(400), 4), (.milliseconds(500), 5)]
            for (delay, next) in steps {
                guard stage < next else { return }
                do { try await Task.sleep(for: delay) } catch { return }
                guard !Task.isCancelled, stage < next else { return }
                withAnimation(.easeOut(duration: 0.2)) { stage = next }
                if next == 1 { shake = true }
                if next == 2 || next == 3 { PlanetAudio.shared.play(.crack) }
                if next >= 4 { shake = false }
            }
        }
    }

    private func burst(color: Color, count: Int) -> some View {
        ZStack {
            ForEach(0..<count, id: \.self) { i in
                Rectangle().fill(i % 3 == 0 ? PlanetPalette.gold : color)
                    .frame(width: 6, height: 6)
                    .offset(x: cos(Double(i) / Double(count) * 6.28) * 100, y: sin(Double(i) / Double(count) * 6.28) * 68)
            }
        }.transition(.scale(scale: 0.2).combined(with: .opacity))
    }
}

// MARK: - Aquascape Workshop (32 Decorations + Interactive Layer & Position Editor)

struct PlanetAquascapePage: View {
    @ObservedObject var store: PlanetStore = .shared
    @State private var biomeFilter: String = "freshwater"
    @State private var selectedPlacementID: UUID?
    @State private var notice: String?

    var body: some View {
        let world = store.world
        let tank = world.activeAquarium
        let decos = PlanetCatalog.decorations(in: biomeFilter)

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .bottom) {
                    pageTitle(L("造景工坊"), L("放置装饰后，可直接用鼠标在上方活鱼缸里按住拖动调整位置。"))
                    Spacer()
                    HStack(spacing: 8) {
                        if store.sandboxActive { PixelTag(text: L("∞ 沙盒全开放"), tint: PlanetPalette.gold, filled: true) }
                        PixelTag(text: LF("鱼鳞 %d", world.scales), tint: PlanetPalette.water)
                        PixelTag(text: LF("当前：%@（%d 件）", tank.localizedName, tank.placedDecorations.count), tint: PlanetPalette.xp)
                    }
                }

                // Placed Decorations Inspector
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(LF("已放置装饰（%d）", tank.placedDecorations.count)).font(PlanetFont.pixel(14))
                        Spacer()
                        Text(L("前景装饰会遮挡鱼类，背景装饰位于鱼群后方。")).font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.muted)
                    }
                    if tank.placedDecorations.isEmpty {
                        Text(L("当前鱼缸还没有装饰，从下方挑选任意生态装饰点击「放置」即可。")).font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.muted)
                    } else {
                        ForEach(tank.placedDecorations) { item in
                            let def = PlanetCatalog.decoration(item.decorationID)
                            let isSelected = selectedPlacementID == item.id
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 10) {
                                    formalDecoThumb(item.decorationID, size: 28)
                                    Text(def?.localizedName ?? item.decorationID).font(PlanetFont.pixel(12))
                                    PixelTag(text: item.foreground ? L("前景遮挡") : L("背景衬托"), tint: item.foreground ? PlanetPalette.gold : PlanetPalette.water)
                                    Spacer()
                                    Button(isSelected ? L("收起调整") : L("移动位置")) { selectedPlacementID = isSelected ? nil : item.id }
                                        .buttonStyle(PixelButtonStyle(tint: PlanetPalette.water))
                                    Button(L("切换层级")) { store.toggleDecorationLayer(item.id) }
                                        .buttonStyle(PixelButtonStyle(tint: PlanetPalette.xp))
                                    Button(L("移除")) { store.removeDecoration(item.id); if isSelected { selectedPlacementID = nil } }
                                        .buttonStyle(PixelButtonStyle(tint: PlanetPalette.coral))
                                }
                                if isSelected {
                                    HStack(spacing: 16) {
                                        HStack(spacing: 8) {
                                            Text(L("水平")).font(PlanetFont.pixel(10)).foregroundStyle(PlanetPalette.muted)
                                            PixelSlider(value: Binding(get: { item.x }, set: { store.moveDecoration(item.id, x: $0, y: item.y) }), range: 0.06...0.94, tint: PlanetPalette.water)
                                        }
                                        HStack(spacing: 8) {
                                            Text(L("高度")).font(PlanetFont.pixel(10)).foregroundStyle(PlanetPalette.muted)
                                            PixelSlider(value: Binding(get: { item.y }, set: { store.moveDecoration(item.id, x: item.x, y: $0) }), range: 0.0...0.75, tint: PlanetPalette.xp)
                                        }
                                    }.padding(.top, 2)
                                }
                            }
                            .padding(8)
                            .pixelPanel(fill: isSelected ? PlanetPalette.panelHigh : PlanetPalette.recess, accent: isSelected ? PlanetPalette.water : nil, notch: 3)
                        }
                    }
                }
                .padding(14)
                .pixelPanel(fill: PlanetPalette.panel, notch: 4, rivets: true)

                // 32 Decorations Catalog
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text(L("装饰图鉴与商店（32 种）")).font(PlanetFont.pixel(14))
                        Spacer()
                        ForEach(PlanetCatalog.biomes) { biome in
                            Button(biome.localizedName) { biomeFilter = biome.biomeID }
                                .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.water, prominent: biomeFilter == biome.biomeID))
                        }
                    }
                    if let notice { Text(notice).font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.gold) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 168), spacing: 10)], spacing: 10) {
                        ForEach(decos) { deco in
                            let unlocked = AquascapeEngine.isUnlocked(deco.decorationID, in: world)
                            VStack(spacing: 8) {
                                ZStack {
                                    PixelNotchShape(notch: 3).fill(PlanetPalette.recess)
                                    formalDecoThumb(deco.decorationID, size: 54)
                                }.frame(height: 68)
                                HStack {
                                    Text(deco.localizedName).font(PlanetFont.pixel(12))
                                    Spacer()
                                    if unlocked {
                                        PixelTag(text: L("已拥有"), tint: PlanetPalette.xp)
                                    } else {
                                        PixelTag(text: LF("%d 鱼鳞", deco.scaleCost), tint: PlanetPalette.gold)
                                    }
                                }
                                if unlocked {
                                    HStack(spacing: 6) {
                                        Button(L("放背景")) {
                                            _ = store.placeDecoration(deco.decorationID, x: Double.random(in: 0.14...0.86), y: 0.05, foreground: false)
                                            notice = LF("已将「%@」放入鱼缸背景层。", deco.localizedName)
                                        }.buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.water))
                                        Button(L("放前景")) {
                                            _ = store.placeDecoration(deco.decorationID, x: Double.random(in: 0.14...0.86), y: 0.02, foreground: true)
                                            notice = LF("已将「%@」放入鱼缸前景层。", deco.localizedName)
                                        }.buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.xp))
                                    }
                                } else {
                                    let canAfford = world.containerLevel >= deco.requiredLevel && world.scales >= deco.scaleCost
                                    Button(world.containerLevel < deco.requiredLevel ? LF("需 Lv.%d", deco.requiredLevel) : LF("用 %d 鱼鳞解锁", deco.scaleCost)) {
                                        if store.unlockDecoration(deco.decorationID) {
                                            notice = LF("已解锁装饰「%@」！", deco.localizedName)
                                        } else {
                                            notice = LF("需要容器 Lv.%d 且拥有 %d 枚鱼鳞。", deco.requiredLevel, deco.scaleCost)
                                        }
                                    }.buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.gold)).disabled(!canAfford)
                                }
                            }
                            .padding(10)
                            .pixelPanel(fill: PlanetPalette.panel, accent: unlocked ? PlanetPalette.water.opacity(0.5) : nil, notch: 3)
                        }
                    }
                }
                .padding(14)
                .pixelPanel(fill: PlanetPalette.panel, notch: 4, rivets: true)
            }
            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 64)
        }
        .onAppear { biomeFilter = store.world.activeAquarium.biomeID }
    }
}

// MARK: - Dex (48 Species Compendium + Grouped ×N Tank Allocation)

private enum DexOwnershipFilter: String, CaseIterable {
    case all = "全部"
    case owned = "已拥有"
    case inTank = "当前缸中"

    var localizedTitle: String { L(rawValue) }
}

struct PlanetDexPage: View {
    @ObservedObject var store: PlanetStore = .shared
    @State private var ownershipFilter: DexOwnershipFilter = .all
    @State private var biomeFilter: String? = nil
    @State private var rarityFilter: FishRarity? = nil
    @State private var message: String?

    var body: some View {
        let world = store.world
        let capacity = DisplayArrangement.capacity(world)
        let ownedBySpecies = Dictionary(grouping: world.fishCollection, by: \.speciesID)
        let displayedIDs = Set(world.activeAquarium.displayedInstanceIDs)
        let ownedSpeciesCount = ownedBySpecies.count
        let inTankSpeciesCount = PlanetCatalog.species.filter { sp in
            (ownedBySpecies[sp.speciesID] ?? []).contains { displayedIDs.contains($0.instanceID) }
        }.count

        let visibleSpecies = PlanetCatalog.species.filter { sp in
            let instances = ownedBySpecies[sp.speciesID] ?? []
            let matchesOwner: Bool = {
                switch ownershipFilter {
                case .all: return true
                case .owned: return !instances.isEmpty
                case .inTank: return instances.contains { displayedIDs.contains($0.instanceID) }
                }
            }()
            return matchesOwner
                && (biomeFilter == nil || sp.biomeTags.contains(biomeFilter!))
                && (rarityFilter == nil || sp.rarity == rarityFilter)
        }

        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .bottom) {
                    pageTitle(L("鱼类图鉴与鱼缸分配"), L("同类鱼按 ×数量 合并展示，直接在卡片上增减入缸数量。"))
                    Spacer()
                    HStack(spacing: 10) {
                        PixelTag(
                            text: capacity == 0 ? L("纳米方缸起展示") : "\(world.activeAquarium.localizedName) \(world.displayedFish.count)/\(capacity)",
                            tint: world.displayedFish.count >= capacity && capacity > 0 ? PlanetPalette.gold : PlanetPalette.xp,
                            filled: true
                        )
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(LF("已发现 %d/%d · 共 %d 条", world.discoveredSpecies.count, PlanetCatalog.species.count, world.fishCollection.count))
                                .font(PlanetFont.pixel(11)).foregroundStyle(PlanetPalette.water)
                            PixelProgressBar(fraction: Double(world.discoveredSpecies.count) / Double(max(1, PlanetCatalog.species.count)),
                                             tint: PlanetPalette.water, segments: 16)
                                .frame(width: 150, height: 8)
                        }
                    }
                }

                // Row 1: Ownership / Active-Tank Quick Filter + Biome Filter
                HStack(spacing: 6) {
                    ForEach(DexOwnershipFilter.allCases, id: \.self) { mode in
                        let count: Int = {
                            switch mode {
                            case .all: return PlanetCatalog.species.count
                            case .owned: return ownedSpeciesCount
                            case .inTank: return inTankSpeciesCount
                            }
                        }()
                        Button("\(mode.localizedTitle) \(count)") { ownershipFilter = mode }
                            .buttonStyle(PixelArcadeButtonStyle(tint: mode == .inTank ? PlanetPalette.xp : PlanetPalette.water, prominent: ownershipFilter == mode))
                    }
                    Rectangle().fill(PlanetPalette.line).frame(width: 1, height: 18).padding(.horizontal, 4)
                    Button(L("全生态")) { biomeFilter = nil }
                        .buttonStyle(PixelButtonStyle(tint: PlanetPalette.water, prominent: biomeFilter == nil))
                    ForEach(PlanetCatalog.biomes) { b in
                        let found = PlanetCatalog.species(in: b.biomeID).filter { world.discoveredSpecies.contains($0.speciesID) }.count
                        Button("\(b.localizedShortName) \(found)/12") { biomeFilter = b.biomeID }
                            .buttonStyle(PixelButtonStyle(tint: PlanetPalette.xp, prominent: biomeFilter == b.biomeID))
                    }
                    Spacer()
                }

                // Row 2: Rarity Filter + Status Feedback
                HStack(spacing: 6) {
                    filterButton(L("全部稀有度"), rarity: nil, count: visibleSpecies.count)
                    ForEach(FishRarity.allCases, id: \.self) { rarity in
                        let c = PlanetCatalog.species.filter { (biomeFilter == nil || $0.biomeTags.contains(biomeFilter!)) && $0.rarity == rarity }.count
                        filterButton(rarity.name, rarity: rarity, count: c)
                    }
                    Spacer()
                    if let message {
                        Text(message).font(PlanetFont.body(11, weight: .medium)).foregroundStyle(PlanetPalette.gold)
                    }
                }

                // Unified Specimen & Allocation Grid
                if visibleSpecies.isEmpty {
                    Text(ownershipFilter == .inTank ? L("当前鱼缸还没有放入符合条件的鱼，切到「已拥有」即可一键放入。") : L("没有符合筛选条件的鱼类。"))
                        .font(PlanetFont.body(12)).foregroundStyle(PlanetPalette.muted)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 36)
                        .pixelPanel(fill: PlanetPalette.recess, notch: 4)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 204), spacing: 10)], spacing: 10) {
                        ForEach(visibleSpecies) { species in
                            speciesCard(species, instances: ownedBySpecies[species.speciesID] ?? [], displayedIDs: displayedIDs, capacity: capacity, world: world)
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 64)
        }
    }

    private func filterButton(_ title: String, rarity: FishRarity?, count: Int) -> some View {
        let selected = rarityFilter == rarity
        let tint = rarity.map(PlanetPalette.rarity) ?? PlanetPalette.water
        return Button { rarityFilter = rarity } label: {
            Text("\(title) \(count)")
        }.buttonStyle(PixelButtonStyle(tint: tint, prominent: selected))
    }

    private func speciesCard(_ species: FishSpeciesDefinition, instances: [FishInstance], displayedIDs: Set<UUID>, capacity: Int, world: AquariumWorldState) -> some View {
        let discovered = world.discoveredSpecies.contains(species.speciesID)
        let owned = instances.count
        let shownInstances = instances.filter { displayedIDs.contains($0.instanceID) }
        let hiddenInstances = instances.filter { !displayedIDs.contains($0.instanceID) }
        let tint = PlanetPalette.rarity(species.rarity)
        let biomeShort = PlanetCatalog.biome(species.biomeTags.first ?? "freshwater")?.localizedShortName ?? L("淡水")

        return VStack(alignment: .leading, spacing: 7) {
            ZStack {
                LinearGradient(
                    colors: discovered ? [Color(hex: 0x164469), Color(hex: 0x0B233D)] : [Color(hex: 0x0A1526), Color(hex: 0x070F1C)],
                    startPoint: .top, endPoint: .bottom
                )
                .clipShape(PixelNotchShape(notch: 3))
                .overlay(PixelNotchShape(notch: 3).strokeBorder((shownInstances.isEmpty ? (discovered ? tint : PlanetPalette.bevelLight) : PlanetPalette.xp).opacity(shownInstances.isEmpty ? 0.35 : 0.72), lineWidth: 1))

                formalFishThumb(speciesID: species.speciesID, silhouette: !discovered, maxHeight: 54)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                VStack {
                    HStack {
                        if owned > 0 {
                            PixelTag(text: "×\(owned)", tint: PlanetPalette.gold, filled: true)
                        }
                        Spacer()
                        PixelTag(text: species.rarity.name, tint: tint, filled: discovered)
                    }
                    Spacer()
                }.padding(6)
            }.frame(height: 76)

            HStack(alignment: .center, spacing: 6) {
                Text(discovered ? species.localizedName : "？？？")
                    .font(PlanetFont.pixel(13))
                    .foregroundStyle(discovered ? PlanetPalette.ink : PlanetPalette.muted)
                    .lineLimit(1)
                Spacer()
                Text(biomeShort)
                    .font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.muted)
            }

            if discovered && !species.lore.isEmpty {
                Text(species.localizedLore).font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.ink.opacity(0.75)).lineLimit(2)
                    .frame(height: 28, alignment: .topLeading)
            } else {
                Text(L("孵化对应生态鱼蛋后解锁图鉴")).font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.muted)
                    .frame(height: 28, alignment: .topLeading)
            }

            if owned > 0 {
                HStack(spacing: 5) {
                    // Direct − / 缸中 N / + stepper right on the species card!
                    Button {
                        if let shown = shownInstances.last {
                            _ = store.setDisplayed(shown.instanceID, false)
                            message = nil
                        }
                    } label: {
                        Text("−").font(PlanetFont.pixel(12)).frame(width: 22, height: 22)
                            .foregroundStyle(shownInstances.isEmpty ? PlanetPalette.muted.opacity(0.4) : PlanetPalette.coral)
                            .background(PixelNotchShape(notch: 2).fill(PlanetPalette.recess))
                            .overlay(PixelNotchShape(notch: 2).strokeBorder((shownInstances.isEmpty ? PlanetPalette.line : PlanetPalette.coral).opacity(0.55), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(shownInstances.isEmpty)

                    Text(LF("缸中 %d/%d", shownInstances.count, owned))
                        .font(PlanetFont.pixel(10))
                        .foregroundStyle(shownInstances.isEmpty ? PlanetPalette.muted : PlanetPalette.xp)
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                        .frame(height: 22)
                        .background(PixelNotchShape(notch: 2).fill(PlanetPalette.recess))
                        .overlay(PixelNotchShape(notch: 2).strokeBorder((shownInstances.isEmpty ? PlanetPalette.line : PlanetPalette.xp).opacity(0.45), lineWidth: 1))

                    Button {
                        if let hidden = hiddenInstances.first {
                            if !store.setDisplayed(hidden.instanceID, true) {
                                message = LF("当前鱼缸已满（%d/%d），先收回一条鱼或升级容器。", world.displayedFish.count, capacity)
                            } else {
                                message = nil
                            }
                        }
                    } label: {
                        Text("+").font(PlanetFont.pixel(12)).frame(width: 22, height: 22)
                            .foregroundStyle(hiddenInstances.isEmpty || capacity == 0 ? PlanetPalette.muted.opacity(0.4) : PlanetPalette.xp)
                            .background(PixelNotchShape(notch: 2).fill(PlanetPalette.recess))
                            .overlay(PixelNotchShape(notch: 2).strokeBorder((hiddenInstances.isEmpty || capacity == 0 ? PlanetPalette.line : PlanetPalette.xp).opacity(0.55), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(hiddenInstances.isEmpty || capacity == 0)
                }
                .padding(.top, 2)

                if world.aquariums.count > 1, let transferable = hiddenInstances.first ?? shownInstances.first {
                    HStack(spacing: 4) {
                        ForEach(world.aquariums.filter { $0.aquariumID != world.activeAquariumID }.prefix(2)) { aq in
                            Button("→\(aq.localizedName)") {
                                message = store.transferFish(transferable.instanceID, to: aq.aquariumID)
                                    ? LF("已将 1 条「%@」转移至「%@」。", species.localizedName, aq.localizedName)
                                    : LF("「%@」已满，请先移回其他鱼。", aq.localizedName)
                            }
                            .buttonStyle(PixelButtonStyle(tint: PlanetPalette.gold))
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(10)
        .pixelPanel(fill: shownInstances.isEmpty ? PlanetPalette.panel : PlanetPalette.panelHigh, accent: shownInstances.isEmpty ? (discovered ? tint : nil) : PlanetPalette.xp, notch: 4, rivets: discovered)
    }
}

// MARK: - Ecology & Multi-Aquarium Manager

struct PlanetEcologyPage: View {
    @ObservedObject var store: PlanetStore = .shared
    @ObservedObject private var prefs: WaterDropPlanetPreferences = .shared
    @State private var newTankName = ""
    @State private var newTankBiome = "freshwater"
    @State private var renamingID: String?
    @State private var renameText = ""

    var body: some View {
        let world = store.world
        let activeTank = world.activeAquarium
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                pageTitle(L("生态建设与多鱼缸"), L("淡水世界随鱼缸初始开放；到达全景水族墙后，继续攒经验依次开放珊瑚、深海与传奇秘境，每次送一枚对应生态蛋。"))

                // 4 Playable Ecosystems + Lv.13 Panorama Backdrop Choice
                let activeEggBiomeID = GrowthEngine.eggBiome(in: world)?.biomeID
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text(L("四大生态世界")).font(PlanetFont.pixel(14))
                        Spacer()
                        if activeTank.containerLevel >= 13 && world.unlockedBiomes.contains(activeTank.biomeID) {
                            Text(L("Lv.13 背景")).font(PlanetFont.pixel(10)).foregroundStyle(PlanetPalette.muted)
                            Button(L("全景水族墙（默认）")) {
                                WaterDropPlanetPreferences.shared.panoramaUsesBiomeArt = false
                            }
                            .buttonStyle(PixelButtonStyle(tint: PlanetPalette.gold, prominent: !WaterDropPlanetPreferences.shared.panoramaUsesBiomeArt))
                            Button(L("全屏无边生态背景")) {
                                WaterDropPlanetPreferences.shared.panoramaUsesBiomeArt = true
                            }
                            .buttonStyle(PixelButtonStyle(tint: PlanetPalette.water, prominent: WaterDropPlanetPreferences.shared.panoramaUsesBiomeArt))
                        }
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], spacing: 10) {
                        ForEach(PlanetCatalog.biomes) { biome in
                            let unlocked = world.mode == .sandbox || world.unlockedBiomes.contains(biome.biomeID)
                            let isActive = activeTank.biomeID == biome.biomeID
                            let accent = biomeAccent(biome.biomeID)
                            let found = PlanetCatalog.species(in: biome.biomeID).filter { world.discoveredSpecies.contains($0.speciesID) }.count
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(biome.localizedName).font(PlanetFont.pixel(14)).foregroundStyle(unlocked ? accent : PlanetPalette.muted)
                                    Spacer()
                                    if isActive && unlocked {
                                        PixelTag(text: L("当前生态"), tint: PlanetPalette.gold, filled: true)
                                    } else if unlocked {
                                        Button(L("切换")) {
                                            _ = store.setAquariumBiome(biome.biomeID)
                                            if activeTank.containerLevel >= 13 {
                                                WaterDropPlanetPreferences.shared.panoramaUsesBiomeArt = true
                                            }
                                        }
                                        .buttonStyle(PixelArcadeButtonStyle(tint: accent))
                                    } else {
                                        HStack(spacing: 4) {
                                            PixelArtImage(canvas: PlanetIcons.lockIcon(), scale: 1.1)
                                            Text(L("未解锁")).font(PlanetFont.pixel(10)).foregroundStyle(PlanetPalette.muted)
                                        }
                                    }
                                }
                                Text(biome.localizedSummary).font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.muted)
                                HStack {
                                    Text(LF("图鉴 %d/12", found)).font(PlanetFont.pixel(10)).foregroundStyle(accent)
                                    Spacer()
                                    if !unlocked {
                                        let remaining = max(0, biome.requiredXP - world.totalXP)
                                        let hint = if biome.requiredXP == PlanetCatalog.panoramaXP {
                                            LF("全景解锁 · 还差 %d XP", remaining)
                                        } else if world.totalXP < PlanetCatalog.panoramaXP {
                                            LF("全景后 +%d XP", biome.xpAfterPanorama)
                                        } else {
                                            LF("还差 %d XP", remaining)
                                        }
                                        Text(hint)
                                            .font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.gold)
                                    } else if world.mode == .normal && world.unlockedBiomes.count > 1 {
                                        let hasMissing = GrowthEngine.hasUncollectedSpecies(in: biome.biomeID, world: world)
                                        let anyIncomplete = PlanetCatalog.biomes.contains {
                                            world.unlockedBiomes.contains($0.biomeID) && GrowthEngine.hasUncollectedSpecies(in: $0.biomeID, world: world)
                                        }
                                        if activeEggBiomeID == biome.biomeID {
                                            PixelTag(text: L("正在收集"), tint: accent, filled: true)
                                        } else if anyIncomplete && !hasMissing {
                                            PixelTag(text: found >= 12 ? L("已集齐") : L("待孵化"), tint: found >= 12 ? PlanetPalette.xp : PlanetPalette.gold)
                                        } else {
                                            Button(L("收集这个世界")) { store.selectEggBiome(biome.biomeID) }
                                                .buttonStyle(PixelButtonStyle(tint: accent))
                                                .accessibilityIdentifier("planet-egg-target-\(biome.biomeID)")
                                        }
                                    }
                                }
                            }
                            .padding(12)
                            .pixelPanel(fill: isActive ? PlanetPalette.panelHigh : (unlocked ? PlanetPalette.panel : PlanetPalette.recess),
                                        accent: isActive ? PlanetPalette.gold : (unlocked ? accent : nil), notch: 4, rivets: unlocked)
                        }
                    }
                }

                // Multi-Aquarium Manager
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(LF("我的鱼缸（%d）", world.aquariums.count)).font(PlanetFont.pixel(14))
                        Spacer()
                        Text(L("删除鱼缸时，鱼会自动安全回到收藏中。")).font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.muted)
                    }
                    ForEach(world.aquariums) { aq in
                        let isCurrent = aq.aquariumID == world.activeAquariumID
                        HStack(spacing: 10) {
                            PixelTag(text: PlanetCatalog.biome(aq.biomeID)?.localizedName ?? aq.biomeID, tint: biomeAccent(aq.biomeID))
                            if renamingID == aq.aquariumID {
                                PixelTextField(placeholder: L("鱼缸名称"), text: $renameText, tint: PlanetPalette.water)
                                    .frame(width: 150)
                                    .onSubmit { store.renameAquarium(aq.aquariumID, to: renameText); renamingID = nil }
                                Button(L("保存")) { store.renameAquarium(aq.aquariumID, to: renameText); renamingID = nil }
                                    .buttonStyle(PixelButtonStyle(tint: PlanetPalette.xp))
                            } else {
                                Text(aq.localizedName).font(PlanetFont.pixel(13))
                            }
                            Text(LF("鱼 %d · 装饰 %d", aq.displayedInstanceIDs.count, aq.placedDecorations.count))
                                .font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.muted)
                            Spacer()
                            if isCurrent {
                                PixelTag(text: L("当前展示"), tint: PlanetPalette.xp, filled: true)
                            } else {
                                Button(L("切换")) { store.selectAquarium(aq.aquariumID) }.buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.water))
                            }
                            Button(L("改名")) { renamingID = aq.aquariumID; renameText = aq.localizedName }.buttonStyle(PixelButtonStyle(tint: PlanetPalette.muted))
                            if aq.aquariumID != "main" {
                                Button(L("删除")) { _ = store.deleteAquarium(aq.aquariumID) }.buttonStyle(PixelButtonStyle(tint: PlanetPalette.coral))
                            }
                        }
                        .padding(10)
                        .pixelPanel(fill: isCurrent ? PlanetPalette.panelHigh : PlanetPalette.recess, accent: isCurrent ? PlanetPalette.water : nil, notch: 3)
                    }
                    let tankBiomes = PlanetCatalog.biomes.filter { world.mode == .sandbox || world.unlockedBiomes.contains($0.biomeID) }
                    if let first = tankBiomes.first {
                        let selectedBiome = tankBiomes.contains { $0.biomeID == newTankBiome } ? newTankBiome : first.biomeID
                        HStack(spacing: 8) {
                            PixelTextField(placeholder: L("新建鱼缸名称（如：深海观景缸）"), text: $newTankName, tint: PlanetPalette.xp)
                                .frame(width: 210)
                            HStack(spacing: 4) {
                                ForEach(tankBiomes) { b in
                                    Button(b.localizedShortName) {
                                        newTankBiome = b.biomeID
                                    }
                                    .buttonStyle(PixelButtonStyle(tint: biomeAccent(b.biomeID), prominent: selectedBiome == b.biomeID))
                                }
                            }
                            Button(L("+ 创建鱼缸")) {
                                _ = store.createAquarium(name: newTankName, biomeID: selectedBiome)
                                newTankName = ""
                            }.buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.xp, prominent: true))
                        }
                    }
                }
                .padding(14)
                .pixelPanel(fill: PlanetPalette.panel, notch: 4, rivets: true)

                // 13-Stage Container Evolution Path
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L("容器进化路线（13 阶段 + 无限扩建）")).font(PlanetFont.pixel(14))
                        Spacer()
                        Text(LF("当前 %d XP", world.totalXP)).font(PlanetFont.pixel(12)).foregroundStyle(PlanetPalette.xp).monospacedDigit()
                    }
                    ForEach(PlanetCatalog.containers) { container in
                        let reached = world.containerLevel >= container.level
                        let current = world.containerLevel == container.level
                        HStack(spacing: 12) {
                            formalContainerThumb(container.containerID)
                                .frame(width: 84, height: 40)
                                .clipShape(PixelNotchShape(notch: 2))
                                .overlay(PixelNotchShape(notch: 2).strokeBorder((current ? PlanetPalette.xp : PlanetPalette.bevelLight).opacity(0.6), lineWidth: 1))
                                .opacity(reached ? 1 : 0.35)
                            PixelTag(text: "LV.\(String(format: "%02d", container.level))",
                                     tint: current ? PlanetPalette.xp : (reached ? PlanetPalette.water : PlanetPalette.muted),
                                     filled: current)
                            Text(container.localizedName).font(PlanetFont.pixel(13)).foregroundStyle(reached ? PlanetPalette.ink : PlanetPalette.muted)
                            if current { PixelTag(text: L("当前"), tint: PlanetPalette.gold, filled: true) }
                            Spacer()
                            Text(container.fishCapacity == 0 ? L("饮水容器") : LF("展示 %d 条", container.fishCapacity))
                                .font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.muted)
                            Text("\(container.requiredXP) XP")
                                .font(PlanetFont.pixel(11)).monospacedDigit()
                                .foregroundStyle(reached ? PlanetPalette.xp : PlanetPalette.muted)
                                .frame(width: 74, alignment: .trailing)
                        }
                        .padding(.vertical, 6).padding(.horizontal, 10)
                        .pixelPanel(fill: current ? PlanetPalette.panelHigh : PlanetPalette.panel, accent: current ? PlanetPalette.xp : nil, notch: 3)
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 64)
        }
    }

    private func biomeAccent(_ id: String) -> Color {
        switch id {
        case "freshwater": return PlanetPalette.water
        case "coral": return PlanetPalette.coral
        case "deep": return Color(hex: 0x6E8CFF)
        default: return Color(hex: 0xC27CFF)
        }
    }
}

// MARK: - History

struct PlanetHistoryPage: View {
    @ObservedObject var store: PlanetStore = .shared
    @State private var editing: DrinkRecord?
    @State private var deleting: DrinkRecord?

    var body: some View {
        let records = store.archive.records
        let week = HydrationStats.lastDays(7, ending: Date())
        let weekTotal = HydrationStats.summary(records, dateKeys: Set(week)).totalML
        let month = HydrationStats.monthKeys(containing: Date())
        let monthly = HydrationStats.summary(records, dateKeys: Set(month))
        let today = store.todaySummary
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                pageTitle(L("饮水记录"), L("按实际记录容量统计各类饮品。修改或删除历史记录不会重复发放或倒扣经验。"))

                HStack(alignment: .top, spacing: 10) {
                    statCard(L("今日液体摄入"), today.totalML.planetML, detail: LF("白水 %@ · %d 次", today.waterML.planetML, today.count), tint: PlanetPalette.water)
                    statCard(L("近 7 天累计"), weekTotal.planetML, detail: LF("日均 %@", (weekTotal / 7).planetML), tint: PlanetPalette.xp)
                    statCard(L("本月累计"), monthly.totalML.planetML, detail: LF("%d 次记录", monthly.count), tint: PlanetPalette.gold)
                }

                if !today.byType.isEmpty {
                    HStack(spacing: 10) {
                        ForEach(DrinkType.allCases.filter { today.byType[$0] != nil }) { type in
                            HStack(spacing: 5) {
                                PixelArtImage(canvas: PlanetIcons.drink(type), scale: 1.4)
                                Text("\(type.name) \(today.byType[type]!) mL").font(PlanetFont.body(11, weight: .medium))
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .pixelPanel(fill: PlanetPalette.recess, notch: 2)
                        }
                    }
                }

                weekChart(week, records: records)

                ForEach(groupedDays(records), id: \.0) { day, items in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(day).font(PlanetFont.pixel(12))
                            Spacer()
                            Text(items.reduce(0) { $0 + $1.volumeML }.planetML).font(PlanetFont.pixel(12)).foregroundStyle(PlanetPalette.water)
                        }
                        Rectangle().fill(PlanetPalette.line).frame(height: 1)
                        ForEach(items) { record in
                            HStack(spacing: 10) {
                                PixelArtImage(canvas: PlanetIcons.drink(record.drinkType), scale: 1.5)
                                Text(record.timestamp.formatted(date: .omitted, time: .shortened))
                                    .font(PlanetFont.pixel(11)).monospacedDigit().foregroundStyle(PlanetPalette.muted).frame(width: 56, alignment: .leading)
                                Text(record.drinkType.name).font(PlanetFont.body(12, weight: .medium)).frame(width: 64, alignment: .leading)
                                Text("\(record.volumeML) mL").font(PlanetFont.pixel(12)).foregroundStyle(PlanetPalette.water).monospacedDigit()
                                if record.source == .notification { PixelTag(text: L("通知"), tint: PlanetPalette.muted) }
                                Spacer()
                                Button(L("修改")) { editing = record }.buttonStyle(PixelButtonStyle(tint: PlanetPalette.muted))
                                Button(L("删除")) { deleting = record }.buttonStyle(PixelButtonStyle(tint: PlanetPalette.coral))
                            }
                        }
                    }
                    .padding(12)
                    .pixelPanel(fill: PlanetPalette.panel, notch: 4)
                }
                if records.isEmpty {
                    Text(L("还没有饮水记录，回「水世界」喝下第一口吧。"))
                        .font(PlanetFont.body(12)).foregroundStyle(PlanetPalette.muted)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .pixelPanel(fill: PlanetPalette.recess, notch: 4)
                }
            }
            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 64)
        }
        .overlay {
            if let record = editing {
                ZStack {
                    Color(hex: 0x040912).opacity(0.68).ignoresSafeArea().onTapGesture { editing = nil }
                    RecordEditor(record: record, onCancel: { editing = nil }) { volume, type in
                        store.updateRecord(record.id, volumeML: volume, type: type)
                        editing = nil
                    }
                }
            }
            if let deletingRecord = deleting {
                PixelConfirmOverlay(
                    title: L("删除这条饮水记录？"),
                    message: L("已获得的经验和鱼类不会因此减少。"),
                    accent: PlanetPalette.coral,
                    actions: [
                        .init(title: L("取消"), tint: PlanetPalette.muted, prominent: false) {},
                        .init(title: L("删除"), tint: PlanetPalette.coral, prominent: true) { store.deleteRecord(deletingRecord.id) }
                    ],
                    onDismiss: { deleting = nil }
                )
            }
        }
    }

    private func groupedDays(_ records: [DrinkRecord]) -> [(String, [DrinkRecord])] {
        let recent = Set(HydrationStats.lastDays(31, ending: Date()))
        let groups = Dictionary(grouping: records.filter { recent.contains($0.localDateKey) }, by: \.localDateKey)
        return groups.keys.sorted(by: >).map { ($0, groups[$0]!.sorted { $0.timestamp > $1.timestamp }) }
    }

    private func weekChart(_ days: [String], records: [DrinkRecord]) -> some View {
        let totals = days.map { HydrationStats.summary(records, dateKeys: [$0]).totalML }
        let goal = store.archive.profile.dailyGoalML
        let peak = max(1, totals.max() ?? 1, goal ?? 0)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L("近 7 天水量走势")).font(PlanetFont.pixel(12))
                Spacer()
                if let goal { Text(LF("参考线：每日目标 %d mL", goal)).font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.gold) }
            }
            ZStack(alignment: .bottom) {
                if let goal {
                    let yOffset = CGFloat(goal) / CGFloat(peak) * 90 + 18
                    Rectangle().fill(PlanetPalette.gold.opacity(0.35)).frame(height: 1).offset(y: -yOffset)
                }
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                        let isToday = index == days.count - 1
                        VStack(spacing: 4) {
                            Text(totals[index] > 0 ? "\(totals[index])" : "")
                                .font(PlanetFont.pixel(9)).foregroundStyle(isToday ? PlanetPalette.water : PlanetPalette.muted).monospacedDigit()
                            Rectangle()
                                .fill(isToday ? PlanetPalette.water : PlanetPalette.water.opacity(0.5))
                                .frame(height: max(3, CGFloat(totals[index]) / CGFloat(peak) * 90))
                                .overlay(Rectangle().strokeBorder(PlanetPalette.inkBorder, lineWidth: 1))
                            Text(String(day.suffix(5)))
                                .font(PlanetFont.pixel(9)).foregroundStyle(isToday ? PlanetPalette.ink : PlanetPalette.muted)
                        }.frame(maxWidth: .infinity)
                    }
                }
            }.frame(height: 132)
        }
        .padding(14)
        .pixelPanel(fill: PlanetPalette.panel, notch: 4, rivets: true)
        .accessibilityElement(children: .combine).accessibilityLabel(L("近 7 天饮水量"))
    }

    private func statCard(_ title: String, _ value: String, detail: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.muted)
            Text(value).font(PlanetFont.pixel(18)).foregroundStyle(tint).monospacedDigit()
            Text(detail).font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .pixelPanel(fill: PlanetPalette.panel, accent: tint.opacity(0.5), notch: 4)
    }
}

struct RecordEditor: View {
    let record: DrinkRecord
    var onCancel: () -> Void = {}
    let save: (Int, DrinkType) -> Void
    @State private var volume: Int
    @State private var type: DrinkType
    init(record: DrinkRecord, onCancel: @escaping () -> Void = {}, save: @escaping (Int, DrinkType) -> Void) {
        self.record = record; self.onCancel = onCancel; self.save = save
        _volume = State(initialValue: record.volumeML); _type = State(initialValue: record.drinkType)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("◆ 修改饮水记录")).font(PlanetFont.pixel(14)).foregroundStyle(PlanetPalette.water)
            HStack {
                Text(L("容量")).font(PlanetFont.pixel(11)).foregroundStyle(PlanetPalette.muted)
                Spacer()
                PixelStepper(value: $volume, range: 5...5_000, step: 5, tint: PlanetPalette.water) { "\($0) mL" }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(L("饮品")).font(PlanetFont.pixel(11)).foregroundStyle(PlanetPalette.muted)
                HStack(spacing: 6) {
                    ForEach(DrinkType.allCases) { item in
                        Button(item.name) { type = item }
                            .buttonStyle(PixelButtonStyle(tint: Color(hex: UInt(item.tint)), prominent: type == item))
                    }
                }
            }
            HStack {
                Spacer()
                Button(L("取消")) { onCancel() }.buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.muted))
                Button(L("保存")) { save(volume, type) }.buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.water, prominent: true)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 360)
        .pixelPanel(fill: PlanetPalette.panelHigh.opacity(0.98), accent: PlanetPalette.water, notch: 4, rivets: true)
    }
}

// MARK: - Collection (24 Persistent Achievements Trophy Room)

struct PlanetCollectionPage: View {
    @ObservedObject var store: PlanetStore = .shared
    @State private var category: AchievementCategory? = nil

    var body: some View {
        let world = store.world
        let hatched = world.eggs.filter { $0.state == .hatched }.count
        let unlockedMap = Dictionary(uniqueKeysWithValues: world.achievements.map { ($0.achievementID, $0.unlockedAt) })
        let filtered = PlanetCatalog.achievements.filter { category == nil || $0.category == category }

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .bottom) {
                    pageTitle(L("成就收藏"), store.sandboxActive ? L("∞ 沙盒世界独立奖杯室，与正常存档互不影响。") : L("共 24 枚像素徽章，解锁即发放鱼鳞与鱼蛋奖励并永久保存。"))
                    Spacer()
                    PixelTag(text: LF("徽章 %d/%d", unlockedMap.count, PlanetCatalog.achievements.count), tint: PlanetPalette.gold, filled: !unlockedMap.isEmpty)
                }

                // Collector's Profile & Pity Gauge Banner
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            PixelArtImage(canvas: PlanetIcons.fishIcon(), scale: 1.5)
                            Text(L("水世界档案")).font(PlanetFont.pixel(14))
                            Spacer()
                            Text(LF("图鉴 %d/%d", world.discoveredSpecies.count, PlanetCatalog.species.count))
                                .font(PlanetFont.pixel(12)).foregroundStyle(PlanetPalette.water)
                        }
                        PixelProgressBar(fraction: Double(world.discoveredSpecies.count) / Double(max(1, PlanetCatalog.species.count)),
                                         tint: PlanetPalette.water, segments: 24)
                            .frame(height: 10)
                        HStack(spacing: 8) {
                            miniMetric(L("鱼类个体"), "\(world.fishCollection.count)", tint: PlanetPalette.ink)
                            miniMetric(L("已孵化"), "\(hatched)", tint: PlanetPalette.gold)
                            miniMetric(L("鱼鳞"), "\(world.scales)", tint: PlanetPalette.water)
                            miniMetric(L("累计 XP"), "\(world.totalXP)", tint: PlanetPalette.xp)
                            miniMetric(L("抽取次数"), "\(world.pity.drawCount)", tint: PlanetPalette.muted)
                        }
                    }.frame(maxWidth: .infinity)

                    Rectangle().fill(PlanetPalette.line).frame(width: 1)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            formalEggThumb(rarity: .legendary, size: 18)
                            Text(L("鱼蛋保底仪")).font(PlanetFont.pixel(14)).foregroundStyle(PlanetPalette.gold)
                        }
                        pityMeter(label: L("稀有及以上保底"), current: world.pity.rareMissCount, max: store.rules.rarePity, tint: PlanetPalette.rarity(.rare))
                        pityMeter(label: L("传说保底"), current: world.pity.legendaryMissCount, max: store.rules.legendaryPity, tint: PlanetPalette.gold)
                    }.frame(width: 228)
                }
                .padding(14)
                .pixelPanel(fill: PlanetPalette.panel, accent: PlanetPalette.water.opacity(0.6), notch: 4, rivets: true)

                // Category Filter
                HStack(spacing: 8) {
                    Button(LF("全部 %d", PlanetCatalog.achievements.count)) { category = nil }
                        .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.gold, prominent: category == nil))
                    ForEach(AchievementCategory.allCases) { cat in
                        let items = PlanetCatalog.achievements.filter { $0.category == cat }
                        let done = items.filter { unlockedMap[$0.achievementID] != nil }.count
                        Button("\(cat.name) \(done)/\(items.count)") { category = cat }
                            .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.water, prominent: category == cat))
                    }
                    Spacer()
                }

                // 2-Column Pixel Medal Shelf
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, def in
                        let unlockedAt = unlockedMap[def.achievementID]
                        medalPlaque(index: idx % 8, def: def, unlockedAt: unlockedAt)
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 64)
        }
    }

    private func miniMetric(_ label: String, _ value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.muted).lineLimit(1)
            Text(value).font(PlanetFont.pixel(13)).foregroundStyle(tint).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8).padding(.vertical, 6)
        .pixelPanel(fill: PlanetPalette.recess, notch: 2)
    }

    private func pityMeter(label: String, current: Int, max total: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.muted)
                Spacer()
                Text("\(current)/\(total)").font(PlanetFont.pixel(11)).foregroundStyle(tint).monospacedDigit()
            }
            PixelProgressBar(fraction: Double(current) / Double(max(1, total)), tint: tint, segments: 15).frame(height: 8)
        }
    }

    private func medalPlaque(index: Int, def: AchievementDefinition, unlockedAt: Date?) -> some View {
        let unlocked = unlockedAt != nil
        return HStack(spacing: 12) {
            ZStack {
                PixelNotchShape(notch: 3).fill(unlocked ? PlanetPalette.gold.opacity(0.14) : PlanetPalette.recess)
                PixelNotchShape(notch: 3).strokeBorder(unlocked ? PlanetPalette.gold.opacity(0.65) : PlanetPalette.bevelLight.opacity(0.35), lineWidth: 1.5)
                PixelArtImage(canvas: PlanetIcons.medal(index: index, unlocked: unlocked), scale: 2.8).opacity(unlocked ? 1 : 0.65)
            }.frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(def.localizedTitle).font(PlanetFont.pixel(13)).foregroundStyle(unlocked ? PlanetPalette.ink : PlanetPalette.muted)
                    Spacer(minLength: 4)
                    if unlocked {
                        PixelTag(text: L("★ 已达成"), tint: PlanetPalette.gold, filled: true)
                    } else {
                        HStack(spacing: 3) {
                            PixelArtImage(canvas: PlanetIcons.lockIcon(), scale: 1.0)
                            Text(L("未解锁")).font(PlanetFont.pixel(10)).foregroundStyle(PlanetPalette.muted)
                        }
                    }
                }
                Text(def.localizedDetail).font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.muted).lineLimit(2)
                HStack(spacing: 6) {
                    Text(def.rewardEggs > 0
                         ? LF("奖励：+%d 鱼鳞 · +%d 鱼蛋", def.rewardScales, def.rewardEggs)
                         : LF("奖励：+%d 鱼鳞", def.rewardScales))
                        .font(PlanetFont.body(10)).foregroundStyle(unlocked ? PlanetPalette.xp : PlanetPalette.muted.opacity(0.8))
                    if let unlockedAt {
                        Spacer()
                        Text(unlockedAt.formatted(date: .abbreviated, time: .omitted))
                            .font(PlanetFont.body(9)).foregroundStyle(PlanetPalette.muted)
                    }
                }
            }
        }
        .padding(12)
        .pixelPanel(fill: unlocked ? PlanetPalette.panelHigh : PlanetPalette.panel.opacity(0.85),
                    accent: unlocked ? PlanetPalette.gold : nil, notch: 4, rivets: unlocked)
    }
}

// MARK: - Formal Asset Helpers

@MainActor func formalFishThumb(speciesID: String, silhouette: Bool, maxHeight: CGFloat) -> some View {
    Group {
        if let img = PlanetAssetLoader.fishPreview(speciesID, silhouette: silhouette) {
            Image(nsImage: img).interpolation(.none).resizable().aspectRatio(contentMode: .fit).frame(maxHeight: maxHeight)
        } else {
            PixelArtImage(canvas: FishArt.draw(speciesID, pose: .swim(0)), scale: 2)
        }
    }
}

@MainActor func formalDecoThumb(_ decorationID: String, size: CGFloat) -> some View {
    Group {
        if let img = PlanetAssetLoader.decorationImage(decorationID) {
            Image(nsImage: img).interpolation(.none).resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
        } else {
            Rectangle().fill(PlanetPalette.panelHigh).frame(width: size, height: size)
        }
    }
}

@MainActor func formalContainerThumb(_ containerID: String) -> some View {
    Group {
        if let img = PlanetAssetLoader.containerImage(containerID) {
            Image(nsImage: img).interpolation(.none).resizable().aspectRatio(contentMode: .fit)
        } else {
            Rectangle().fill(PlanetPalette.recess)
        }
    }
}

func pageTitle(_ title: String, _ detail: String) -> some View {
    VStack(alignment: .leading, spacing: 5) {
        Text(title).font(PlanetFont.pixel(22))
        Text(detail).font(PlanetFont.body(12)).foregroundStyle(PlanetPalette.muted).fixedSize(horizontal: false, vertical: true)
    }.padding(.top, 12)
}
