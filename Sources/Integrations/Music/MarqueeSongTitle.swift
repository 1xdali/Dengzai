import AppKit
import SwiftUI
struct MarqueeSongTitle: View { let title: String
    let artist: String
    var scrollsOnHover = true
    var fitsContent = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var visibility = WindowVisibilityState()
    @State private var hovered = false
    @State private var beganAt = Date()
    private var byline: String { artist.isEmpty ? "" : " · " + artist }
    private var fullText: String { title + byline }
    private var textWidth: CGFloat {
        ceil((fullText as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium)]).width)
    }
    private var label: Text { Text(title).foregroundColor(.white.opacity(0.96)) + Text(byline).foregroundColor(.white.opacity(0.68)) }
    var body: some View { GeometryReader { geometry in
            let distance = max(0, textWidth - geometry.size.width)
            let moving = scrollsOnHover && hovered && !reduceMotion && visibility.visible && distance > 0
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { context in
                Group { if moving { label.fixedSize().offset(x: -SongMarqueeMotion.offset(elapsed: context.date.timeIntervalSince(beganAt), distance: distance))
                    } else { label.lineLimit(1).truncationMode(.tail) }
                }.font(.system(size: 11, weight: .medium)).frame(width: geometry.size.width, height: 16, alignment: .leading).clipped() }
        }.frame(idealWidth: fitsContent ? textWidth : nil, maxWidth: fitsContent ? textWidth : .infinity, minHeight: 16, maxHeight: 16)
            .contentShape(Rectangle()).onHover { inside in hovered = inside; beganAt = Date() }.onChange(of: fullText) { _ in beganAt = Date() }
            .background {
                if scrollsOnHover {
                    WindowVisibilityReader(state: visibility).allowsHitTesting(false)
                }
            }
            .onDisappear { hovered = false; visibility.setVisible(false) }.accessibilityElement(children: .ignore).accessibilityLabel(fullText) } }
enum SongMarqueeMotion { static func offset(elapsed: TimeInterval, distance: CGFloat) -> CGFloat { guard distance > 0 else { return 0 }
        let travel = Double(distance) / 24
        let phase = max(0, elapsed).truncatingRemainder(dividingBy: travel * 2 + 2)
        if phase < 0.6 { return 0 }
        if phase < 0.6 + travel { return min(distance, CGFloat((phase - 0.6) * 24)) }
        if phase < 2 + travel { return distance }
        return max(0, distance - CGFloat((phase - 2 - travel) * 24)) } }
