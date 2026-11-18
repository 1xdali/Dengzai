import SwiftUI

/// The clock's left screen: a fixed bezel whose faces travel upward. The bezel
/// belongs to this host, so a face can slide inside it without its frame moving.
/// Rotation follows the clock's own minute and needs no timer of its own.
struct ClockScreenRotator<Content: View>: View {
    var panel: ClockScreenPanel
    var rotates: Bool
    @ViewBuilder var content: (ClockScreenPanel, Bool) -> Content
    @Environment(\.clockInstrumentStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var side: CGFloat { ClockInstrumentLayout.screenSide - 4 }
    private static var slide: Animation { .timingCurve(0.22, 1, 0.36, 1, duration: 0.38) }

    var body: some View {
        Group {
            if rotates {
                ZStack {
                    face.id(panel)
                        .transition(.asymmetric(insertion: .move(edge: .bottom), removal: .move(edge: .top)))
                }.animation(reduceMotion ? nil : Self.slide, value: panel)
            } else {
                face
            }
        }
        .frame(width: side, height: side, alignment: .top)
        .background(LinearGradient(colors: style.colors(style.flightGlass), startPoint: .topLeading, endPoint: .bottomTrailing))
        .modifier(ClockRecessedScreen(radius: 5))
        .clipShape(RoundedRectangle(cornerRadius: 5))
    }

    private var face: some View {
        content(panel, true).frame(width: side, height: side)
    }
}
