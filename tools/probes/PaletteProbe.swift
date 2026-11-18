import AppKit
import SwiftUI

@main struct PaletteProbe {
    static func main() {
        func hex(_ c: Color) -> String {
            let n = NSColor(c).usingColorSpace(.sRGB)!
            return String(format: "#%02X%02X%02X", Int((n.redComponent*255).rounded()), Int((n.greenComponent*255).rounded()), Int((n.blueComponent*255).rounded()))
        }
        for theme in clockThemes {
            let p = ThemePalette.glint(theme)
            print("\(theme.id): paper \(hex(p.paper))  glow \(hex(p.paperGlow))  gradEnd \(hex(p.gradientEnd))  ink \(hex(p.ink))  accent \(hex(p.accent))  stops \(p.stops.map(hex))")
        }
        let lamp = ClockPaperMaterial.palette
        print("lamp material: paper \(hex(lamp.paper)) ink \(hex(lamp.ink))")
    }
}
