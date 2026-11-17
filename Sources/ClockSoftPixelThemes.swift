import SwiftUI
import AppKit

// Silicone and pixel instruments follow the creation-mode presets of the same
// names. Every layer here is decoration: no layout, hit testing or timers.

// MARK: Silicone

struct ClockSiliconeCabinet: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius, style: .continuous)
        let style = ClockInstrumentStyle.silicone
        shape.fill(LinearGradient(colors: style.colors(style.shell), startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                // Moulded edge: lit along the top-left, rolling into shade below.
                shape.inset(by: 0.5).strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .clear, Color(hex: 0x443A33).opacity(0.10)],
                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
            }
            .overlay {
                RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius - 3, style: .continuous)
                    .inset(by: 3).strokeBorder(.white.opacity(0.28), lineWidth: 0.6)
            }
            .allowsHitTesting(false)
    }
}

/// A screen pressed into soft rubber: a thick rounded lip that is shaded on top
/// and catches light along the bottom, without a hard printed border.
struct ClockSiliconeScreen: ViewModifier {
    var radius: CGFloat
    var showsBorder: Bool
    func body(content: Content) -> some View {
        let inner = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let lip = RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
        content
            .clipShape(inner)
            .overlay {
                inner.stroke(Color(hex: 0x5C4436).opacity(0.32), lineWidth: 3)
                    .blur(radius: 2.2).offset(y: 1.6)
                    .mask(inner).allowsHitTesting(false)
            }
            .padding(2)
            .background {
                lip.fill(LinearGradient(colors: [Color(hex: 0xD3C5B4), Color(hex: 0xF7F0E6)], startPoint: .top, endPoint: .bottom))
                    .overlay(lip.strokeBorder(Color(hex: 0x443A33).opacity(0.08), lineWidth: 0.6))
                    .opacity(showsBorder ? 1 : 0)
            }
    }
}

/// A squishy moulded cap: a shallow side wall under a soft dome that sinks when pressed.
struct ClockSiliconeKey<S: InsettableShape>: View {
    let shape: S
    var pressed: Bool
    var primary = false
    var body: some View {
        let style = ClockInstrumentStyle.silicone
        let face = style.colors(primary ? style.primaryKeyFace : style.keyFace)
        ZStack {
            shape.fill(Color(hex: primary ? 0xB9735C : style.keySide))
                .offset(y: pressed ? 0.4 : 1.6)
                .shadow(color: Color(hex: 0x443A33).opacity(pressed ? 0.06 : 0.18), radius: pressed ? 0.6 : 1.6, y: pressed ? 0.3 : 1.6)
            shape.fill(LinearGradient(colors: face, startPoint: .top, endPoint: .bottom))
                .overlay(shape.fill(LinearGradient(colors: [.white.opacity(pressed ? 0.12 : 0.45), .clear], startPoint: .top, endPoint: .center)))
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.65), Color(hex: 0x443A33).opacity(0.12)],
                    startPoint: .top, endPoint: .bottom), lineWidth: 0.6))
                .offset(y: pressed ? 1.1 : 0)
        }
        .allowsHitTesting(false)
    }
}

// MARK: Pixel

private enum PixelInk {
    static let deep = Color(hex: 0x0C1128)
    static let rim = Color(hex: 0x3A4670)
    static let light = Color(hex: 0x56628F)
    static let lamp = Color(hex: 0xFFD565)
}

struct ClockPixelCabinet: View {
    var body: some View {
        let style = ClockInstrumentStyle.pixel
        ZStack {
            PixelOutline().fill(LinearGradient(colors: style.colors(style.shell), startPoint: .top, endPoint: .bottom))
            PixelOutline().inset(by: 1.5).stroke(PixelInk.rim.opacity(0.6), lineWidth: 1)
            // Two stars where the metal case keeps its screws.
            VStack {
                HStack { star; Spacer(); star }
                Spacer()
            }.padding(5)
        }
        .allowsHitTesting(false)
    }
    private var star: some View {
        Canvas { context, _ in
            for (x, y) in [(1, 0), (0, 1), (1, 1), (2, 1), (1, 2)] {
                context.fill(Path(CGRect(x: CGFloat(x), y: CGFloat(y), width: 1, height: 1)), with: .color(PixelInk.lamp.opacity(0.55)))
            }
        }.frame(width: 3, height: 3)
    }
}

/// A square-stepped bezel: lit rim, black wall, then the glass.
struct ClockPixelScreen: ViewModifier {
    var showsBorder: Bool
    func body(content: Content) -> some View {
        content
            .clipShape(PixelOutline())
            .overlay(PixelOutline().stroke(PixelInk.deep, lineWidth: 1).allowsHitTesting(false))
            .padding(2)
            .background {
                ZStack {
                    PixelOutline().fill(PixelInk.light)
                    PixelOutline().fill(PixelInk.deep).padding(.top, 1).padding(.leading, 1)
                }.opacity(showsBorder ? 1 : 0)
            }
    }
}

/// Flat colour blocks: a dark base step under the face; pressing drops the
/// face onto it instead of moving the surrounding case.
struct ClockPixelKey: View {
    var pressed: Bool
    var primary = false
    var body: some View {
        let face = primary ? PixelInk.lamp : PixelInk.rim
        ZStack(alignment: .top) {
            PixelOutline().fill(PixelInk.deep).offset(y: 1.5)
            PixelOutline().fill(face)
                .overlay(alignment: .top) {
                    Rectangle().fill(.white.opacity(primary ? 0.45 : 0.18)).frame(height: 1).padding(.horizontal, 3).padding(.top, 1)
                }
                .offset(y: pressed ? 1.5 : 0)
        }
        .allowsHitTesting(false)
    }
}

// MARK: Sound switch artwork

enum ClockSoftPixelSwitch {
    static func drawSiliconeBar(_ slot: NSRect, muted: Bool, marker: UInt) {
        let groove = NSBezierPath(roundedRect: slot, xRadius: slot.height / 2, yRadius: slot.height / 2)
        NSGradient(starting: ThemePalette.rgb(0xCDBFAE), ending: ThemePalette.rgb(0xE6DACB))?.draw(in: groove, angle: -90)
        NSGraphicsContext.saveGraphicsState()
        groove.addClip()
        let shade = NSBezierPath(roundedRect: slot.offsetBy(dx: 0, dy: 1.4), xRadius: slot.height / 2, yRadius: slot.height / 2)
        ThemePalette.rgb(0x5C4436).withAlphaComponent(0.25).setStroke()
        shade.lineWidth = 1.6; shade.stroke()
        NSGraphicsContext.restoreGraphicsState()
        if muted {
            ThemePalette.rgb(marker).setFill()
            NSBezierPath(ovalIn: NSRect(x: slot.maxX - 5.5, y: slot.midY - 1.5, width: 3, height: 3)).fill()
        }
    }
    static func drawSiliconeKnob(_ face: NSRect, on: Bool) {
        let dome = NSBezierPath(ovalIn: face.insetBy(dx: 0.3, dy: 0.3))
        NSGraphicsContext.saveGraphicsState()
        let drop = NSShadow()
        drop.shadowColor = ThemePalette.rgb(0x443A33).withAlphaComponent(0.3)
        drop.shadowBlurRadius = 1.4; drop.shadowOffset = NSSize(width: 0, height: -0.8)
        drop.set()
        NSGradient(starting: ThemePalette.rgb(on ? 0xFFF8EF : 0xF5EDE1), ending: ThemePalette.rgb(on ? 0xE7DCCF : 0xDAD0C1))?.draw(in: dome, angle: -90)
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.withAlphaComponent(0.7).setStroke()
        let gloss = NSBezierPath(ovalIn: face.insetBy(dx: 2, dy: 2).offsetBy(dx: 0, dy: 0.6))
        gloss.lineWidth = 0.5; gloss.stroke()
    }
    /// Whole-point rectangles only, so the switch lands on the same pixel grid as the glyphs.
    static func drawPixelBar(_ slot: NSRect, muted: Bool, marker: UInt) {
        let well = NSRect(x: slot.minX.rounded(), y: (slot.minY + 1).rounded(), width: slot.width.rounded(), height: (slot.height - 2).rounded())
        ThemePalette.rgb(0x56628F).setFill(); NSBezierPath(rect: well.insetBy(dx: -1, dy: -1)).fill()
        ThemePalette.rgb(0x0C1128).setFill(); NSBezierPath(rect: well).fill()
        if muted {
            ThemePalette.rgb(marker).setFill()
            NSBezierPath(rect: NSRect(x: well.maxX - 4, y: well.midY - 1, width: 2, height: 2)).fill()
        }
    }
    static func drawPixelKnob(_ face: NSRect, on: Bool) {
        let block = NSRect(x: face.minX.rounded() + 1, y: face.minY.rounded() + 1, width: 6, height: 6)
        ThemePalette.rgb(on ? 0xFFD565 : 0x56628F).setFill(); NSBezierPath(rect: block).fill()
        ThemePalette.rgb(on ? 0xFFF2C9 : 0x7A86B0).setFill()
        NSBezierPath(rect: NSRect(x: block.minX + 1, y: block.maxY - 1, width: block.width - 2, height: 1)).fill()
    }
}
