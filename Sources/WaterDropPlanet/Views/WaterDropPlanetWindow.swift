import AppKit
import SwiftUI

/// The full native water world. It is an independent window, not another Notch mode.
@MainActor final class WaterDropPlanetWindow: NSObject, NSWindowDelegate, AuxiliaryWindowControlling {
    static let shared = WaterDropPlanetWindow()
    static var title: String { L("水滴星球 · 灯仔") }
    private(set) var window: NSWindow?
    let navigation = PlanetNavigation()
    var isKey: Bool { window?.isKeyWindow == true }

    func show(page: PlanetPage? = nil) {
        PlanetStore.shared.prepare()
        if let page { navigation.page = page }
        let window = self.window ?? makeWindow()
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func makeWindow() -> NSWindow {
        let window = CollapsibleWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 700),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = Self.title
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.minSize = NSSize(width: 860, height: 580)
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(calibratedRed: 0.031, green: 0.071, blue: 0.133, alpha: 1)
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.delegate = self
        window.collapse = { [weak self] in self?.handleEscape() }
        hideNativeTrafficLights(window)
        window.setFrameAutosaveName("Dengzai.WaterDropPlanet")
        if !window.setFrameUsingName("Dengzai.WaterDropPlanet") { window.center() }
        let host = NSHostingController(rootView: WaterDropPlanetRootView(navigation: navigation))
        host.sizingOptions = []
        window.contentViewController = host
        self.window = window
        return window
    }

    private func hideNativeTrafficLights(_ window: NSWindow) {
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(kind)?.isHidden = true
            window.standardWindowButton(kind)?.setAccessibilityHidden(true)
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if let window { hideNativeTrafficLights(window) }
    }

    func windowDidResize(_ notification: Notification) {
        if let window { hideNativeTrafficLights(window) }
    }

    func performClose() { window?.close() }
    func performMinimize() { window?.miniaturize(nil) }
    func performZoom() { window?.zoom(nil) }

    private func handleEscape() {
        if navigation.hatching != nil { navigation.hatching = nil }
        else if navigation.page != .world { navigation.page = .world }
        else if navigation.eggsDrawerOpen { navigation.eggsDrawerOpen = false }
        else if navigation.sandboxDrawerOpen { navigation.sandboxDrawerOpen = false }
        else if navigation.inspectedFishID != nil { navigation.inspectedFishID = nil }
        else { performClose() }
    }

    func closeIfKey() -> Bool {
        guard isKey, let window else { return false }
        window.close()
        return true
    }

    /// Closing unloads the SwiftUI tree and the full renderer; the world and records stay saved.
    func windowWillClose(_ notification: Notification) {
        guard let closedWindow = notification.object as? NSWindow, closedWindow === window else { return }
        closedWindow.saveFrame(usingName: "Dengzai.WaterDropPlanet")
        closedWindow.setFrameAutosaveName("")
        window = nil
        navigation.sandboxDrawerOpen = false
        DispatchQueue.main.async {
            closedWindow.contentViewController = nil
            closedWindow.contentView = NSView()
        }
    }

    func finish() async {
        window?.close()
        await PlanetStore.shared.finish()
    }

    func unload() async {
        HydrationReminderScheduler.shared.stop()
        WaterDropPlanetFloatingController.shared.hide()
        AquariumSceneController.shared.teardown()
        await finish()
    }
}

enum PlanetPage: String, CaseIterable, Identifiable {
    case world = "水世界", history = "饮水记录", aquascape = "造景工坊", dex = "鱼类图鉴", ecology = "生态建设", collection = "成就收藏"
    var id: String { rawValue }
    var localizedTitle: String { L(rawValue) }
}

@MainActor final class PlanetNavigation: ObservableObject {
    @Published var page: PlanetPage = .world
    @Published var hatching: FishEgg?
    @Published var inspectedFishID: UUID?
    @Published var sandboxDrawerOpen: Bool = false
    @Published var eggsDrawerOpen: Bool = false
    /// Zen / pure aquarium viewing mode: hides all four-corner HUD so the user can daydream freely.
    @Published var zenMode: Bool = false
}

/// Full-bleed game canvas root: the living aquarium fills the entire window, with four-corner
/// game HUD controls opening floating modal overlays (图鉴、造景、生态、记录、成就、沙盒、孵化).
struct WaterDropPlanetRootView: View {
    @ObservedObject var navigation: PlanetNavigation
    @ObservedObject private var languageStore = AppLanguageStore.shared
    private let store = PlanetStore.shared
    @State private var sandboxActive = PlanetStore.shared.sandboxActive
    @State private var achievementToast: AchievementDefinition?
    @StateObject private var visibility = WindowVisibilityState()

    var body: some View {
        VStack(spacing: 0) {
            // Custom 16-bit Pixel Game Titlebar: draggable across the whole strip + Zen Mode + pixel window controls
            PlanetWindowTitlebar(sandbox: sandboxActive, zenMode: $navigation.zenMode)

            ZStack {
                // Layer 0: Full-bleed living Aquarium Game World (always alive in background)
                PlanetGameWorldCanvas(navigation: navigation)

                // Layer 1: Modal Game Overlay Panels (opened from four-corner HUD buttons)
                if navigation.page != .world {
                    gameModalContainer(page: navigation.page)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                        .zIndex(20)
                }

                // Layer 2: Egg Hatching Ceremony Modal
                if let egg = navigation.hatching {
                    EggHatchingView(egg: egg, visible: visibility.visible) { navigation.hatching = nil }
                        .transition(.opacity)
                        .zIndex(30)
                }

                // Layer 3: Achievement Toast (Top Center)
                if let ach = achievementToast {
                    VStack {
                        HStack(spacing: 10) {
                            PixelArtImage(canvas: PlanetIcons.medal(index: 4, unlocked: true), scale: 2.2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(LF("★ 成就解锁 · %@", ach.localizedTitle)).font(PlanetFont.pixel(12)).foregroundStyle(PlanetPalette.gold)
                                Text(ach.rewardEggs > 0
                                     ? LF("%@（+%d 鱼鳞 · +%d 鱼蛋）", ach.localizedDetail, ach.rewardScales, ach.rewardEggs)
                                     : LF("%@（+%d 鱼鳞）", ach.localizedDetail, ach.rewardScales))
                                    .font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.ink)
                                if ach.achievementID == PlanetCatalog.firstDrinkAchievementID {
                                    Text(L("去孵化巢看看你的第一枚鱼蛋"))
                                        .font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.gold)
                                }
                            }
                        }
                        .padding(12)
                        .pixelPanel(fill: PlanetPalette.panelHigh.opacity(0.96), accent: PlanetPalette.gold, notch: 4, rivets: true)
                        .padding(.top, 14)
                        .onTapGesture { achievementToast = nil }
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(40)
                }
            }
        }
        .background(WindowVisibilityReader(state: visibility).allowsHitTesting(false))
        .ignoresSafeArea(.container, edges: .top)
        .foregroundStyle(PlanetPalette.ink)
        .preferredColorScheme(.dark)
        .animation(.easeOut(duration: 0.18), value: navigation.page)
        .onReceive(store.$sandbox.combineLatest(store.preferences.$sandboxActive) { $0 != nil && $1 }.removeDuplicates()) { active in
            sandboxActive = active
            if !active && navigation.sandboxDrawerOpen { navigation.sandboxDrawerOpen = false }
        }
        .onChange(of: languageStore.effective) { _ in
            WaterDropPlanetWindow.shared.window?.title = WaterDropPlanetWindow.title
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in store.refreshDay() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in store.refreshDay() }
        .onReceive(store.events.receive(on: DispatchQueue.main)) { event in
            if visibility.visible, case .achievementUnlocked(let def) = event {
                withAnimation(.easeOut(duration: 0.25)) { achievementToast = def }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) {
                    if achievementToast?.id == def.id { withAnimation { achievementToast = nil } }
                }
            }
        }
    }

    private func gameModalContainer(page: PlanetPage) -> some View {
        ZStack {
            // Dimmed backdrop; clicking outside returns to the live aquarium world.
            Color(hex: 0x040912).opacity(0.68)
                .ignoresSafeArea()
                .onTapGesture { navigation.page = .world }

            VStack(spacing: 0) {
                // Modal Top Tab Bar + Close Button
                HStack(spacing: 8) {
                    ForEach(PlanetPage.allCases.filter { $0 != .world }) { tab in
                        let active = navigation.page == tab
                        Button { navigation.page = tab } label: {
                            HStack(spacing: 6) {
                                PixelArtImage(canvas: PlanetIcons.page(tab, active: active), scale: 1.4)
                                Text(tab.localizedTitle).font(PlanetFont.pixel(12))
                            }
                        }
                        .buttonStyle(PixelArcadeButtonStyle(tint: active ? (sandboxActive ? PlanetPalette.gold : PlanetPalette.water) : PlanetPalette.muted, prominent: active))
                        .accessibilityIdentifier("planet-tab-\(tab.rawValue)")
                    }
                    Spacer()
                    Button { navigation.page = .world } label: {
                        HStack(spacing: 4) {
                            Text("✕").font(PlanetFont.pixel(12))
                            Text(L("返回鱼缸")).font(PlanetFont.pixel(11))
                        }
                    }
                    .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.coral))
                    .accessibilityLabel(L("返回鱼缸"))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(PlanetPalette.recess.opacity(0.96))

                Rectangle().fill(PlanetPalette.bevelLight.opacity(0.4)).frame(height: 1)

                // Modal Body
                Group {
                    switch page {
                    case .world: EmptyView()
                    case .aquascape: PlanetAquascapePage()
                    case .dex: PlanetDexPage()
                    case .ecology: PlanetEcologyPage()
                    case .history: PlanetHistoryPage()
                    case .collection: PlanetCollectionPage()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
            .frame(maxHeight: .infinity)
            .pixelPanel(fill: PlanetPalette.deep.opacity(0.95), accent: sandboxActive ? PlanetPalette.gold : PlanetPalette.water, notch: 5, rivets: true)
            .padding(.top, 18)
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
    }
}

// MARK: - Full-Screen Game World Canvas with Four-Corner HUD

private struct PlanetFloater: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let tint: Color
}

struct PlanetGameWorldCanvas: View {
    @ObservedObject var navigation: PlanetNavigation
    @ObservedObject var store: PlanetStore = .shared
    @State private var customSandboxML = 250
    @State private var customSandboxXP = 1_000
    @State private var customEggCount = 5
    @State private var sandboxBiomeFilter: String? = nil
    @State private var confirmSandboxReset = false
    @State private var editingFavorites = false
    @State private var hoveringWindow = true
    @StateObject private var visibility = WindowVisibilityState()

    var body: some View {
        let world = store.world
        let tank = world.activeAquarium
        let progress = GrowthEngine.progress(xp: world.totalXP)
        let activeBiome = PlanetCatalog.biome(tank.biomeID)?.localizedName ?? L("淡水世界")
        let inspectedFish = navigation.inspectedFishID.flatMap { id in world.fishCollection.first { $0.instanceID == id } }
        let hudHidden = navigation.zenMode
        let hudOpacity: Double = hudHidden ? 0 : (hoveringWindow || editingFavorites || navigation.eggsDrawerOpen || navigation.sandboxDrawerOpen ? 1.0 : 0.34)

        ZStack {
            // 1. Edge-to-edge live SpriteKit aquarium viewport
            AquariumViewport(profile: .full)
                .ignoresSafeArea()

            PlanetDrinkFeedback(store: store, visible: visibility.visible)

            // 3. Four-Corner Game HUD Layout
            VStack(spacing: 0) {
                // TOP ROW: Top-Left Player/Tank Plaque  |  Top-Right Resources, Eggs & System Controls
                HStack(alignment: .top, spacing: 12) {
                    topLeftHUD(world: world, tank: tank, progress: progress, activeBiome: activeBiome)
                    Spacer(minLength: 16)
                    topRightHUD(world: world)
                }
                .padding(.top, 14)
                .padding(.horizontal, 18)

                // Optional floating drawers anchored right under HUD (Sandbox Console / Egg Nest / Fish Inspector)
                if let notice = store.storageError ?? store.notice {
                    HStack {
                        Text(notice).font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.gold)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .pixelPanel(fill: PlanetPalette.panel.opacity(0.94), accent: PlanetPalette.gold, notch: 3)
                            .onTapGesture { store.dismissNotice() }
                        Spacer()
                    }
                    .padding(.horizontal, 18).padding(.top, 8)
                }

                Spacer(minLength: 0)

                // Floating Fish Inspector Card (when user clicks a fish in the tank)
                if let fish = inspectedFish, let sp = PlanetCatalog.species(fish.speciesID) {
                    HStack {
                        fishInspectorOverlay(fish: fish, species: sp)
                        Spacer()
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 10)
                }

                // Floating Egg Nest Drawer (when toggled from Top-Right Egg Button)
                if navigation.eggsDrawerOpen {
                    eggsDrawer(world)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // Floating Sandbox Console Drawer (when toggled in Sandbox Mode)
                if store.sandboxActive && navigation.sandboxDrawerOpen {
                    sandboxDrawer
                        .padding(.horizontal, 18)
                        .padding(.bottom, 10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // BOTTOM ROW: Bottom-Left Hydration Dock  |  Bottom-Right 5 Game Menu Corner Buttons
                HStack(alignment: .bottom, spacing: 12) {
                    PlanetHydrationDock(store: store, visible: visibility.visible) {
                        withAnimation(.easeOut(duration: 0.15)) { editingFavorites.toggle() }
                    }
                    Spacer(minLength: 0)
                    bottomRightMenuDock(world: world).fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
            }
            .opacity(hudOpacity)
            .allowsHitTesting(!hudHidden)
            .animation(.easeInOut(duration: 0.35), value: hudOpacity)

            // 4. Pixel Favorites Editor Overlay (replaces native white macOS popover)
            if editingFavorites {
                favoritesEditorOverlay
                    .transition(.opacity)
                    .zIndex(25)
            }

            // 5. Pixel Confirm Overlay for Sandbox Reset (replaces native macOS alert)
            if confirmSandboxReset {
                PixelConfirmOverlay(
                    title: L("重置沙盒世界？"),
                    message: L("只重置沙盒存档，正常模式的真实饮水记录、经验与鱼类完全不受影响。"),
                    accent: PlanetPalette.gold,
                    actions: [
                        .init(title: L("取消"), tint: PlanetPalette.muted, prominent: false) {},
                        .init(title: L("复制正常世界"), tint: PlanetPalette.water, prominent: false) { store.resetSandbox(copyNormalWorld: true) },
                        .init(title: L("从空白开始"), tint: PlanetPalette.coral, prominent: true) { store.resetSandbox(copyNormalWorld: false) }
                    ],
                    onDismiss: { confirmSandboxReset = false }
                )
                .transition(.opacity)
                .zIndex(35)
            }
        }
        .onHover { hovering in
            hoveringWindow = hovering
        }
        .background(WindowVisibilityReader(state: visibility).allowsHitTesting(false))
        .onReceive(AquariumSceneController.shared.inspectedFish.receive(on: DispatchQueue.main)) { id in
            withAnimation(.easeOut(duration: 0.18)) { navigation.inspectedFishID = id }
        }

    }

    // MARK: - Top-Left Corner HUD (Boxless Floating Tank Title, Level & EXP)

    private func topLeftHUD(world: AquariumWorldState, tank: AquariumState, progress: (current: ContainerDefinition, next: ContainerDefinition?, fraction: Double), activeBiome: String) -> some View {
        let shadowColor = Color(hex: 0x05101F).opacity(0.88)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                PixelTag(text: "LV.\(String(format: "%02d", progress.current.level))", tint: store.sandboxActive ? PlanetPalette.gold : PlanetPalette.water, filled: true)
                Text(tank.localizedName)
                    .font(PlanetFont.pixel(15))
                    .foregroundStyle(.white)
                    .shadow(color: shadowColor, radius: 0, x: 1, y: 1)
                Text("· \(activeBiome)")
                    .font(PlanetFont.pixel(11))
                    .foregroundStyle(Color.white.opacity(0.82))
                    .shadow(color: shadowColor, radius: 0, x: 1, y: 1)
                if store.sandboxActive {
                    PixelTag(text: L("∞ 沙盒"), tint: PlanetPalette.gold, filled: true)
                }
            }
            HStack(spacing: 7) {
                PixelProgressBar(fraction: progress.fraction, tint: store.sandboxActive ? PlanetPalette.gold : PlanetPalette.xp, segments: 20)
                    .frame(width: 148, height: 6)
                    .shadow(color: shadowColor, radius: 0, x: 1, y: 1)
                Text(progress.next.map { "\(world.totalXP)/\($0.requiredXP) XP" } ?? "\(world.totalXP) XP · T\(GrowthEngine.expansionTier(xp: world.totalXP))")
                    .font(PlanetFont.pixel(10))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .monospacedDigit()
                    .shadow(color: shadowColor, radius: 0, x: 1, y: 1)
            }
            // Quick multi-tank switcher pills right under the title when user has >1 tank
            if world.aquariums.count > 1 {
                HStack(spacing: 6) {
                    ForEach(world.aquariums) { aq in
                        let selected = aq.aquariumID == world.activeAquariumID
                        Button { store.selectAquarium(aq.aquariumID) } label: {
                            Text(aq.localizedName).font(PlanetFont.pixel(10))
                        }
                        .buttonStyle(PixelButtonStyle(tint: PlanetPalette.water, prominent: selected))
                    }
                }.padding(.top, 2)
            }
        }
    }

    // MARK: - Top-Right Corner HUD (Boxless Floating Resources, Eggs & Settings)

    private func topRightHUD(world: AquariumWorldState) -> some View {
        let eggs = world.pendingEggs
        let firstEgg = eggs.count == 1 && eggs.first?.source == .welcome
        return HStack(spacing: 10) {
            hudChip(icon: PlanetIcons.fishIcon(), text: "\(world.displayedFish.count)/\(DisplayArrangement.capacity(world))", tint: .white)
                .help(L("当前鱼缸展示鱼数量 / 容量"))
            hudChip(icon: PlanetIcons.scaleIcon(), text: "\(world.scales)", tint: Color(hex: 0xFFE68A))
                .help(L("鱼鳞（用于解锁造景装饰）"))

            // Eggs Nest Button
            Button {
                if firstEgg, let only = eggs.first {
                    navigation.hatching = only
                } else {
                    withAnimation(.easeOut(duration: 0.16)) { navigation.eggsDrawerOpen.toggle() }
                }
            } label: {
                HStack(spacing: 5) {
                    formalEggThumb(rarity: eggs.first?.rarity ?? .common, size: 15)
                    Text(firstEgg ? L("孵化第一枚鱼蛋") : eggs.isEmpty ? L("孵化巢") : "×\(eggs.count)")
                        .font(PlanetFont.pixel(11))
                }
            }
            .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.gold, prominent: !eggs.isEmpty))
            .accessibilityLabel(firstEgg ? L("孵化第一枚鱼蛋") : L("孵化巢"))

            if store.sandboxActive {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { navigation.sandboxDrawerOpen.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Text("∞").font(PlanetFont.pixel(12))
                        Text(navigation.sandboxDrawerOpen ? L("收起沙盒台") : L("沙盒台")).font(PlanetFont.pixel(11))
                    }
                }
                .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.gold, prominent: true))
                .accessibilityLabel(navigation.sandboxDrawerOpen ? L("收起沙盒台") : L("沙盒台"))
            }

            // Settings Gear Button (opens 灯仔设置 → 水滴星球)
            Button { (NSApp.delegate as? AppDelegate)?.showPreferences(.waterDrop) } label: {
                PhosphorIcon("gear", size: 15)
                    .foregroundStyle(.white)
                    .shadow(color: Color(hex: 0x05101F).opacity(0.85), radius: 0, x: 1, y: 1)
                    .frame(width: 28, height: 26)
                    .background(Color(hex: 0x091424).opacity(0.42), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("水滴星球设置"))
            .accessibilityLabel(L("水滴星球设置"))
        }
    }

    // MARK: - Bottom-Right Corner HUD (Boxless Floating Game Menu Entries)

    private func bottomRightMenuDock(world: AquariumWorldState) -> some View {
        HStack(spacing: 6) {
            cornerMenuButton(.history, label: L("记录"))
            cornerMenuButton(.aquascape, label: L("造景"))
            cornerMenuButton(.dex, label: L("图鉴"), badge: "\(world.discoveredSpecies.count)/\(PlanetCatalog.species.count)")
            cornerMenuButton(.ecology, label: L("生态"))
            cornerMenuButton(.collection, label: L("成就"))
        }
    }

    private func cornerMenuButton(_ page: PlanetPage, label: String, badge: String? = nil) -> some View {
        Button { navigation.page = page } label: {
            VStack(spacing: 3) {
                PixelArtImage(canvas: PlanetIcons.page(page, active: true), scale: 1.45)
                Text(label).font(PlanetFont.pixel(10)).foregroundStyle(.white).lineLimit(1)
                if let badge {
                    Text(badge).font(PlanetFont.body(8, weight: .semibold)).foregroundStyle(Color(hex: 0x9EE8FF))
                }
            }
            .frame(width: 46, height: 42)
            .background(Color(hex: 0x091424).opacity(0.48), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.20), lineWidth: 0.9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(page.localizedTitle)
        .accessibilityIdentifier("planet-dock-\(page.rawValue)")
    }

    // MARK: - Floating Drawers (Fish Inspector, Egg Nest, Sandbox Console)

    private func fishInspectorOverlay(fish: FishInstance, species: FishSpeciesDefinition) -> some View {
        let tint = PlanetPalette.rarity(species.rarity)
        return HStack(spacing: 10) {
            if let img = PlanetAssetLoader.fishPreview(species.speciesID) {
                Image(nsImage: img).interpolation(.none).resizable().aspectRatio(contentMode: .fit).frame(width: 56, height: 36)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(species.localizedName).font(PlanetFont.pixel(13))
                    PixelTag(text: species.rarity.name, tint: tint, filled: true)
                    Text(species.behaviorType.name).font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.muted)
                }
                Text(species.localizedLore).font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.ink.opacity(0.88)).lineLimit(2)
                Text(LF("获得于 %@", fish.acquiredAt.formatted(date: .abbreviated, time: .shortened)))
                    .font(PlanetFont.body(9)).foregroundStyle(PlanetPalette.muted)
            }
            Spacer(minLength: 4)
            VStack(spacing: 4) {
                Button(L("收回收藏")) {
                    _ = store.setDisplayed(fish.instanceID, false)
                    navigation.inspectedFishID = nil
                }
                .buttonStyle(PixelButtonStyle(tint: PlanetPalette.coral))
                HStack(spacing: 4) {
                    Button(L("图鉴")) { navigation.inspectedFishID = nil; navigation.page = .dex }
                        .buttonStyle(PixelButtonStyle(tint: tint))
                    Button(L("关闭")) { navigation.inspectedFishID = nil }
                        .buttonStyle(PixelButtonStyle(tint: PlanetPalette.muted))
                }
            }
        }
        .padding(10)
        .frame(maxWidth: 472)
        .pixelPanel(fill: PlanetPalette.panel.opacity(0.95), accent: tint, notch: 3, rivets: true)
    }

    @ViewBuilder private func eggsDrawer(_ world: AquariumWorldState) -> some View {
        let eggs = world.pendingEggs
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                formalEggThumb(rarity: eggs.first?.rarity ?? .common, size: 18)
                Text(L("鱼蛋孵化巢")).font(PlanetFont.pixel(13))
                if !eggs.isEmpty {
                    Text(LF("%d 枚待孵化", eggs.count)).font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.muted)
                }
                Spacer()
                if eggs.count > 1 {
                    Button(L("全部孵化")) { hatchAll(eggs) }.buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.gold, prominent: true))
                }
                Button(L("收起")) { navigation.eggsDrawerOpen = false }.buttonStyle(PixelButtonStyle(tint: PlanetPalette.muted))
            }
            if world.mode == .normal {
                HStack(spacing: 8) {
                    let hint: String = if world.totalXP >= PlanetCatalog.panoramaXP, let biome = GrowthEngine.eggBiome(in: world) {
                        LF("下一枚成长蛋：%@ · 还差 %d XP", biome.localizedName, GrowthEngine.nextEggXP(after: world.totalXP) - world.totalXP)
                    } else if let nextContainer = GrowthEngine.nextLevelEggContainer(after: world.totalXP, rules: store.rules) {
                        LF("下一枚升级蛋：Lv.%d %@ · 还差 %d XP", nextContainer.level, nextContainer.localizedName, nextContainer.requiredXP - world.totalXP)
                    } else {
                        L("第一口水、容器升级和成就都会送鱼蛋。到达全景后解锁珊瑚等生态。")
                    }
                    Text(hint).font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.muted)
                    if world.totalXP >= PlanetCatalog.panoramaXP {
                        Button(L("查看生态")) {
                            navigation.eggsDrawerOpen = false
                            navigation.page = .ecology
                        }.buttonStyle(PixelButtonStyle(tint: PlanetPalette.water))
                    }
                }
            }
            if !eggs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(eggs) { egg in
                            let tint = PlanetPalette.rarity(egg.rarity)
                            Button { navigation.hatching = egg } label: {
                                VStack(spacing: 3) {
                                    formalEggThumb(rarity: egg.rarity, size: 32)
                                    Text(LF("%@蛋", egg.rarity.name)).font(PlanetFont.pixel(10))
                                    Text(egg.source.label + (egg.biomeID.flatMap(PlanetCatalog.biome).map { " · " + $0.localizedName } ?? ""))
                                        .font(PlanetFont.body(9)).foregroundStyle(PlanetPalette.muted)
                                }.padding(.horizontal, 8).padding(.vertical, 5)
                            }.buttonStyle(PixelArcadeButtonStyle(tint: tint))
                        }
                    }.padding(.vertical, 2)
                }
            }
        }
        .padding(12)
        .pixelPanel(fill: PlanetPalette.panel.opacity(0.95), accent: PlanetPalette.gold, notch: 4, rivets: true)
    }

    private var favoritesEditorOverlay: some View {
        let selectedIDs = store.archive.profile.favorites(for: .world).map(\.id)
        let limit = HydrationShortcutSurface.world.limit
        return ZStack {
            Color(hex: 0x040912).opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture { editingFavorites = false }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("◆ 常用饮水")).font(PlanetFont.pixel(13)).foregroundStyle(PlanetPalette.water)
                    Spacer()
                    Text("\(selectedIDs.count)/\(limit)")
                        .font(PlanetFont.pixel(11)).foregroundStyle(PlanetPalette.muted).monospacedDigit()
                }
                Text(LF("最多选择 %d 项，按选中顺序显示在左下角快捷栏。", limit))
                    .font(PlanetFont.body(10)).foregroundStyle(PlanetPalette.muted)
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(store.archive.profile.quickAmounts) { amount in
                            let on = selectedIDs.contains(amount.id)
                            PixelToggle(
                                title: "\(amount.localizedName) · \(amount.volumeML) mL",
                                isOn: Binding(
                                    get: { store.archive.profile.favorites(for: .world).contains { $0.id == amount.id } },
                                    set: { store.setFavorite(amount.id, selected: $0, for: .world) }
                                ),
                                tint: Color(hex: UInt(amount.drinkType.tint))
                            )
                            .disabled(!on && selectedIDs.count >= limit)
                            .opacity(!on && selectedIDs.count >= limit ? 0.45 : 1)
                            .accessibilityIdentifier("planet-favorite-\(amount.id)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 224)

                HStack {
                    Spacer()
                    Button(L("完成")) { editingFavorites = false }
                        .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.water, prominent: true))
                        .accessibilityLabel(L("完成"))
                }
            }
            .padding(16)
            .frame(width: 280)
            .pixelPanel(fill: PlanetPalette.panelHigh.opacity(0.98), accent: PlanetPalette.water, notch: 4, rivets: true)
        }
    }

    private var sandboxDrawer: some View {
        let sb = store.sandbox
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                PixelTag(text: L("∞ 无限水源控制台"), tint: PlanetPalette.gold, filled: true)
                PixelToggle(
                    title: L("无限水源"),
                    isOn: Binding(get: { sb?.infiniteWaterEnabled ?? false }, set: { store.setSandboxInfiniteWater($0) }),
                    tint: PlanetPalette.water
                )
                PixelToggle(
                    title: L("自动孵化"),
                    isOn: Binding(get: { sb?.autoHatchEnabled ?? false }, set: { store.setSandboxAutoHatch($0) }),
                    tint: PlanetPalette.gold
                )
                Spacer()
                Button(L("全图鉴 48 鱼")) { store.sandboxUnlockAllForTesting() }
                    .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.xp))
                Button(L("重置沙盒")) { confirmSandboxReset = true }.buttonStyle(PixelButtonStyle(tint: PlanetPalette.coral))
                Button(L("收起")) { navigation.sandboxDrawerOpen = false }.buttonStyle(PixelButtonStyle(tint: PlanetPalette.muted))
            }
            HStack(spacing: 6) {
                Text(L("水量")).font(PlanetFont.pixel(11)).foregroundStyle(PlanetPalette.water).frame(width: 32, alignment: .leading)
                ForEach([100, 250, 500, 1000], id: \.self) { ml in
                    Button("+\(ml)mL") { store.pourSandbox(ml) }.buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.water))
                }
                Spacer()
                Text(L("经验")).font(PlanetFont.pixel(11)).foregroundStyle(PlanetPalette.xp)
                ForEach([500, 2000, 10000], id: \.self) { xp in
                    Button("+\(xp)XP") { store.sandboxGrantXP(xp) }.buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.xp))
                }
            }
            HStack(spacing: 6) {
                Text(L("生态")).font(PlanetFont.pixel(11)).foregroundStyle(PlanetPalette.gold).frame(width: 32, alignment: .leading)
                Button(L("全生态")) { sandboxBiomeFilter = nil }
                    .buttonStyle(PixelButtonStyle(tint: PlanetPalette.gold, prominent: sandboxBiomeFilter == nil))
                ForEach(PlanetCatalog.biomes) { b in
                    Button(b.localizedShortName) {
                        sandboxBiomeFilter = b.biomeID
                    }
                    .buttonStyle(PixelButtonStyle(tint: PlanetPalette.gold, prominent: sandboxBiomeFilter == b.biomeID))
                }
                Spacer()
                Button(L("抽 1 枚")) { store.sandboxDrawEggs(count: 1, biomeID: sandboxBiomeFilter, autoHatch: sb?.autoHatchEnabled ?? false) }
                    .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.gold))
                Button(L("连抽 10 枚")) { store.sandboxDrawEggs(count: 10, biomeID: sandboxBiomeFilter, autoHatch: sb?.autoHatchEnabled ?? false) }
                    .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.gold))
                Button(L("连抽 50 枚")) { store.sandboxDrawEggs(count: 50, biomeID: sandboxBiomeFilter, autoHatch: sb?.autoHatchEnabled ?? false) }
                    .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.gold, prominent: true))
                PixelStepper(value: $customEggCount, range: 1...100, step: 1, tint: PlanetPalette.gold) { LF("%d枚", $0) }
                Button(L("抽取")) { store.sandboxDrawEggs(count: customEggCount, biomeID: sandboxBiomeFilter, autoHatch: sb?.autoHatchEnabled ?? false) }
                    .buttonStyle(PixelArcadeButtonStyle(tint: PlanetPalette.gold))
            }
        }
        .padding(12)
        .pixelPanel(fill: PlanetPalette.panel.opacity(0.95), accent: PlanetPalette.gold, notch: 4, rivets: true)
    }

    private func hudChip(icon: PixelCanvas, text: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            PixelArtImage(canvas: icon, scale: 1.4)
            Text(text).font(PlanetFont.pixel(13)).foregroundStyle(tint).monospacedDigit()
        }
        .shadow(color: Color(hex: 0x05101F).opacity(0.9), radius: 0, x: 1, y: 1)
    }

    private func hatchAll(_ eggs: [FishEgg]) {
        for egg in eggs { _ = store.hatch(egg.eggID) }
    }
}

// Keep timer ticks and feedback animations local to their own overlays.
private struct PlanetHydrationDock: View {
    @ObservedObject var store: PlanetStore
    let visible: Bool
    let configure: () -> Void
    @State private var nowTick = Date()

    var body: some View {
        let summary = store.todaySummary
        let goal = store.archive.profile.dailyGoalML
        let favorites = store.archive.profile.favorites(for: .world)
        let lastDrink = store.lastDrinkTimestamp
        let displayTime = lastDrink.map { $0 > nowTick ? Date() : nowTick } ?? nowTick
        let cooldown = store.drinkCooldownRemaining(at: displayTime)
        let sinceText = store.sinceLastDrinkText(at: displayTime)
        let shadowColor = Color(hex: 0x05101F).opacity(0.88)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                PixelArtImage(canvas: PlanetIcons.drink(.water), scale: 1.35)
                Text(store.sandboxActive ? L("虚拟水源") : L("今日饮水"))
                    .font(PlanetFont.pixel(11))
                    .foregroundStyle(Color.white.opacity(0.90))
                    .shadow(color: shadowColor, radius: 0, x: 1, y: 1)
                Text((store.sandboxActive ? (store.sandbox?.virtualWaterML ?? 0) : summary.totalML).planetML)
                    .font(PlanetFont.pixel(13))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .shadow(color: shadowColor, radius: 0, x: 1, y: 1)
                if !store.sandboxActive, let goal {
                    Text("/ \(goal) mL")
                        .font(PlanetFont.pixel(10))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .monospacedDigit()
                        .shadow(color: shadowColor, radius: 0, x: 1, y: 1)
                }
                if cooldown > 0 {
                    PixelTag(text: LF("%d:%02d 后可再记", cooldown / 60, cooldown % 60), tint: PlanetPalette.gold, filled: true)
                } else if let sinceText {
                    Text("· \(sinceText)")
                        .font(PlanetFont.body(10, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.84))
                        .shadow(color: shadowColor, radius: 0, x: 1, y: 1)
                } else if !store.sandboxActive {
                    let xp = store.todayLedger?.grantedXP ?? 0
                    Text("+\(xp) XP")
                        .font(PlanetFont.pixel(10))
                        .foregroundStyle(Color(hex: 0xB8F5D4))
                        .shadow(color: shadowColor, radius: 0, x: 1, y: 1)
                }
                Button(action: configure) {
                    PhosphorIcon("gear", size: 12)
                        .foregroundStyle(Color.white.opacity(0.90))
                        .shadow(color: shadowColor, radius: 0, x: 1, y: 1)
                        .frame(width: 22, height: 20)
                        .background(Color(hex: 0x091424).opacity(0.55), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("配置常用饮水"))
                .help(L("配置常用饮水"))
            }
            if !favorites.isEmpty {
                ScrollView(.horizontal) { hydrationButtons(favorites, cooldown: cooldown) }
                    .scrollIndicators(.hidden)
            }
        }
        .frame(maxWidth: 460, alignment: .leading)
        .task(id: visible && !store.sandboxActive ? lastDrink : nil) {
            guard visible, !store.sandboxActive, let lastDrink else { return }
            while !Task.isCancelled {
                let now = Date()
                nowTick = now
                let elapsed = max(0, now.timeIntervalSince(lastDrink))
                let remaining = store.rules.drinkCooldownSeconds - elapsed
                let delay = remaining > 0 ? min(1, remaining) : 60 - elapsed.truncatingRemainder(dividingBy: 60)
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            }
        }
    }

    private func hydrationButtons(_ amounts: [QuickAmount], cooldown: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(amounts) { amount in
                let tint = Color(hex: UInt(amount.drinkType.tint))
                Button { store.record(amount) } label: {
                    HStack(spacing: 5) {
                        PixelArtImage(canvas: PlanetIcons.drink(amount.drinkType), scale: 1.35)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(amount.localizedName).font(PlanetFont.pixel(11)).foregroundStyle(.white).lineLimit(1).fixedSize()
                            Text("\(amount.volumeML) mL").font(PlanetFont.body(9, weight: .semibold)).foregroundStyle(Color.white.opacity(0.84)).monospacedDigit().lineLimit(1).fixedSize()
                        }
                    }
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(Color(hex: 0x081324).opacity(0.72), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(tint.opacity(0.62), lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(cooldown > 0 ? 0.68 : 1)
                .disabled(!store.canEdit || cooldown > 0)
                .accessibilityLabel(LF("记录%@ %d 毫升", amount.localizedName, amount.volumeML))
                .accessibilityIdentifier("planet-drink-\(amount.id)")
            }
        }
    }
}

private struct PlanetDrinkFeedback: View {
    let store: PlanetStore
    let visible: Bool
    @State private var banner: String?
    @State private var bannerToken = UUID()
    @State private var floaters: [PlanetFloater] = []

    var body: some View {
        ZStack {
            if !floaters.isEmpty {
                VStack(spacing: 4) {
                    ForEach(floaters) { item in
                        Text(item.text)
                            .font(PlanetFont.pixel(16))
                            .foregroundStyle(item.tint)
                            .shadow(color: Color(hex: 0x040912), radius: 0, x: 2, y: 2)
                            .transition(.asymmetric(
                                insertion: .move(edge: .bottom).combined(with: .opacity),
                                removal: .move(edge: .top).combined(with: .opacity)
                            ))
                    }
                }
                .padding(.top, 74)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .allowsHitTesting(false)
            }

            if let banner {
                VStack(spacing: 4) {
                    Text("★ LEVEL UP ★").font(PlanetFont.pixel(12)).foregroundStyle(Color(hex: 0x08111E))
                    Text(banner).font(PlanetFont.pixel(18)).foregroundStyle(Color(hex: 0x08111E))
                    Text(L("点按继续")).font(PlanetFont.body(10)).foregroundStyle(Color(hex: 0x08111E).opacity(0.72))
                }
                .padding(.horizontal, 26).padding(.vertical, 12)
                .pixelPanel(fill: PlanetPalette.gold, accent: Color(hex: 0xFFF2B2), notch: 4, rivets: true)
                .onTapGesture { self.banner = nil }
                .accessibilityHint(L("点按跳过"))
            }
        }
        .onReceive(store.events.receive(on: DispatchQueue.main)) { event in
            guard visible else { return }
            switch event {
            case .drink(let volume, _): flash("+\(volume) mL", tint: PlanetPalette.water)
            case .xp(let xp): flash("+\(xp) XP", tint: PlanetPalette.gold)
            case .levelUp(let level):
                if level == PlanetCatalog.containers.count && store.world.mode == .normal {
                    showBanner(L("全景水族墙已开放 · 获得珊瑚蛋"), duration: 3.4)
                } else {
                    showBanner(LF("容器进化 · %@", PlanetCatalog.container(level: level).localizedName), duration: 2.8)
                }
            case .biomeUnlocked(let bid):
                showBanner(LF("新生态开放 · %@", PlanetCatalog.biome(bid)?.localizedName ?? bid), duration: 3.0)
            default: break
            }
        }
    }

    private func showBanner(_ text: String, duration: TimeInterval) {
        let token = UUID()
        bannerToken = token
        banner = text
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            if bannerToken == token { banner = nil }
        }
    }

    private func flash(_ text: String, tint: Color = PlanetPalette.gold) {
        let item = PlanetFloater(text: text, tint: tint)
        withAnimation(.easeOut(duration: 0.18)) {
            floaters.append(item)
            if floaters.count > 5 { floaters.removeFirst(floaters.count - 5) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
            withAnimation(.easeIn(duration: 0.22)) {
                floaters.removeAll { $0.id == item.id }
            }
        }
    }
}

@MainActor func formalEggThumb(rarity: FishRarity, crack: Int = 0, size: CGFloat = 28) -> some View {
    Group {
        if let img = PlanetAssetLoader.eggImage(rarity: rarity, crack: crack) {
            Image(nsImage: img).interpolation(.none).resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
        } else {
            PixelArtImage(canvas: TankArt.egg(crack: crack), scale: size / 20)
        }
    }
}

// MARK: - 16-Bit Pixel Game Titlebar (Full-Width Drag Strip + Pixel Window Controls)

private struct PlanetWindowTitlebar: View {
    let sandbox: Bool
    @Binding var zenMode: Bool

    var body: some View {
        ZStack {
            // Native AppKit drag surface spanning the entire titlebar
            WindowDragSurface()

            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    WaterDropGlyph(size: 13)
                        .foregroundStyle(sandbox ? PlanetPalette.gold : PlanetPalette.water)
                    Text(L("水滴星球"))
                        .font(PlanetFont.pixel(12))
                        .foregroundStyle(PlanetPalette.ink)
                    Text(sandbox ? L("∞ 无限沙盒") : "DROPLET PLANET")
                        .font(PlanetFont.pixel(9))
                        .foregroundStyle(sandbox ? PlanetPalette.gold : PlanetPalette.muted)
                }
                .allowsHitTesting(false)

                Spacer()

                // Zen / Daydream Mode Toggle + 16-bit Pixel Window Controls
                HStack(spacing: 6) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) { zenMode.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: zenMode ? "eye.slash" : "eye")
                                .font(.system(size: 10, weight: .semibold))
                            Text(zenMode ? L("退出发呆") : L("纯净观赏"))
                                .font(PlanetFont.pixel(10))
                        }
                        .foregroundStyle(zenMode ? Color(hex: 0x08111E) : PlanetPalette.water)
                        .padding(.horizontal, 8)
                        .frame(height: 20)
                        .background(PixelNotchShape(notch: 2).fill(zenMode ? PlanetPalette.water : PlanetPalette.panelHigh))
                        .overlay(PixelNotchShape(notch: 2).strokeBorder(PlanetPalette.water.opacity(0.6), lineWidth: 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(zenMode ? L("恢复界面浮层") : L("隐藏四周界面，纯净观赏鱼缸发呆"))
                    .accessibilityLabel(zenMode ? L("退出纯净观赏") : L("开启纯净观赏"))

                    pixelWindowControl(symbol: "—", tint: PlanetPalette.muted, label: L("最小化")) {
                        WaterDropPlanetWindow.shared.performMinimize()
                    }
                    pixelWindowControl(symbol: "□", tint: PlanetPalette.water, label: L("缩放窗口")) {
                        WaterDropPlanetWindow.shared.performZoom()
                    }
                    pixelWindowControl(symbol: "✕", tint: PlanetPalette.coral, label: L("关闭窗口")) {
                        WaterDropPlanetWindow.shared.performClose()
                    }
                }
            }
            .padding(.horizontal, 12)
        }
        .frame(height: 34)
        .background(
            ZStack(alignment: .bottom) {
                LinearGradient(
                    colors: sandbox
                        ? [Color(hex: 0x16142A), Color(hex: 0x0C1324)]
                        : [Color(hex: 0x0D1B33), Color(hex: 0x081324)],
                    startPoint: .top, endPoint: .bottom
                )
                Rectangle()
                    .fill((sandbox ? PlanetPalette.gold : PlanetPalette.bevelLight).opacity(0.45))
                    .frame(height: 1)
            }
        )
    }

    private func pixelWindowControl(symbol: String, tint: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(symbol)
                .font(PlanetFont.pixel(10))
                .foregroundStyle(tint)
                .frame(width: 24, height: 20)
                .background(PixelNotchShape(notch: 2).fill(PlanetPalette.panelHigh))
                .overlay(PixelNotchShape(notch: 2).strokeBorder(tint.opacity(0.55), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }
}

private struct WindowDragSurface: NSViewRepresentable {
    func makeNSView(context: Context) -> DragSurfaceView { DragSurfaceView() }
    func updateNSView(_ nsView: DragSurfaceView, context: Context) {}

    final class DragSurfaceView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                window?.zoom(nil)
            } else {
                window?.performDrag(with: event)
            }
        }
    }
}
