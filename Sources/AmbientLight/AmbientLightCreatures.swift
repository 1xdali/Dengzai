import AppKit
import CoreGraphics
import Foundation
import simd

/// GPU-ready particle sampled directly from a real 3D-lit biological creature luminance/rim map.
struct AmbientLightCreatureParticle: Sendable {
    /// (targetX, targetY, luma, rim) in normalized [-0.72, 0.72] UV space.
    var target: SIMD4<Float>
    /// (orbAngle, orbRadius, orbZ, order) — origin on the 3D DNA double-helix & stagger order (0=core, 1=outer rim).
    var origin: SIMD4<Float>
    /// (seed, sizeScale, edgeDrift, highlight)
    var style: SIMD4<Float>
}

struct AmbientLightCreatureAsset: Sendable {
    let width: Int
    let height: Int
    /// RG8 pixel buffer: R = sculpted 3D luminance (0..255), G = studio rim-light / edge gradient (0..255).
    let rgPixels: [UInt8]
    let particles: [AmbientLightCreatureParticle]
}

/// 20 Earth species rendered as dense photorealistic halftone/stipple light-dot matrices
/// and 2,600 GPU-instanced bioluminescent particles morphing to/from the DNA living orb.
enum AmbientLightCreature: String, CaseIterable, Identifiable, Sendable {
    case cat = "猫"
    case dog = "狗"
    case monkey = "猴子"
    case crocodile = "鳄鱼"
    case shark = "鲨鱼"
    case ox = "牛"
    case human = "人类"
    case whale = "鲸鱼"
    case dolphin = "海豚"
    case deer = "梅花鹿"
    case fox = "狐狸"
    case butterfly = "蝴蝶"
    case hummingbird = "蜂鸟"
    case owl = "猫头鹰"
    case jellyfish = "水母"
    case turtle = "海龟"
    case elephant = "大象"
    case crane = "仙鹤"
    case wolf = "狼"
    case horse = "奔马"

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .cat: return L("猫")
        case .dog: return L("狗")
        case .monkey: return L("猴子")
        case .crocodile: return L("鳄鱼")
        case .shark: return L("鲨鱼")
        case .ox: return L("牛")
        case .human: return L("人类")
        case .whale: return L("鲸鱼")
        case .dolphin: return L("海豚")
        case .deer: return L("梅花鹿")
        case .fox: return L("狐狸")
        case .butterfly: return L("蝴蝶")
        case .hummingbird: return L("蜂鸟")
        case .owl: return L("猫头鹰")
        case .jellyfish: return L("水母")
        case .turtle: return L("海龟")
        case .elephant: return L("大象")
        case .crane: return L("仙鹤")
        case .wolf: return L("狼")
        case .horse: return L("奔马")
        }
    }

    var resourceKey: String {
        switch self {
        case .cat: return "cat"
        case .dog: return "dog"
        case .monkey: return "monkey"
        case .crocodile: return "crocodile"
        case .shark: return "shark"
        case .ox: return "ox"
        case .human: return "human"
        case .whale: return "whale"
        case .dolphin: return "dolphin"
        case .deer: return "deer"
        case .fox: return "fox"
        case .butterfly: return "butterfly"
        case .hummingbird: return "hummingbird"
        case .owl: return "owl"
        case .jellyfish: return "jellyfish"
        case .turtle: return "turtle"
        case .elephant: return "elephant"
        case .crane: return "crane"
        case .wolf: return "wolf"
        case .horse: return "horse"
        }
    }

    static let particleCount = 2600

    func resourceURL() -> URL? {
        if let bundleURL = Bundle.main.resourceURL?
            .appendingPathComponent("AmbientLight/Creatures/\(resourceKey).png"),
           FileManager.default.fileExists(atPath: bundleURL.path) {
            return bundleURL
        }
        let cwdURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/AmbientLight/Creatures/\(resourceKey).png")
        if FileManager.default.fileExists(atPath: cwdURL.path) {
            return cwdURL
        }
        return nil
    }

    /// Loads the 256×256 creature luminance + Sobel rim map and importance-samples 2,600 real particles.
    func loadAsset(particleCount: Int = Self.particleCount) -> AmbientLightCreatureAsset? {
        guard let url = resourceURL(),
              let img = NSImage(contentsOf: url),
              let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }

        let w = 256
        let h = 256
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &rgba, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        var luma = [Float](repeating: 0, count: w * h)
        for i in 0..<(w * h) {
            luma[i] = Float(rgba[i * 4]) / 255.0
        }

        // Compute studio rim-light gradient (Sobel magnitude) into G channel and build importance-sampling CDF.
        var rgPixels = [UInt8](repeating: 0, count: w * h * 2)
        var cdf = [Float](repeating: 0, count: w * h)
        var sumWeight: Float = 0

        for y in 0..<h {
            let ym = max(0, y - 1)
            let yp = min(h - 1, y + 1)
            for x in 0..<w {
                let xm = max(0, x - 1)
                let xp = min(w - 1, x + 1)
                let idx = y * w + x
                let l = luma[idx]
                let gx = luma[y * w + xp] - luma[y * w + xm]
                let gy = luma[yp * w + x] - luma[ym * w + x]
                let rim = min(1.0, hypot(gx, gy) * 3.2)

                rgPixels[idx * 2] = UInt8(min(255, max(0, Int(l * 255.0))))
                rgPixels[idx * 2 + 1] = UInt8(min(255, max(0, Int(rim * 255.0))))

                // Importance weight: densely sample bright 3D highlights & crisp rim contours, sparsely sample midtones
                let weight: Float = l > 0.04 ? (pow(l, 1.15) * 0.85 + rim * 1.10) : 0.0
                sumWeight += weight
                cdf[idx] = sumWeight
            }
        }

        guard sumWeight > 0.001 else { return nil }

        // Deterministic PRNG seeded by creature name so every species has a repeatable, jitter-free point cloud
        var rngState: UInt64 = 0x9E3779B97F4A7C15
        for b in resourceKey.utf8 {
            rngState ^= UInt64(b) &* 0xBF58476D1CE4E5B9
            rngState = (rngState << 13) | (rngState >> 51)
        }
        func nextFloat() -> Float {
            rngState ^= rngState >> 12
            rngState ^= rngState << 25
            rngState ^= rngState >> 27
            let val = (rngState &* 0x2545F4914F6CDD1D) >> 40
            return Float(val) / Float(1 << 24)
        }

        var particles = [AmbientLightCreatureParticle]()
        particles.reserveCapacity(particleCount)

        for i in 0..<particleCount {
            // Stratified + jittered CDF sampling for super even, clump-free stipple distribution
            let u = (Float(i) + nextFloat()) / Float(particleCount)
            let targetW = u * sumWeight
            var lo = 0
            var hi = w * h - 1
            while lo < hi {
                let mid = (lo + hi) >> 1
                if cdf[mid] < targetW {
                    lo = mid + 1
                } else {
                    hi = mid
                }
            }

            let px = lo % w
            let py = lo / w
            // Sub-pixel jitter for organic stipple texture; Metal +Y is upward while CGImage y=0 is top
            let nx = ((Float(px) + nextFloat()) / Float(w) * 2.0 - 1.0) * 0.78
            let ny = (1.0 - (Float(py) + nextFloat()) / Float(h) * 2.0) * 0.78
            let l = Float(rgPixels[lo * 2]) / 255.0
            let rim = Float(rgPixels[lo * 2 + 1]) / 255.0

            // Order: radial distance from center so forward morph builds heart->rim and reverse dissolves rim->heart first!
            let radial = min(1.0, hypot(nx, ny) / 0.78)
            let order = min(1.0, max(0.0, radial * 0.78 + nextFloat() * 0.22))

            // Origin on the 3D DNA double-helix shell
            let strandPick: Float = (i % 2 == 0) ? 0.0 : Float.pi
            let orbZ = (nextFloat() * 2.0 - 1.0) * 0.52
            let orbAngle = orbZ * 3.6 + strandPick + (nextFloat() - 0.5) * 0.45
            let orbRadius: Float = (0.20 + 0.16 * nextFloat()) * exp(-orbZ * orbZ * 0.9)

            // ~18% of outer-rim particles act as delicate atmospheric edge-dispersion stipple motes (like ref images 1 & 2)
            let isEdgeSpray = (rim > 0.26 || radial > 0.52) && nextFloat() < 0.24
            let edgeDrift: Float = isEdgeSpray ? (0.45 + nextFloat() * 0.55) : (nextFloat() * 0.12)
            let sizeScale: Float = isEdgeSpray ? (0.55 + nextFloat() * 0.45) : (0.72 + l * 0.78)
            let highlight: Float = min(1.0, pow(l, 1.35) * 0.72 + rim * 0.55)

            particles.append(AmbientLightCreatureParticle(
                target: SIMD4<Float>(nx, ny, l, rim),
                origin: SIMD4<Float>(orbAngle, orbRadius, orbZ, order),
                style: SIMD4<Float>(nextFloat(), sizeScale, edgeDrift, highlight)
            ))
        }

        return AmbientLightCreatureAsset(width: w, height: h, rgPixels: rgPixels, particles: particles)
    }
}
