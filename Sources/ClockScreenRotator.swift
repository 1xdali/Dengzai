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
    /// The face on screen. Driven separately from `panel` so the change always
    /// happens inside an explicit animation; a bare state change flashes.
    @State private var shown: ClockScreenPanel

    init(panel: ClockScreenPanel, rotates: Bool, @ViewBuilder content: @escaping (ClockScreenPanel, Bool) -> Content) {
        self.panel = panel
        self.rotates = rotates
        self.content = content
        _shown = State(initialValue: panel)
    }

    private var side: CGFloat { ClockInstrumentLayout.screenSide - 4 }
    private static var slide: Animation { .timingCurve(0.22, 1, 0.36, 1, duration: 0.38) }

    var body: some View {
        ZStack {
            if rotates {
                // One face at a time: the outgoing slides up out of the bezel
                // while the next rises from below. Identity changes with the
                // panel, which is what makes the transition play at all.
                content(shown, true)
                    .frame(width: side, height: side)
                    .id(shown)
                    .transition(.asymmetric(insertion: .move(edge: .bottom), removal: .move(edge: .top)))
            } else {
                content(shown, true).frame(width: side, height: side)
            }
        }
        .frame(width: side, height: side, alignment: .top)
        .background(LinearGradient(colors: style.colors(style.flightGlass), startPoint: .topLeading, endPoint: .bottomTrailing))
        .modifier(ClockRecessedScreen(radius: 5))
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .onChange(of: panel) { next in
            guard rotates, !reduceMotion, next != shown else {
                withoutAnimation { shown = next }
                return
            }
            withAnimation(Self.slide) { shown = next }
        }
        .onChange(of: rotates) { enabled in
            // Leaving rotation keeps the frame the screen already holds.
            if !enabled { withoutAnimation { shown = panel } }
        }
    }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction(); transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}
