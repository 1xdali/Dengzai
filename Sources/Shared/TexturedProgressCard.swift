import SwiftUI

enum TexturedProgressTexture: Sendable {
    case bands
    case grain
    case liquid
    case diamond
}

/// Shared dark textured progress card inspired by recent.design's tactile progress bars
/// (Bands / Grain / Liquid / Diamond). Zero timers, pure Canvas rendering.
struct TexturedProgressCard: View {
    let title: String
    let subtitle: String
    let valueText: String
    let unitText: String
    let ratio: CGFloat
    let texture: TexturedProgressTexture
    let baseColor: Color
    let accentColor: Color
    let highlightColor: Color
    var height: CGFloat = 56
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let clamped = max(0, min(1, ratio))
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)

        ZStack {
            ZStack {
                shape.fill(
                    LinearGradient(
                        colors: [baseColor, Color(hex: 0x0B0C0F)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )

                Canvas { ctx, size in
                    guard clamped > 0.005 else { return }
                    let fillWidth = max(10, size.width * clamped)
                    switch texture {
                    case .bands:
                        drawBands(ctx: &ctx, size: size, fillWidth: fillWidth)
                    case .grain:
                        drawGrain(ctx: &ctx, size: size, fillWidth: fillWidth)
                    case .liquid:
                        drawLiquid(ctx: &ctx, size: size, fillWidth: fillWidth)
                    case .diamond:
                        drawDiamond(ctx: &ctx, size: size, fillWidth: fillWidth)
                    }
                }
                .clipShape(shape)

                LinearGradient(
                    stops: [
                        .init(color: Color.black.opacity(0.42), location: 0),
                        .init(color: Color.black.opacity(0.18), location: 0.48),
                        .init(color: Color.black.opacity(0.04), location: 0.8),
                        .init(color: Color.black.opacity(0.28), location: 1)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .clipShape(shape)
            }
            .drawingGroup()
            .allowsHitTesting(false)

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2.5) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.95))
                        .lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.66))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(valueText)
                        .font(.system(size: 21, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.96))
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: valueText)
                    if !unitText.isEmpty {
                        Text(unitText)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.68))
                    }
                }
            }
            .padding(.horizontal, 14)
        }
        .frame(height: height)
        .overlay(shape.strokeBorder(Color.white.opacity(0.10), lineWidth: 0.6))
        .shadow(color: Color.black.opacity(0.14), radius: 3, y: 1.5)
    }

    private func drawBands(ctx: inout GraphicsContext, size: CGSize, fillWidth: CGFloat) {
        let rows = 9
        let step = size.height / CGFloat(rows)
        let barH = max(2.2, step - 2.2)
        for row in 0..<rows {
            let stagger = CGFloat(sin(Double(row) * 1.9 + 0.6)) * 12
            let w = max(8, min(size.width, fillWidth + stagger))
            let y = CGFloat(row) * step + 1.1
            let rect = CGRect(x: 0, y: y, width: w, height: barH)
            let grad = Gradient(stops: [
                .init(color: accentColor.opacity(0.28), location: 0),
                .init(color: accentColor.opacity(0.62), location: 0.72),
                .init(color: highlightColor.opacity(0.92), location: 1.0)
            ])
            ctx.fill(
                Path(roundedRect: rect, cornerRadius: barH * 0.5),
                with: .linearGradient(grad, startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: w, y: y))
            )
        }
    }

    private func drawGrain(ctx: inout GraphicsContext, size: CGSize, fillWidth: CGFloat) {
        ctx.fill(
            Path(CGRect(x: 0, y: 0, width: fillWidth, height: size.height)),
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: accentColor.opacity(0.56), location: 0),
                    .init(color: accentColor.opacity(0.42), location: 0.76),
                    .init(color: accentColor.opacity(0.0), location: 1.0)
                ]),
                startPoint: .zero,
                endPoint: CGPoint(x: fillWidth + 24, y: 0)
            )
        )
        var hash: UInt64 = 0x5EED_C1A0_DE01
        let dotCount = max(40, Int(fillWidth * 1.9))
        var low = Path()
        var mid = Path()
        var high = Path()
        for _ in 0..<dotCount {
            hash = hash &* 6364136223846793005 &+ 1442695040888963407
            let u = CGFloat((hash >> 33) & 0xFFFF) / 65535.0
            let v = CGFloat((hash >> 17) & 0xFFFF) / 65535.0
            let x = u * (fillWidth + 20)
            let edgeFade = max(0, min(1, 1.0 - (x - (fillWidth - 18)) / 36.0))
            if edgeFade <= 0.05 { continue }
            let y = v * size.height
            let dotSize: CGFloat = (hash & 1 == 0) ? 1.5 : 2.1
            let alpha = Double(edgeFade) * (0.28 + Double((hash >> 8) & 0xFF) / 255.0 * 0.48)
            let rect = CGRect(x: x, y: y, width: dotSize, height: dotSize)
            if alpha < 0.34 {
                low.addEllipse(in: rect)
            } else if alpha < 0.56 {
                mid.addEllipse(in: rect)
            } else {
                high.addEllipse(in: rect)
            }
        }
        ctx.fill(low, with: .color(highlightColor.opacity(0.24)))
        ctx.fill(mid, with: .color(highlightColor.opacity(0.45)))
        ctx.fill(high, with: .color(highlightColor.opacity(0.68)))
    }

    private func drawLiquid(ctx: inout GraphicsContext, size: CGSize, fillWidth: CGFloat) {
        var path = Path()
        path.move(to: .zero)
        let waveAmp: CGFloat = 5.5
        let steps = 28
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let y = t * size.height
            let dx = sin(t * .pi * 2.5 + 0.4) * waveAmp + cos(t * .pi * 5.0) * 1.8
            path.addLine(to: CGPoint(x: max(6, min(size.width, fillWidth + dx)), y: y))
        }
        path.addLine(to: CGPoint(x: 0, y: size.height))
        path.closeSubpath()

        ctx.fill(
            path,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: accentColor.opacity(0.45), location: 0),
                    .init(color: accentColor.opacity(0.75), location: 0.78),
                    .init(color: highlightColor.opacity(0.95), location: 1.0)
                ]),
                startPoint: .zero,
                endPoint: CGPoint(x: fillWidth + waveAmp, y: 0)
            )
        )

        var rim = Path()
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let y = t * size.height
            let dx = sin(t * .pi * 2.5 + 0.4) * waveAmp + cos(t * .pi * 5.0) * 1.8
            let pt = CGPoint(x: max(6, min(size.width, fillWidth + dx)), y: y)
            if i == 0 { rim.move(to: pt) } else { rim.addLine(to: pt) }
        }
        ctx.stroke(rim, with: .color(highlightColor.opacity(0.85)), lineWidth: 1.4)
    }

    private func drawDiamond(ctx: inout GraphicsContext, size: CGSize, fillWidth: CGFloat) {
        let cell: CGFloat = 8
        let tile: CGFloat = 4.6
        let cols = Int((fillWidth + 24) / cell)
        let rows = Int(ceil(size.height / cell))
        var hiStrong = Path()
        var hiSoft = Path()
        var acStrong = Path()
        var acSoft = Path()
        for col in 0...cols {
            let x = CGFloat(col) * cell + 2
            let fade = max(0, min(1, 1.0 - (x - (fillWidth - 16)) / 34.0))
            if fade <= 0.05 { continue }
            let isStrong = fade >= 0.55
            for row in 0..<rows {
                let y = CGFloat(row) * cell + 2
                let rect = CGRect(x: x, y: y, width: tile, height: tile)
                if (col + row) % 2 == 0 {
                    if isStrong { hiStrong.addRoundedRect(in: rect, cornerSize: CGSize(width: 1.1, height: 1.1)) }
                    else { hiSoft.addRoundedRect(in: rect, cornerSize: CGSize(width: 1.1, height: 1.1)) }
                } else {
                    if isStrong { acStrong.addRoundedRect(in: rect, cornerSize: CGSize(width: 1.1, height: 1.1)) }
                    else { acSoft.addRoundedRect(in: rect, cornerSize: CGSize(width: 1.1, height: 1.1)) }
                }
            }
        }
        ctx.fill(hiStrong, with: .color(highlightColor.opacity(0.68)))
        ctx.fill(hiSoft, with: .color(highlightColor.opacity(0.28)))
        ctx.fill(acStrong, with: .color(accentColor.opacity(0.28)))
        ctx.fill(acSoft, with: .color(accentColor.opacity(0.12)))
    }
}
