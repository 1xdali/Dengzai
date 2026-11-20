import AppKit
import SpriteKit

/// Loads formal 16-bit PNG sprite sheets and layered biome assets from Resources/WaterDropPlanet/.
/// Uses nearest-neighbour filtering everywhere so pixel edges stay razor-sharp.
@MainActor enum PlanetAssetLoader {
    struct FishSheet {
        let swim: [SKTexture]
        let turn: [SKTexture]
        let idle: SKTexture
        let special: SKTexture
        let preview: NSImage
        let size: CGSize
    }

    private static var fishCache: [String: FishSheet] = [:]
    private static var imageCache: [String: NSImage] = [:]
    private static var textureCache: [String: SKTexture] = [:]

    static var resourceRoot: URL {
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("WaterDropPlanet", isDirectory: true),
           FileManager.default.fileExists(atPath: bundled.appendingPathComponent("art-manifest.json").path) {
            return bundled
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/WaterDropPlanet", isDirectory: true)
    }

    private static func biomeFolder(_ biomeID: String) -> String {
        switch biomeID {
        case "coral": return "Coral"
        case "deep": return "DeepSea"
        case "fantasy": return "Fantasy"
        default: return "Freshwater"
        }
    }

    private static func loadCGImage(relativePath: String) -> CGImage? {
        let url = resourceRoot.appendingPathComponent(relativePath)
        guard let nsImage = NSImage(contentsOf: url) else { return nil }
        var rect = NSRect(origin: .zero, size: nsImage.size)
        return nsImage.cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }

    private static func crop(_ cg: CGImage, index: Int, frameCount: Int) -> CGImage? {
        let fw = cg.width / max(1, frameCount)
        return cg.cropping(to: CGRect(x: index * fw, y: 0, width: fw, height: cg.height))
    }

    static func fishSheet(_ speciesID: String) -> FishSheet? {
        if let hit = fishCache[speciesID] { return hit }
        let biome = PlanetCatalog.species(speciesID)?.biomeTags.first ?? "freshwater"
        let rel = "Fish/\(biomeFolder(biome))/fish_\(speciesID).png"
        guard let sheet = loadCGImage(relativePath: rel) else { return nil }
        let frames: [SKTexture] = (0..<8).compactMap { i in
            guard let part = crop(sheet, index: i, frameCount: 8) else { return nil }
            let tex = SKTexture(cgImage: part)
            tex.filteringMode = .nearest
            return tex
        }
        guard frames.count == 8, let firstCG = crop(sheet, index: 0, frameCount: 8) else { return nil }
        let sz = CGSize(width: firstCG.width, height: firstCG.height)
        let preview = NSImage(cgImage: firstCG, size: sz)
        let result = FishSheet(swim: Array(frames[0..<4]), turn: Array(frames[4..<6]),
                               idle: frames[6], special: frames[7], preview: preview, size: sz)
        fishCache[speciesID] = result
        return result
    }

    static func fishPreview(_ speciesID: String, silhouette: Bool = false) -> NSImage? {
        let key = "fish-prev-\(speciesID)-\(silhouette)"
        if let hit = imageCache[key] { return hit }
        guard let base = fishSheet(speciesID)?.preview else { return nil }
        if !silhouette { imageCache[key] = base; return base }
        let sz = base.size
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(sz.width), pixelsHigh: Int(sz.height),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return base }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        base.draw(in: NSRect(origin: .zero, size: sz))
        NSColor(calibratedRed: 0.11, green: 0.18, blue: 0.28, alpha: 1).setFill()
        NSRect(origin: .zero, size: sz).fill(using: .sourceAtop)
        NSGraphicsContext.restoreGraphicsState()
        let out = NSImage(size: sz); out.addRepresentation(rep)
        imageCache[key] = out
        return out
    }

    static func eggImage(rarity: FishRarity, crack: Int) -> NSImage? {
        let stage = max(0, min(3, crack))
        let key = "egg-\(rarity.rawValue)-\(stage)"
        if let hit = imageCache[key] { return hit }
        guard let sheet = loadCGImage(relativePath: "Eggs/egg_\(rarity.rawValue).png"),
              let part = crop(sheet, index: stage, frameCount: 4) else { return nil }
        let img = NSImage(cgImage: part, size: CGSize(width: part.width, height: part.height))
        imageCache[key] = img
        return img
    }

    static func decorationImage(_ decorationID: String) -> NSImage? {
        let key = "deco-img-\(decorationID)"
        if let hit = imageCache[key] { return hit }
        let biome = PlanetCatalog.decoration(decorationID)?.biomeID ?? "freshwater"
        guard let cg = loadCGImage(relativePath: "Decorations/\(biome)/deco_\(decorationID).png") else { return nil }
        let img = NSImage(cgImage: cg, size: CGSize(width: cg.width, height: cg.height))
        imageCache[key] = img
        return img
    }

    static func decorationTexture(_ decorationID: String) -> SKTexture? {
        let key = "deco-tex-\(decorationID)"
        if let hit = textureCache[key] { return hit }
        let biome = PlanetCatalog.decoration(decorationID)?.biomeID ?? "freshwater"
        guard let cg = loadCGImage(relativePath: "Decorations/\(biome)/deco_\(decorationID).png") else { return nil }
        let tex = SKTexture(cgImage: cg)
        tex.filteringMode = .nearest
        textureCache[key] = tex
        return tex
    }

    static func biomeTexture(_ biomeID: String, layer: String) -> SKTexture? {
        let key = "biome-\(biomeID)-\(layer)"
        if let hit = textureCache[key] { return hit }
        guard let cg = loadCGImage(relativePath: "Ecosystems/\(biomeID)_\(layer).png") else { return nil }
        let tex = SKTexture(cgImage: cg)
        tex.filteringMode = .nearest
        textureCache[key] = tex
        return tex
    }

    /// Hand-painted 16-bit container stage backgrounds for Lv.01 through Lv.13.
    /// At Lv.13, returns `lv13.png` by default unless `useBiomeAtMax` is enabled (switching to the 4 full-bleed biome worlds).
    static func stageTexture(for level: Int, useBiomeAtMax: Bool = false) -> SKTexture? {
        let clamped = max(1, min(13, level))
        if clamped >= 13 && useBiomeAtMax { return nil }
        let name = String(format: "lv%02d", clamped)
        let key = "stage-\(name)"
        if let hit = textureCache[key] { return hit }
        guard let cg = loadCGImage(relativePath: "Stages/\(name).png") else { return nil }
        let tex = SKTexture(cgImage: cg)
        tex.filteringMode = .nearest
        textureCache[key] = tex
        return tex
    }

    static func containerImage(_ containerID: String) -> NSImage? {
        let key = "container-\(containerID)"
        if let hit = imageCache[key] { return hit }
        guard let cg = loadCGImage(relativePath: "Containers/container_\(containerID).png") else { return nil }
        let img = NSImage(cgImage: cg, size: CGSize(width: cg.width, height: cg.height))
        imageCache[key] = img
        return img
    }
}
