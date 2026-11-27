import SwiftUI
import AppKit

/// SwiftUI wrapper around the controller's cached SpriteKit viewport.
struct AquariumViewport: NSViewRepresentable {
    let profile: AquariumProfile
    var controller: AquariumSceneController = .shared

    func makeNSView(context: Context) -> AquariumContainerView {
        let view = AquariumContainerView(frame: .zero)
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.image)
        view.setAccessibilityLabel(profile == .compact ? L("水滴星球鱼缸") : L("水滴星球水世界"))
        let profile = profile
        view.visibilityProbe.onVisibilityChange = { [weak controller] _ in controller?.updateRenderingActivity() }
        view.onWindowChange = { [weak controller] container in
            guard let controller else { return }
            MainActor.assumeIsolated {
                if container.window != nil {
                    if profile == .compact { controller.attachCompact(to: container) } else { controller.attachFull(to: container) }
                } else {
                    if profile == .compact { controller.detachCompact(container) } else { controller.detachFull(container) }
                }
            }
        }
        view.onResize = { [weak controller] container in
            guard let controller, container.window != nil else { return }
            MainActor.assumeIsolated {
                if profile == .compact { controller.resizeCompact(container) } else { controller.resizeFull(container) }
            }
        }
        view.onDismantle = { [weak controller] container in
            guard let controller else { return }
            MainActor.assumeIsolated {
                if profile == .compact { controller.detachCompact(container) } else { controller.detachFull(container) }
            }
        }
        return view
    }

    func updateNSView(_ view: AquariumContainerView, context: Context) {}

    static func dismantleNSView(_ view: AquariumContainerView, coordinator: ()) {
        let detach = view.onDismantle
        view.visibilityProbe.onVisibilityChange = nil
        view.onWindowChange = nil
        view.onResize = nil
        view.onDismantle = nil
        detach?(view)
    }
}

/// Crisp, integer-scaled pixel art inside SwiftUI.
struct PixelArtImage: View {
    let canvas: PixelCanvas
    var scale: CGFloat = 2
    var body: some View {
        Group {
            if let image = canvas.image {
                Image(nsImage: image).interpolation(.none).resizable()
            } else { Color.clear }
        }.frame(width: CGFloat(canvas.width) * scale, height: CGFloat(canvas.height) * scale)
    }
}

enum PlanetPalette {
    static let deep = Color(hex: 0x081222)
    static let panel = Color(hex: 0x111E35)
    static let panelHigh = Color(hex: 0x1A2C4A)
    static let recess = Color(hex: 0x091324)
    static let bevelLight = Color(hex: 0x2F4C75)
    static let inkBorder = Color(hex: 0x040912)
    static let line = Color(hex: 0x223859)
    static let water = Color(hex: 0x5CE1FF)
    static let xp = Color(hex: 0x6CF5A8)
    static let ink = Color(hex: 0xEBF6FF)
    static let muted = Color(hex: 0x8BA5C4)
    static let gold = Color(hex: 0xFFD056)
    static let coral = Color(hex: 0xFF7A8A)
    static func rarity(_ rarity: FishRarity) -> Color { Color(hex: UInt(rarity.color)) }
}

/// Square-cornered 16-bit pixel-style button used across the compact and full planet UI.
struct PixelButtonStyle: ButtonStyle {
    var tint: Color = PlanetPalette.water
    var prominent = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        let shape = PixelNotchShape(notch: 2)
        configuration.label
            .font(PlanetFont.body(11, weight: .semibold))
            .foregroundStyle(prominent ? Color(hex: 0x08111E) : tint)
            .padding(.horizontal, 8).frame(minHeight: 24)
            .background(
                ZStack {
                    shape.fill(prominent ? tint.opacity(configuration.isPressed ? 0.72 : 1) : tint.opacity(configuration.isPressed ? 0.28 : 0.14))
                    VStack(spacing: 0) {
                        Rectangle().fill(Color.white.opacity(prominent ? 0.28 : 0.08)).frame(height: 1)
                        Spacer(minLength: 0)
                    }.clipShape(shape)
                }
            )
            .overlay(shape.strokeBorder(tint.opacity(prominent ? 0.9 : 0.42), lineWidth: 1))
            .offset(y: configuration.isPressed ? 1 : 0)
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}

/// Segmented 16-bit pixel progress bar with sunken track and bright top pixel highlight.
struct PixelProgressBar: View {
    let fraction: Double
    var tint: Color = PlanetPalette.xp
    var segments = 20
    var body: some View {
        GeometryReader { proxy in
            let filled = Int((max(0, min(1, fraction)) * Double(segments)).rounded(.down))
            HStack(spacing: 1) {
                ForEach(0..<segments, id: \.self) { index in
                    ZStack(alignment: .top) {
                        Rectangle().fill(index < filled ? tint : Color.white.opacity(0.08))
                        if index < filled {
                            Rectangle().fill(Color.white.opacity(0.35)).frame(height: max(1, proxy.size.height * 0.28))
                        }
                    }
                }
            }
            .padding(2)
            .background(PlanetPalette.recess)
            .overlay(Rectangle().strokeBorder(PlanetPalette.bevelLight.opacity(0.6), lineWidth: 1))
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement().accessibilityLabel(L("成长进度")).accessibilityValue("\(Int(fraction * 100))%")
    }
}

extension Int {
    var planetML: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return (formatter.string(from: NSNumber(value: self)) ?? "\(self)") + " mL"
    }
}
