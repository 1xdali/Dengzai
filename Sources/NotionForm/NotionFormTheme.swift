import AppKit
import SwiftUI

// MARK: - Tactile Monochrome + Jewel Micro-Accent Design System

struct TactileMonoPalette {
    let dark: Bool
    let theme: ThemePalette?

    init(dark: Bool) {
        self.dark = dark
        self.theme = nil
    }

    init(theme: ThemePalette) {
        self.dark = theme.isDark
        self.theme = theme
    }

    var bgTop: Color { theme?.paper ?? (dark ? Color(hex: 0x111113) : Color(hex: 0xFFFFFF)) }
    var bgBottom: Color { theme?.gradientEnd ?? (dark ? Color(hex: 0x0A0A0B) : Color(hex: 0xFBFBFA)) }
    var surface: Color {
        if let theme { return theme.isDark ? Color.white.opacity(0.075) : theme.ink.opacity(0.05) }
        return dark ? Color(hex: 0x18181B) : Color(hex: 0xF4F4F3)
    }
    var surfaceElevated: Color {
        if let theme { return theme.card }
        return dark ? Color(hex: 0x242428) : Color(hex: 0xFFFFFF)
    }
    var surfaceHover: Color {
        if let theme { return theme.isDark ? Color.white.opacity(0.11) : theme.ink.opacity(0.085) }
        return dark ? Color(hex: 0x202024) : Color(hex: 0xEFEFED)
    }
    var ink: Color { theme?.ink ?? (dark ? Color(hex: 0xFAFAFA) : Color(hex: 0x111111)) }
    var inkSecondary: Color { theme.map { $0.ink.opacity(0.76) } ?? (dark ? Color(hex: 0xA1A1AA) : Color(hex: 0x57575A)) }
    var inkMuted: Color { theme?.muted ?? (dark ? Color(hex: 0x71717A) : Color(hex: 0x8A8A8E)) }
    var inkFaint: Color { theme.map { $0.muted.opacity(0.55) } ?? (dark ? Color(hex: 0x45454B) : Color(hex: 0xC2C2C6)) }
    var hairline: Color { theme.map { $0.ink.opacity($0.isDark ? 0.08 : 0.065) } ?? (dark ? Color.white.opacity(0.065) : Color.black.opacity(0.055)) }
    var border: Color { theme.map { $0.ink.opacity($0.isDark ? 0.14 : 0.10) } ?? (dark ? Color.white.opacity(0.11) : Color.black.opacity(0.085)) }
    var rim: Color { dark ? Color.white.opacity(0.12) : Color.white.opacity(0.95) }
    var primaryTop: Color { theme?.accent ?? (dark ? Color(hex: 0xFFFFFF) : Color(hex: 0x262628)) }
    var primaryBottom: Color { theme?.accent ?? (dark ? Color(hex: 0xE8E8EC) : Color(hex: 0x0E0E10)) }
    var primaryFg: Color { theme?.onAccent ?? (dark ? Color(hex: 0x09090B) : Color(hex: 0xFFFFFF)) }
    var invertedBg: Color { theme?.accent ?? (dark ? Color(hex: 0xFAFAFA) : Color(hex: 0x141416)) }
    var invertedFg: Color { theme?.onAccent ?? (dark ? Color(hex: 0x09090B) : Color(hex: 0xFFFFFF)) }
    var pillShadow: Color { dark ? Color.black.opacity(0.42) : Color.black.opacity(0.075) }

    // Restrained Jewel Micro-Accents (or Theme-Harmonized Accent when inside Creation Mode)
    var accent: Color { theme?.accent ?? (dark ? Color(hex: 0x60A5FA) : Color(hex: 0x2563EB)) }
    var amber: Color { theme?.accent ?? (dark ? Color(hex: 0xFBBF24) : Color(hex: 0xD97706)) }
    var indigo: Color { theme?.accent ?? (dark ? Color(hex: 0x818CF8) : Color(hex: 0x4F46E5)) }
    var sky: Color { theme?.accent ?? (dark ? Color(hex: 0x38BDF8) : Color(hex: 0x0284C7)) }
    var emerald: Color { theme?.accent ?? (dark ? Color(hex: 0x34D399) : Color(hex: 0x059669)) }
    var rose: Color { theme?.accent ?? (dark ? Color(hex: 0xF472B6) : Color(hex: 0xDB2777)) }
    var coral: Color { theme?.accent ?? (dark ? Color(hex: 0xFB923C) : Color(hex: 0xEA580C)) }
    var success: Color { theme?.success ?? (dark ? Color(hex: 0x4ADE80) : Color(hex: 0x15803D)) }
    var danger: Color { theme?.danger ?? (dark ? Color(hex: 0xF87171) : Color(hex: 0xDC2626)) }

    func fieldTint(_ type: NotionFieldType) -> Color {
        if let theme { return theme.accent }
        switch type {
        case .title: return accent
        case .richText: return accent
        case .number: return emerald
        case .select, .status: return indigo
        case .multiSelect: return rose
        case .date: return coral
        case .checkbox: return emerald
        case .files: return sky
        case .url, .email, .phoneNumber: return indigo
        }
    }

    func notionDot(_ name: String) -> Color {
        switch name {
        case "gray": return Color(hex: dark ? 0xA1A1AA : 0x71717A)
        case "brown": return Color(hex: dark ? 0xC49A78 : 0x8F5E3C)
        case "orange": return Color(hex: dark ? 0xFB923C : 0xEA580C)
        case "yellow": return Color(hex: dark ? 0xFACC15 : 0xCA8A04)
        case "green": return Color(hex: dark ? 0x4ADE80 : 0x16A34A)
        case "blue": return Color(hex: dark ? 0x60A5FA : 0x2563EB)
        case "purple": return Color(hex: dark ? 0xC084FC : 0x7C3AED)
        case "pink": return Color(hex: dark ? 0xF472B6 : 0xDB2777)
        case "red": return Color(hex: dark ? 0xF87171 : 0xDC2626)
        default: return inkMuted
        }
    }
}

struct TactilePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 0.76), value: configuration.isPressed)
    }
}

struct PaperFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 220
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for view in subviews {
            let sz = view.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
        return CGSize(width: maxW, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for view in subviews {
            let sz = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}
