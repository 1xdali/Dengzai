import SwiftUI

struct MarketSettingsView: View {
    @ObservedObject var store: MarketStore
    let palette: ThemePalette
    var detail: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("显示合约行情").font(detail == nil ? .system(size: 12) : SettingsMetrics.body).foregroundStyle(detail == nil ? palette.ink.opacity(0.85) : palette.ink)
                    if let detail { Text(detail).font(SettingsMetrics.caption).foregroundStyle(palette.muted) }
                }
                Spacer(minLength: 8)
                Toggle("显示合约行情", isOn: $store.enabled).labelsHidden().fixedSize()
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
