import AppKit
import SwiftUI

/// Physical layout of the book. Everything is drawn as if seen from slightly above the reader:
/// anything lower in the stack appears shifted down and outward, so page edges, board edges and
/// the spine tail show exactly where a real book exposes them.
enum BookGeometry {
    static let scene = CGSize(width: 500, height: 304)
    static let leaf = CGSize(width: 204, height: 268)
    static let pageTop: CGFloat = 11
    /// Visual thickness of the full text block, in depth units.
    static let block: CGFloat = 12
    static let depthX: CGFloat = 0.32
    static let depthY: CGFloat = 0.8
    static let square: CGFloat = 3
    static var half: CGSize { CGSize(width: scene.width / 2, height: scene.height) }
    static var board: CGSize { CGSize(width: leaf.width + square + 1, height: leaf.height + square * 2) }
    /// Centre of the right-hand page relative to the scene centre (SwiftUI offset, y down).
    static var answerOffset: CGSize { CGSize(width: leaf.width / 2, height: pageTop + leaf.height / 2 - scene.height / 2) }

    static func thickness(before page: Int) -> CGFloat {
        let fraction = CGFloat(min(max(page, 1), AnswerBookPluginReply.pageCount)) / CGFloat(AnswerBookPluginReply.pageCount)
        return min(max(block * fraction, 0.45), block - 0.45)
    }
}

enum BookPrint {
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Renders with a top-left origin, matching how CALayer shows CGImage contents.
    static func render(_ size: CGSize, _ draw: (CGContext) -> Void) -> CGImage? {
        let scale: CGFloat = 2
        guard let context = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: 0, y: size.height * scale)
        context.scaleBy(x: scale, y: -scale)
        draw(context)
        return context.makeImage()
    }

    static func upright(_ image: CGImage?, in rect: CGRect, _ context: CGContext) {
        guard let image else { return }
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }

    static func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }

    @MainActor static func swiftUI<Content: View>(_ content: Content, size: CGSize) -> CGImage? {
        let renderer = ImageRenderer(content: content.frame(width: size.width, height: size.height))
        renderer.scale = 2
        return renderer.cgImage
    }

    @MainActor static let grain = swiftUI(BookGrain(leather: false), size: BookGeometry.leaf)

    /// Outline of a page lying in an open book: near the gutter the paper curves down into the
    /// spine, so both the head and the tail dip a little.
    static func pagePath(_ rect: CGRect, curved: Bool) -> CGPath {
        let path = CGMutablePath()
        guard curved else { path.addRect(rect); return path }
        let dip: CGFloat = 2.4, reach: CGFloat = 34
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + dip))
        path.addQuadCurve(to: CGPoint(x: rect.minX + reach, y: rect.minY), control: CGPoint(x: rect.minX + 9, y: rect.minY + 0.2))
        path.addLine(to: CGPoint(x: rect.maxX - 1.5, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + 1.5), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 1.5))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - 1.5, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + reach, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY + dip), control: CGPoint(x: rect.minX + 9, y: rect.maxY + 0.3))
        path.closeSubpath()
        return path
    }

    /// Paper surface with the gutter shadow on the spine side (left edge of `rect`).
    @MainActor static func paper(_ path: CGPath, rect: CGRect, _ context: CGContext, gutter: CGFloat = 1) {
        context.saveGState()
        context.addPath(path); context.clip()
        let stops: [(CGFloat, CGColor)] = [
            (0, color(0.50, 0.38, 0.24)), (0.025, color(0.72, 0.60, 0.43)), (0.075, color(0.87, 0.78, 0.62)),
            (0.17, color(0.945, 0.885, 0.76)), (0.62, color(0.96, 0.905, 0.79)), (0.94, color(0.945, 0.885, 0.765)), (1, color(0.89, 0.81, 0.66))
        ]
        let gradient = CGGradient(colorsSpace: space, colors: stops.map(\.1) as CFArray, locations: stops.map { $0.0 / max(gutter, 0.01) }.map { min($0, 1) })!
        context.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: 0), end: CGPoint(x: rect.maxX, y: 0), options: [.drawsAfterEndLocation])
        let vignette = CGGradient(colorsSpace: space, colors: [color(0.35, 0.22, 0.1, 0.10), color(0.35, 0.22, 0.1, 0), color(0.35, 0.22, 0.1, 0), color(0.35, 0.22, 0.1, 0.12)] as CFArray,
                                  locations: [0, 0.06, 0.9, 1])!
        context.drawLinearGradient(vignette, start: CGPoint(x: 0, y: rect.minY), end: CGPoint(x: 0, y: rect.maxY), options: [])
        if let grain { context.draw(grain, in: rect) }
        context.restoreGState()
    }

    /// The arc where the leaves meet the rounded spine on a closed book, from under the cover
    /// down to the lower board.
    static func spineArc(board: CGRect, lowest: CGFloat) -> (top: CGPoint, control: CGPoint, bottom: CGPoint) {
        let bottom = board.maxY + lowest * BookGeometry.depthY
        return (CGPoint(x: 9, y: board.maxY - 3), CGPoint(x: 19, y: board.maxY + (bottom - board.maxY) * 0.45), CGPoint(x: 10, y: bottom + 0.6))
    }

    static func leather(_ rect: CGRect, depth: CGFloat, _ context: CGContext) {
        let path = CGPath(roundedRect: rect, cornerWidth: 3, cornerHeight: 3, transform: nil)
        context.addPath(path)
        context.setFillColor(color(0.20 - depth * 0.05, 0.075 - depth * 0.02, 0.058 - depth * 0.015))
        context.fillPath()
        context.addPath(path)
        context.setStrokeColor(color(0.06, 0.02, 0.015, 0.7)); context.setLineWidth(0.5)
        context.strokePath()
    }

    /// One half of the book with the spine on the left edge of the canvas. `pages` is the visual
    /// thickness of the paper on this side; `closed` draws the spine tail visible under a closed cover.
    @MainActor static func half(pages: CGFloat, closed: Bool, mirrored: Bool, folio: Int?) -> CGImage? {
        let size = BookGeometry.half, leaf = BookGeometry.leaf, sq = BookGeometry.square
        let top = CGRect(x: 0, y: BookGeometry.pageTop, width: leaf.width, height: leaf.height)
        func shift(_ depth: CGFloat) -> CGAffineTransform { .init(translationX: depth * BookGeometry.depthX, y: depth * BookGeometry.depthY) }
        let board = CGRect(x: 0, y: top.minY - sq, width: leaf.width + sq + 1, height: leaf.height + sq * 2)
        return render(size) { context in
            context.saveGState()
            if mirrored { context.translateBy(x: size.width, y: 0); context.scaleBy(x: -1, y: 1) }
            let lowest = pages + (closed ? 1.9 : 1.1)
            // Board under the text block: its edge reads as a dark rim along the tail and fore-edge.
            leather(board.applying(shift(lowest + 1.2)), depth: 1, context)
            leather(board.applying(shift(lowest)), depth: 0.4, context)
            // Text block: one fine line per bundle of leaves, stepping down and out. On a closed
            // book the leaves curve into the rounded spine instead of ending in a square step.
            context.saveGState()
            if closed {
                let tuck = CGMutablePath()
                let spine = Self.spineArc(board: board, lowest: lowest)
                tuck.move(to: CGPoint(x: spine.top.x + 0.4, y: -20))
                tuck.addLine(to: CGPoint(x: spine.top.x + 0.4, y: spine.top.y))
                tuck.addQuadCurve(to: CGPoint(x: spine.bottom.x + 0.4, y: spine.bottom.y), control: CGPoint(x: spine.control.x + 0.4, y: spine.control.y))
                tuck.addLine(to: CGPoint(x: size.width, y: spine.bottom.y))
                tuck.addLine(to: CGPoint(x: size.width, y: -20))
                tuck.closeSubpath()
                context.addPath(tuck); context.clip()
            }
            let lines = max(2, Int((pages * 3.2).rounded()))
            let first: CGFloat = closed ? 1.1 : 0
            for line in stride(from: lines, through: 1, by: -1) {
                let depth = first + pages * CGFloat(line) / CGFloat(lines)
                let path = pagePath(top.applying(shift(depth)), curved: !closed)
                let tone = 0.86 + 0.05 * CGFloat(sin(Double(line) * 1.7))
                context.addPath(path)
                context.setFillColor(color(tone, tone * 0.905, tone * 0.74))
                context.fillPath()
                context.addPath(path)
                context.setStrokeColor(color(0.42, 0.30, 0.17, line.isMultiple(of: 4) ? 0.42 : 0.2)); context.setLineWidth(closed ? 0.35 : 0.3)
                context.strokePath()
            }
            context.restoreGState()
            if closed {
                // The cover overhangs the leaves and shades the top of the page band; the spine
                // cap shades where the leaves turn into it.
                let band = CGRect(x: 0, y: board.maxY, width: leaf.width + pages * BookGeometry.depthX, height: lowest * BookGeometry.depthY)
                context.saveGState(); context.clip(to: band)
                let overhang = CGGradient(colorsSpace: space, colors: [color(0.1, 0.04, 0.02, 0.45), color(0.1, 0.04, 0.02, 0)] as CFArray, locations: [0, 1])!
                context.drawLinearGradient(overhang, start: CGPoint(x: 0, y: band.minY), end: CGPoint(x: 0, y: band.minY + 3.2), options: [])
                let tuckShade = CGGradient(colorsSpace: space, colors: [color(0.1, 0.04, 0.02, 0.4), color(0.1, 0.04, 0.02, 0)] as CFArray, locations: [0, 1])!
                context.drawLinearGradient(tuckShade, start: CGPoint(x: 14, y: 0), end: CGPoint(x: 24, y: 0), options: [])
                context.restoreGState()
                // Front board edge: a hairline of leather between the cover and the leaves.
                let edge = board.applying(shift(0.75))
                context.saveGState()
                context.clip(to: CGRect(x: 8, y: edge.maxY - 1.6, width: size.width, height: 1.6))
                leather(edge, depth: 0.2, context)
                context.restoreGState()
                // Spine tail: the leather wraps round the text block and ends in a soft rounded cap,
                // a little proud of both boards.
                // Spine tail: the rounded spine shows as a leather bulge whose edge arcs out from
                // under the cover and back in towards the lower board.
                let spine = Self.spineArc(board: board, lowest: lowest)
                let bottom = spine.bottom.y + 1.2
                let cap = CGMutablePath()
                cap.move(to: CGPoint(x: 0, y: board.minY + 4))
                cap.addLine(to: CGPoint(x: 0, y: bottom - 4))
                cap.addQuadCurve(to: CGPoint(x: 5, y: bottom), control: CGPoint(x: 0.3, y: bottom))
                cap.addLine(to: CGPoint(x: spine.bottom.x - 1.5, y: bottom))
                cap.addQuadCurve(to: spine.bottom, control: CGPoint(x: spine.bottom.x + 0.4, y: bottom - 0.2))
                cap.addQuadCurve(to: spine.top, control: spine.control)
                cap.addLine(to: CGPoint(x: spine.top.x, y: board.minY))
                cap.addLine(to: CGPoint(x: 4, y: board.minY))
                cap.closeSubpath()
                context.saveGState(); context.addPath(cap); context.clip()
                let gradient = CGGradient(colorsSpace: space, colors: [color(0.07, 0.025, 0.02), color(0.17, 0.065, 0.05), color(0.25, 0.10, 0.075),
                                                                        color(0.16, 0.06, 0.045), color(0.10, 0.035, 0.028)] as CFArray,
                                          locations: [0, 0.25, 0.5, 0.8, 1])!
                context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 15, y: 0), options: [])
                // Headband-like shading where the cap turns under.
                let under = CGGradient(colorsSpace: space, colors: [color(0, 0, 0, 0), color(0, 0, 0, 0.35)] as CFArray, locations: [0, 1])!
                context.drawLinearGradient(under, start: CGPoint(x: 0, y: bottom - 9), end: CGPoint(x: 0, y: bottom + 1), options: [])
                context.restoreGState()
                context.addPath(cap)
                context.setStrokeColor(color(0.05, 0.015, 0.01, 0.6)); context.setLineWidth(0.4); context.strokePath()
            }
            if !closed { paper(pagePath(top, curved: true), rect: top, context) }
            context.restoreGState()
            if let folio {
                let x = mirrored ? size.width - leaf.width / 2 : leaf.width / 2
                text("\(folio)", at: CGPoint(x: x, y: top.maxY - 20), font: NSFont(name: "Baskerville", size: 9) ?? .systemFont(ofSize: 9),
                     color: NSColor(srgbRed: 0.33, green: 0.24, blue: 0.16, alpha: 0.7), context)
            }
        }
    }

    /// A single loose leaf for the turning sheets. `spineOnLeft` matches the side it is seen on.
    @MainActor static func leaf(spineOnLeft: Bool, ink: CGImage? = nil) -> CGImage? {
        let size = BookGeometry.leaf
        return render(size) { context in
            context.saveGState()
            if !spineOnLeft { context.translateBy(x: size.width, y: 0); context.scaleBy(x: -1, y: 1) }
            let rect = CGRect(origin: .zero, size: size)
            paper(CGPath(rect: rect, transform: nil), rect: rect, context, gutter: 0.7)
            context.restoreGState()
            upright(ink, in: CGRect(origin: .zero, size: size), context)
        }
    }

    @MainActor static func text(_ string: String, at center: CGPoint, font: NSFont, color: NSColor, _ context: CGContext) {
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        let value = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        let measured = value.size()
        value.draw(at: CGPoint(x: center.x - measured.width / 2, y: center.y - measured.height / 2))
        NSGraphicsContext.current = previous
    }

    /// The closed cover as seen from above, laid on the half canvas with its spine at x = 0.
    @MainActor private static var coverCache: [String: CGImage] = [:]

    @MainActor static func cover(for script: BookScript, language: AppLanguage = AppLocalization.shared.current) -> CGImage? {
        let key = "\(script.rawValue)-\(language.rawValue)"
        if let cached = coverCache[key] { return cached }
        guard let image = coverFace(script, language: language) else { return nil }
        coverCache[key] = image
        return image
    }

    @MainActor private static func coverFace(_ script: BookScript, language: AppLanguage) -> CGImage? {
        let cover = swiftUI(BookCover(script: script, language: language), size: BookGeometry.board)
        return render(BookGeometry.half) { context in
            upright(cover, in: CGRect(origin: CGPoint(x: 0, y: BookGeometry.pageTop - BookGeometry.square), size: BookGeometry.board), context)
        }
    }
}

/// A leaf split into hinged vertical strips so that it bends while it turns instead of
/// swinging like a rigid card.
@MainActor final class PageSheet {
    static let strips = 18
    let root = CATransformLayer()
    private(set) var joints: [CATransformLayer] = []
    private var fronts: [CALayer] = [], backs: [CALayer] = []
    private(set) var shades: [CALayer] = []

    init() {
        let size = BookGeometry.leaf, count = Self.strips
        let width = size.width / CGFloat(count)
        var parent: CATransformLayer?
        for index in 0..<count {
            let node = index == 0 ? root : CATransformLayer()
            node.bounds = CGRect(x: 0, y: 0, width: width, height: size.height)
            node.anchorPoint = CGPoint(x: 0, y: 0.5)
            if let parent { node.position = CGPoint(x: width, y: size.height / 2); parent.addSublayer(node) }
            let front = CALayer(), back = CALayer()
            for face in [front, back] {
                face.frame = node.bounds
                face.isDoubleSided = false
                face.allowsEdgeAntialiasing = true
                face.contentsScale = 2
                let shade = CALayer()
                shade.frame = face.bounds
                shade.backgroundColor = NSColor.black.cgColor
                shade.opacity = 0
                face.addSublayer(shade)
                shades.append(shade)
                node.addSublayer(face)
            }
            let slice = CGFloat(index) / CGFloat(count)
            front.contentsRect = CGRect(x: slice, y: 0, width: 1 / CGFloat(count), height: 1)
            back.contentsRect = CGRect(x: 1 - slice - 1 / CGFloat(count), y: 0, width: 1 / CGFloat(count), height: 1)
            back.transform = CATransform3DMakeRotation(.pi, 0, 1, 0)
            fronts.append(front); backs.append(back); joints.append(node)
            parent = node
        }
    }

    func set(front: CGImage?, back: CGImage?) {
        fronts.forEach { $0.contents = front }
        backs.forEach { $0.contents = back }
    }

    func rest(onLeft: Bool) {
        root.removeAllAnimations()
        root.transform = CATransform3DMakeRotation(onLeft ? -.pi : 0, 0, 1, 0)
        for joint in joints.dropFirst() { joint.removeAllAnimations(); joint.transform = CATransform3DIdentity }
        for shade in shades { shade.removeAllAnimations(); shade.opacity = 0 }
    }

    /// Per-joint share of a total bend (sums to 1), heavier towards the fore-edge.
    nonisolated static func weights(_ strips: Int, power: Double) -> [Double] {
        let raw = (1..<strips).map { pow(Double($0) / Double(strips - 1), power) }
        let total = raw.reduce(0, +)
        return raw.map { $0 / total }
    }

    /// One leaf's pose over a turn: the hinge swings through half a turn while the paper first curls
    /// with the fore-edge leading, then trails it as the leaf falls.
    struct Motion {
        let forward: Bool
        let strips: Int

        struct Pose {
            let root: Double
            let joints: [Double]
            func shade(strip: Int) -> Double {
                let angle = root + joints[0...strip].reduce(0, +)
                return min(0.62, (1 - abs(cos(angle))) * 0.58 + abs(sin(angle * 2)) * 0.04)
            }
        }

        func at(_ progress: Double) -> Pose {
            let p = min(max(progress, 0), 1)
            let eased = p * p * p * (p * (p * 6 - 15) + 10)
            let rest = forward ? 0.0 : -Double.pi, goal = forward ? -Double.pi : 0
            let curl = Self.curve(p, [(0, 0), (0.2, 1), (0.42, 0.6), (0.68, -0.75), (0.88, -0.2), (1, 0)])
            let sign = forward ? -1.0 : 1.0
            // Total bend across the leaf, spread towards the free edge.
            let weights = PageSheet.weights(strips, power: 1.35)
            let joints = [0.0] + weights.map { 1.25 * $0 * sign * curl }
            return Pose(root: rest + (goal - rest) * eased, joints: joints)
        }

        private static func curve(_ x: Double, _ points: [(Double, Double)]) -> Double {
            for (a, b) in zip(points, points.dropFirst()) where x <= b.0 {
                let t = (x - a.0) / (b.0 - a.0)
                return a.1 + (b.1 - a.1) * (1 - cos(t * .pi)) / 2
            }
            return points.last?.1 ?? 0
        }
    }

    /// Lifts the fore-edge a little, the way a page corner rises under a fingertip.
    func peek(_ amount: CGFloat) {
        root.transform = CATransform3DMakeRotation(-0.03 * amount, 0, 1, 0)
        for (joint, weight) in zip(joints.dropFirst(), Self.weights(joints.count, power: 2.6)) {
            joint.transform = CATransform3DMakeRotation(-0.5 * weight * amount, 0, 1, 0)
        }
    }
}

@MainActor struct BookScene: NSViewRepresentable {
    let face: AnswerBookModel.Face
    let script: BookScript
    let reduceMotion: Bool
    var peek = false
    let finished: (UUID) -> Void

    func makeNSView(context: Context) -> BookSceneView { BookSceneView(script: script) }
    func updateNSView(_ view: BookSceneView, context: Context) {
        view.show(face, reduceMotion: reduceMotion, finished: finished)
        view.setPeek(peek, reduceMotion: reduceMotion)
    }
    static func dismantleNSView(_ view: BookSceneView, coordinator: ()) { view.reset() }
}

@MainActor final class BookSceneView: NSView {
    static let width = BookGeometry.scene.width
    static let height = BookGeometry.scene.height
    private static let riffle = 3
    private let script: BookScript
    private let stage = CALayer()
    private let right = CALayer()
    private let cover = CATransformLayer()
    private let coverFront = CALayer()
    private let coverBack = CALayer()
    private let printedAnswer = CALayer()
    private let shadowRight = CAGradientLayer()
    private let shadowLeft = CAGradientLayer()
    private let sheets: [PageSheet] = (0..<riffle).map { _ in PageSheet() }
    private var face: AnswerBookModel.Face?
    private var generation = UUID()
    private var page: Int?
    private var peeking = false
    private var halves: [String: CGImage] = [:]
    private var ink: CGImage? { didSet { printedAnswer.contents = ink } }

    private var spine: CGFloat { Self.width / 2 }
    private var closedShift: CGFloat { -BookGeometry.board.width / 2 }
    private var leafFrame: CGRect {
        CGRect(x: spine, y: Self.height - BookGeometry.pageTop - BookGeometry.leaf.height, width: BookGeometry.leaf.width, height: BookGeometry.leaf.height)
    }

    init(script: BookScript) {
        self.script = script
        super.init(frame: CGRect(origin: .zero, size: BookGeometry.scene))
        wantsLayer = true
        layer?.addSublayer(stage)
        stage.frame = bounds
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 1900
        stage.sublayerTransform = perspective
        // Order matters: siblings in a flat layer draw by zPosition, then by insertion.
        stage.addSublayer(cover)
        stage.addSublayer(right)
        stage.addSublayer(printedAnswer)
        stage.addSublayer(shadowRight)
        stage.addSublayer(shadowLeft)
        sheets.forEach { stage.addSublayer($0.root) }

        right.frame = CGRect(x: spine, y: 0, width: BookGeometry.half.width, height: Self.height)
        right.contentsScale = 2
        printedAnswer.frame = leafFrame
        printedAnswer.contentsScale = 2
        printedAnswer.zPosition = 0.1
        for (shadow, frame, left) in [(shadowRight, leafFrame, false), (shadowLeft, leafFrame.offsetBy(dx: -BookGeometry.leaf.width, dy: 0), true)] {
            shadow.frame = frame
            shadow.colors = [NSColor.black.withAlphaComponent(0.55).cgColor, NSColor.black.withAlphaComponent(0.12).cgColor, NSColor.clear.cgColor]
            shadow.locations = [0, 0.35, 1]
            shadow.startPoint = CGPoint(x: left ? 1 : 0, y: 0.5)
            shadow.endPoint = CGPoint(x: left ? 0 : 1, y: 0.5)
            shadow.opacity = 0
        }
        shadowRight.zPosition = 0.5
        shadowLeft.zPosition = 0.9

        cover.bounds = CGRect(origin: .zero, size: BookGeometry.half)
        cover.anchorPoint = CGPoint(x: 0, y: 0.5)
        cover.position = CGPoint(x: spine, y: Self.height / 2)
        cover.zPosition = 0.8
        for surface in [coverBack, coverFront] {
            surface.frame = cover.bounds
            surface.isDoubleSided = false
            surface.contentsScale = 2
            surface.allowsEdgeAntialiasing = true
            cover.addSublayer(surface)
        }
        coverBack.transform = CATransform3DMakeRotation(.pi, 0, 1, 0)
        coverFront.contents = BookPrint.cover(for: script)
        coverFront.shadowOpacity = 0.5
        coverFront.shadowRadius = 7
        coverFront.shadowOffset = CGSize(width: 0, height: -3)
        coverFront.shadowPath = CGPath(roundedRect: CGRect(x: 0, y: Self.height - BookGeometry.pageTop + BookGeometry.square - BookGeometry.board.height,
                                                           width: BookGeometry.board.width, height: BookGeometry.board.height), cornerWidth: 4, cornerHeight: 4, transform: nil)
        for sheet in sheets {
            sheet.root.position = CGPoint(x: spine, y: leafFrame.midY)
            sheet.set(front: BookPrint.leaf(spineOnLeft: true), back: BookPrint.leaf(spineOnLeft: false))
        }
        staticPose(open: false)
    }

    required init?(coder: NSCoder) { nil }

    private func half(_ pages: CGFloat, closed: Bool = false, left: Bool = false, folio: Int? = nil) -> CGImage? {
        let key = "\(Int((pages * 8).rounded()))-\(closed)-\(left)-\(folio ?? -1)"
        if let cached = halves[key] { return cached }
        let image = BookPrint.half(pages: pages, closed: closed, mirrored: left, folio: folio)
        if halves.count > 48 { halves.removeAll() }
        halves[key] = image
        return image
    }

    private func setThickness(left: CGFloat, folio: Int?) {
        coverBack.contents = half(left, left: true, folio: folio)
        right.contents = half(BookGeometry.block - left)
    }

    private func staticPose(open: Bool) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        stage.removeAllAnimations()
        stage.transform = CATransform3DMakeTranslation(open ? 0 : closedShift, 0, 0)
        cover.removeAllAnimations()
        cover.transform = CATransform3DMakeRotation(open ? -.pi : 0, 0, 1, 0)
        if open, let page {
            setThickness(left: BookGeometry.thickness(before: page), folio: page - 1)
        } else {
            coverBack.contents = half(0.45, left: true)
            right.contents = half(BookGeometry.block, closed: true)
        }
        printedAnswer.isHidden = true
        printedAnswer.removeAllAnimations()
        for shadow in [shadowRight, shadowLeft] { shadow.removeAllAnimations(); shadow.opacity = 0 }
        for sheet in sheets {
            sheet.rest(onLeft: false)
            sheet.root.removeAllAnimations()
            sheet.root.isHidden = true
            sheet.root.zPosition = 1
            sheet.root.opacity = 1
        }
        peeking = false
        CATransaction.commit()
    }

    func reset() {
        generation = UUID(); face = nil; page = nil
        ink = nil
        staticPose(open: false)
    }

    func setPeek(_ on: Bool, reduceMotion: Bool) {
        guard on != peeking, !reduceMotion else { return }
        switch face {
        case .closed?:
            peeking = on
            CATransaction.begin(); CATransaction.setAnimationDuration(0.32)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
            cover.transform = CATransform3DMakeRotation(on ? -0.24 : 0, 0, 1, 0)
            CATransaction.commit()
        case .revealed?:
            peeking = on
            let sheet = sheets[0]
            if on {
                CATransaction.begin(); CATransaction.setDisableActions(true)
                sheet.set(front: BookPrint.leaf(spineOnLeft: true, ink: ink), back: BookPrint.leaf(spineOnLeft: false))
                sheet.rest(onLeft: false)
                sheet.root.isHidden = false
                // The ink now travels with the lifted leaf instead of staying flat on the page.
                printedAnswer.isHidden = true
                CATransaction.commit()
            }
            CATransaction.begin(); CATransaction.setAnimationDuration(on ? 0.34 : 0.26)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
            CATransaction.setCompletionBlock { [weak self] in
                guard let self, !self.peeking, case .revealed? = self.face else { return }
                CATransaction.begin(); CATransaction.setDisableActions(true)
                sheet.root.isHidden = true
                self.printedAnswer.isHidden = false
                CATransaction.commit()
            }
            sheet.peek(on ? 1 : 0)
            shadowRight.opacity = on ? 0.18 : 0
            CATransaction.commit()
        default: break
        }
    }

    func show(_ next: AnswerBookModel.Face, reduceMotion: Bool, finished: @escaping (UUID) -> Void) {
        guard face != next else { return }
        let previous = face
        face = next
        let current = UUID(); generation = current
        switch next {
        case .closed:
            page = nil
            staticPose(open: false)
        case .revealed(let reading):
            page = reading.answer.page
            staticPose(open: true)
            CATransaction.begin(); CATransaction.setDisableActions(true)
            ink = BookPrint.swiftUI(BookPageInk(reading: reading, script: script), size: BookGeometry.leaf)
            printedAnswer.isHidden = false
            if case .turning? = previous, !reduceMotion {
                // The answer surfaces on the paper like ink soaking in, only once the leaf has settled.
                let soak = CABasicAnimation(keyPath: "opacity")
                soak.fromValue = 0; soak.toValue = 1; soak.duration = 0.9
                soak.timingFunction = CAMediaTimingFunction(name: .easeOut)
                printedAnswer.add(soak, forKey: "soak")
            }
            CATransaction.commit()
        case .turning(let token, let opening, let target):
            let from = page
            page = target.page
            if reduceMotion { return complete(token, open: true, current, finished) }
            turn(from: from, to: target.page, opening: opening, token: token, current: current, finished: finished)
        case .closing(let token):
            if reduceMotion { page = nil; return complete(token, open: false, current, finished) }
            close(token: token, current: current, finished: finished)
        }
    }

    private func complete(_ token: UUID, open: Bool, _ current: UUID, _ finished: @escaping (UUID) -> Void) {
        staticPose(open: open)
        DispatchQueue.main.async { [weak self] in if self?.generation == current { finished(token) } }
    }

    private func after(_ seconds: Double, _ current: UUID, _ work: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard self?.generation == current else { return }
            CATransaction.begin(); CATransaction.setDisableActions(true)
            work()
            CATransaction.commit()
        }
    }

    private func turn(from: Int?, to target: Int, opening: Bool, token: UUID, current: UUID, finished: @escaping (UUID) -> Void) {
        let forward = opening || (from ?? 0) < target
        let startLeft = opening ? 0.45 : BookGeometry.thickness(before: from ?? 1)
        let endLeft = BookGeometry.thickness(before: target)
        let duration = opening ? 1.62 : 1.18
        let starts: [Double] = opening ? [0.36, 0.47, 0.57] : [0, 0.15, 0.27]
        let length = opening ? 0.43 : 0.6
        let oldInk = ink

        CATransaction.begin(); CATransaction.setDisableActions(true)
        stage.removeAllAnimations()
        stage.transform = CATransform3DMakeTranslation(opening ? closedShift : 0, 0, 0)
        cover.removeAllAnimations()
        cover.transform = CATransform3DMakeRotation(opening ? 0 : -.pi, 0, 1, 0)
        if opening {
            coverBack.contents = half(startLeft, left: true)
        } else {
            setThickness(left: startLeft, folio: from.map { $0 - 1 })
        }
        printedAnswer.isHidden = forward || oldInk == nil
        peeking = false
        CATransaction.setCompletionBlock { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.generation == current else { return }
                self.staticPose(open: true)
                finished(token)
            }
        }
        if opening {
            cover.add(track("transform.rotation.y", [0, -Double.pi], [0, 0.5], duration), forKey: "hinge")
            stage.add(track("transform.translation.x", [Double(closedShift), 0], [0, 0.42], duration), forKey: "center-book")
            after(duration * 0.12, current) { [self] in right.contents = half(BookGeometry.block - startLeft) }
            shadowRight.add(track("opacity", [0, 0.32, 0], [0, 0.3, 0.5], duration), forKey: "cover-shadow")
        }
        for (index, sheet) in sheets.enumerated() {
            let start = starts[index], end = start + length
            sheet.rest(onLeft: !forward)
            sheet.root.isHidden = false
            let blankFront = BookPrint.leaf(spineOnLeft: true), blankBack = BookPrint.leaf(spineOnLeft: false)
            if index == 0, forward, let oldInk { sheet.set(front: BookPrint.leaf(spineOnLeft: true, ink: oldInk), back: blankBack) }
            else { sheet.set(front: blankFront, back: blankBack) }
            animate(sheet, index: index, forward: forward, start: start, end: end, duration: duration)
            // When each leaf settles, the paper it carried moves from one stack to the other.
            let fraction = CGFloat(index + 1) / CGFloat(sheets.count)
            let left = startLeft + (endLeft - startLeft) * fraction
            let folioPage = Int((Double(from ?? 1) + Double(target - (from ?? 1)) * Double(fraction)).rounded())
            let folio = max(2, folioPage - (folioPage % 2 == 0 ? 0 : 1))
            after(duration * end, current) { [self] in setThickness(left: left, folio: index == sheets.count - 1 ? target - 1 : folio) }
            if !forward && index == 0 { after(duration * end, current) { [self] in printedAnswer.isHidden = true } }
        }
        let landing = forward ? shadowLeft : shadowRight, leaving = forward ? shadowRight : shadowLeft
        leaving.add(track("opacity", [0, 0.42, 0.1, 0], [starts[0], starts[0] + length * 0.32, starts[2] + length * 0.5, 1], duration), forKey: "lift")
        landing.add(track("opacity", [0, 0.36, 0], [starts[0] + length * 0.6, starts[2] + length * 0.85, 1], duration), forKey: "land")
        CATransaction.commit()
    }

    private func animate(_ sheet: PageSheet, index: Int, forward: Bool, start: Double, end: Double, duration: Double) {
        // Upper sheets sit on top while on their own side, lower ones once they have landed.
        let middle = start + (end - start) * 0.5
        let before = 1 + 0.01 * Double(forward ? sheets.count - index : index)
        let after = 1.05 + 0.01 * Double(forward ? index : sheets.count - index)
        sheet.root.add(track("zPosition", [before, before, after, after], [0, middle, middle + 0.0005, 1], duration), forKey: "order")
        sheet.root.add(track("opacity", [0, 0, 1, 1], [0, max(0, start - 0.001), start, 1], duration), forKey: "appear")
        let pose = PageSheet.Motion(forward: forward, strips: sheet.joints.count)
        let samples = 40
        let times = (0...samples).map { start + (end - start) * Double($0) / Double(samples) }
        let poses = (0...samples).map { pose.at(Double($0) / Double(samples)) }
        func linear(_ path: String, _ values: [Double]) -> CAKeyframeAnimation {
            track(path, values, times, duration, timing: CAMediaTimingFunction(name: .linear))
        }
        sheet.root.add(linear("transform.rotation.y", poses.map(\.root)), forKey: "turn")
        for (offset, joint) in sheet.joints.enumerated().dropFirst() {
            joint.add(linear("transform.rotation.y", poses.map { $0.joints[offset] }), forKey: "curl")
        }
        // Light falls off as each strip tilts away from the reader, which is what makes the bend legible.
        for (offset, shade) in sheet.shades.enumerated() {
            shade.add(linear("opacity", poses.map { $0.shade(strip: offset / 2) }), forKey: "shade")
        }
    }

    private func close(token: UUID, current: UUID, finished: @escaping (UUID) -> Void) {
        let duration = 0.82
        CATransaction.begin(); CATransaction.setDisableActions(true)
        staticPose(open: true)
        printedAnswer.isHidden = ink == nil
        CATransaction.setCompletionBlock { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.generation == current else { return }
                self.page = nil
                self.staticPose(open: false)
                finished(token)
            }
        }
        // The cover lifts the whole left-hand block and lays it over the right-hand pages.
        cover.add(track("transform.rotation.y", [-Double.pi, 0], [0, 0.78], duration,
                        timing: CAMediaTimingFunction(controlPoints: 0.4, 0, 0.25, 1)), forKey: "hinge")
        stage.add(track("transform.translation.x", [0, Double(closedShift)], [0.42, 1], duration), forKey: "center-book")
        shadowRight.add(track("opacity", [0, 0, 0.5, 0], [0, 0.36, 0.74, 0.8], duration), forKey: "fall")
        after(duration * 0.79, current) { [self] in right.contents = half(BookGeometry.block, closed: true) }
        CATransaction.commit()
    }

    private func track(_ path: String, _ values: [Double], _ times: [Double], _ duration: Double,
                       timing: CAMediaTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)) -> CAKeyframeAnimation {
        var values = values, times = times
        if let first = times.first, first > 0 { times.insert(0, at: 0); values.insert(values[0], at: 0) }
        if let last = times.last, last < 1 { times.append(1); values.append(values[values.count - 1]) }
        let animation = CAKeyframeAnimation(keyPath: path)
        animation.values = values; animation.keyTimes = times.map { NSNumber(value: $0) }; animation.duration = duration
        animation.fillMode = .both; animation.isRemovedOnCompletion = false
        animation.timingFunctions = Array(repeating: timing, count: values.count - 1)
        return animation
    }
}
