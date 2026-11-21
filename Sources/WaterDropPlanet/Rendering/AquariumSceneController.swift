import SpriteKit
import AppKit
import Combine

/// Owns one simulation for all attached SpriteKit viewports; only visible viewports run it.
@MainActor final class AquariumSceneController {
    static let shared = AquariumSceneController(store: .shared)

    let store: PlanetStore
    let simulation = AquariumSimulation()
    private(set) var compactView: AquariumSKView?
    private(set) var compactScene: AquariumScene?
    private(set) var fullView: AquariumSKView?
    private(set) var fullScene: AquariumScene?
    private(set) var snapshot: NSImage?
    private weak var compactContainer: AquariumContainerView?
    private weak var fullContainer: AquariumContainerView?
    private var heartbeatTimer: Timer?
    private var fullResizeWork: DispatchWorkItem?
    private var subscriptions = Set<AnyCancellable>()
    private var worldSyncQueued = false
    private var sleeping = false
    private var renderedLevel = 0
    private var renderedBiome = "freshwater"
    let inspectedFish = PassthroughSubject<UUID?, Never>()

    init(store: PlanetStore) {
        self.store = store
        store.objectWillChange.sink { [weak self] _ in
            guard let self, !self.worldSyncQueued else { return }
            self.worldSyncQueued = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.worldSyncQueued = false
                self.syncWorld()
            }
        }.store(in: &subscriptions)
        store.events.receive(on: DispatchQueue.main).sink { [weak self] event in self?.handle(event) }.store(in: &subscriptions)
        let center = NSWorkspace.shared.notificationCenter
        center.publisher(for: NSWorkspace.willSleepNotification).sink { [weak self] _ in self?.setSleeping(true) }.store(in: &subscriptions)
        center.publisher(for: NSWorkspace.didWakeNotification).sink { [weak self] _ in self?.setSleeping(false) }.store(in: &subscriptions)
        WaterDropPlanetPreferences.shared.$animationQuality.dropFirst().sink { [weak self] quality in
            DispatchQueue.main.async { [weak self] in
                for scene in [self?.compactScene, self?.fullScene].compactMap({ $0 }) { scene.particleScale = quality.particleScale; if scene.ambientEnabled { scene.setAmbient(false); scene.setAmbient(true) } }
            }
        }.store(in: &subscriptions)
        WaterDropPlanetPreferences.shared.$panoramaUsesBiomeArt.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.snapshot = nil
                self?.syncWorld()
            }
        }.store(in: &subscriptions)
    }

    private func isVisible(_ container: AquariumContainerView?, _ view: AquariumSKView?) -> Bool {
        guard !sleeping, let container, let view, view.superview === container else { return false }
        return WindowVisibility.isActive(container) && !container.visibleRect.isEmpty
    }

    func inspectFish(_ id: UUID?) { inspectedFish.send(id) }

    func syncWorld() {
        let world = store.world
        let tank = world.activeAquarium
        let changedTank = renderedLevel != tank.containerLevel || renderedBiome != tank.biomeID
        if changedTank {
            renderedLevel = tank.containerLevel
            renderedBiome = tank.biomeID
            snapshot = nil
        }
        guard !visibleScenes.isEmpty else { return }
        simulation.sync(with: world.displayedFish)
        simulation.obstacles = tank.placedDecorations.map { SIMD2($0.x, 0.12 + $0.y * 0.45) }
        if isVisible(compactContainer, compactView), let scene = compactScene, let view = compactView {
            scene.apply(level: tank.containerLevel, biomeID: tank.biomeID,
                        pixelSize: Self.pixelSize(view.bounds.size, profile: .compact, view: view),
                        decorations: tank.placedDecorations)
        }
        if isVisible(fullContainer, fullView), let scene = fullScene, let view = fullView {
            scene.apply(level: tank.containerLevel, biomeID: tank.biomeID,
                        pixelSize: Self.pixelSize(view.bounds.size, profile: .full, view: view),
                        decorations: tank.placedDecorations)
        }
    }

    /// Crisp HD 16-bit pixel density: 2 device pixels per art pixel on Retina so backgrounds & fish stay detailed.
    static func pixelScale(profile: AquariumProfile, backing: CGFloat) -> CGFloat {
        // Align SpriteKit scene pixels closely with the 480x270 ecosystem art & fish sprite grid (no mixels).
        let device: CGFloat = backing >= 2 ? (profile == .compact ? 3.5 : 3.5) : 1.75
        return device / max(1, backing)
    }

    static func pixelSize(_ size: CGSize, profile: AquariumProfile, view: NSView?) -> CGSize {
        // Lock the virtual pixel-art canvas height (270px for full window = 1:1 with 480x270 biome art,
        // 146px for compact panel) so resizing the window scales background, fish, critters, and decorations
        // 100% proportionally together with zero mixels or resolution drift.
        let safeW = max(1, size.width)
        let safeH = max(1, size.height)
        let aspect = max(0.75, min(3.6, safeW / safeH))
        let virtualH: CGFloat = profile == .compact ? 146 : 270
        let virtualW = max(120, (virtualH * aspect).rounded())
        return CGSize(width: virtualW, height: virtualH)
    }

    // MARK: Compact (Notch)

    private func makeCompact(size: CGSize) {
        let view = AquariumSKView(frame: NSRect(origin: .zero, size: size))
        view.preferredFramesPerSecond = 30
        view.ignoresSiblingOrder = true
        view.allowsTransparency = false
        view.autoresizingMask = [.width, .height]
        let tank = store.world.activeAquarium
        let scene = AquariumScene(pixelSize: Self.pixelSize(size, profile: .compact, view: nil), level: tank.containerLevel, biomeID: tank.biomeID, profile: .compact)
        scene.controller = self
        scene.particleScale = WaterDropPlanetPreferences.shared.animationQuality.particleScale
        scene.applyDecorations(tank.placedDecorations)
        view.isPaused = true
        scene.isPaused = true
        view.presentScene(scene)
        compactView = view; compactScene = scene
        renderedLevel = tank.containerLevel
        renderedBiome = tank.biomeID
    }

    func attachCompact(to container: AquariumContainerView) {
        compactContainer = container
        // Phase 1: snapshot is already in the container's image layer.
        container.showSnapshot(snapshot)
        // Phase 2: live scene on the next turn of the run loop, after the Notch frame is on screen.
        DispatchQueue.main.async { [weak self, weak container] in
            guard let self, let container, container.window != nil, self.compactContainer === container else { return }
            if self.compactView == nil { self.makeCompact(size: container.bounds.size) }
            guard let view = self.compactView, let scene = self.compactScene else { return }
            let tank = self.store.world.activeAquarium
            scene.apply(level: tank.containerLevel, biomeID: tank.biomeID,
                        pixelSize: Self.pixelSize(container.bounds.size, profile: .compact, view: container),
                        decorations: tank.placedDecorations)
            container.embed(view)
            self.updateRenderingActivity()
        }
    }

    func detachCompact(_ container: AquariumContainerView) {
        guard compactContainer === container else { return }
        compactContainer = nil
        updateRenderingActivity()
        if snapshot == nil, let view = compactView {
            snapshot = renderSnapshot(size: view.bounds.size)
        }
        releaseCompact()
    }

    private func releaseCompact() {
        compactView?.presentScene(nil)
        compactView?.removeFromSuperview()
        compactScene = nil; compactView = nil
    }

    /// Feature switched off: stop rendering immediately, keep all saved data.
    func teardown() {
        compactContainer = nil
        releaseCompact()
        if let fullContainer { detachFull(fullContainer) }
        updateRenderingActivity()
    }

    // MARK: Full window

    func attachFull(to container: AquariumContainerView) {
        fullContainer = container
        let size = container.bounds.size
        let tank = store.world.activeAquarium
        if fullView == nil {
            let view = AquariumSKView(frame: NSRect(origin: .zero, size: size))
            view.preferredFramesPerSecond = 60
            view.ignoresSiblingOrder = true
            view.autoresizingMask = [.width, .height]
            let scene = AquariumScene(pixelSize: Self.pixelSize(size, profile: .full, view: container), level: tank.containerLevel, biomeID: tank.biomeID, profile: .full)
            scene.controller = self
            scene.particleScale = WaterDropPlanetPreferences.shared.animationQuality.particleScale
            view.isPaused = true
            scene.isPaused = true
            view.presentScene(scene)
            fullView = view; fullScene = scene
        }
        guard let view = fullView, let scene = fullScene else { return }
        scene.apply(level: tank.containerLevel, biomeID: tank.biomeID,
                    pixelSize: Self.pixelSize(size, profile: .full, view: container),
                    decorations: tank.placedDecorations)
        container.embed(view)
        updateRenderingActivity()
    }

    func resizeFull(_ container: AquariumContainerView) {
        guard isVisible(fullContainer, fullView), fullContainer === container, fullResizeWork == nil else { return }
        let work = DispatchWorkItem { [weak self, weak container] in
            guard let self else { return }
            self.fullResizeWork = nil
            guard let container, self.fullContainer === container, self.isVisible(container, self.fullView), let scene = self.fullScene else { return }
            let tank = self.store.world.activeAquarium
            scene.apply(level: tank.containerLevel, biomeID: tank.biomeID,
                        pixelSize: Self.pixelSize(container.bounds.size, profile: .full, view: container),
                        decorations: tank.placedDecorations)
        }
        fullResizeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    func resizeCompact(_ container: AquariumContainerView) {
        guard isVisible(compactContainer, compactView), compactContainer === container, let scene = compactScene else { return }
        let tank = store.world.activeAquarium
        scene.apply(level: tank.containerLevel, biomeID: tank.biomeID,
                    pixelSize: Self.pixelSize(container.bounds.size, profile: .compact, view: container),
                    decorations: tank.placedDecorations)
    }

    func detachFull(_ container: AquariumContainerView) {
        guard fullContainer === container else { return }
        fullResizeWork?.cancel(); fullResizeWork = nil
        fullView?.presentScene(nil)
        fullView?.removeFromSuperview()
        fullView = nil; fullScene = nil; fullContainer = nil
        updateRenderingActivity()
    }

    func updateRenderingActivity() {
        let compactActive = isVisible(compactContainer, compactView)
        let fullActive = isVisible(fullContainer, fullView)
        let waking = (compactActive && compactScene?.isPaused == true) || (fullActive && fullScene?.isPaused == true)
        if waking { syncWorld() }
        compactScene?.setAmbient(compactActive)
        fullScene?.setAmbient(fullActive)
        compactScene?.isPaused = !compactActive; compactView?.isPaused = !compactActive
        fullScene?.isPaused = !fullActive; fullView?.isPaused = !fullActive
        if !fullActive { fullResizeWork?.cancel(); fullResizeWork = nil }
        let audio = PlanetAudio.shared
        if compactActive || fullActive {
            audio.canPlay = { [weak self] in self?.visibleScenes.isEmpty == false }
        } else {
            audio.canPlay = nil
            audio.stopAll()
        }
        let interval: TimeInterval = fullActive ? 1.0 / 60 : 1.0 / 30
        if let timer = heartbeatTimer, (compactActive || fullActive) && timer.timeInterval == interval { return }
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        simulation.lastTick = 0
        guard compactActive || fullActive else { return }
        simulation.minimumInterval = interval
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.sleeping else { return }
                let scenes = self.visibleScenes.filter { !$0.isPaused }
                guard !scenes.isEmpty else { self.updateRenderingActivity(); return }
                let previous = self.simulation.tickCount
                self.simulation.advance(to: CACurrentMediaTime())
                guard self.simulation.tickCount != previous else { return }
                for scene in scenes { scene.layoutFish(self.simulation.agents) }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        heartbeatTimer = timer
    }

    // MARK: Events

    private func handle(_ event: PlanetEvent) {
        switch event {
        case .drink(_, let type):
            let x = Double.random(in: 0.3...0.7)
            for scene in visibleScenes { scene.splash(normalizedX: x, tint: type.tint) }
        case .levelUp:
            syncWorld()
            for scene in visibleScenes { scene.celebrate() }
        case .hatched:
            syncWorld()
        default: break
        }
    }

    private var visibleScenes: [AquariumScene] {
        var scenes: [AquariumScene] = []
        if isVisible(compactContainer, compactView), let compactScene { scenes.append(compactScene) }
        if isVisible(fullContainer, fullView), let fullScene { scenes.append(fullScene) }
        return scenes
    }

    private func setSleeping(_ value: Bool) {
        sleeping = value
        updateRenderingActivity()
    }

    // MARK: Snapshot

    /// Still snapshot of the current V2 tank (formal biome layers, decorations and fish sprites)
    /// used for the instant first frame when expanding the Notch.
    func renderSnapshot(size: CGSize) -> NSImage? {
        let pixels = Self.pixelSize(size, profile: .compact, view: nil)
        guard pixels.width >= 32, pixels.height >= 24 else { return nil }
        let tank = store.world.activeAquarium
        let layout = TankLayout(level: tank.containerLevel, width: Int(pixels.width), height: Int(pixels.height))
        let w = layout.sceneWidth, h = layout.sceneHeight
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: rep)
        ctx?.imageInterpolation = .none
        NSGraphicsContext.current = ctx
        TankArt.background(layout).image?.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
        let waterRect = NSRect(x: layout.water.x, y: h - layout.water.y - layout.water.h, width: layout.water.w, height: layout.water.h)
        if !layout.vessel {
            for layer in ["far", "mid"] {
                if let img = NSImage(contentsOf: PlanetAssetLoader.resourceRoot.appendingPathComponent("Ecosystems/\(tank.biomeID)_\(layer).png")) {
                    img.draw(in: waterRect)
                }
            }
        }
        for deco in tank.placedDecorations where !deco.foreground {
            if let img = NSImage(contentsOf: PlanetAssetLoader.resourceRoot.appendingPathComponent("Decorations/\(deco.decorationID).png")) {
                let dw = (img.size.width * 0.44 * deco.scale).rounded(), dh = (img.size.height * 0.44 * deco.scale).rounded()
                let dx = waterRect.minX + deco.x * waterRect.width - dw / 2
                let dy = waterRect.minY + deco.y * waterRect.height * 0.48
                img.draw(in: NSRect(x: dx.rounded(), y: dy.rounded(), width: dw, height: dh))
            }
        }
        let rect = layout.swimRect
        for agent in simulation.agents {
            if let img = PlanetAssetLoader.fishPreview(agent.species.speciesID) {
                let fw = (img.size.width * 0.50).rounded(), fh = (img.size.height * 0.50).rounded()
                let cx = rect.minX + CGFloat(agent.position.x) * rect.width
                let cy = rect.minY + CGFloat(agent.position.y) * rect.height
                img.draw(in: NSRect(x: (cx - fw / 2).rounded(), y: (cy - fh / 2).rounded(), width: fw, height: fh))
            }
        }
        for deco in tank.placedDecorations where deco.foreground {
            if let img = NSImage(contentsOf: PlanetAssetLoader.resourceRoot.appendingPathComponent("Decorations/\(deco.decorationID).png")) {
                let dw = (img.size.width * 0.44 * deco.scale).rounded(), dh = (img.size.height * 0.44 * deco.scale).rounded()
                let dx = waterRect.minX + deco.x * waterRect.width - dw / 2
                let dy = waterRect.minY + deco.y * waterRect.height * 0.48
                img.draw(in: NSRect(x: dx.rounded(), y: dy.rounded(), width: dw, height: dh))
            }
        }
        if !layout.vessel,
           let fgImg = NSImage(contentsOf: PlanetAssetLoader.resourceRoot.appendingPathComponent("Ecosystems/\(tank.biomeID)_fg.png")) {
            fgImg.draw(in: waterRect)
        }
        TankArt.foreground(layout, frame: 0).image?.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
        NSGraphicsContext.restoreGraphicsState()
        let out = NSImage(size: NSSize(width: w, height: h))
        out.addRepresentation(rep)
        return out
    }
}

/// AppKit host for a cached SKView plus the snapshot shown before the live scene arrives.
final class AquariumContainerView: NSView {
    private let snapshotView = NSImageView()
    let visibilityProbe = WindowVisibilityProbe(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
    var onWindowChange: ((AquariumContainerView) -> Void)?
    var onResize: ((AquariumContainerView) -> Void)?
    var onDismantle: ((AquariumContainerView) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(visibilityProbe)
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedRed: 0.047, green: 0.075, blue: 0.133, alpha: 1).cgColor
        snapshotView.imageScaling = .scaleAxesIndependently
        snapshotView.autoresizingMask = [.width, .height]
        snapshotView.frame = bounds
        snapshotView.wantsLayer = true
        snapshotView.layer?.magnificationFilter = .nearest
        addSubview(snapshotView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); onWindowChange?(self) }
    override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize != frame.size
        super.setFrameSize(newSize)
        if changed {
            visibilityProbe.refresh()
            onResize?(self)
        }
    }

    func showSnapshot(_ image: NSImage?) {
        snapshotView.image = image
        snapshotView.isHidden = image == nil
    }

    func embed(_ view: SKView) {
        if view.superview !== self { view.removeFromSuperview(); view.frame = bounds; addSubview(view) }
        view.frame = bounds
    }

    var hasLiveScene: Bool { subviews.contains { $0 is SKView } }
}
