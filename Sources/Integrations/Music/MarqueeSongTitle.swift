import AppKit
import SwiftUI

struct MarqueeSongTitle: View {
    let title: String
    let artist: String
    var scrollsOnHover = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var visibility = WindowVisibilityState()
    @State private var hovered = false
    @State private var beganAt = Date()
    private var fullText: String { title + (artist.isEmpty ? "" : "（" + artist + "）") }
    private var label: Text {
        Text(title).foregroundColor(.white.opacity(0.92)) + Text(artist.isEmpty ? "" : "（" + artist + "）").foregroundColor(.gray)
    }
    var body: some View {
        GeometryReader { geometry in
            let width = (fullText as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium)]).width
            let distance = max(0, width - geometry.size.width)
            let moving = scrollsOnHover && hovered && !reduceMotion && visibility.visible && distance > 0
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { context in
                Group {
                    if moving {
                        label.fixedSize().offset(x: -SongMarqueeMotion.offset(elapsed: context.date.timeIntervalSince(beganAt), distance: distance))
                    } else { label.lineLimit(1).truncationMode(.tail) }
                }.font(.system(size: 11, weight: .medium))
                    .frame(width: geometry.size.width, height: 16, alignment: .leading).clipped()
            }
        }.frame(height: 16).contentShape(Rectangle())
            .onHover { inside in hovered = inside; beganAt = Date() }
            .onChange(of: fullText) { _ in beganAt = Date() }
            .background(WindowVisibilityReader(state: visibility).allowsHitTesting(false))
            .onDisappear { hovered = false; visibility.setVisible(false) }
            .accessibilityElement(children: .ignore).accessibilityLabel(fullText)
    }
}
enum SongMarqueeMotion {
    /// Pause at each end and travel both ways, without a visible jump at the loop seam.
    static func offset(elapsed: TimeInterval, distance: CGFloat) -> CGFloat {
        guard distance > 0 else { return 0 }
        let travel = Double(distance) / 24
        let phase = max(0, elapsed).truncatingRemainder(dividingBy: travel * 2 + 2)
        if phase < 0.6 { return 0 }
        if phase < 0.6 + travel { return min(distance, CGFloat((phase - 0.6) * 24)) }
        if phase < 2 + travel { return distance }
        return max(0, distance - CGFloat((phase - 2 - travel) * 24))
    }
}
