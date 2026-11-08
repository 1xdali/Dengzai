import SwiftUI
import AppKit
import CoreText

/// Native vector digits keep the electronic face crisp at every window size.
struct ClockDigits: View {
    let text: String
    let size: CGFloat
    let style: ClockFontStyle
    var alignsVisibleLeading = false
    var terminal = false

    var body: some View {
        Group {
            if alignsVisibleLeading {
                digits.offset(x: -leadingInkInset).clipped()
            } else { digits }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private var leadingInkInset: CGFloat {
        guard let first = text.first else { return 0 }
        if terminal { return 0 }
        if style == .digital {
            return SevenSegmentGlyph(character: first)
                .path(in: CGRect(x: 0, y: 0, width: size * 0.5, height: size * 0.9)).boundingRect.minX
        }
        let base = NSFont.systemFont(ofSize: size, weight: .bold)
        let descriptor = (base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor)
            .addingAttributes([.featureSettings: [
                [NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                 NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector]
            ]])
        let font = NSFont(descriptor: descriptor, size: size) ?? base
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        return max(0, CTLineGetBoundsWithOptions(line, .useGlyphPathBounds).minX)
    }

    private var digits: some View {
        Group {
            if terminal {
                Text(text).font(.system(size: size, weight: .medium, design: .monospaced))
            } else if style == .digital {
                HStack(spacing: size * 0.09) {
                    ForEach(Array(text.enumerated()), id: \.offset) { _, character in
                        if character == ":" {
                            VStack(spacing: size * 0.28) {
                                dot
                                dot
                            }.frame(width: size * 0.14)
                        } else {
                            ZStack {
                                SevenSegmentGlyph(character: "8").fill(.foreground.opacity(0.055))
                                SevenSegmentGlyph(character: character).fill(.foreground)
                            }.frame(width: size * 0.5, height: size * 0.9)
                        }
                    }
                }
            } else {
                Text(text).font(.system(size: size, weight: .bold, design: .rounded)).monospacedDigit()
            }
        }
        .frame(height: size * 1.2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
    private var dot: some View {
        RoundedRectangle(cornerRadius: size * 0.015).frame(width: size * 0.075, height: size * 0.075)
    }
}

struct SevenSegmentGlyph: Shape {
    let character: Character
    func path(in rect: CGRect) -> Path {
        let mask = SevenSegmentEncoding.mask(for: character)
        var path = Path()
        func polygon(_ points: [(CGFloat, CGFloat)]) {
            path.addLines(points.map { CGPoint(x: rect.minX + $0.0 / 100 * rect.width, y: rect.minY + $0.1 / 180 * rect.height) })
            path.closeSubpath()
        }
        func horizontal(_ y: CGFloat) {
            polygon([(12,y),(88,y),(98,y+8),(88,y+16),(12,y+16),(2,y+8)])
        }
        func vertical(_ x: CGFloat, _ y: CGFloat) {
            polygon([(x+8,y),(x+16,y+8),(x+16,y+54),(x+8,y+62),(x,y+54),(x,y+8)])
        }
        if mask & 1 != 0 { horizontal(0) }
        if mask & 2 != 0 { vertical(84,18) }
        if mask & 4 != 0 { vertical(84,100) }
        if mask & 8 != 0 { horizontal(164) }
        if mask & 16 != 0 { vertical(0,100) }
        if mask & 32 != 0 { vertical(0,18) }
        if mask & 64 != 0 { horizontal(82) }
        return path
    }
}
