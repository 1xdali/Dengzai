import SwiftUI
import AppKit

// Trading console instrument: dark anodized turret enclosure, K-line chart glass,
// bull/bear buy-sell keycaps, and alert-style sound toggle. All layers are static
// decoration: no layout changes, hit testing or extra timers.

private enum TradingInk {
    static let chassisTop = Color(hex: 0x181E27)
    static let chassisMid = Color(hex: 0x11151C)
    static let chassisBottom = Color(hex: 0x0B0E14)
    static let bezelLight = Color(hex: 0x2F3B4D)
    static let bezelDark = Color(hex: 0x05070B)
    static let bull = Color(hex: 0x26D98B)
    static let bear = Color(hex: 0xF2545B)
    static let amber = Color(hex: 0xF5B041)
    static let grid = Color(hex: 0x6E88A8)
}

struct ClockTradingCabinet: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ClockInstrumentLayout.shellRadius, style: .continuous)
        shape.fill(LinearGradient(
            stops: [
                .init(color: TradingInk.chassisTop, location: 0.0),
                .init(color: TradingInk.chassisMid, location: 0.45),
                .init(color: TradingInk.chassisBottom, location: 1.0),
            ],
            startPoint: .top, endPoint: .bottom
        ))
        .overlay(
            Image(nsImage: ClockMetalGrain.image).resizable()
                .blendMode(.softLight).opacity(0.14).clipShape(shape)
        )
        // Machined chamfer edge: cool steel catchlight at top, deep shadow below.
        .overlay(
            shape.inset(by: 0.5).strokeBorder(
                LinearGradient(colors: [TradingInk.bezelLight.opacity(0.85), TradingInk.bezelLight.opacity(0.22), TradingInk.bezelDark],
                               startPoint: .top, endPoint: .bottom),
                lineWidth: 0.9
            )
        )
        // Top turret telemetry strip: live status LED and balanced bid/ask depth bars.
        .overlay(alignment: .top) {
            HStack(spacing: 4) {
                Circle().fill(TradingInk.bull)
                    .frame(width: 3, height: 3)
                    .shadow(color: TradingInk.bull.opacity(0.85), radius: 1.5)
                HStack(spacing: 2) {
                    ForEach([7.0, 5.0, 4.0], id: \.self) { width in
                        Capsule().fill(TradingInk.bull.opacity(0.45)).frame(width: width, height: 1.2)
                    }
                }
                Rectangle().fill(TradingInk.grid.opacity(0.28)).frame(width: 1, height: 3)
                HStack(spacing: 2) {
                    ForEach([4.0, 5.0, 7.0], id: \.self) { width in
                        Capsule().fill(TradingInk.bear.opacity(0.45)).frame(width: width, height: 1.2)
                    }
                }
                Circle().fill(TradingInk.amber.opacity(0.85))
                    .frame(width: 2.5, height: 2.5)
            }
            .padding(.top, 5.5)
        }
        // Four dark gunmetal hex bolts at the corners.
        .overlay {
            VStack {
                HStack { hexBolt; Spacer(); hexBolt }
                Spacer()
                HStack { hexBolt; Spacer(); hexBolt }
            }.padding(5.5)
        }
        .allowsHitTesting(false)
    }

    private var hexBolt: some View {
        Circle()
            .fill(LinearGradient(colors: [Color(hex: 0x2C3646), Color(hex: 0x0E1219)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Circle().strokeBorder(Color.black.opacity(0.75), lineWidth: 0.5))
            .overlay(Circle().fill(Color(hex: 0x090C11)).frame(width: 2.1, height: 2.1))
            .frame(width: 5, height: 5)
    }
}

/// Recessed OLED chart display: price/time grid, translucent K-line candlesticks
/// with moving-average curve on the main readout, and mini volume bars on the left screen.
struct ClockTradingScreen {
    var radius: CGFloat
    var showsBorder: Bool

    /// Static representative candlestick sequence: (open, close, high, low) normalized 0...1 (0 = bottom).
    private static let candles: [(open: CGFloat, close: CGFloat, high: CGFloat, low: CGFloat)] = [
        (0.22, 0.34, 0.42, 0.16),
        (0.34, 0.28, 0.39, 0.22),
        (0.28, 0.44, 0.50, 0.24),
        (0.44, 0.56, 0.64, 0.40),
        (0.56, 0.48, 0.61, 0.43),
        (0.48, 0.40, 0.52, 0.34),
        (0.40, 0.55, 0.62, 0.36),
        (0.55, 0.68, 0.76, 0.51),
        (0.68, 0.61, 0.74, 0.56),
        (0.61, 0.78, 0.86, 0.58),
        (0.78, 0.72, 0.84, 0.66),
        (0.72, 0.85, 0.92, 0.68),
    ]

    var glassEffect: some View {
        let glass = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack {
            Canvas { context, size in
                let isTicker = size.height < 28
                let isMainChart = size.width > 110 && !isTicker

                if isTicker {
                    // Subtle bid/ask end markers on the market tape without obstructing quotes.
                    context.fill(Path(CGRect(x: 0, y: 2, width: 1.5, height: size.height - 4)), with: .color(TradingInk.bull.opacity(0.65)))
                    context.fill(Path(CGRect(x: size.width - 1.5, y: 2, width: 1.5, height: size.height - 4)), with: .color(TradingInk.bear.opacity(0.65)))
                    return
                }

                // Trading chart grid lines.
                var grid = Path()
                let rows = isMainChart ? 4 : 3
                for i in 1..<rows {
                    let y = (size.height * CGFloat(i) / CGFloat(rows)).rounded() + 0.5
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                let cols = isMainChart ? 6 : 3
                for i in 1..<cols {
                    let x = (size.width * CGFloat(i) / CGFloat(cols)).rounded() + 0.5
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: size.height))
                }
                context.stroke(grid, with: .color(TradingInk.grid.opacity(0.11)),
                               style: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))

                if isMainChart {
                    // Right-hand price-scale ticks.
                    var ticks = Path()
                    for i in 1..<rows {
                        let y = (size.height * CGFloat(i) / CGFloat(rows)).rounded() + 0.5
                        ticks.move(to: CGPoint(x: size.width - 3.5, y: y))
                        ticks.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.stroke(ticks, with: .color(TradingInk.grid.opacity(0.32)), lineWidth: 0.6)

                    // Translucent K-line candlesticks across the chart background.
                    let padX: CGFloat = 10
                    let topY: CGFloat = 10
                    let bottomY: CGFloat = size.height - 7
                    let chartH = max(1, bottomY - topY)
                    let count = Self.candles.count
                    let step = (size.width - padX * 2) / CGFloat(count)
                    let bodyW = max(3, (step * 0.52).rounded())

                    var maPath = Path()
                    for (index, c) in Self.candles.enumerated() {
                        let cx = (padX + (CGFloat(index) + 0.5) * step).rounded() + 0.5
                        let bull = c.close >= c.open
                        let tint = (bull ? TradingInk.bull : TradingInk.bear).opacity(0.20)
                        let wickTint = (bull ? TradingInk.bull : TradingInk.bear).opacity(0.24)
                        let yHigh = bottomY - c.high * chartH
                        let yLow = bottomY - c.low * chartH
                        let yOpen = bottomY - c.open * chartH
                        let yClose = bottomY - c.close * chartH

                        var wick = Path()
                        wick.move(to: CGPoint(x: cx, y: yHigh))
                        wick.addLine(to: CGPoint(x: cx, y: yLow))
                        context.stroke(wick, with: .color(wickTint), lineWidth: 0.9)

                        let bodyTop = min(yOpen, yClose)
                        let bodyH = max(2, abs(yClose - yOpen))
                        let bodyRect = CGRect(x: cx - bodyW / 2, y: bodyTop, width: bodyW, height: bodyH)
                        context.fill(Path(roundedRect: bodyRect, cornerRadius: 0.8), with: .color(tint))

                        // Subtle volume bar anchored at the bottom edge.
                        let volH = max(2, (c.high - c.low) * 20)
                        let volRect = CGRect(x: cx - bodyW / 2, y: size.height - volH, width: bodyW, height: volH)
                        context.fill(Path(volRect), with: .color(tint.opacity(0.55)))

                        let midY = (yOpen + yClose) / 2
                        if index == 0 { maPath.move(to: CGPoint(x: cx, y: midY)) }
                        else { maPath.addLine(to: CGPoint(x: cx, y: midY)) }
                    }
                    // Moving-average trend line in soft amber.
                    context.stroke(maPath, with: .color(TradingInk.amber.opacity(0.22)),
                                   style: StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round))
                } else {
                    // Left auxiliary monitor: subtle bottom volume histogram and corner brackets.
                    let bars: [(CGFloat, Bool)] = [(0.30, true), (0.20, false), (0.48, true), (0.36, true), (0.24, false), (0.58, true), (0.40, false), (0.52, true)]
                    let padX: CGFloat = 6
                    let step = (size.width - padX * 2) / CGFloat(bars.count)
                    for (idx, bar) in bars.enumerated() {
                        let h = bar.0 * 14
                        let rect = CGRect(x: padX + CGFloat(idx) * step + 1, y: size.height - h - 2, width: max(2, step - 2.5), height: h)
                        context.fill(Path(rect), with: .color((bar.1 ? TradingInk.bull : TradingInk.bear).opacity(0.16)))
                    }
                }
            }
            // Subtle top-left glass reflection and vignette.
            glass.fill(LinearGradient(colors: [Color.white.opacity(0.045), .clear], startPoint: .topLeading, endPoint: .center))
            glass.strokeBorder(TradingInk.bezelLight.opacity(0.28), lineWidth: 0.6)
        }
    }

    var bezel: some View {
        let well = RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
        return well.fill(LinearGradient(colors: [TradingInk.bezelDark, Color(hex: 0x1A222E)], startPoint: .top, endPoint: .bottom))
            .overlay(well.strokeBorder(TradingInk.bezelLight.opacity(0.65), lineWidth: 0.65))
            .opacity(showsBorder ? 1 : 0)
    }
}

/// Sculpted trading-turret keycaps: emerald BUY (primary) and crimson SELL (secondary)
/// seated in dark machined wells, with directional ▲ / ▼ indicators.
struct ClockTradingModeKey: View {
    let pressed: Bool
    var primary = false

    private var faceColors: [Color] {
        primary
            ? [Color(hex: 0x22B573), Color(hex: 0x117A4B)]
            : [Color(hex: 0xD94850), Color(hex: 0x94242B)]
    }
    private var wallColor: Color { Color(hex: primary ? 0x0A4B2E : 0x5E1419) }
    private var rimHighlight: Color { primary ? TradingInk.bull.opacity(0.55) : TradingInk.bear.opacity(0.50) }

    var body: some View {
        let key = RoundedRectangle(cornerRadius: 2.5, style: .continuous)
        let well = RoundedRectangle(cornerRadius: 3.2, style: .continuous)
        ZStack {
            // Recessed dark socket.
            well.fill(Color(hex: 0x05070B))
                .overlay(
                    well.strokeBorder(
                        LinearGradient(colors: [Color(hex: 0x090C12), TradingInk.bezelLight.opacity(0.75)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 0.6
                    )
                )
                .padding(-1.1)
            // Side wall under the raised keycap.
            key.fill(wallColor)
                .offset(y: 1.3)
            // Tactile sculpted cap face.
            key.fill(LinearGradient(colors: faceColors, startPoint: .top, endPoint: .bottom))
                .overlay(
                    key.fill(LinearGradient(colors: [.white.opacity(0.24), .clear], startPoint: .top, endPoint: .center))
                )
                .overlay(key.strokeBorder(rimHighlight, lineWidth: 0.5))
                .overlay {
                    // Tiny directional bull ▲ / bear ▼ emblem on the keycap.
                    TradingArrowGlyph(up: primary)
                        .fill(Color.white.opacity(pressed ? 0.65 : 0.85))
                        .frame(width: 5, height: 3.5)
                }
                .padding(.horizontal, 0.8)
                .padding(.vertical, 0.5)
                .offset(y: pressed ? ClockKeyTravel.trading : -0.7)
        }
        .allowsHitTesting(false)
    }
}

private struct TradingArrowGlyph: Shape {
    let up: Bool
    func path(in rect: CGRect) -> Path {
        var p = Path()
        if up {
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
        p.closeSubpath()
        return p
    }
}

/// Round dark-gunmetal function key for settings, accented with a subtle amber console rim.
struct ClockTradingRoundKey: View {
    let pressed: Bool
    var body: some View {
        let cap = Circle()
        ZStack {
            Circle().fill(Color(hex: 0x05070B))
                .overlay(Circle().strokeBorder(TradingInk.bezelLight.opacity(0.65), lineWidth: 0.6))
                .padding(-1.1)
            cap.fill(Color(hex: 0x0D121A)).offset(y: 1.3)
            cap.fill(LinearGradient(colors: [Color(hex: 0x2B3646), Color(hex: 0x171E28)], startPoint: .top, endPoint: .bottom))
                .overlay(cap.fill(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .top, endPoint: .center)))
                .overlay(cap.strokeBorder(TradingInk.amber.opacity(pressed ? 0.55 : 0.32), lineWidth: 0.6))
                .padding(1)
                .offset(y: pressed ? ClockKeyTravel.trading : -0.7)
        }
        .allowsHitTesting(false)
    }
}

/// Alert toggle switch: emerald live indicator when sound is on, crimson mute marker when off.
enum ClockTradingSwitch {
    static func drawBar(_ slot: NSRect, muted: Bool) {
        let groove = NSBezierPath(roundedRect: slot, xRadius: 2.5, yRadius: 2.5)
        NSGradient(starting: ThemePalette.rgb(0x05070B), ending: ThemePalette.rgb(0x18202B))?.draw(in: groove, angle: -90)
        ThemePalette.rgb(0x324054).setStroke()
        groove.lineWidth = 0.65
        groove.stroke()
        if muted {
            ThemePalette.rgb(0xF2545B).setFill()
            NSBezierPath(roundedRect: NSRect(x: slot.maxX - 4.8, y: slot.midY - 1.7, width: 2.6, height: 3.4), xRadius: 0.7, yRadius: 0.7).fill()
        } else {
            ThemePalette.rgb(0x26D98B).setFill()
            NSBezierPath(roundedRect: NSRect(x: slot.minX + 2.2, y: slot.midY - 1.7, width: 2.6, height: 3.4), xRadius: 0.7, yRadius: 0.7).fill()
        }
    }

    static func drawKnob(_ face: NSRect, on: Bool) {
        let capRect = face.insetBy(dx: 0.5, dy: 0.9).offsetBy(dx: 0, dy: -0.3)
        let cap = NSBezierPath(roundedRect: capRect, xRadius: 1.8, yRadius: 1.8)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.7)
        shadow.shadowBlurRadius = 1.0
        shadow.shadowOffset = NSSize(width: 0, height: -0.9)
        shadow.set()
        NSGradient(starting: ThemePalette.rgb(0x465468), ending: ThemePalette.rgb(0x212936))?.draw(in: cap, angle: 90)
        NSGraphicsContext.restoreGraphicsState()
        ThemePalette.rgb(0x10151D).setStroke()
        cap.lineWidth = 0.6
        cap.stroke()
        // Center indicator bar on the cap: emerald when live, crimson when muted.
        let bar = NSBezierPath(roundedRect: NSRect(x: capRect.midX - 0.7, y: capRect.minY + 1.4, width: 1.4, height: capRect.height - 2.8), xRadius: 0.5, yRadius: 0.5)
        ThemePalette.rgb(on ? 0x26D98B : 0xF2545B).setFill()
        bar.fill()
    }
}
