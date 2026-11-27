import AppKit
import SwiftUI

/// An inset iPhone-style mute tab; native tracking keeps its position attached to the pointer.
struct ClockSoundSwitch: NSViewRepresentable {
    let isOn: Bool
    let changed: (Bool) -> Void
    @Environment(\.clockInstrumentStyle) private var style
    func makeNSView(context: Context) -> ClockSoundSlider {
        let slider = ClockSoundSlider(frame: .zero)
        slider.cell = ClockSoundSliderCell()
        slider.minValue = 0
        slider.maxValue = 1
        slider.isContinuous = false
        slider.focusRingType = .none
        slider.target = slider
        slider.action = #selector(ClockSoundSlider.commit)
        slider.setAccessibilityLabel(L("时钟声音"))
        return slider
    }
    func updateNSView(_ slider: ClockSoundSlider, context: Context) {
        (slider.cell as? ClockSoundSliderCell)?.style = style
        slider.setAccessibilityLabel(L("时钟声音"))
        slider.needsDisplay = true
        slider.changed = changed
        if !slider.tracking { slider.doubleValue = isOn ? 1 : 0 }
    }
}

struct ClockSoundSwitchArtwork: View {
    @Environment(\.clockInstrumentStyle) private var style
    let isOn: Bool

    var body: some View {
        Canvas { context, size in
            context.withCGContext { graphics in
                NSGraphicsContext.saveGraphicsState()
                defer { NSGraphicsContext.restoreGraphicsState() }
                NSGraphicsContext.current = NSGraphicsContext(cgContext: graphics, flipped: true)
                let cell = ClockSoundSliderCell()
                cell.style = style
                cell.minValue = 0
                cell.maxValue = 1
                cell.doubleValue = isOn ? 1 : 0
                let bounds = CGRect(origin: .zero, size: size)
                cell.drawSlot(in: bounds)
                cell.drawCap(in: bounds)
            }
        }
    }
}

final class ClockSoundSlider: NSSlider {
    var changed: ((Bool) -> Void)?
    var tracking = false
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        tracking = true
        defer { tracking = false }
        let origin = convert(event.locationInWindow, from: nil).x
        let original = doubleValue
        var dragged = false
        while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp], until: .distantFuture, inMode: .eventTracking, dequeue: true) {
            let delta = convert(next.locationInWindow, from: nil).x - origin
            if abs(delta) >= 3 { dragged = true }
            if dragged { doubleValue = min(1, max(0, original + Double(delta / 5))) }
            needsDisplay = true
            if next.type == .leftMouseUp {
                if !dragged { doubleValue = original >= 0.5 ? 0 : 1 }
                commit()
                break
            }
        }
    }
    @objc func commit() {
        let enabled = doubleValue >= 0.5
        doubleValue = enabled ? 1 : 0
        changed?(enabled)
    }
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123: doubleValue = 0; commit()
        case 124: doubleValue = 1; commit()
        case 49: doubleValue = doubleValue >= 0.5 ? 0 : 1; commit()
        default: super.keyDown(with: event)
        }
    }
}

enum ClockSoundGeometry {
    static func slot(in bounds: NSRect) -> NSRect {
        NSRect(x: bounds.midX - 7.5, y: bounds.midY - 4, width: 15, height: 8)
    }
    static let travel: CGFloat = 5
}

private final class ClockSoundSliderCell: NSSliderCell {
    var style = ClockInstrumentStyle.metal
    override func drawBar(inside rect: NSRect, flipped: Bool) {
        guard let bounds = controlView?.bounds else { return }
        drawSlot(in: bounds)
    }
    func drawSlot(in bounds: NSRect) {
        let slotRect = ClockSoundGeometry.slot(in: bounds)
        if style.isSilicone { ClockSoftPixelSwitch.drawSiliconeBar(slotRect, muted: doubleValue < 0.5, marker: style.muteMarker); return }
        if style.isBlueprint { ClockBlueprintSwitch.drawBar(slotRect); return }
        if style.isPixel { ClockSoftPixelSwitch.drawPixelBar(slotRect, muted: doubleValue < 0.5, marker: style.muteMarker); return }
        if style.isMonochrome { ClockMonochromeSwitch.drawBar(slotRect, muted: doubleValue < 0.5, dark: style.isPureBlack); return }
        if style.isTrading { ClockTradingSwitch.drawBar(slotRect, muted: doubleValue < 0.5); return }
        if style.isPaper || style.isCRT {
            let paper = style.isPaper
            let groove = NSBezierPath(roundedRect: slotRect, xRadius: paper ? 4 : 2, yRadius: paper ? 4 : 2)
            NSGradient(starting: ThemePalette.rgb(paper ? 0xB9AA92 : 0x030806),
                       ending: ThemePalette.rgb(paper ? 0xE5D8C2 : 0x263C2D))?.draw(in: groove, angle: -90)
            ThemePalette.rgb(paper ? 0xA8977D : 0x435B48).setStroke()
            groove.lineWidth = 0.6; groove.stroke()
            // The inset lip stays visible around the raised cap in either position.
            let lip = NSBezierPath()
            lip.move(to: NSPoint(x: slotRect.minX + 3, y: slotRect.minY + 1))
            lip.line(to: NSPoint(x: slotRect.maxX - 3, y: slotRect.minY + 1))
            NSColor.black.withAlphaComponent(paper ? 0.15 : 0.45).setStroke()
            lip.lineWidth = 0.7; lip.stroke()
            if doubleValue < 0.5 {
                ThemePalette.rgb(paper ? 0xC97B48 : 0xBA9752).setFill()
                NSBezierPath(roundedRect: NSRect(x: slotRect.maxX - 4.5, y: slotRect.midY - 1.5, width: 2.5, height: 3), xRadius: 0.5, yRadius: 0.5).fill()
            }
            return
        }
        let slot = NSBezierPath(roundedRect: slotRect, xRadius: 4, yRadius: 4)
        NSGradient(starting: ThemePalette.rgb(style.soundSlot[0]), ending: ThemePalette.rgb(style.soundSlot[1]))?.draw(in: slot, angle: 90)
        NSColor(white: 0.28, alpha: 1).setStroke()
        slot.lineWidth = 0.6
        slot.stroke()
        // The recessed orange marker is uncovered only in the mute position.
        if doubleValue < 0.5 {
            let marker = NSBezierPath(roundedRect: NSRect(x: slotRect.maxX - 6, y: slotRect.midY - 2, width: 3.5, height: 4), xRadius: 1.5, yRadius: 1.5)
            ThemePalette.rgb(style.muteMarker).setFill()
            marker.fill()
        }
    }
    override func drawKnob(_ knobRect: NSRect) {
        guard let bounds = controlView?.bounds else { return }
        drawCap(in: bounds)
    }
    func drawCap(in bounds: NSRect) {
        let slot = ClockSoundGeometry.slot(in: bounds)
        let face = NSRect(x: slot.minX + 1 + CGFloat(doubleValue) * ClockSoundGeometry.travel, y: bounds.midY - 4, width: 8, height: 8)
        if style.isSilicone { ClockSoftPixelSwitch.drawSiliconeKnob(face, on: doubleValue >= 0.5); return }
        if style.isBlueprint { ClockBlueprintSwitch.drawKnob(face, on: doubleValue >= 0.5); return }
        if style.isPixel { ClockSoftPixelSwitch.drawPixelKnob(face, on: doubleValue >= 0.5); return }
        if style.isMonochrome { ClockMonochromeSwitch.drawKnob(face, on: doubleValue >= 0.5, dark: style.isPureBlack); return }
        if style.isTrading { ClockTradingSwitch.drawKnob(face, on: doubleValue >= 0.5); return }
        if style.isPaper || style.isCRT {
            let paper = style.isPaper
            // A compact cap leaves a visible well above, below and beside it.
            let capRect = face.insetBy(dx: 0.5, dy: 1).offsetBy(dx: 0, dy: -0.4)
            let cap = NSBezierPath(roundedRect: capRect, xRadius: paper ? 3 : 1.3, yRadius: paper ? 3 : 1.3)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(paper ? 0.28 : 0.65)
            shadow.shadowBlurRadius = 0.8; shadow.shadowOffset = NSSize(width: 0, height: -1)
            shadow.set()
            NSGradient(starting: ThemePalette.rgb(paper ? 0xFFF9EB : 0xC3D3B9),
                       ending: ThemePalette.rgb(paper ? 0xDBCBB0 : 0x6B856A))?.draw(in: cap, angle: 90)
            NSGraphicsContext.restoreGraphicsState()
            ThemePalette.rgb(paper ? 0x9B876B : 0x344B38).setStroke()
            cap.lineWidth = 0.6; cap.stroke()
            let crown = NSBezierPath()
            crown.move(to: NSPoint(x: capRect.minX + 1.5, y: capRect.minY + 1))
            crown.line(to: NSPoint(x: capRect.maxX - 1.5, y: capRect.minY + 1))
            NSColor.white.withAlphaComponent(0.65).setStroke()
            crown.lineWidth = 0.7; crown.stroke()
            return
        }
        let shape = NSBezierPath(roundedRect: face, xRadius: 4, yRadius: 4)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
        shadow.shadowBlurRadius = 1
        shadow.shadowOffset = NSSize(width: 0, height: -0.5)
        shadow.set()
        NSGradient(colors: style.soundMetal.map { NSColor(white: $0, alpha: 1) })?.draw(in: shape, angle: 90)
        NSGraphicsContext.restoreGraphicsState()
        NSColor(white: 0.23, alpha: 1).setStroke()
        shape.lineWidth = 0.6
        shape.stroke()
        let highlight = NSBezierPath(roundedRect: face.insetBy(dx: 1, dy: 1), xRadius: 3, yRadius: 3)
        NSColor.white.withAlphaComponent(0.18).setStroke()
        highlight.lineWidth = 0.5
        highlight.stroke()
    }
}

/// Paired dark groove and lower light edge make the mark read as cut into metal.
struct ClockEngravedIcon: View {
    @Environment(\.clockInstrumentStyle) private var style
    let name: String
    var size: CGFloat = 13
    @ViewBuilder var body: some View {
        if !style.isMetal {
            PhosphorIcon(name, size: size).foregroundStyle(Color(hex: style.iconInk))
        } else {
        ZStack {
            PhosphorIcon(name, size: size)
                .foregroundStyle(.white.opacity(style.engravedLight)).offset(y: 0.6)
            PhosphorIcon(name, size: size)
                .foregroundStyle(Color(hex: style.engraving))
                .shadow(color: .black.opacity(0.3), radius: 0.3, y: -0.3)
        }
        }
    }
}

struct ClockRecessedKeyStyle: ButtonStyle {
    @Environment(\.clockPointerPressed) private var pointerPressed
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(ClockRecessedKeyFace(pressed: configuration.isPressed || pointerPressed))
    }
}

/// The engraved mark follows the face, while the socket stays in the cabinet.
enum ClockKeyTravel {
    static let paper: CGFloat = 0.8
    static let silicone: CGFloat = 1.1
    static let pixel: CGFloat = 1.5
    static let monochrome: CGFloat = 0.8
    static let trading: CGFloat = 0.9
}

struct ClockRecessedKeyFace: ViewModifier {
    @Environment(\.clockInstrumentStyle) private var style
    var pressed = false
    func body(content: Content) -> some View {
        let offset: CGFloat = {
            switch style.themeID {
            case .terminal: return pressed ? 1 : -0.8
            case .trading: return pressed ? ClockKeyTravel.trading : -0.7
            case .lamp: return pressed ? ClockKeyTravel.paper : 0
            case .silicone: return pressed ? ClockKeyTravel.silicone : 0
            case .pixel: return pressed ? ClockKeyTravel.pixel : 0
            case .white, .black: return pressed ? ClockKeyTravel.monochrome : 0
            // A schematic key indicates a press with hatching rather than travel.
            case .blueprint: return 0
            case .metal: return pressed ? 1 : 0
            }
        }()
        content.offset(y: offset)
            .background {
                switch style.themeID {
                case .lamp:
                    ClockPaperKey(pressed: pressed).clipShape(Circle())
                case .silicone:
                    ClockSiliconeKey(shape: Circle(), pressed: pressed)
                case .pixel:
                    ClockPixelKey(pressed: pressed)
                case .blueprint:
                    ClockBlueprintKey(shape: Circle(), pressed: pressed, centerMarks: true)
                case .white:
                    ClockMonochromeKey(shape: Circle(), pressed: pressed, dark: false)
                case .black:
                    ClockMonochromeKey(shape: Circle(), pressed: pressed, dark: true)
                case .trading:
                    ClockTradingRoundKey(pressed: pressed)
                case .terminal:
                    // Same moulded family as the mode keys: a round cap in a cut socket.
                    let cap = Circle()
                    ZStack {
                        Circle().fill(Color(hex: 0x010402))
                            .overlay(Circle().strokeBorder(Color(hex: 0x24342A), lineWidth: 0.6))
                            .padding(-1.1)
                        cap.fill(Color(hex: 0x1F3426)).offset(y: 1.4)
                        cap.fill(LinearGradient(colors: [Color(hex: 0x84A08A), Color(hex: 0x50705A)],
                                                startPoint: .top, endPoint: .bottom))
                            .overlay(cap.fill(LinearGradient(colors: [.white.opacity(0.16), .clear],
                                                             startPoint: .top, endPoint: .center)))
                            .overlay(cap.strokeBorder(Color.white.opacity(0.12), lineWidth: 0.45))
                            .padding(1)
                            .offset(y: offset)
                    }
                case .metal:
                    Circle().fill(LinearGradient(stops: zip(style.colors(style.settingsFace), [0.0, 0.28, 0.65, 1.0]).map { .init(color: $0.0, location: $0.1) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(Circle().strokeBorder(Color(hex: style.settingsRim).opacity(0.65), lineWidth: 0.7))
                        .overlay(Circle().inset(by: 1).stroke(.white.opacity(style.rimLight), lineWidth: 0.5))
                        .overlay(Circle().fill(.black.opacity(pressed ? 0.13 : 0)))
                        .offset(y: offset)
                }
            }
    }
}

struct ClockEngravedText: View {
    static let height: CGFloat = 10
    @Environment(\.clockInstrumentStyle) private var style
    let text: String
    var body: some View {
        Text(text).font(style.font(size: 8))
            .lineLimit(1).fixedSize(horizontal: true, vertical: false).frame(height: Self.height)
            .foregroundStyle(Color(hex: style.ink))
            .shadow(color: .white.opacity(!style.isMetal ? 0 : style.engravedLight), radius: 0, y: 0.6)
            .shadow(color: .black.opacity(!style.isMetal ? 0 : 0.2), radius: 0.25, y: -0.3)
    }
}
