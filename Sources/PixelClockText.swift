import SwiftUI

/// 5×7 native pixel glyphs: no font download, hinting, or fractional strokes.
struct PixelClockText: View {
    let text: String
    var pixel: CGFloat = 2
    var body: some View {
        HStack(spacing: pixel) {
            ForEach(Array(text.enumerated()), id: \.offset) { _, glyph in
                PixelClockGlyph(character: glyph).fill().frame(width: CGFloat(glyph == " " ? 1 : (PixelClockGlyph.rows[glyph]?.first?.count ?? 5)) * pixel, height: 7 * pixel)
            }
        }.fixedSize().accessibilityElement(children: .ignore).accessibilityLabel(text)
    }
}
struct PixelClockGlyph: Shape {
    let character: Character
    static let rows: [Character: [String]] = [
        "0":["01110","10001","10011","10101","11001","10001","01110"],
        "1":["00100","01100","00100","00100","00100","00100","01110"],
        "2":["01110","10001","00001","00010","00100","01000","11111"],
        "3":["11110","00001","00001","01110","00001","00001","11110"],
        "4":["00010","00110","01010","10010","11111","00010","00010"],
        "5":["11111","10000","10000","11110","00001","00001","11110"],
        "6":["01110","10000","10000","11110","10001","10001","01110"],
        "7":["11111","00001","00010","00100","01000","01000","01000"],
        "8":["01110","10001","10001","01110","10001","10001","01110"],
        "9":["01110","10001","10001","01111","00001","00001","01110"],
        ".":["0","0","0","0","0","0","1"],
        ",":["00","00","00","00","01","01","10"],
        "—":["00000","00000","00000","11111","00000","00000","00000"],
        ":":["0","1","1","0","1","1","0"],
        "A":["01110","10001","10001","11111","10001","10001","10001"],
        "M":["10001","11011","10101","10101","10001","10001","10001"],
        "P":["11110","10001","10001","11110","10000","10000","10000"]
    ]
    func path(in rect: CGRect) -> Path {
        guard let rows = Self.rows[character] else { return Path() }
        let unit = min(rect.width / CGFloat(rows[0].count), rect.height / 7)
        var path = Path()
        for (y, row) in rows.enumerated() {
            for (x, value) in row.enumerated() where value == "1" {
                path.addRect(CGRect(x: rect.minX + CGFloat(x) * unit, y: rect.minY + CGFloat(y) * unit, width: unit, height: unit))
            }
        }
        return path
    }
}
enum NotchMinuteColor {
    static let colors: [UInt] = [0xA6E3E9, 0xB5E6B3, 0xF3D49B, 0xE8B1CE, 0xC8B9F2, 0x9CCCF3, 0xF1B5A4]
    static func index(at date: Date) -> Int {
        let minute = Int(floor(date.timeIntervalSince1970 / 60))
        return (minute % colors.count + colors.count) % colors.count
    }
}
