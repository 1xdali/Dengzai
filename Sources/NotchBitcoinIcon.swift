import SwiftUI

/// An integer-grid coin and Bitcoin mark, matching the notch clock's pixel edges.
struct NotchBitcoinIcon: View {
    var size: CGFloat = 17
    private static let coin = [
        "000011111110000", "001111111111100", "011111111111110",
        "011111111111110", "111111111111111", "111111111111111",
        "111111111111111", "111111111111111", "111111111111111",
        "111111111111111", "111111111111111", "011111111111110",
        "011111111111110", "001111111111100", "000011111110000"
    ]
    private static let mark = [
        "000000000000000", "000000101000000", "000000101000000",
        "000011111100000", "000001000110000", "000001000110000",
        "000001111100000", "000001000110000", "000001000110000",
        "000001000110000", "000011111100000", "000000101000000",
        "000000101000000", "000000000000000", "000000000000000"
    ]
    var body: some View {
        Canvas { context, rect in
            let unit = min(rect.width, rect.height) / 15
            for (rows, color) in [(Self.coin, Color(hex: 0xF7931A)), (Self.mark, .white)] {
                var path = Path()
                for (y, row) in rows.enumerated() {
                    for (x, value) in row.enumerated() where value == "1" {
                        path.addRect(CGRect(x:CGFloat(x)*unit,y:CGFloat(y)*unit,width:unit,height:unit))
                    }
                }
                context.fill(path, with: .color(color))
            }
        }.frame(width:size,height:size).accessibilityHidden(true)
    }
}
