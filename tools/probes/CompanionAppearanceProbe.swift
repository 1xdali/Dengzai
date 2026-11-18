import AppKit
import ImageIO
import UniformTypeIdentifiers

@main struct CompanionAppearanceProbe {
    static func main() throws {
        let output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/previews")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        // Front-facing eyes must remain readable at 20pt/2x. During the orbit,
        // perspective can temporarily hide a back-facing eye, as in the reference.
        for step in 0..<248 {
            let c = CGContext(data: nil, width: 40, height: 40, bitsPerComponent: 8, bytesPerRow: 160,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
            c.setFillColor(NSColor.white.cgColor); c.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
            CompanionDrawing.draw(in: c, bounds: CGRect(x: 0, y: 0, width: 40, height: 40),
                time: Double(step) / 20, ink: .blue, eyes: .red, allowsBlink: false)
            let bytes = c.data!.assumingMemoryBound(to: UInt8.self)
            var remaining = Set((0..<1600).filter { i in bytes[i * 4] > 180 && bytes[i * 4 + 1] < 80 && bytes[i * 4 + 2] < 80 })
            var groups = 0
            var sizes: [Int] = []
            while let first = remaining.first {
                groups += 1
                remaining.remove(first)
                var stack = [first]
                var size = 0
                while let i = stack.popLast() {
                    size += 1
                    for j in [i - 41, i - 40, i - 39, i - 1, i + 1, i + 39, i + 40, i + 41] where j >= 0 && j < 1600 {
                        if abs(j % 40 - i % 40) <= 1 && remaining.remove(j) != nil { stack.append(j) }
                    }
                }
                sizes.append(size)
            }
            let face = CompanionDrawing.face(at: Double(step) / 20)
            if face.eyes.allSatisfy({ $0.depth > 0.35 }) {
                precondition(groups == 2, "Front-facing eyes lost at time \(Double(step) / 20): \(groups)")
                precondition(sizes.allSatisfy { $0 >= 4 }, "Front-facing eye became illegible at time \(Double(step) / 20): \(sizes)")
            }
        }
        let faces = (0..<248).map { CompanionDrawing.face(at: Double($0) / 20) }
        let yaw = faces.map(\.yaw), pitch = faces.map(\.pitch)
        precondition(yaw.max()! - yaw.min()! > 90, "Orbit must visibly turn the head, not pin the eyes")
        precondition(pitch.max()! - pitch.min()! > 40, "States must look in different vertical directions")
        for boundary in 1...8 {
            let t = Double(boundary) * CompanionDrawing.cycleDuration / 8
            let before = CompanionDrawing.face(at: t - 0.0001), after = CompanionDrawing.face(at: t + 0.0001)
            precondition(abs(before.yaw - after.yaw) < 0.1 && abs(before.pitch - after.pitch) < 0.1,
                         "Gaze must remain continuous across shape transitions")
        }
        var families = Set<Int>()
        for preset in ThemePresets.all {
            let color = CompanionColors(palette: preset.palette(dark: false)).body.usingColorSpace(.sRGB)!
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
            color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            let family = h < 0.04 ? 0 : h < 0.11 ? 1 : h < 0.23 ? 2 : h < 0.45 ? 3 : h < 0.67 ? 4 : h < 0.75 ? 5 : 6
            families.insert(family)
            precondition(s > 0.5, "Even black/white themes should have a colourful companion")
        }
        precondition(families == Set(0..<7), "All seven rainbow colour families must be represented")
        let names = ["white", "black", "lamp", "twilight", "rose", "aurora", "sunset", "denim"]
        var palettes = names.map { name in ThemePresets.all.first { $0.id == name }!.palette(dark: false) }
        palettes.append(ThemePresets.all.first { $0.id == "twilight" }!.palette(dark: true))
        palettes.append(ThemePresets.glint[0].palette(dark: true))
        palettes.append(ThemePresets.glint[1].palette(dark: true))
        let times = [0.0, 1.8, 3.4, 4.9, 6.5, 8.0, 9.6, 11.2]
        let sheet = CGContext(data: nil, width: 800, height: 100 * palettes.count, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (row, palette) in palettes.enumerated() {
            let colors = CompanionColors(palette: palette)
            precondition(ThemePalette.contrast(colors.body, colors.eyes) >= 4.5)
            sheet.setFillColor(palette.nsPaper.cgColor)
            sheet.fill(CGRect(x: 0, y: row * 100, width: 800, height: 100))
            for (column, time) in times.enumerated() {
                CompanionDrawing.draw(in: sheet, bounds: CGRect(x: column * 100 + 10, y: row * 100 + 10, width: 80, height: 80),
                                      time: time, ink: colors.body, eyes: colors.eyes)
            }
        }
        let png = CGImageDestinationCreateWithURL(output.appendingPathComponent("writing-bot-themes.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(png, sheet.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(png))
        let previewPalette = ThemePresets.white.palette(dark: false)
        let previewColors = CompanionColors(palette: previewPalette)
        let gif = CGImageDestinationCreateWithURL(output.appendingPathComponent("writing-bot.gif") as CFURL, UTType.gif.identifier as CFString, 248, nil)!
        CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for step in 0..<248 {
            let c = CGContext(data: nil, width: 160, height: 160, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setFillColor(previewPalette.nsPaper.cgColor); c.fill(CGRect(x: 0, y: 0, width: 160, height: 160))
            CompanionDrawing.draw(in: c, bounds: CGRect(x: 16, y: 16, width: 128, height: 128),
                                  time: Double(step) / 20, ink: previewColors.body, eyes: previewColors.eyes)
            CGImageDestinationAddImage(gif, c.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.05]] as CFDictionary)
        }
        precondition(CGImageDestinationFinalize(gif))
        print("PASS: front-facing eyes readable across 248 frames; head turns >90 degrees with continuous state transitions; eleven theme palettes checked; seven rainbow colour families represented")
    }
}
