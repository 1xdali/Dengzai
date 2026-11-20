import SwiftUI
import Combine

/// Compact aquarium view shared by the Notch dropdown and the independent floating panel.
struct WaterDropPlanetCompactView: View {
    enum Surface { case notch, floating }
    /// Height of the expanded area beneath the Notch bar while the planet is shown — matches floating panel aspect ratio.
    static let panelHeight: CGFloat = 334
    static let floatingHeight: CGFloat = 344
    static let horizontalInset: CGFloat = 16
    static let tankHeight: CGFloat = 256
    static let floatingTankHeight: CGFloat = 256
    @ObservedObject var store: PlanetStore = .shared
    @ObservedObject var preferences: WaterDropPlanetPreferences = .shared
    var width: CGFloat = 560
    var surface: Surface = .notch
    var popOut: (() -> Void)? = nil
    var openSettings: (() -> Void)? = nil
    var openWorld: () -> Void = { WaterDropPlanetWindow.shared.show() }
    var close: (() -> Void)? = nil
    @State private var floater: String?
    @State private var floaterID = UUID()
    @State private var banner: String?
    @State private var nowTick = Date()
    @StateObject private var visibility = WindowVisibilityState()

    var body: some View {
        let world = store.world
        let container = store.container
        let progress = GrowthEngine.progress(xp: world.totalXP)
        let tankHeight = surface == .floating ? Self.floatingTankHeight : Self.tankHeight
        VStack(spacing: 7) {
            if surface == .notch {
                Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
            }
            // Compact Top Header Strip
            HStack(spacing: 7) {
                HStack(spacing: 5) {
                    WaterDropGlyph(size: 13)
                        .foregroundStyle(store.sandboxActive ? PlanetPalette.gold : PlanetPalette.water)
                    Text("水滴星球")
                        .font(PlanetFont.pixel(12))
                        .foregroundStyle(PlanetPalette.ink)
                }
                PixelTag(
                    text: "LV.\(String(format: "%02d", container.level))",
                    tint: store.sandboxActive ? PlanetPalette.gold : PlanetPalette.water,
                    filled: true
                )
                Text(container.name)
                    .font(PlanetFont.pixel(11))
                    .foregroundStyle(PlanetPalette.muted)
                    .lineLimit(1)
                if store.sandboxActive {
                    PixelTag(text: "∞ 沙盒", tint: PlanetPalette.gold)
                        .accessibilityLabel("无限水源沙盒模式")
                }
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    PixelArtImage(canvas: PlanetIcons.fishIcon(), scale: 1.15)
                    Text(fishText(world: world, capacity: container.fishCapacity))
                        .font(PlanetFont.pixel(10))
                        .foregroundStyle(PlanetPalette.muted)
                        .monospacedDigit()
                }
                if !world.pendingEggs.isEmpty {
                    Button { openWorld() } label: {
                        HStack(spacing: 3) {
                            formalEggThumb(rarity: world.pendingEggs.first?.rarity ?? .common, size: 12)
                            Text("×\(world.pendingEggs.count)").font(PlanetFont.pixel(10))
                        }
                    }
                    .buttonStyle(PixelButtonStyle(tint: PlanetPalette.gold, prominent: true))
                    .accessibilityLabel("\(world.pendingEggs.count) 枚鱼蛋待孵化，打开水世界")
                }
                if let openSettings {
                    Button(action: openSettings) {
                        PhosphorIcon("gear", size: 12)
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(PixelButtonStyle(tint: PlanetPalette.muted))
                    .accessibilityLabel("水滴星球设置")
                    .help("打开设置")
                }
                if let popOut {
                    Button(action: popOut) {
                        Image(systemName: "macwindow.on.rectangle")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(PixelButtonStyle(tint: PlanetPalette.water))
                    .accessibilityLabel("弹出为独立悬浮窗")
                    .help("弹出为独立悬浮窗")
                }
                if let close {
                    Button(action: close) {
                        Text("✕")
                            .font(PlanetFont.pixel(10))
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(PixelButtonStyle(tint: PlanetPalette.coral))
                    .accessibilityLabel("关闭悬浮窗")
                    .help("关闭悬浮窗")
                }
            }
            .frame(height: 24)

            // Full-width Crisp Pixel Aquarium Frame
            ZStack(alignment: .topLeading) {
                AquariumViewport(profile: .compact)
                    .frame(height: tankHeight)
                    .clipShape(PixelNotchShape(notch: 3))
                PixelNotchShape(notch: 3)
                    .strokeBorder((store.sandboxActive ? PlanetPalette.gold : PlanetPalette.bevelLight).opacity(0.65), lineWidth: 1.2)
                    .allowsHitTesting(false)
                if let floater {
                    Text(floater)
                        .font(PlanetFont.pixel(13))
                        .foregroundStyle(PlanetPalette.gold)
                        .shadow(color: Color(hex: 0x040912), radius: 0, x: 1.5, y: 1.5)
                        .id(floaterID)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .allowsHitTesting(false)
                }
                if let message = store.storageError ?? banner {
                    Text(message)
                        .font(PlanetFont.pixel(12))
                        .foregroundStyle(Color(hex: 0x08111E))
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .pixelPanel(fill: PlanetPalette.gold, accent: Color(hex: 0xFFF2B2), notch: 3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onTapGesture { self.banner = nil }
                }
                if !preferences.introDismissed { intro }
            }
            .frame(height: tankHeight)

            // Bottom Hydration & Quick Actions Bar
            let cooldown = store.drinkCooldownRemaining(at: nowTick)
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(store.sandboxActive ? "虚拟" : "今日")
                            .font(PlanetFont.pixel(10))
                            .foregroundStyle(PlanetPalette.muted)
                        Text((store.sandboxActive ? store.sandbox?.virtualWaterML ?? 0 : store.todaySummary.totalML).planetML)
                            .font(PlanetFont.pixel(11))
                            .foregroundStyle(PlanetPalette.water)
                            .monospacedDigit()
                        if cooldown > 0 {
                            Text(String(format: "· %d:%02d", cooldown / 60, cooldown % 60))
                                .font(PlanetFont.pixel(9))
                                .foregroundStyle(PlanetPalette.gold)
                                .monospacedDigit()
                        } else if !store.sandboxActive, let goal = store.archive.profile.dailyGoalML {
                            Text("/ \(goal)")
                                .font(PlanetFont.pixel(10))
                                .foregroundStyle(PlanetPalette.muted)
                                .monospacedDigit()
                        }
                    }
                    if store.sandboxActive || store.archive.profile.dailyGoalML != nil {
                        PixelProgressBar(fraction: progress.fraction, tint: store.sandboxActive ? PlanetPalette.gold : PlanetPalette.xp, segments: 20)
                            .frame(width: 146, height: 7)
                            .help(progress.next.map { "距离「\($0.name)」还需 \($0.requiredXP - world.totalXP) XP" } ?? "生态扩张中")
                    } else {
                        Text(store.sinceLastDrinkText(at: nowTick) ?? "未设目标 · 首饮 +\(store.rules.noGoalParticipationXP) XP")
                            .font(PlanetFont.body(9))
                            .foregroundStyle(PlanetPalette.muted)
                    }
                }
                .frame(minWidth: 148, alignment: .leading)

                Spacer(minLength: 4)

                ForEach(store.archive.profile.favorites(for: .compact)) { amount in
                    Button { store.record(amount) } label: {
                        HStack(spacing: 3) {
                            Text(amount.name).font(PlanetFont.pixel(10)).lineLimit(1).fixedSize()
                            Text("\(amount.volumeML)")
                                .font(PlanetFont.body(9, weight: .semibold))
                                .foregroundStyle(PlanetPalette.water.opacity(0.75))
                                .monospacedDigit()
                                .fixedSize()
                        }
                    }
                    .buttonStyle(PixelButtonStyle(tint: PlanetPalette.water))
                    .disabled(!store.canEdit || cooldown > 0)
                    .accessibilityLabel("记录\(amount.name) \(amount.volumeML) 毫升")
                }

                Button { openWorld() } label: {
                    HStack(spacing: 3) {
                        Text("水世界").font(PlanetFont.pixel(10)).fixedSize()
                        PhosphorIcon("arrow-up-right", size: 11)
                    }
                }
                .buttonStyle(PixelButtonStyle(tint: PlanetPalette.xp, prominent: true))
                .accessibilityLabel("进入完整水世界")
                .help("进入完整水世界")
            }
            .frame(height: 30)
        }
        .padding(.horizontal, Self.horizontalInset)
        .padding(.top, surface == .floating ? 10 : 0)
        .padding(.bottom, surface == .floating ? 10 : 8)
        .frame(width: width, height: surface == .floating ? Self.floatingHeight : Self.panelHeight, alignment: .top)
        .foregroundStyle(PlanetPalette.ink)
        .background(
            Group {
                if surface == .floating {
                    LinearGradient(colors: [Color(hex: 0x0C1A30), Color(hex: 0x07101E)], startPoint: .top, endPoint: .bottom)
                } else {
                    Color.black
                }
            }
        )
        .onAppear { store.prepare() }
        .background(WindowVisibilityReader(state: visibility).allowsHitTesting(false))
        .task(id: visibility.visible) {
            guard visibility.visible else { return }
            while !Task.isCancelled {
                nowTick = Date()
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
        .onReceive(store.events.receive(on: DispatchQueue.main)) { event in
            if visibility.visible { react(event) }
        }
    }

    private var intro: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("从一滴水开始：点下方按钮记录饮水，设定目标后积累经验，玻璃杯会逐步长成鱼缸。")
                .font(PlanetFont.body(11)).foregroundStyle(PlanetPalette.ink).fixedSize(horizontal: false, vertical: true)
            Button("知道了") { preferences.introDismissed = true; store.markWelcomed() }.buttonStyle(PixelButtonStyle(prominent: true))
        }.padding(8).pixelPanel(fill: Color(hex: 0x0C1322).opacity(0.92), accent: PlanetPalette.water, notch: 3)
            .padding(6).frame(maxWidth: 360, alignment: .leading)
    }

    private func fishText(world: AquariumWorldState, capacity: Int) -> String {
        capacity == 0 ? "\(world.fishCollection.count) 条" : "\(world.displayedFish.count)/\(capacity)"
    }

    private func react(_ event: PlanetEvent) {
        switch event {
        case .drink(let volume, _): flash("+\(volume) mL")
        case .xp(let xp): flash((floater.map { $0 + " · " } ?? "") + "+\(xp) XP")
        case .levelUp(let level): show(banner: "容器进化 · \(PlanetCatalog.container(level: level).name)")
        case .egg: show(banner: "获得一枚鱼蛋")
        default: break
        }
    }

    private func flash(_ text: String) {
        let id = UUID()
        withAnimation(.easeOut(duration: 0.2)) { floater = text; floaterID = id }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { if floaterID == id { withAnimation(.easeIn(duration: 0.25)) { floater = nil } } }
    }

    private func show(banner text: String) {
        banner = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { if banner == text { banner = nil } }
    }
}
