import SwiftUI
import AppKit

// Pure white and pure black instruments: flat matte surfaces with crisp
// hairline boundaries and inverted monochrome controls.

struct ClockMonochromeCabinet: View {
    let dark: Bool
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius, style: .continuous)
        shape.fill(Color(hex: dark ? 0x000000 : 0xFFFFFF))
            .overlay(
                shape.inset(by: 0.4)
                    .strokeBorder(dark ? Color.white.opacity(0.16) : Color.black.opacity(0.11), lineWidth: 0.75)
            )
            .allowsHitTesting(false)
    }
}

struct ClockMonochromeScreen {
    var radius: CGFloat
    var showsBorder: Bool
    var dark: Bool
    var edge: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(dark ? Color.white.opacity(0.14) : Color.black.opacity(0.11), lineWidth: 0.65)
    }
    var bezel: some View {
        let well = RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
        return well.fill(Color(hex: dark ? 0x0F0F0F : 0xF2F2F2))
            .overlay(well.strokeBorder(dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05), lineWidth: 0.5))
            .opacity(showsBorder ? 1 : 0)
    }
}

struct ClockMonochromeKey<S: InsettableShape>: View {
    let shape: S
    var pressed: Bool
    var primary = false
    var dark: Bool
    var body: some View {
        let fill: Color = {
            if primary {
                if dark { return Color(hex: pressed ? 0xCCCCCC : 0xF2F2F2) }
                return Color(hex: pressed ? 0x333333 : 0x141414)
            }
            if dark { return Color(hex: pressed ? 0x262626 : 0x141414) }
            return Color(hex: pressed ? 0xECECEC : 0xFFFFFF)
        }()
        let border: Color = primary
            ? (dark ? Color.white.opacity(0.20) : Color.black.opacity(0.20))
            : (dark ? Color.white.opacity(0.22) : Color.black.opacity(0.18))
        ZStack {
            if !dark {
                shape.fill(Color.black.opacity(pressed ? 0.04 : (primary ? 0.16 : 0.08)))
                    .offset(y: pressed ? 0.3 : 1.0)
            }
            shape.fill(fill)
                .overlay(shape.strokeBorder(border, lineWidth: 0.75))
                .offset(y: pressed ? ClockKeyTravel.monochrome : 0)
        }
        .allowsHitTesting(false)
    }
}

enum ClockMonochromeSwitch {
    static func drawBar(_ slot: NSRect, muted: Bool, dark: Bool) {
        let groove = NSBezierPath(roundedRect: slot, xRadius: slot.height / 2, yRadius: slot.height / 2)
        ThemePalette.rgb(dark ? 0x161616 : 0xEBEBEB).setFill()
        groove.fill()
        (dark ? NSColor.white.withAlphaComponent(0.22) : NSColor.black.withAlphaComponent(0.16)).setStroke()
        groove.lineWidth = 0.65
        groove.stroke()
        if muted {
            (dark ? NSColor.white.withAlphaComponent(0.45) : NSColor.black.withAlphaComponent(0.35)).setFill()
            NSBezierPath(ovalIn: NSRect(x: slot.maxX - 5.2, y: slot.midY - 1.3, width: 2.6, height: 2.6)).fill()
        }
    }

    static func drawKnob(_ face: NSRect, on: Bool, dark: Bool) {
        let dot = NSBezierPath(ovalIn: face.insetBy(dx: 0.7, dy: 0.7))
        if on {
            ThemePalette.rgb(dark ? 0xF2F2F2 : 0x141414).setFill()
            dot.fill()
        } else {
            ThemePalette.rgb(dark ? 0x1A1A1A : 0xFFFFFF).setFill()
            dot.fill()
            ThemePalette.rgb(dark ? 0xE6E6E6 : 0x1A1A1A).setStroke()
            dot.lineWidth = 0.8
            dot.stroke()
        }
    }
}
