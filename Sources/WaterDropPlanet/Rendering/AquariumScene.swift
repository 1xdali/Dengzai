import SpriteKit
import AppKit

/// Nearest-neighbour textures generated once per species / layout and reused by every scene.
@MainActor enum AquariumTextures {
    struct FishFrames { let swim: [SKTexture]; let turn: SKTexture; let dart: SKTexture; let size: CGSize }
    private static var fish: [String: FishFrames] = [:]
    private static var effects: [String: (texture: SKTexture, bytes: Int)] = [:]
    private static var effectOrder: [String] = []
    private static var effectBytes = 0
    private static let effectBudget = 8 * 1024 * 1024

    static func texture(_ canvas: PixelCanvas) -> SKTexture {
        let texture = canvas.cgImage.map { SKTexture(cgImage: $0) } ?? SKTexture()
        texture.filteringMode = .nearest
        return texture
    }

    static func frames(_ speciesID: String) -> FishFrames {
        if let cached = fish[speciesID] { return cached }
        if let sheet = PlanetAssetLoader.fishSheet(speciesID) {
            let loaded = FishFrames(swim: sheet.swim, turn: sheet.turn.first ?? sheet.swim[0], dart: sheet.special, size: sheet.size)
            fish[speciesID] = loaded
            return loaded
        }
        let swim = (0..<4).map { texture(FishArt.draw(speciesID, pose: .swim($0))) }
        let first = FishArt.draw(speciesID, pose: .swim(0))
        let frames = FishFrames(swim: swim, turn: texture(FishArt.draw(speciesID, pose: .turn)), dart: texture(FishArt.draw(speciesID, pose: .dart)),
                                size: CGSize(width: first.width, height: first.height))
        fish[speciesID] = frames
        return frames
    }

    static func effect(_ key: String, _ make: () -> PixelCanvas) -> SKTexture {
        if let cached = effects[key] {
            effectOrder.removeAll { $0 == key }
            effectOrder.append(key)
            return cached.texture
        }
        let canvas = make()
        let made = texture(canvas)
        let bytes = canvas.width * canvas.height * 4
        guard bytes <= effectBudget else { return made }
        while effectBytes + bytes > effectBudget || effectOrder.count >= 64 {
            if let old = effects.removeValue(forKey: effectOrder.removeFirst()) { effectBytes -= old.bytes }
        }
        effects[key] = (made, bytes)
        effectOrder.append(key)
        effectBytes += bytes
        return made
    }

    static var ripple: [SKTexture] { (0..<5).map { step in effect("ripple-\(step)") { TankArt.ripple(step: step) } } }

    static func preload(species: [String]) {
        let all = species.flatMap { id -> [SKTexture] in let f = frames(id); return f.swim + [f.turn, f.dart] }
        SKTexture.preload(all) {}
    }
}

enum AquariumProfile { case compact, full }

/// One renderer viewport. Several scenes may exist; they all read the controller's single simulation.
final class AquariumScene: SKScene {
    let profile: AquariumProfile
    weak var controller: AquariumSceneController?
    private(set) var layout: TankLayout
    private(set) var biomeID: String = "freshwater"
    private(set) var useBiomeAtMax: Bool = false
    private let background = SKSpriteNode()
    private let biomeFar = SKSpriteNode()
    private let biomeMid = SKSpriteNode()
    private let waterEffectCrop = SKCropNode()
    private let causticsNode = SKSpriteNode()
    private let rays = SKSpriteNode()
    private let raysB = SKSpriteNode()
    private let waterSurfaceNode = SKSpriteNode()
    private let backDecoLayer = SKNode()
    private let wallZonesLayer = SKNode()
    private let fishCropNode = SKCropNode()
    private let fishLayer = SKNode()
    private let critterLayer = SKNode()
    private let frontDecoLayer = SKNode()
    private let glassOverlay = SKSpriteNode()
    private let biomeFg = SKSpriteNode()
    private let foreground = SKSpriteNode()
    private let shimmer = SKSpriteNode()
    private let effects = SKNode()
    private var fishNodes: [UUID: SKSpriteNode] = [:]
    private var decoNodes: [UUID: SKSpriteNode] = [:]
    private var draggingDecoID: UUID?
    private var draggingDecoOffset: CGPoint = .zero
    private var renderedDecorations: [DecorationPlacement]?
    private(set) var ambientEnabled = false
    var particleScale = 0.6

    init(pixelSize: CGSize, level: Int, biomeID: String = "freshwater", profile: AquariumProfile) {
        self.profile = profile
        self.biomeID = biomeID
        layout = TankLayout(level: level, width: max(32, Int(pixelSize.width)), height: max(24, Int(pixelSize.height)))
        super.init(size: CGSize(width: layout.sceneWidth, height: layout.sceneHeight))
        scaleMode = .fill
        backgroundColor = NSColor(calibratedRed: 0.031, green: 0.071, blue: 0.133, alpha: 1)
        for node in [background, biomeFar, biomeMid, causticsNode, rays, raysB, waterSurfaceNode, glassOverlay, biomeFg, foreground, shimmer] as [SKSpriteNode] { node.anchorPoint = .zero }
        background.zPosition = 0; biomeFar.zPosition = 0.2; biomeMid.zPosition = 0.4; wallZonesLayer.zPosition = 0.6
        causticsNode.zPosition = 1.5
        backDecoLayer.zPosition = 5; fishCropNode.zPosition = 10; critterLayer.zPosition = 12; frontDecoLayer.zPosition = 15
        waterEffectCrop.zPosition = 16; glassOverlay.zPosition = 17
        biomeFg.zPosition = 18; foreground.zPosition = 20; shimmer.zPosition = 21; effects.zPosition = 30
        causticsNode.blendMode = .add
        causticsNode.alpha = 0.26
        rays.blendMode = .add
        raysB.blendMode = .add
        waterSurfaceNode.blendMode = .add
        waterSurfaceNode.alpha = 0.48
        glassOverlay.blendMode = .add
        glassOverlay.alpha = 0.22
        fishCropNode.addChild(fishLayer)
        waterEffectCrop.addChild(rays)
        waterEffectCrop.addChild(raysB)
        waterEffectCrop.addChild(waterSurfaceNode)
        [background, biomeFar, biomeMid, wallZonesLayer, causticsNode, backDecoLayer, fishCropNode, critterLayer, frontDecoLayer, waterEffectCrop, glassOverlay, biomeFg, foreground, shimmer, effects].forEach(addChild)
        rebuildArt()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var swimRect: CGRect { layout.swimRect }

    func apply(level: Int, biomeID: String = "freshwater", pixelSize: CGSize, decorations: [DecorationPlacement] = [], useBiomeAtMax: Bool = WaterDropPlanetPreferences.shared.panoramaUsesBiomeArt) {
        let next = TankLayout(level: level, width: max(32, Int(pixelSize.width)), height: max(24, Int(pixelSize.height)))
        let changed = next != layout || biomeID != self.biomeID || useBiomeAtMax != self.useBiomeAtMax
        if changed {
            layout = next
            self.biomeID = biomeID
            self.useBiomeAtMax = useBiomeAtMax
            size = CGSize(width: next.sceneWidth, height: next.sceneHeight)
            renderedDecorations = nil
            rebuildArt()
        }
        applyDecorations(decorations)
    }

    func applyDecorations(_ placements: [DecorationPlacement]) {
        guard placements != renderedDecorations else { return }
        renderedDecorations = placements
        backDecoLayer.removeAllChildren()
        frontDecoLayer.removeAllChildren()
        decoNodes = [:]
        guard !layout.vessel else { return }
        let w = layout.water
        let floorY = CGFloat(layout.sceneHeight - (w.y + w.h - layout.sandHeight))
        let usableH = CGFloat(max(8, w.h - layout.sandHeight - 6))
        let scale: CGFloat = profile == .compact ? 0.55 : 0.72
        for item in placements {
            guard let tex = PlanetAssetLoader.decorationTexture(item.decorationID) else { continue }
            let node = SKSpriteNode(texture: tex)
            node.anchorPoint = CGPoint(x: 0.5, y: 0.0)
            node.size = CGSize(width: (tex.size().width * scale * CGFloat(item.scale)).rounded(),
                               height: (tex.size().height * scale * CGFloat(item.scale)).rounded())
            let x = CGFloat(w.x) + CGFloat(item.x) * CGFloat(w.w)
            let y = floorY + CGFloat(item.y) * usableH * 0.55 - 1
            node.position = CGPoint(x: x.rounded(), y: y.rounded())
            if item.foreground { frontDecoLayer.addChild(node) } else { backDecoLayer.addChild(node) }
            decoNodes[item.id] = node
        }
    }

    private func rebuildArt() {
        let l = layout
        let key = "\(l.level)-\(l.sceneWidth)x\(l.sceneHeight)"
        background.size = size
        let w = l.water
        let waterOrigin = CGPoint(x: w.x, y: l.sceneHeight - w.y - w.h)
        let waterSize = CGSize(width: w.w, height: w.h)
        wallZonesLayer.removeAllChildren()
        let hasStageArt: Bool
        let hasBiomeArt: Bool
        if let stageTex = PlanetAssetLoader.stageTexture(for: l.level, useBiomeAtMax: useBiomeAtMax) {
            // Lv.01-12 dedicated container scenes & Lv.13 default three-zone Panorama Aquarium Wall
            hasStageArt = true
            hasBiomeArt = false
            background.texture = stageTex
            background.size = size
            biomeFar.isHidden = true; biomeMid.isHidden = true; biomeFg.isHidden = true
            foreground.isHidden = true
            foreground.removeAllActions()
        } else if let farTex = PlanetAssetLoader.biomeTexture(biomeID, layer: "far"),
                  let midTex = PlanetAssetLoader.biomeTexture(biomeID, layer: "mid"),
                  let fgTex = PlanetAssetLoader.biomeTexture(biomeID, layer: "fg") {
            // Lv.13 optional full-bleed 4-biome underwater worlds
            hasStageArt = false
            hasBiomeArt = true
            // The biome layers cover only the water rectangle; keep the backdrop around it.
            background.texture = AquariumTextures.effect("bg-" + key) { TankArt.background(l) }
            biomeFar.isHidden = false; biomeFar.texture = farTex; biomeFar.size = waterSize; biomeFar.position = waterOrigin
            biomeMid.isHidden = false; biomeMid.texture = midTex; biomeMid.size = waterSize; biomeMid.position = waterOrigin
            biomeFg.isHidden = false; biomeFg.texture = fgTex; biomeFg.size = waterSize; biomeFg.position = waterOrigin
            foreground.isHidden = true
            foreground.removeAllActions()
        } else {
            hasStageArt = false
            hasBiomeArt = false
            background.texture = AquariumTextures.effect("bg-" + key) { TankArt.background(l) }
            biomeFar.isHidden = true; biomeMid.isHidden = true; biomeFg.isHidden = true
            foreground.isHidden = false
            let fg = (0..<3).map { f in AquariumTextures.effect("fg-\(f)-" + key) { TankArt.foreground(l, frame: f, includeScenery: true) } }
            foreground.texture = fg[0]; foreground.size = size
            foreground.removeAllActions()
            foreground.run(.repeatForever(.animate(with: fg + [fg[1]], timePerFrame: 0.7)))
        }
        shimmer.removeAllActions()
        if !hasStageArt && !hasBiomeArt && l.level != 2 && l.level != 3 {
            let frames = (0..<4).map { f in AquariumTextures.effect("sh-\(f)-\(l.water.w)") { TankArt.surfaceShimmer(width: l.water.w, frame: f) } }
            shimmer.texture = frames[0]
            shimmer.size = CGSize(width: l.water.w, height: 2)
            shimmer.position = CGPoint(x: l.water.x, y: l.sceneHeight - l.water.y - 2)
            shimmer.isHidden = false
            shimmer.run(.repeatForever(.animate(with: frames, timePerFrame: 0.35)))
        } else {
            shimmer.isHidden = true
            shimmer.texture = nil
        }
        if hasStageArt && l.level <= 12 {
            // Clip fish strictly inside the glass/mug/bowl/tank interior so noses/tails never poke onto the desk!
            let mask = SKSpriteNode(color: .white, size: waterSize)
            mask.anchorPoint = .zero
            mask.position = waterOrigin
            fishCropNode.maskNode = mask
            // Whisper-soft additive front glass sheen ABOVE the fish
            let rounded = l.level == 2 || l.level == 3 || l.level == 4
            glassOverlay.isHidden = false
            glassOverlay.texture = AquariumTextures.effect("glass-\(l.water.w)x\(l.water.h)-\(rounded)") {
                TankArt.glassFrontOverlay(width: l.water.w, height: l.water.h, rounded: rounded)
            }
            glassOverlay.size = waterSize
            glassOverlay.position = waterOrigin
        } else {
            fishCropNode.maskNode = nil
            glassOverlay.isHidden = true
            glassOverlay.texture = nil
        }
        // Clip all water light effects (surface shimmer + swaying god rays) cleanly inside the water interior.
        let waterMask = SKSpriteNode(color: .white, size: waterSize)
        waterMask.anchorPoint = .zero
        waterMask.position = waterOrigin
        waterEffectCrop.maskNode = waterMask

        // 1. Animated shimmering water-surface wave band
        let surfFrames = (0..<6).map { f in
            AquariumTextures.effect("wsurf-\(f)-\(l.water.w)") { TankArt.waterSurfaceShimmer(width: l.water.w, frame: f) }
        }
        waterSurfaceNode.texture = surfFrames[0]
        waterSurfaceNode.size = CGSize(width: waterSize.width, height: min(12, max(6, waterSize.height * 0.08)))
        waterSurfaceNode.position = CGPoint(x: waterOrigin.x, y: waterOrigin.y + waterSize.height - waterSurfaceNode.size.height)
        waterSurfaceNode.removeAllActions()
        waterSurfaceNode.run(.repeatForever(.animate(with: surfFrames, timePerFrame: 0.24)))

        // 2. Animated dancing sand-floor caustic light webs
        let causticH = max(12, Int(Double(l.water.h) * 0.30))
        let causticFrames = (0..<8).map { f in
            AquariumTextures.effect("caustic-\(f)-\(l.water.w)x\(causticH)") {
                TankArt.sandCaustics(width: l.water.w, height: causticH, frame: f)
            }
        }
        causticsNode.texture = causticFrames[0]
        causticsNode.size = CGSize(width: waterSize.width, height: CGFloat(causticH))
        causticsNode.position = waterOrigin
        causticsNode.removeAllActions()
        causticsNode.run(.repeatForever(.animate(with: causticFrames, timePerFrame: 0.26)))

        // 3. Dual swaying & breathing diagonal sunbeams passing gently through the water
        let rayTex = AquariumTextures.effect("rays-" + key) { TankArt.lightRays(width: l.water.w, height: l.water.h) }
        rays.texture = rayTex
        rays.size = CGSize(width: waterSize.width + 24, height: waterSize.height)
        rays.position = CGPoint(x: waterOrigin.x - 12, y: waterOrigin.y)
        raysB.texture = rayTex
        raysB.size = CGSize(width: waterSize.width + 24, height: waterSize.height)
        raysB.position = CGPoint(x: waterOrigin.x + 6, y: waterOrigin.y)
        startWaterLightMotion()

        rebuildCritters()
        fishNodes.values.forEach { $0.removeFromParent() }
        fishNodes = [:]
    }

    private func startWaterLightMotion() {
        rays.removeAllActions()
        raysB.removeAllActions()
        let isDarkDeep = layout.level >= 13 && useBiomeAtMax && biomeID == "deep"
        let baseAlpha: CGFloat = isDarkDeep ? 0.07 : 0.14
        let peakAlpha: CGFloat = isDarkDeep ? 0.13 : 0.25
        rays.alpha = baseAlpha
        raysB.alpha = peakAlpha * 0.85

        let swayA = SKAction.repeatForever(.sequence([
            .moveBy(x: 10, y: 0, duration: 4.2),
            .moveBy(x: -10, y: 0, duration: 4.2)
        ]))
        let breathA = SKAction.repeatForever(.sequence([
            .fadeAlpha(to: peakAlpha, duration: 3.1),
            .fadeAlpha(to: baseAlpha, duration: 3.1)
        ]))
        rays.run(.group([swayA, breathA]))

        let swayB = SKAction.repeatForever(.sequence([
            .moveBy(x: -12, y: 0, duration: 5.4),
            .moveBy(x: 12, y: 0, duration: 5.4)
        ]))
        let breathB = SKAction.repeatForever(.sequence([
            .fadeAlpha(to: baseAlpha * 0.7, duration: 3.8),
            .fadeAlpha(to: peakAlpha * 0.9, duration: 3.8)
        ]))
        raysB.run(.group([swayB, breathB]))
    }

    private func rebuildCritters() {
        critterLayer.removeAllChildren()
        // Show sand crabs & sea turtle in the full-bleed Lv.13 panoramic worlds (both default Panorama Wall and 4 Biome Worlds)
        guard layout.level >= 13 else { return }
        let w = layout.water
        let waterBottom = CGFloat(layout.sceneHeight - w.y - w.h)
        let waterH = CGFloat(w.h)
        let waterW = CGFloat(w.w)
        let scale: CGFloat = profile == .compact ? 0.85 : 1.05

        // 1. Scuttling red sand crab along the 2.5D sand floor
        let crabFrames = [0, 1].map { f in AquariumTextures.effect("crab-\(f)") { TankArt.crab(frame: f) } }
        let crab = SKSpriteNode(texture: crabFrames[0])
        crab.size = CGSize(width: (crabFrames[0].size().width * scale).rounded(), height: (crabFrames[0].size().height * scale).rounded())
        let crabY = (waterBottom + waterH * 0.13).rounded()
        crab.position = CGPoint(x: (CGFloat(w.x) + waterW * 0.42).rounded(), y: crabY)
        crab.run(.repeatForever(.animate(with: crabFrames, timePerFrame: 0.32)))
        let crabPatrol = SKAction.repeatForever(.sequence([
            .moveBy(x: waterW * 0.16, y: 0, duration: 5.2),
            .wait(forDuration: 2.4),
            .moveBy(x: -waterW * 0.16, y: 0, duration: 5.2),
            .wait(forDuration: 2.0)
        ]))
        crab.run(crabPatrol)
        critterLayer.addChild(crab)

        // 2. Cute purple-shelled hermit crab wandering on the right sand floor
        let hermitFrames = [0, 1].map { f in AquariumTextures.effect("hermit-\(f)") { TankArt.hermitCrab(frame: f) } }
        let hermit = SKSpriteNode(texture: hermitFrames[0])
        hermit.size = CGSize(width: (hermitFrames[0].size().width * scale).rounded(), height: (hermitFrames[0].size().height * scale).rounded())
        let hermitY = (waterBottom + waterH * 0.17).rounded()
        hermit.position = CGPoint(x: (CGFloat(w.x) + waterW * 0.66).rounded(), y: hermitY)
        hermit.xScale = -1
        hermit.run(.repeatForever(.animate(with: hermitFrames, timePerFrame: 0.42)))
        let hermitPatrol = SKAction.repeatForever(.sequence([
            .wait(forDuration: 1.8),
            .run { hermit.xScale = -1 },
            .moveBy(x: -waterW * 0.12, y: 0, duration: 6.4),
            .wait(forDuration: 3.0),
            .run { hermit.xScale = 1 },
            .moveBy(x: waterW * 0.12, y: 0, duration: 6.4)
        ]))
        hermit.run(hermitPatrol)
        critterLayer.addChild(hermit)

        // 3. Peaceful baby sea turtle paddling gently in upper-mid water
        let turtleFrames = [0, 1].map { f in AquariumTextures.effect("turtle-\(f)") { TankArt.seaTurtle(frame: f) } }
        let turtle = SKSpriteNode(texture: turtleFrames[0])
        turtle.size = CGSize(width: (turtleFrames[0].size().width * scale).rounded(), height: (turtleFrames[0].size().height * scale).rounded())
        let turtleY = (waterBottom + waterH * 0.74).rounded()
        turtle.position = CGPoint(x: (CGFloat(w.x) + waterW * 0.24).rounded(), y: turtleY)
        turtle.color = biomeWaterTint()
        turtle.colorBlendFactor = 0.12
        turtle.run(.repeatForever(.animate(with: turtleFrames, timePerFrame: 0.45)))
        let turtleSwim = SKAction.repeatForever(.sequence([
            .run { turtle.xScale = 1 },
            .group([
                .moveBy(x: waterW * 0.50, y: 0, duration: 14.0),
                .sequence([.moveBy(x: 0, y: 5, duration: 3.5), .moveBy(x: 0, y: -5, duration: 3.5),
                           .moveBy(x: 0, y: 5, duration: 3.5), .moveBy(x: 0, y: -5, duration: 3.5)])
            ]),
            .wait(forDuration: 1.5),
            .run { turtle.xScale = -1 },
            .group([
                .moveBy(x: -waterW * 0.50, y: 0, duration: 14.0),
                .sequence([.moveBy(x: 0, y: -5, duration: 3.5), .moveBy(x: 0, y: 5, duration: 3.5),
                           .moveBy(x: 0, y: -5, duration: 3.5), .moveBy(x: 0, y: 5, duration: 3.5)])
            ]),
            .wait(forDuration: 1.5)
        ]))
        turtle.run(turtleSwim)
        critterLayer.addChild(turtle)
    }

    private func biomeWaterTint() -> NSColor {
        if layout.level <= 12 || !useBiomeAtMax {
            return NSColor(calibratedRed: 0.14, green: 0.72, blue: 0.74, alpha: 1)
        }
        switch biomeID {
        case "coral": return NSColor(calibratedRed: 0.92, green: 0.46, blue: 0.36, alpha: 1)
        case "deep": return NSColor(calibratedRed: 0.10, green: 0.18, blue: 0.54, alpha: 1)
        case "fantasy": return NSColor(calibratedRed: 0.24, green: 0.36, blue: 0.78, alpha: 1)
        default: return NSColor(calibratedRed: 0.12, green: 0.56, blue: 0.72, alpha: 1)
        }
    }

    /// Size & depth tier: small nimble fish cruise in the crisp foreground ("近处小卡拉米"),
    /// while large/giant species loom majestically in the misty deep background ("远处深海霸主").
    private enum FishTier { case tiny, small, medium, large, giant }

    private func fishTier(for species: FishSpeciesDefinition) -> FishTier {
        switch species.speciesID {
        case "blue-dot-tetra", "glass-fin", "silver-dart", "blue-damselfish",
             "redspot-goby", "silver-lanternfish", "stardust-minnow", "glaze-bubble", "mistlight-tetra":
            return .tiny
        case "orange-moonfish", "cyan-carplet", "coral-clownfish", "pearl-cardinal":
            return .small
        case "gold-bubble", "yellow-butterfly", "flame-angelfish", "purple-anthias",
             "crystal-fish", "blueflame-goby", "barreleye", "laurel-fin":
            return .medium
        case "violet-butterfly", "red-crown", "moon-betta", "silver-koi",
             "green-parrotfish", "spotted-lionfish", "moonlight-butterfly",
             "deep-chimaera", "blacksand-ray", "redlip-angler", "striped-viperfish",
             "cloudtail-fish", "prism-carplet", "starring-butterfly", "aurora-tail":
            return .large
        case "glaze-guppy", "sapphire-tang", "slender-abyss", "abyss-gulper",
             "starlight-eel", "galaxy-arowana", "aurora-ray", "coral-crownfish",
             "abyss-emperor", "dream-betta", "eclipse-ray", "star-dragon-king":
            return .giant
        default:
            switch species.rarity {
            case .common: return .small
            case .rare: return .medium
            case .epic: return .large
            case .legendary: return .giant
            }
        }
    }

    /// Returns depth in [0.0 (crisp foreground) ... 1.0 (hazy deep background)].
    private func depthFactor(for agent: FishAgent) -> CGFloat {
        let jitter = CGFloat(abs(agent.instanceID.hashValue) % 5) / 4.0 // 0.0 ... 1.0
        switch fishTier(for: agent.species) {
        case .tiny:   return 0.00 + jitter * 0.14   // Crisp front foreground
        case .small:  return 0.14 + jitter * 0.18   // Near foreground
        case .medium: return 0.36 + jitter * 0.24   // Midground
        case .large:  return 0.66 + jitter * 0.20   // Deep midground / back
        case .giant:  return 0.84 + jitter * 0.16   // Looming deep-water titan in the far back
        }
    }

    private func individualVariation(for id: UUID) -> CGFloat {
        let bucket = abs(id.hashValue / 7) % 9
        return 0.92 + CGFloat(bucket) * 0.02
    }

    private func fishRenderScale(for agent: FishAgent) -> CGFloat {
        // Near small fish stay small & nimble; distant titans loom large & imposing!
        let tierScale: CGFloat
        switch fishTier(for: agent.species) {
        case .tiny:   tierScale = 0.56
        case .small:  tierScale = 0.72
        case .medium: tierScale = 0.96
        case .large:  tierScale = 1.32
        case .giant:  tierScale = 1.72
        }
        // Scene height is locked to 270 (full) / 146 (compact), so fish scale 100% proportionally with window size.
        let base: CGFloat = profile == .compact ? 0.44 : 0.62
        return base * tierScale * individualVariation(for: agent.instanceID)
    }

    func layoutFish(_ agents: [FishAgent]) {
        let rect = swimRect
        var seen = Set<UUID>()
        for agent in agents {
            seen.insert(agent.instanceID)
            let frames = AquariumTextures.frames(agent.species.speciesID)
            let node = fishNodes[agent.instanceID] ?? makeFish(agent, frames: frames)
            let texture: SKTexture
            switch agent.state {
            case .turn: texture = frames.turn
            case .dart, .flee: texture = frames.dart
            default: texture = frames.swim[Int(agent.phase) % frames.swim.count]
            }
            if node.texture !== texture {
                node.texture = texture
                let s = fishRenderScale(for: agent)
                node.size = CGSize(width: max(6, (texture.size().width * s).rounded()),
                                   height: max(5, (texture.size().height * s).rounded()))
            }
            node.xScale = agent.facingRight ? 1 : -1
            let w = node.size.width, h = node.size.height
            let x = rect.minX + CGFloat(agent.position.x) * rect.width
            let y = rect.minY + CGFloat(agent.position.y) * rect.height
            node.position = CGPoint(x: (x - w / 2).rounded() + w / 2, y: (y - h / 2).rounded() + h / 2)
        }
        for (id, node) in fishNodes where !seen.contains(id) { node.removeFromParent(); fishNodes[id] = nil }
    }

    private func makeFish(_ agent: FishAgent, frames: AquariumTextures.FishFrames) -> SKSpriteNode {
        let node = SKSpriteNode(texture: frames.swim[0])
        let depth = depthFactor(for: agent)
        let s = fishRenderScale(for: agent)
        node.size = CGSize(width: max(6, (frames.size.width * s).rounded()),
                           height: max(5, (frames.size.height * s).rounded()))
        node.color = biomeWaterTint()
        // Strong underwater immersion: even near foreground fish pick up the tank's water tint (0.12),
        // while distant giant bosses blend deeply into the water haze (up to 0.46) while remaining solid.
        node.colorBlendFactor = 0.12 + depth * 0.34
        node.alpha = depth > 0.75 ? 0.96 : 1.0
        node.zPosition = (1.0 - depth) * 3.0
        fishLayer.addChild(node)
        fishNodes[agent.instanceID] = node
        return node
    }

    // MARK: Ambient (third display phase)

    func setAmbient(_ enabled: Bool) {
        guard enabled != ambientEnabled else { return }
        ambientEnabled = enabled
        removeAction(forKey: "bubbles")
        removeAction(forKey: "motes")
        guard enabled else { return }
        let interval = max(0.25, 1.4 / max(0.2, particleScale) / Double(profile == .full ? 2 : 1))
        run(.repeatForever(.sequence([.run { [weak self] in self?.spawnBubble() }, .wait(forDuration: interval, withRange: interval)])), withKey: "bubbles")
        let moteInterval = max(0.35, 1.1 / max(0.2, particleScale))
        run(.repeatForever(.sequence([.run { [weak self] in self?.spawnWaterMote() }, .wait(forDuration: moteInterval, withRange: moteInterval * 0.6)])), withKey: "motes")
    }

    /// Tiny sunlit drifting water motes / plankton sparkles that give the whole water volume living depth.
    private func spawnWaterMote() {
        let w = layout.water
        guard w.w > 8, w.h > 8 else { return }
        let sizePx: CGFloat = Bool.random() ? 1 : 2
        let col = Bool.random()
            ? NSColor(calibratedRed: 0.85, green: 0.99, blue: 1.0, alpha: 0.85)
            : NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.78, alpha: 0.80)
        let mote = SKSpriteNode(color: col, size: CGSize(width: sizePx, height: sizePx))
        let x = CGFloat(w.x + Int.random(in: 3..<max(4, w.w - 3)))
        let waterBottom = CGFloat(layout.sceneHeight - w.y - w.h)
        let y = waterBottom + CGFloat.random(in: CGFloat(layout.sandHeight)...max(CGFloat(layout.sandHeight + 2), CGFloat(w.h - 4)))
        mote.position = CGPoint(x: x.rounded(), y: y.rounded())
        mote.alpha = 0
        mote.zPosition = 14
        effects.addChild(mote)
        let dur = Double.random(in: 3.4...6.0)
        let driftX = CGFloat.random(in: -14...14)
        let driftY = CGFloat.random(in: -6...10)
        mote.run(.sequence([
            .group([
                .moveBy(x: driftX, y: driftY, duration: dur),
                .sequence([
                    .fadeAlpha(to: CGFloat.random(in: 0.35...0.72), duration: dur * 0.35),
                    .fadeAlpha(to: 0.15, duration: dur * 0.30),
                    .fadeOut(withDuration: dur * 0.35)
                ])
            ]),
            .removeFromParent()
        ]))
    }

    private func spawnBubble() {
        let w = layout.water
        guard w.w > 4, w.h > 6 else { return }
        let radius = Int.random(in: 1...(profile == .full ? 3 : 2))
        let node = SKSpriteNode(texture: AquariumTextures.effect("bubble-\(radius)") { TankArt.bubble(radius: radius) })
        node.size = node.texture!.size()
        let floor = CGFloat(layout.sceneHeight - (w.y + w.h - layout.sandHeight))
        let top = CGFloat(layout.sceneHeight - w.y - 2)
        let x = CGFloat(w.x + Int.random(in: 2..<max(3, w.w - 2)))
        node.position = CGPoint(x: x.rounded(), y: floor)
        node.zPosition = 15
        effects.addChild(node)
        let rise = top - floor
        let duration = Double(rise) / Double.random(in: 10...18)
        let wobble = SKAction.repeatForever(.sequence([.moveBy(x: 1, y: 0, duration: 0.4), .moveBy(x: -1, y: 0, duration: 0.4)]))
        node.run(wobble)
        node.run(.sequence([.moveBy(x: 0, y: rise, duration: duration), .fadeOut(withDuration: 0.15), .removeFromParent()]))
    }

    // MARK: Interaction effects

    func ripple(at point: CGPoint) {
        let node = SKSpriteNode(texture: AquariumTextures.ripple[0])
        node.size = node.texture!.size()
        node.position = CGPoint(x: point.x.rounded(), y: point.y.rounded())
        node.zPosition = 31
        effects.addChild(node)
        node.run(.sequence([.animate(with: AquariumTextures.ripple, timePerFrame: 0.08, resize: true, restore: false), .removeFromParent()]))
    }

    /// A glowing pixel droplet falls into the tank, sinks gently into the water as nourishing light,
    /// and draws nearby fish over with tiny floating sparkles.
    func splash(normalizedX: Double, tint: UInt32) {
        let w = layout.water
        let surface = CGFloat(layout.sceneHeight - w.y)
        let x = (CGFloat(w.x) + CGFloat(normalizedX) * CGFloat(w.w)).rounded()
        let tintColor = NSColor(
            calibratedRed: CGFloat((tint >> 16) & 0xFF) / 255,
            green: CGFloat((tint >> 8) & 0xFF) / 255,
            blue: CGFloat(tint & 0xFF) / 255,
            alpha: 1
        )
        let drop = SKSpriteNode(texture: AquariumTextures.effect("drop-\(tint)") { TankArt.droplet(tint: tint) })
        drop.size = drop.texture!.size()
        drop.position = CGPoint(x: x, y: CGFloat(layout.sceneHeight) + 4)
        drop.zPosition = 32
        effects.addChild(drop)
        let fall = Double(CGFloat(layout.sceneHeight) + 4 - surface) / 160
        drop.run(.sequence([.moveTo(y: surface, duration: max(0.12, fall)), .removeFromParent()])) { [weak self] in
            guard let self else { return }
            self.ripple(at: CGPoint(x: x, y: surface - 1))
            for k in 0..<5 {
                let mote = SKSpriteNode(color: k % 2 == 0 ? tintColor : NSColor(calibratedWhite: 1, alpha: 0.9),
                                        size: CGSize(width: k == 2 ? 2 : 1, height: k == 2 ? 2 : 1))
                mote.position = CGPoint(x: x + CGFloat(k - 2) * 3, y: surface - 1)
                mote.zPosition = 31
                self.effects.addChild(mote)
                let sink = CGFloat.random(in: 14...28)
                let drift = CGFloat.random(in: -5...5)
                let dur = Double.random(in: 1.4...2.4)
                mote.run(.sequence([
                    .group([.moveBy(x: drift, y: -sink, duration: dur), .sequence([.wait(forDuration: dur * 0.6), .fadeOut(withDuration: dur * 0.4)])]),
                    .removeFromParent()
                ]))
            }
            for (_, fNode) in self.fishNodes.prefix(2) {
                let spark = SKSpriteNode(color: NSColor(calibratedRed: 1, green: 0.85, blue: 0.45, alpha: 0.95), size: CGSize(width: 2, height: 2))
                spark.position = CGPoint(x: fNode.position.x, y: fNode.position.y + fNode.size.height * 0.55)
                spark.zPosition = 33
                self.effects.addChild(spark)
                spark.run(.sequence([
                    .wait(forDuration: 0.35),
                    .group([.moveBy(x: 0, y: 8, duration: 0.9), .fadeOut(withDuration: 0.9)]),
                    .removeFromParent()
                ]))
            }
        }
        controller?.simulation.attract(toX: normalizedX)
    }

    func celebrate() {
        let flash = SKSpriteNode(color: NSColor(calibratedRed: 0.85, green: 0.97, blue: 1, alpha: 1), size: size)
        flash.anchorPoint = .zero
        flash.alpha = 0
        flash.zPosition = 40
        addChild(flash)
        flash.run(.sequence([.fadeAlpha(to: 0.55, duration: 0.12), .fadeOut(withDuration: 0.6), .removeFromParent()]))
    }

    override func mouseDown(with event: NSEvent) {
        let point = event.location(in: self)
        let w = layout.water
        let water = CGRect(x: w.x, y: layout.sceneHeight - w.y - w.h, width: w.w, height: w.h)
        guard water.contains(point) else { return }

        // 1. Direct decoration drag in full tank
        if profile == .full {
            for (id, node) in decoNodes {
                if node.frame.insetBy(dx: -4, dy: -4).contains(point) {
                    draggingDecoID = id
                    draggingDecoOffset = CGPoint(x: node.position.x - point.x, y: node.position.y - point.y)
                    node.alpha = 0.85
                    return
                }
            }
        }

        // 2. Click a specific fish to inspect it.
        for (id, node) in fishNodes {
            if node.frame.insetBy(dx: -3, dy: -3).contains(point) {
                controller?.inspectFish(id)
                let rect = swimRect
                controller?.simulation.disturb(at: SIMD2(Double((point.x - rect.minX) / max(1, rect.width)), Double((point.y - rect.minY) / max(1, rect.height))), radius: 0.10)
                ripple(at: point)
                return
            }
        }

        // 3. Gentle tap on water: ripple + curious fish drift over to say hi.
        controller?.inspectFish(nil)
        ripple(at: point)
        PlanetAudio.shared.play(.bubble)
        let normX = max(0.05, min(0.95, Double((point.x - CGFloat(w.x)) / CGFloat(max(1, w.w)))))
        controller?.simulation.attract(toX: normX)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let id = draggingDecoID, let node = decoNodes[id] else { return }
        let point = event.location(in: self)
        let w = layout.water
        let floorY = CGFloat(layout.sceneHeight - (w.y + w.h - layout.sandHeight))
        let usableH = CGFloat(max(8, w.h - layout.sandHeight - 6))
        let nx = max(0.05, min(0.95, Double((point.x + draggingDecoOffset.x - CGFloat(w.x)) / CGFloat(max(1, w.w)))))
        let ny = max(0.0, min(0.75, Double((point.y + draggingDecoOffset.y - floorY) / max(1, usableH * 0.55))))
        node.position = CGPoint(x: (CGFloat(w.x) + CGFloat(nx) * CGFloat(w.w)).rounded(),
                                y: (floorY + CGFloat(ny) * usableH * 0.55 - 1).rounded())
        controller?.store.moveDecoration(id, x: nx, y: ny)
    }

    override func mouseUp(with event: NSEvent) {
        if let id = draggingDecoID, let node = decoNodes[id] {
            node.alpha = 1.0
        }
        draggingDecoID = nil
    }
}

/// Accepts the first click in the non-activating Notch panel.
final class AquariumSKView: SKView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
