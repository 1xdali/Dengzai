import SwiftUI

/// Integer-grid coin marks for every market asset, matching the notch clock's pixel edges.
struct NotchPixelAssetIcon: View {
    let asset: MarketAsset
    var size: CGFloat = 17
    private static let coin = [
        "000011111110000", "001111111111100", "011111111111110",
        "011111111111110", "111111111111111", "111111111111111",
        "111111111111111", "111111111111111", "111111111111111",
        "111111111111111", "111111111111111", "011111111111110",
        "011111111111110", "001111111111100", "000011111110000"
    ]
    private static let empty = Array(repeating: "000000000000000", count: 15)
    private static func mark(_ rows: [Int: String]) -> [String] {
        empty.enumerated().map { rows[$0.offset] ?? $0.element }
    }
    private static let marks: [MarketAsset: [String]] = [
        .btc: [
            "000000000000000", "000000101000000", "000000101000000",
            "000011111100000", "000001000110000", "000001000110000",
            "000001111100000", "000001000110000", "000001000110000",
            "000001000110000", "000011111100000", "000000101000000",
            "000000101000000", "000000000000000", "000000000000000"
        ],
        .eth: mark([
            1: "000000010000000", 2: "000000111000000", 3: "000000111000000",
            4: "000001111100000", 5: "000001111100000", 6: "000011111110000",
            7: "000011111110000", 8: "000010000010000", 9: "000011000110000",
            10: "000001101100000", 11: "000000111000000", 12: "000000010000000"
        ]),
        .hype: mark([
            4: "000110000011000", 5: "001110000011100", 6: "001111000111100",
            7: "001111111111100", 8: "001111000111100", 9: "001110000011100",
            10: "000110000011000"
        ]),
        .xau: mark([
            3: "000001111100000", 4: "000011111110000", 5: "000011111110000",
            7: "000111101111000", 8: "000111101111000", 9: "001111101111100",
            10: "001111101111100"
        ])
    ]
    private var colors: (coin: Color, mark: Color) {
        switch asset {
        case .btc: (Color(hex: 0xF7931A), .white)
        case .eth: (Color(hex: 0x627EEA), .white)
        case .hype: (Color(hex: 0x97FCE4), Color(hex: 0x072723))
        case .xau: (Color(hex: 0xC99B20), Color(hex: 0xFFF2B5))
        }
    }
    var body: some View {
        Canvas { context, rect in
            let unit = min(rect.width, rect.height) / 15
            let markRows = Self.marks[asset] ?? Self.empty
            for (rows, color) in [(Self.coin, colors.coin), (markRows, colors.mark)] {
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

/// Kept for existing call sites that show only Bitcoin.
struct NotchBitcoinIcon: View {
    var size: CGFloat = 17
    var body: some View { NotchPixelAssetIcon(asset: .btc, size: size) }
}
