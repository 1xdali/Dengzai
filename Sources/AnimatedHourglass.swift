import SwiftUI

struct AnimatedHourglass: View {
    let startedAt: Date
    var size: CGFloat = 20
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var visibility = WindowVisibilityState()

    var body: some View {
        Group {
            if reduceMotion {
                glass(.state(elapsed: 0, reducedMotion: true))
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 12, paused: !visibility.visible)) { context in
                    glass(.state(elapsed: context.date.timeIntervalSince(startedAt)))
                }
            }
        }
        .frame(width: size, height: size)
        .background(WindowVisibilityReader(state: visibility).allowsHitTesting(false))
        .onDisappear { visibility.setVisible(false) }
        .accessibilityHidden(true)
    }

    private func glass(_ state: HourglassMotion) -> some View {
        ZStack {
            GeometryReader { geometry in
                let scale = geometry.size.width / 256
                ZStack(alignment: .topLeading) {
                    chamber(top: true).applying(CGAffineTransform(scaleX: scale, y: scale))
                        .fill(.foreground.opacity(0.65))
                        .mask(alignment: .topLeading) {
                            Rectangle().frame(width: 112 * scale, height: 78 * state.topFill * scale)
                                .offset(x: 72 * scale, y: (118 - 78 * state.topFill) * scale)
                        }
                    chamber(top: false).applying(CGAffineTransform(scaleX: scale, y: scale))
                        .fill(.foreground.opacity(0.65))
                        .mask(alignment: .topLeading) {
                            Rectangle().frame(width: 112 * scale, height: 78 * (1 - state.topFill) * scale)
                                .offset(x: 72 * scale, y: (216 - 78 * (1 - state.topFill)) * scale)
                        }
                    if state.flowing {
                        Rectangle().fill(.foreground.opacity(0.4))
                            .frame(width: 7 * scale, height: 62 * scale)
                            .offset(x: 124.5 * scale, y: state.angle < 90 ? 124 * scale : 70 * scale)
                    }
                }.frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            }
            PhosphorIcon("hourglass", size: size)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(state.angle))
    }

    private func chamber(top: Bool) -> Path {
        var p = Path()
        let points: [CGPoint] = top
            ? [.init(x: 72, y: 40), .init(x: 184, y: 40), .init(x: 184, y: 76), .init(x: 128, y: 118), .init(x: 72, y: 76)]
            : [.init(x: 72, y: 180), .init(x: 128, y: 138), .init(x: 184, y: 180), .init(x: 184, y: 216), .init(x: 72, y: 216)]
        p.addLines(points); p.closeSubpath()
        return p
    }
}
