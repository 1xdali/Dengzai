import AppKit

enum DengzaiStatusIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            // The classic app icon in silhouette. The eyes are cutouts so the face
            // stays readable when the system changes the menu bar's tint.
            let shade = CGMutablePath()
            shade.move(to: CGPoint(x: 6.4, y: 1.8))
            shade.addQuadCurve(to: CGPoint(x: 11.6, y: 1.8), control: CGPoint(x: 9.0, y: 1.1))
            shade.addQuadCurve(to: CGPoint(x: 13.3, y: 3.3), control: CGPoint(x: 12.8, y: 2.1))
            shade.addLine(to: CGPoint(x: 16.0, y: 9.3))
            shade.addQuadCurve(to: CGPoint(x: 14.7, y: 11.2), control: CGPoint(x: 16.8, y: 11.0))
            shade.addQuadCurve(to: CGPoint(x: 3.3, y: 11.2), control: CGPoint(x: 9, y: 11.9))
            shade.addQuadCurve(to: CGPoint(x: 2.0, y: 9.3), control: CGPoint(x: 1.2, y: 11.0))
            shade.addLine(to: CGPoint(x: 4.7, y: 3.3))
            shade.addQuadCurve(to: CGPoint(x: 6.4, y: 1.8), control: CGPoint(x: 5.2, y: 2.1))
            shade.closeSubpath()
            shade.addEllipse(in: CGRect(x: 5.5, y: 7.0, width: 2, height: 2))
            shade.addEllipse(in: CGRect(x: 10.5, y: 7.0, width: 2, height: 2))

            let stand = CGMutablePath()
            stand.move(to: CGPoint(x: 7.1, y: 12.6))
            stand.addLine(to: CGPoint(x: 9.2, y: 12.6))
            stand.addQuadCurve(to: CGPoint(x: 10.1, y: 14.2), control: CGPoint(x: 9.3, y: 13.6))
            stand.addCurve(to: CGPoint(x: 13.9, y: 15.7), control1: CGPoint(x: 12.0, y: 14.3), control2: CGPoint(x: 13.9, y: 14.9))
            stand.addQuadCurve(to: CGPoint(x: 12.6, y: 16.6), control: CGPoint(x: 13.9, y: 16.6))
            stand.addLine(to: CGPoint(x: 5.4, y: 16.6))
            stand.addQuadCurve(to: CGPoint(x: 4.1, y: 15.7), control: CGPoint(x: 4.1, y: 16.6))
            stand.addQuadCurve(to: CGPoint(x: 7.8, y: 14.2), control: CGPoint(x: 4.1, y: 14.6))
            stand.addQuadCurve(to: CGPoint(x: 7.1, y: 12.6), control: CGPoint(x: 7.3, y: 13.7))
            stand.closeSubpath()

            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(NSColor.black.cgColor)
            context.addPath(shade)
            context.fillPath(using: .evenOdd)
            context.addPath(stand)
            context.fillPath()
            return true
        }
        image.isTemplate = true
        return image
    }()
}
