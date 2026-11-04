import AppKit
import SwiftUI

/// System vector sports silhouettes share optical weight and rotate as one activity cue.
enum StandingSports {
    static let symbols = ["figure.stand", "figure.walk", "figure.run", "figure.pool.swim", "figure.yoga", "figure.dance", "figure.boxing", "figure.flexibility", "figure.cooldown", "figure.mind.and.body", "figure.strengthtraining.traditional"]
    static func symbol(at time: TimeInterval) -> String {
        let index = Int(max(0, time) / 0.9) % symbols.count
        return NSImage(systemSymbolName: symbols[index], accessibilityDescription: nil) == nil ? "figure.walk" : symbols[index]
    }
}
struct MovingStandingFigure: View {
    var moving: Bool
    var tint: Color? = .mint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var visibility = WindowVisibilityState()
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.9, paused: !moving || reduceMotion || !visibility.visible)) { context in
            let symbol = moving && !reduceMotion && visibility.visible ? StandingSports.symbol(at: context.date.timeIntervalSinceReferenceDate) : "figure.stand"
            let figure = Image(systemName: symbol).resizable().scaledToFit().frame(width: 16, height: 18)
            Group {
                if let tint { figure.symbolRenderingMode(.hierarchical).foregroundStyle(tint) }
                else { figure.symbolRenderingMode(.monochrome) }
            }.id(symbol).transition(.opacity)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: symbol)
        }.frame(width: 24, height: 24)
            .background(WindowVisibilityReader(state: visibility).allowsHitTesting(false))
            .onDisappear { visibility.setVisible(false) }
            .accessibilityHidden(true)
    }
}

