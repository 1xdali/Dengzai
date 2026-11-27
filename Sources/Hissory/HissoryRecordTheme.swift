import AppKit
import SwiftUI

struct HissoryRecordPalette {
    let paper, ink, secondary, muted, line: Color
}

enum HissoryRecordTheme: String {
    case crt, interstellar

    var name: String { self == .crt ? "CRT" : L("星际穿越") }
    var next: Self { self == .crt ? .interstellar : .crt }
    var palette: HissoryRecordPalette { self == .crt ? Self.terminal : Self.starlight }

    private static let terminal = HissoryRecordPalette(paper: HissoryChrome.paper, ink: HissoryChrome.ink,
        secondary: HissoryChrome.secondary, muted: HissoryChrome.muted, line: HissoryChrome.line)
    private static let starlight = HissoryRecordPalette(paper: Color(hex: 0x151210), ink: Color(hex: 0xF1E6D0),
        secondary: Color(hex: 0xD7C4A6), muted: Color(hex: 0xB3A496), line: Color(hex: 0x9E7B57).opacity(0.28))
}

struct HissoryThemeToggle: View {
    @Binding var theme: HissoryRecordTheme

    var body: some View {
        Button { theme = theme.next } label: {
            Group {
                if theme == .crt { HissoryCRTMark() }
                else { HissoryHorizonMark(compact: true) }
            }.frame(width: 20, height: 20)
             .frame(width: 30, height: 28)
             .contentShape(Rectangle())
             .overlay(Rectangle().stroke(theme.palette.line, lineWidth: 0.7))
        }.buttonStyle(.plain)
         .help(LF("当前：%@ · 点击切换到%@", theme.name, theme.next.name))
         .accessibilityLabel(L("主题切换"))
         .accessibilityValue(theme.name)
         .accessibilityHint(LF("切换到%@主题", theme.next.name))
         .accessibilityIdentifier("hissory-theme-toggle")
    }
}

private struct HissoryCRTMark: View {
    var body: some View {
        Canvas { context, _ in
            let green = Color(hex: 0xA4F5AB)
            let stand = Path(roundedRect: CGRect(x: 6.3, y: 14.2, width: 6.8, height: 3.2), cornerRadius: 0.7)
            let foot = Path(roundedRect: CGRect(x: 4.3, y: 16.6, width: 10.8, height: 1.55), cornerRadius: 0.6)
            context.fill(stand, with: .color(Color(hex: 0x606654)))
            context.fill(foot, with: .color(Color(hex: 0x939681)))

            var side = Path()
            side.move(to: CGPoint(x: 13.8, y: 2.25))
            side.addQuadCurve(to: CGPoint(x: 19.1, y: 5.2), control: CGPoint(x: 18.7, y: 2.6))
            side.addLine(to: CGPoint(x: 19.1, y: 11.4))
            side.addQuadCurve(to: CGPoint(x: 15.1, y: 15.45), control: CGPoint(x: 18.8, y: 13.6))
            side.addLine(to: CGPoint(x: 13.4, y: 13.6))
            side.closeSubpath()
            context.fill(side, with: .linearGradient(
                Gradient(colors: [Color(hex: 0x858974), Color(hex: 0x444C3F)]),
                startPoint: CGPoint(x: 16, y: 3), endPoint: CGPoint(x: 18.9, y: 14)
            ))
            let bezel = Path(roundedRect: CGRect(x: 0.85, y: 2.25, width: 15.9, height: 13.25), cornerRadius: 2.2)
            context.fill(bezel, with: .linearGradient(
                Gradient(colors: [Color(hex: 0xC3C3A8), Color(hex: 0x888C76)]),
                startPoint: CGPoint(x: 7.8, y: 2.25), endPoint: CGPoint(x: 7.8, y: 15.5)
            ))
            let socket = Path(roundedRect: CGRect(x: 2.1, y: 3.55, width: 13.4, height: 9.3), cornerRadius: 2.05)
            context.fill(socket, with: .color(Color(hex: 0x303C31)))

            var glass = Path()
            glass.move(to: CGPoint(x: 3.45, y: 5.35))
            glass.addQuadCurve(to: CGPoint(x: 14.05, y: 5.35), control: CGPoint(x: 8.75, y: 3.35))
            glass.addQuadCurve(to: CGPoint(x: 14.05, y: 10.95), control: CGPoint(x: 15.3, y: 8.15))
            glass.addQuadCurve(to: CGPoint(x: 3.45, y: 10.95), control: CGPoint(x: 8.75, y: 12.8))
            glass.addQuadCurve(to: CGPoint(x: 3.45, y: 5.35), control: CGPoint(x: 2.2, y: 8.15))
            glass.closeSubpath()
            context.fill(glass, with: .radialGradient(
                Gradient(colors: [Color(hex: 0x316641), Color(hex: 0x101E18)]),
                center: CGPoint(x: 8.55, y: 7.7), startRadius: 0.25, endRadius: 6.4
            ))
            context.stroke(glass, with: .color(green.opacity(0.25)), lineWidth: 0.4)

            var prompt = Path()
            prompt.move(to: CGPoint(x: 5.6, y: 6.85))
            prompt.addLine(to: CGPoint(x: 7.05, y: 8.1))
            prompt.addLine(to: CGPoint(x: 5.6, y: 9.35))
            prompt.move(to: CGPoint(x: 8.55, y: 9.35))
            prompt.addLine(to: CGPoint(x: 11.15, y: 9.35))
            context.stroke(prompt, with: .color(green), style: StrokeStyle(lineWidth: 0.84, lineCap: .round, lineJoin: .round))

            var vents = Path()
            for column in [3.7, 4.95, 6.2] {
                vents.move(to: CGPoint(x: column, y: 13.85))
                vents.addLine(to: CGPoint(x: column + 0.62, y: 13.85))
            }
            context.stroke(vents, with: .color(Color(hex: 0x555B4D)), style: StrokeStyle(lineWidth: 0.65, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: 13.05, y: 13.2, width: 1.2, height: 1.2)), with: .color(green))
        }.accessibilityHidden(true)
    }
}

struct HissoryHorizonMark: View {
    var compact = false

    static let artwork: NSImage? = {
        if let url = Bundle.main.url(forResource: "HissoryBlackHole", withExtension: "jpg") {
            return NSImage(contentsOf: url)
        }
        if Bundle.main.bundleURL.pathExtension != "app" {
            return NSImage(contentsOfFile: "Resources/HissoryBlackHole.jpg")
        }
        return nil
    }()

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            if let artwork = Self.artwork {
                Image(nsImage: artwork).resizable().interpolation(.high).scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .mask {
                        RadialGradient(stops: [
                            .init(color: .white, location: 0),
                            .init(color: .white, location: compact ? 0.62 : 0.58),
                            .init(color: .white.opacity(0.6), location: 0.82),
                            .init(color: .clear, location: 1)
                        ], center: .center, startRadius: 0, endRadius: size.height / 2)
                        .frame(width: size.height, height: size.height)
                        .scaleEffect(x: size.width / max(1, size.height), y: 1)
                        .frame(width: size.width, height: size.height)
                    }
            } else if compact {
                Image(systemName: "circle.lefthalf.filled")
                    .frame(width: size.width, height: size.height)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct HissoryLensTrack: View {
    let axis: CGFloat
    let emphasized: Bool

    var body: some View {
        Canvas { context, size in
            let ivory = Color(hex: 0xF1DBB4)
            let amber = Color(hex: 0xCAA06D)
            let seam = Color(hex: 0x735E46)
            for side: CGFloat in [-1, 1] {
                var ray = Path()
                ray.move(to: CGPoint(x: axis, y: 0))
                ray.addCurve(to: CGPoint(x: axis + side * 14, y: 18), control1: CGPoint(x: axis, y: 5), control2: CGPoint(x: axis + side * 14, y: 7))
                ray.addCurve(to: CGPoint(x: axis, y: 39), control1: CGPoint(x: axis + side * 14, y: 30), control2: CGPoint(x: axis, y: 31))
                let light = GraphicsContext.Shading.linearGradient(
                    Gradient(stops: [
                        .init(color: seam.opacity(0.61), location: 0),
                        .init(color: amber.opacity(emphasized ? 0.9 : 0.59), location: 0.24),
                        .init(color: ivory.opacity(emphasized ? 1 : 0.76), location: side < 0 ? 0.43 : 0.25),
                        .init(color: seam.opacity(0.56), location: 1)
                    ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: 39)
                )
                if emphasized { context.stroke(ray, with: .color(amber.opacity(0.18)), lineWidth: 3) }
                context.stroke(ray, with: light, style: StrokeStyle(lineWidth: side < 0 ? 1 : 0.6, lineCap: .round))
            }
            var stem = Path()
            stem.move(to: CGPoint(x: axis, y: 39))
            stem.addLine(to: CGPoint(x: axis, y: size.height))
            context.stroke(stem, with: .color(seam.opacity(0.65)), lineWidth: 0.7)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct HissoryShelfBook: View {
    let bundle: String
    let highlighted: Bool

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let foreEdge = width * 0.87
            let drop = height * 0.11
            let coverHeight = height - drop
            let backLift = drop * 0.82
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    var paper = Path()
                    paper.move(to: CGPoint(x: foreEdge, y: drop))
                    paper.addLine(to: CGPoint(x: width, y: drop - backLift))
                    paper.addLine(to: CGPoint(x: width, y: height - backLift))
                    paper.addLine(to: CGPoint(x: foreEdge, y: height))
                    paper.closeSubpath()
                    context.fill(paper, with: .linearGradient(
                        Gradient(colors: [Color(hex: 0xEFE4CE), Color(hex: 0xAD9C82), Color(hex: 0xD5C1A6)]),
                        startPoint: CGPoint(x: foreEdge, y: 0), endPoint: CGPoint(x: width, y: 0)
                    ))
                    let bindingX = width - 0.35
                    var binding = Path()
                    binding.move(to: CGPoint(x: bindingX, y: drop - backLift))
                    binding.addLine(to: CGPoint(x: bindingX, y: height - backLift))
                    context.stroke(binding, with: .color(Color(hex: 0x6C5543)), lineWidth: 0.55)
                }
                HissoryDockAppIcon(bundle: bundle)
                    .frame(width: coverHeight, height: coverHeight)
                    .frame(width: foreEdge, height: coverHeight)
                    .clipped()
                    .background(Color(hex: 0x362A23))
                    .transformEffect(CGAffineTransform(a: 1, b: drop / max(1, foreEdge), c: 0, d: 1, tx: 0, ty: 0))
            }.shadow(color: highlighted ? Color(hex: 0xF0C18B).opacity(0.65) : .black.opacity(0.72),
                     radius: highlighted ? 1.6 : 0.7, x: 0.45, y: 0.65)
        }.allowsHitTesting(false)
    }
}

enum HissoryShelves {
    static func draw(in context: GraphicsContext, size: CGSize, points: [CGPoint], filled: Int, cellSize: CGFloat) {
        guard size.height >= 2.6 else { return }
        func shelfHeight(_ point: CGPoint) -> CGFloat { min(point.y + (cellSize + 3) / 2, size.height - 2.6) }
        for firstCell in stride(from: 0, to: points.count, by: 8) {
            let height = shelfHeight(points[firstCell])
            let rail = CGRect(x: 6, y: height, width: max(0, size.width - 12), height: 2.6)
            context.fill(Path(roundedRect: rail, cornerRadius: 1), with: .linearGradient(
                Gradient(colors: [Color(hex: 0x947152).opacity(0.63), Color(hex: 0x422E22).opacity(0.65)]),
                startPoint: CGPoint(x: 0, y: height), endPoint: CGPoint(x: 0, y: height + 3)
            ))
        }
        for point in points.dropFirst(filled) {
            let slot = CGRect(x: point.x - 3, y: shelfHeight(point) - 3, width: 6, height: 0.75)
            context.fill(Path(roundedRect: slot, cornerRadius: 0.35), with: .color(Color(hex: 0xD7C4A6).opacity(0.27)))
        }
    }

    static func drawSandDrift(in context: GraphicsContext, from: CGPoint, to: CGPoint, side: CGFloat, row: Int) {
        var particles = [Path(), Path(), Path()]
        func noise(_ index: Int, _ channel: Int) -> CGFloat {
            var bits = UInt32(index + channel * 109 + row * 257) &* 0x9e3779b9
            bits ^= bits >> 16
            bits = bits &* 0x85ebca6b
            return CGFloat((bits ^ (bits >> 13)) & 0xffff) / 65535
        }
        let grainCount = 36
        for index in 0..<grainCount {
            let fraction = (CGFloat(index) + noise(index, 0)) / CGFloat(grainCount)
            let spread = 2 + 5.5 * fraction
            let lift = 27 * fraction * (1 - fraction) + 2.5 * fraction
            let horizontal = from.x + side * lift + (noise(index, 1) - 0.5) * spread
            let vertical = from.y + (to.y - from.y) * fraction + (noise(index, 2) - 0.5) * 3.5
            let diameter = 0.48 + noise(index, 3) * 0.62
            let colorIndex = min(2, Int(noise(index, 4) * 3))
            particles[colorIndex].addEllipse(in: CGRect(x: horizontal, y: vertical, width: diameter * 1.32, height: diameter))
        }
        let shades = [Color(hex: 0xA07651).opacity(0.62), Color(hex: 0xCAA679).opacity(0.73), Color(hex: 0xE2C397).opacity(0.82)]
        for (path, shade) in zip(particles, shades) { context.fill(path, with: .color(shade)) }
    }
}
