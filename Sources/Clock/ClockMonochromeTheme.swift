import SwiftUI
import AppKit
struct ClockMonochromeCabinet: View { let dark: Bool
    var body: some View { let shape = RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius, style: .continuous)
        let top = Color(hex: dark ? 0x161616 : 0xFFFFFF)
        let mid = Color(hex: dark ? 0x0A0A0A : 0xF8F8F8)
        let bottom = Color(hex: dark ? 0x030303 : 0xEFEFEF)
        shape.fill(LinearGradient(stops: [.init(color: top, location: 0), .init(color: mid, location: 0.45), .init(color: bottom, location: 1)], startPoint: .top, endPoint: .bottom))
            .overlay(shape.inset(by: 0.45).strokeBorder(LinearGradient(colors: [dark ? .white.opacity(0.22) : .white.opacity(0.95), dark ? .white.opacity(0.08) : .black.opacity(0.13)], startPoint: .top, endPoint: .bottom), lineWidth: 0.85))
            .overlay(shape.inset(by: 1.8).strokeBorder(dark ? Color.white.opacity(0.04) : Color.black.opacity(0.03), lineWidth: 0.5))
            .allowsHitTesting(false) } }
struct ClockMonochromeScreen { var radius: CGFloat
    var showsBorder: Bool
    var dark: Bool
    var glassEffect: some View { let glass = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack {
            glass.fill(LinearGradient(stops: [.init(color: .white.opacity(dark ? 0.08 : 0.45), location: 0), .init(color: .clear, location: 0.40)], startPoint: .topLeading, endPoint: .bottomTrailing))
            glass.stroke(dark ? Color.black.opacity(0.75) : Color.black.opacity(0.14), lineWidth: 2.2).blur(radius: 1.5).offset(y: 1.1)
        } }
    var edge: some View { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(dark ? Color.white.opacity(0.16) : Color.black.opacity(0.13), lineWidth: 0.7) }
    var bezel: some View { let well = RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
        return well.fill(LinearGradient(colors: dark ? [Color(hex: 0x030303), Color(hex: 0x1A1A1A)] : [Color(hex: 0xE2E2E2), Color(hex: 0xFFFFFF)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(well.strokeBorder(dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06), lineWidth: 0.55)).opacity(showsBorder ? 1 : 0) } }
struct ClockMonochromeKey<S: InsettableShape>: View { let shape: S
    var pressed: Bool
    var primary = false
    var dark: Bool
    var body: some View { let fill: Color = { if primary { if dark { return Color(hex: pressed ? 0xCCCCCC : 0xF2F2F2) }
                return Color(hex: pressed ? 0x333333 : 0x141414) }
            if dark { return Color(hex: pressed ? 0x262626 : 0x141414) }
            return Color(hex: pressed ? 0xECECEC : 0xFFFFFF)
        }()
        let border: Color = primary
            ? (dark ? Color.white.opacity(0.20) : Color.black.opacity(0.20))
            : (dark ? Color.white.opacity(0.22) : Color.black.opacity(0.18))
        ZStack { if !dark { shape.fill(Color.black.opacity(pressed ? 0.04 : (primary ? 0.16 : 0.08))).offset(y: pressed ? 0.3 : 1.0) }
            shape.fill(fill).overlay(shape.strokeBorder(border, lineWidth: 0.75)).offset(y: pressed ? ClockKeyTravel.monochrome : 0)
        }.allowsHitTesting(false) } }
enum ClockMonochromeSwitch { static func drawBar(_ slot: NSRect, muted: Bool, dark: Bool) { let groove = NSBezierPath(roundedRect: slot, xRadius: slot.height / 2, yRadius: slot.height / 2)
        ThemePalette.rgb(dark ? 0x161616 : 0xEBEBEB).setFill()
        groove.fill()
        (dark ? NSColor.white.withAlphaComponent(0.22) : NSColor.black.withAlphaComponent(0.16)).setStroke()
        groove.lineWidth = 0.65
        groove.stroke()
        if muted { (dark ? NSColor.white.withAlphaComponent(0.45) : NSColor.black.withAlphaComponent(0.35)).setFill()
            NSBezierPath(ovalIn: NSRect(x: slot.maxX - 5.2, y: slot.midY - 1.3, width: 2.6, height: 2.6)).fill() } }
    static func drawKnob(_ face: NSRect, on: Bool, dark: Bool) { let dot = NSBezierPath(ovalIn: face.insetBy(dx: 0.7, dy: 0.7))
        if on { ThemePalette.rgb(dark ? 0xF2F2F2 : 0x141414).setFill()
            dot.fill()
        } else { ThemePalette.rgb(dark ? 0x1A1A1A : 0xFFFFFF).setFill()
            dot.fill()
            ThemePalette.rgb(dark ? 0xE6E6E6 : 0x1A1A1A).setStroke()
            dot.lineWidth = 0.8
            dot.stroke() } } }
