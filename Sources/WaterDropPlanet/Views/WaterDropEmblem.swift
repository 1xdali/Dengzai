import SwiftUI

/// Droplet outline in a unit square, pointed tip at the top.
struct DropletShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: p(0.5, 0.02))
        path.addCurve(to: p(0.92, 0.63), control1: p(0.64, 0.22), control2: p(0.92, 0.42))
        path.addCurve(to: p(0.5, 0.98), control1: p(0.92, 0.84), control2: p(0.73, 0.98))
        path.addCurve(to: p(0.08, 0.63), control1: p(0.27, 0.98), control2: p(0.08, 0.84))
        path.addCurve(to: p(0.5, 0.02), control1: p(0.08, 0.42), control2: p(0.36, 0.22))
        path.closeSubpath()
        return path
    }
}

/// Small fish facing left, drawn inside the droplet's lower bowl.
struct DropletFishShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.addEllipse(in: CGRect(origin: p(0.27, 0.56), size: CGSize(width: rect.width * 0.36, height: rect.height * 0.21)))
        path.move(to: p(0.60, 0.665))
        path.addLine(to: p(0.76, 0.56))
        path.addLine(to: p(0.74, 0.665))
        path.addLine(to: p(0.76, 0.77))
        path.closeSubpath()
        return path
    }
}

/// Full-colour emblem used on plugin tiles and the settings sidebar: a white droplet with a fish and an orbit ring.
struct WaterDropEmblem: View {
    var size: CGFloat = 24
    var body: some View {
        ZStack {
            Ellipse().stroke(Color.white.opacity(0.55), lineWidth: max(0.8, size * 0.05))
                .frame(width: size * 1.18, height: size * 0.36)
                .rotationEffect(.degrees(-18)).offset(y: size * 0.14)
            DropletShape()
                .fill(LinearGradient(colors: [.white, Color(hex: 0xC9F2FF)], startPoint: .top, endPoint: .bottom))
                .shadow(color: Color(hex: 0x0A3A6B).opacity(0.35), radius: size * 0.04, y: size * 0.03)
            DropletFishShape().fill(Color(hex: 0x1C86CF), style: FillStyle(eoFill: false))
            Circle().fill(.white).frame(width: max(1, size * 0.055)).offset(x: -size * 0.13, y: size * 0.165)
            // Front half of the orbit passes over the droplet.
            Ellipse().trim(from: 0.0, to: 0.5).stroke(Color.white.opacity(0.85), lineWidth: max(0.8, size * 0.05))
                .frame(width: size * 1.18, height: size * 0.36)
                .rotationEffect(.degrees(-18)).offset(y: size * 0.14)
        }
        .frame(width: size * 0.78, height: size)
        .accessibilityHidden(true)
    }
}

/// Monochrome bar glyph matching Phosphor line weight: droplet outline with a filled fish.
struct WaterDropGlyph: View {
    var size: CGFloat = 15
    var body: some View {
        ZStack {
            DropletShape().stroke(style: StrokeStyle(lineWidth: max(0.95, size * 0.07), lineJoin: .round))
            DropletFishShape()
        }
        .frame(width: size * 0.74, height: size * 0.94)
        .accessibilityHidden(true)
    }
}
