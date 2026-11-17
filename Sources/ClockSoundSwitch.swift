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
        slider.setAccessibilityLabel("时钟声音")
        return slider
    }
    func updateNSView(_ slider: ClockSoundSlider, context: Context) {
        (slider.cell as? ClockSoundSliderCell)?.style = style
        slider.needsDisplay = true
        slider.changed = changed
        if !slider.tracking { slider.doubleValue = isOn ? 1 : 0 }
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
        let slotRect = ClockSoundGeometry.slot(in: bounds)
        if style.isSilicone { ClockSoftPixelSwitch.drawSiliconeBar(slotRect, muted: doubleValue < 0.5, marker: style.muteMarker); return }
        if style.isBlueprint { ClockBlueprintSwitch.drawBar(slotRect); return }
        if style.isPixel { ClockSoftPixelSwitch.drawPixelBar(slotRect, muted: doubleValue < 0.5, marker: style.muteMarker); return }
        if style.isPaper {
            // A slide cut through cardstock: the well is punched, so it holds a
            // shadow along the top and shows raw paper fibre along the bottom.
            let groove = NSBezierPath(roundedRect: slotRect, xRadius: 2.5, yRadius: 2.5)
            NSColor(calibratedRed: 0.80, green: 0.73, blue: 0.61, alpha: 1).setFill()
            groove.fill()
            // Punched upper lip.
            let shadow = NSBezierPath()
            shadow.move(to: NSPoint(x: slotRect.minX+0.6, y: slotRect.maxY-0.7))
            shadow.line(to: NSPoint(x: slotRect.maxX-0.6, y: slotRect.maxY-0.7))
            NSColor(calibratedRed: 0.45, green: 0.37, blue: 0.26, alpha: 0.62).setStroke()
            shadow.lineWidth = 1.1; shadow.lineCapStyle = .round; shadow.stroke()
            // Cut edge lifts lighter than the surrounding card.
            let lower = NSBezierPath()
            lower.move(to: NSPoint(x: slotRect.minX+0.6, y: slotRect.minY+0.6))
            lower.line(to: NSPoint(x: slotRect.maxX-0.6, y: slotRect.minY+0.6))
            NSColor.white.withAlphaComponent(0.92).setStroke()
            lower.lineWidth = 0.9; lower.lineCapStyle = .round; lower.stroke()
            // Fibre tick at each end, so it reads as cut rather than printed.
            for endX in [slotRect.minX+0.5, slotRect.maxX-0.5] {
                let fibre = NSBezierPath()
                fibre.move(to: NSPoint(x: endX, y: slotRect.minY+1.6))
                fibre.line(to: NSPoint(x: endX, y: slotRect.maxY-1.6))
                NSColor(calibratedRed: 0.52, green: 0.43, blue: 0.30, alpha: 0.34).setStroke()
                fibre.lineWidth = 0.7; fibre.stroke()
            }
            return
        }
        if style.isCRT {
            // A phosphor cell on the terminal's own deck: black well, thin grid
            // rule, and an unlit segment at the far end while muted.
            let well = NSBezierPath(rect: slotRect.insetBy(dx: 0, dy: 1))
            NSColor(calibratedWhite: 0.015, alpha: 1).setFill()
            well.fill()
            ThemePalette.rgb(0x2E4234).setStroke()
            well.lineWidth = 0.7; well.stroke()
            // Corner crop marks instead of a rounded outline.
            let marks = NSBezierPath()
            marks.move(to: NSPoint(x: slotRect.minX, y: slotRect.midY))
            marks.line(to: NSPoint(x: slotRect.minX+1.5, y: slotRect.midY))
            marks.move(to: NSPoint(x: slotRect.maxX-1.5, y: slotRect.midY))
            marks.line(to: NSPoint(x: slotRect.maxX, y: slotRect.midY))
            ThemePalette.rgb(0x577861).setStroke()
            marks.lineWidth = 0.6; marks.stroke()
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
        let slot = ClockSoundGeometry.slot(in: bounds)
        let face = NSRect(x: slot.minX + 1 + CGFloat(doubleValue) * ClockSoundGeometry.travel, y: bounds.midY - 4, width: 8, height: 8)
        if style.isSilicone { ClockSoftPixelSwitch.drawSiliconeKnob(face, on: doubleValue >= 0.5); return }
        if style.isBlueprint { ClockBlueprintSwitch.drawKnob(face, on: doubleValue >= 0.5); return }
        if style.isPixel { ClockSoftPixelSwitch.drawPixelKnob(face, on: doubleValue >= 0.5); return }
        if style.isPaper {
            // A moulded plastic bead, matching the lamp's collectible body rather
            // than a pencil mark: warm off-white cap over a shallow drop shadow.
            let bead = NSBezierPath(ovalIn: face.insetBy(dx: 0.4, dy: 0.4))
            NSGraphicsContext.saveGraphicsState()
            let drop = NSShadow()
            drop.shadowColor = NSColor(calibratedRed: 0.42, green: 0.34, blue: 0.22, alpha: 0.42)
            drop.shadowBlurRadius = doubleValue >= 0.5 ? 1.2 : 0.6
            drop.shadowOffset = NSSize(width: 0, height: -0.7)
            drop.set()
            NSGradient(colors: doubleValue >= 0.5
                ? [NSColor(calibratedRed: 1.0, green: 0.97, blue: 0.89, alpha: 1),
                   NSColor(calibratedRed: 0.85, green: 0.77, blue: 0.62, alpha: 1)]
                : [NSColor(calibratedRed: 0.93, green: 0.90, blue: 0.83, alpha: 1),
                   NSColor(calibratedRed: 0.76, green: 0.70, blue: 0.59, alpha: 1)])?.draw(in: bead, angle: 90)
            NSGraphicsContext.restoreGraphicsState()
            NSColor(calibratedRed: 0.44, green: 0.36, blue: 0.24, alpha: 0.55).setStroke()
            bead.lineWidth = 0.55; bead.stroke()
            return
        }
        if style.isCRT {
            // Solid phosphor block: lit while audible, dim while muted.
            let key = NSBezierPath(rect: face.insetBy(dx: 1, dy: 1))
            let lit = doubleValue >= 0.5
            ThemePalette.rgb(lit ? 0xA6FFBC : 0x3A5142).setFill()
            key.fill()
            if lit {
                ThemePalette.rgb(0xD8FFE4).setStroke()
                key.lineWidth = 0.5; key.stroke()
            }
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
    @Environment(\.clockInstrumentStyle) private var style
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if style.isPaper {
                    ClockPaperKey(pressed: configuration.isPressed || pointerPressed).clipShape(Circle())
                } else if style.isSilicone {
                    ClockSiliconeKey(shape: Circle(), pressed: configuration.isPressed || pointerPressed)
                } else if style.isPixel {
                    ClockPixelKey(pressed: configuration.isPressed || pointerPressed)
                } else if style.isBlueprint {
                    ClockBlueprintKey(shape: Circle(), pressed: configuration.isPressed || pointerPressed, centerMarks: true)
                } else if style.isCRT {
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
                            .offset(y: (configuration.isPressed || pointerPressed) ? 1 : -0.8)
                    }
                } else {
                Circle().fill(LinearGradient(stops: zip(style.colors(style.settingsFace), [0.0, 0.28, 0.65, 1.0]).map { .init(color: $0.0, location: $0.1) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(Circle().strokeBorder(Color(hex: style.settingsRim).opacity(0.65), lineWidth: 0.7))
                    .overlay(Circle().inset(by: 1).stroke(.white.opacity(style.rimLight), lineWidth: 0.5))
                    .overlay(Circle().fill(.black.opacity((configuration.isPressed || pointerPressed) ? 0.13 : 0)))
                }
            }
    }
}

struct ClockEngravedText: View {
    @Environment(\.clockInstrumentStyle) private var style
    let text: String
    var body: some View {
        Text(text).font(style.font(size: 8))
            .lineLimit(1).frame(height: 10)
            .foregroundStyle(Color(hex: style.ink))
            .shadow(color: .white.opacity(!style.isMetal ? 0 : style.engravedLight), radius: 0, y: 0.6)
            .shadow(color: .black.opacity(!style.isMetal ? 0 : 0.2), radius: 0.25, y: -0.3)
    }
}
