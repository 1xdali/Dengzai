import SwiftUI

/// A non-layout overlay in the existing lower clock padding; no empty reserved row.
struct ClockActivityStrip: View {
    @ObservedObject var model: ClockModel
    private var accent: Color { Color(hex: model.theme.glow) }
    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 10) {
                if model.showsTimeProgress {
                    Text(model.progressTitle + " · " + model.progressText)
                } else {
                    Text("00:00").hidden()
                }
            }.font(.system(size: 10, weight: .medium, design: .rounded)).monospacedDigit().lineLimit(1)

        }.foregroundStyle(accent).frame(height: 14)
    }
}
