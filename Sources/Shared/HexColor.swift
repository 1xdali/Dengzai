import AppKit
import SwiftUI

extension Color {
    /// Canonical sRGB hex initializer (`0xRRGGBB`).
    init(hex: UInt, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }

    var srgbHex: UInt {
        NSColor(self).srgbHex
    }
}

extension NSColor {
    /// Canonical sRGB hex initializer (`0xRRGGBB`).
    convenience init(hex: UInt, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    var srgbHex: UInt {
        guard let color = usingColorSpace(.sRGB) else { return 0 }
        let r = UInt((color.redComponent * 255).rounded())
        let g = UInt((color.greenComponent * 255).rounded())
        let b = UInt((color.blueComponent * 255).rounded())
        return (r << 16) | (g << 8) | b
    }
}

extension CGColor {
    /// Canonical sRGB hex factory (`0xRRGGBB`).
    static func srgb(hex: UInt, alpha: CGFloat = 1) -> CGColor {
        NSColor(hex: hex, alpha: alpha).cgColor
    }
}
