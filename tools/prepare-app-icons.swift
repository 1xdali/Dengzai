import AppKit
import ImageIO
import SwiftUI

// Export all Dengzai app icons through Apple's official macOS HIG + Liquid Glass spec:
// - 824×824 continuous squircle centered in a 1024×1024 canvas (100px margin per side)
// - 22.37% continuous superellipse corner radius
// - Soft downward macOS Dock drop shadow
// - Diagonal top-left & bottom-right Liquid Glass specular rim
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let source = root.appendingPathComponent("Resources/AppIcons/source")
let output = root.appendingPathComponent("Resources/AppIcons")
let names = ["classic", "peek", "pixel", "vinyl", "face", "retro", "blueprint", "venom"]
let requested = Array(CommandLine.arguments.dropFirst())
guard requested.allSatisfy(names.contains) else {
    fatalError("Unknown icon: \(requested.filter { !names.contains($0) })")
}

func opaqueCenterlineBounds(of cg: CGImage) -> CGRect {
    let w = cg.width, h = cg.height
    var pixels = [UInt8](repeating: 0, count: w * h * 4)
    return pixels.withUnsafeMutableBytes { bytes in
        let ctx = CGContext(
            data: bytes.baseAddress, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        func opaque(_ x: Int, _ y: Int) -> Bool { bytes[(y * w + x) * 4 + 3] > 245 }
        let xs = (0..<w).filter { opaque($0, h / 2) }
        let ys = (0..<h).filter { opaque(w / 2, $0) }
        guard let x0 = xs.first, let x1 = xs.last, let y0 = ys.first, let y1 = ys.last else {
            return CGRect(x: 0, y: 0, width: w, height: h)
        }
        // Inset by 1px on each side when cropped inside transparent padding to avoid soft fringe.
        let padX = (x0 > 0 && x1 < w - 1) ? 1 : 0
        let padY = (y0 > 0 && y1 < h - 1) ? 1 : 0
        return CGRect(x: x0 + padX, y: y0 + padY, width: max(1, x1 - x0 + 1 - padX * 2), height: max(1, y1 - y0 + 1 - padY * 2))
    }
}

func fillTransparentEdges(of cg: CGImage) -> CGImage {
    let w = cg.width, h = cg.height
    let count = w * h
    var pixels = [UInt8](repeating: 0, count: count * 4)
    let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let filledOK: CGImage? = pixels.withUnsafeMutableBytes { raw in
        guard let ctx = CGContext(
            data: raw.baseAddress, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w * 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        var filled = [Bool](repeating: false, count: count)
        var queued = [Bool](repeating: false, count: count)
        var frontier: [Int] = []
        frontier.reserveCapacity(4096)

        for i in 0..<count {
            let off = i * 4
            let a = Int(raw[off + 3])
            if a >= 245 {
                if a < 255 {
                    raw[off] = UInt8(min(255, Int(raw[off]) * 255 / a))
                    raw[off + 1] = UInt8(min(255, Int(raw[off + 1]) * 255 / a))
                    raw[off + 2] = UInt8(min(255, Int(raw[off + 2]) * 255 / a))
                    raw[off + 3] = 255
                }
                filled[i] = true
            }
        }

        let dirs = [(-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, -1), (-1, 1), (1, 1)]
        for y in 0..<h {
            for x in 0..<w {
                let idx = y * w + x
                guard !filled[idx] else { continue }
                for (dx, dy) in dirs {
                    let nx = x + dx, ny = y + dy
                    if nx >= 0, nx < w, ny >= 0, ny < h, filled[ny * w + nx] {
                        frontier.append(idx)
                        queued[idx] = true
                        break
                    }
                }
            }
        }

        while !frontier.isEmpty {
            var nextFrontier: [Int] = []
            var updates: [(Int, UInt8, UInt8, UInt8)] = []
            updates.reserveCapacity(frontier.count)

            for idx in frontier {
                let x = idx % w, y = idx / w
                var sr = 0, sg = 0, sb = 0, n = 0
                for (dx, dy) in dirs {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, nx < w, ny >= 0, ny < h else { continue }
                    let nIdx = ny * w + nx
                    if filled[nIdx] {
                        let off = nIdx * 4
                        sr += Int(raw[off])
                        sg += Int(raw[off + 1])
                        sb += Int(raw[off + 2])
                        n += 1
                    } else if !queued[nIdx] {
                        queued[nIdx] = true
                        nextFrontier.append(nIdx)
                    }
                }
                if n > 0 {
                    updates.append((idx, UInt8(sr / n), UInt8(sg / n), UInt8(sb / n)))
                }
            }

            for (idx, r, g, b) in updates {
                let off = idx * 4
                raw[off] = r
                raw[off + 1] = g
                raw[off + 2] = b
                raw[off + 3] = 255
                filled[idx] = true
            }
            frontier = nextFrontier
        }

        return ctx.makeImage()
    }
    return filledOK ?? cg
}

func continuousSquirclePath(in rect: CGRect, radius: CGFloat) -> CGPath {
    // SwiftUI's RoundedRectangle(style: .continuous) produces Apple's exact superellipse curvature.
    RoundedRectangle(cornerRadius: radius, style: .continuous)
        .path(in: rect)
        .cgPath
}

func renderIcon(source cg: CGImage, crop: CGRect, size: Int, pixelated: Bool, preserveOutline: Bool) -> CGImage {
    let side = CGFloat(size)
    let scale = side / 1024.0
    // Official Apple macOS icon grid: 824×824 centered in 1024×1024 (100px margin per side).
    let margin = 100.0 * scale
    let tileSide = 824.0 * scale
    let tile = CGRect(x: margin, y: margin, width: tileSide, height: tileSide)
    let cornerRadius = tileSide * 0.2237
    let squircle = continuousSquirclePath(in: tile, radius: cornerRadius)

    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let ctx = CGContext(
            data: nil, width: size, height: size,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          ) else {
        fatalError("Could not allocate bitmap context")
    }
    ctx.interpolationQuality = pixelated ? .none : .high

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -10.0 * scale),
        blur: 22.0 * scale,
        color: CGColor(gray: 0, alpha: 0.28)
    )
    if preserveOutline {
        let bounds = CGRect(x: 0, y: 0, width: cg.width, height: cg.height)
        let artwork = cg.cropping(to: crop.insetBy(dx: -4, dy: -4).intersection(bounds)) ?? cg
        ctx.draw(artwork, in: tile)
        ctx.restoreGState()
        return ctx.makeImage()!
    }

    // 1. Soft downward macOS Dock drop shadow cast by a slightly inset squircle so black never fringes light edges.
    let shadowTile = tile.insetBy(dx: 1.5 * scale, dy: 1.5 * scale)
    let shadowSquircle = continuousSquirclePath(in: shadowTile, radius: max(1, cornerRadius - 1.5 * scale))
    ctx.addPath(shadowSquircle)
    ctx.setFillColor(CGColor(gray: 0, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // 2. Draw cropped source artwork (with any rounded-corner transparency extended seamlessly) clipped cleanly to the continuous squircle.
    let cropped = fillTransparentEdges(of: cg.cropping(to: crop) ?? cg)
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    ctx.draw(cropped, in: tile)

    // 3. macOS Liquid Glass inner edge rim: subtle full perimeter + top-left & bottom-right specular sheen.
    let rimWidth = 4.2 * scale
    let rimStrokePath = squircle.copy(strokingWithWidth: rimWidth * 2, lineCap: .round, lineJoin: .round, miterLimit: 4)

    // 3a. Subtle full-perimeter hairline so dark icons stay crisp on dark Docks.
    ctx.saveGState()
    ctx.addPath(rimStrokePath)
    ctx.clip()
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.15))
    ctx.fill(tile)

    // 3b. Top-left diagonal specular highlight (CoreGraphics y=0 is bottom, so top-left is (minX, maxY)).
    let topLeft = CGPoint(x: tile.minX + tileSide * 0.06, y: tile.maxY - tileSide * 0.06)
    if let gradTL = CGGradient(
        colorsSpace: space,
        colors: [
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.66),
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.22),
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.0)
        ] as CFArray,
        locations: [0.0, 0.48, 1.0]
    ) {
        ctx.drawRadialGradient(
            gradTL,
            startCenter: topLeft, startRadius: 0,
            endCenter: topLeft, endRadius: tileSide * 0.65,
            options: []
        )
    }

    // 3c. Bottom-right diagonal specular highlight.
    let bottomRight = CGPoint(x: tile.maxX - tileSide * 0.06, y: tile.minY + tileSide * 0.06)
    if let gradBR = CGGradient(
        colorsSpace: space,
        colors: [
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.52),
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.16),
            CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.0)
        ] as CFArray,
        locations: [0.0, 0.48, 1.0]
    ) {
        ctx.drawRadialGradient(
            gradBR,
            startCenter: bottomRight, startRadius: 0,
            endCenter: bottomRight, endRadius: tileSide * 0.60,
            options: []
        )
    }
    ctx.restoreGState()
    ctx.restoreGState()

    return ctx.makeImage()!
}

for name in requested.isEmpty ? names : requested {
    let url = source.appendingPathComponent(name + ".png")
    guard let image = NSImage(contentsOf: url),
          let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        fatalError("Missing artwork: \(name)")
    }
    let crop = opaqueCenterlineBounds(of: cg)
    for size in name == "classic" ? [512, 1024] : [512] {
        let rendered = renderIcon(source: cg, crop: crop, size: size, pixelated: name == "pixel", preserveOutline: name == "face")
        let target = size == 1024
            ? root.appendingPathComponent(".build/AppIcon-classic-1024.png")
            : output.appendingPathComponent(name + ".png")
        try NSBitmapImageRep(cgImage: rendered).representation(using: .png, properties: [:])!.write(to: target)
    }
    let finish = name == "face" ? "source outline + soft shadow" : "824/1024 continuous squircle + Liquid Glass rim"
    print("\(name): crop \(crop) → \(finish)")
}
