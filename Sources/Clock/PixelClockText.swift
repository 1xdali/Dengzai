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
/// Chinese reminder at an intrinsic, whole-device-pixel size so every dot is identical.
/// The 12×12 Ark glyphs share an empty top row; it is dropped so the 11 inked rows
/// centre on the same line as the neighbouring 7-row digits and icons.
struct PixelReminderText: View {
    let text:String
    var pixel:CGFloat = 1.5
    /// Snaps to half points (one Retina device pixel) for a target inked height.
    static func pixel(forInkHeight height:CGFloat)->CGFloat { max(1,(height/11*2).rounded()/2) }
    var body:some View {
        let pixel=self.pixel
        Canvas { context,_ in
            for (index,character) in text.enumerated() {
                let rect=CGRect(x:CGFloat(index)*13*pixel,y:-pixel,width:12*pixel,height:12*pixel)
                context.fill(PixelClockGlyph(character:character).path(in:rect),with:.foreground)
            }
        }.frame(width:CGFloat(max(0,text.count*13-1))*pixel,height:11*pixel).fixedSize()
            .accessibilityElement(children:.ignore).accessibilityLabel(text)
    }
}
struct PixelClockGlyph: Shape {
    let character: Character
    static let rows: [Character: [String]] = [
        // Chinese bitmap glyphs: Ark Pixel, SIL OFL 1.1 (notice: OpenSourceCredits.swift).
        "回":["000000000000","111111111110","100000000010","100000000010","100111110010","100100010010","100100010010","100100010010","100111110010","100000000010","100000000010","111111111110"],
        "到":["000000000000","111111100010","000100001010","001000001010","010001001010","111110101010","000100001010","000100001010","111111101010","000100000010","000111100010","111000001110"],
        "起":["000000000000","000100111100","011110000100","000100000100","000100000100","111110111100","000100100000","010100100010","010110100010","010100011110","101100000000","100011111110"],
        "来":["000000000000","000001000000","011111111100","000001000000","001001001000","000101010000","111111111110","000011100000","000101010000","001001001000","110001000110","000001000000"],
        "活":["000000000000","010000001100","001011110000","000000010000","100000010000","010111111110","000000010000","000000010000","010011111100","010010000100","100010000100","100011111100"],
        "动":["000000000000","000000010000","011110010000","000001111110","000000010010","111110010010","001000010010","010000010010","010010010010","100110100010","111010100010","000001001100"],
        "继":["000000000000","010010001000","010010101010","100010011100","101010001000","110010111110","010010001000","100010011100","111010101010","000010001000","001010000000","110011111110"],
        "续":["000000000000","010000010000","010001111100","100000010000","101011111110","110001000010","010010101000","100001001000","111011111110","000000010000","001000100100","110011000010"],
        "工":["000000000000","011111111100","000001000000","000001000000","000001000000","000001000000","000001000000","000001000000","000001000000","000001000000","000001000000","111111111110"],
        "作":["000000000000","001001000000","001001000000","010001111110","010010100000","110100100000","010000111110","010000100000","010000100000","010000111110","010000100000","010000100000"],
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
        "°":["010","101","010","000","000","000","000"],
        ",":["00","00","00","00","01","01","10"],
        "—":["00000","00000","00000","11111","00000","00000","00000"],
        ":":["0","1","1","0","1","1","0"],
        "+":["00000","00100","00100","11111","00100","00100","00000"],
        "-":["00000","00000","00000","11111","00000","00000","00000"],
        "%":["11001","11010","00010","00100","01000","01011","10011"],
        "A":["01110","10001","10001","11111","10001","10001","10001"],
        "M":["10001","11011","10101","10101","10001","10001","10001"],
        "P":["11110","10001","10001","11110","10000","10000","10000"]
    ]
    func path(in rect: CGRect) -> Path {
        guard let rows = Self.rows[character] else { return Path() }
        let unit = min(rect.width / CGFloat(rows[0].count), rect.height / CGFloat(rows.count))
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
    static func tint(at date: Date, phosphor: Bool) -> Color {
        let index = index(at: date)
        return Color(hex: phosphor ? (index % 2 == 0 ? 0x74DC8F : 0x5DFF8A) : colors[index])
    }
    static func index(at date: Date) -> Int {
        let minute = Int(floor(date.timeIntervalSince1970 / 60))
        return (minute % colors.count + colors.count) % colors.count
    }
}
