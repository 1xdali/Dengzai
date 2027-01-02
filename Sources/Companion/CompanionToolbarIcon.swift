import SwiftUI

struct CompanionToolbarIcon: View {
    let item: CompanionItem
    let context: CompanionItemView.Context
    let asset: MarketAsset
    var muted = false
    var style: CompanionAppearanceStyle = .classic
    var body: some View {
        CompanionItemGlyph(item: item, asset: asset, size: item == .clock || context == .bar ? 17 : 15, muted: muted, style: style)
            .trayInk()
            .frame(width: item.slotWidth(), height: context == .bar ? 24 : 26)
    }
}

struct CompanionItemGlyph: View {
    let item: CompanionItem
    let asset: MarketAsset
    var size: CGFloat
    var muted = false
    var artwork: CGImage? = nil
    var style: CompanionAppearanceStyle = .classic
    var body: some View {
        switch item {
        case .market: NotchPixelAssetIcon(asset: asset, size: size + 2, artwork: artwork)
        case .aiUsage: AIProviderBadge(provider: AIUsageStore.shared.selectedProvider, size: size + 2)
        case .weather: Image(systemName: "cloud.sun.fill").symbolRenderingMode(.hierarchical).font(.system(size: size - 1))
        case .stock: Image(systemName: "chart.line.uptrend.xyaxis").font(.system(size: size - 1.5, weight: .semibold))
        case .fx: Image(systemName: "dollarsign.arrow.circlepath").font(.system(size: size - 1.5, weight: .medium))
        case .countdown: Image(systemName: "hourglass").font(.system(size: size - 1.5, weight: .medium))
        case .hydration: Image(systemName: "drop.fill").font(.system(size: size - 1.5, weight: .medium))
        case .nowPlaying: Image(systemName: "music.note").font(.system(size: size - 1))
        case .musicControls: PhosphorIcon("play", size: size)
        case .time:
            Text("9:41")
                .font(.system(size: size * 0.9, weight: .semibold, design: .monospaced))
                .fixedSize()
                .accessibilityHidden(true)
        case .audioOutput: CompanionAudioOutputGlyph(size: size - 0.5, multiActive: CompanionAudioOutputStore.shared.isMultiOutputActive, style: style)
        case .sound: outline(muted ? "speaker-slash" : "speaker-high", extent: size - 1.5)
        case .keepAwake: CompanionKeepAwakeGlyph(size: size - 0.5, active: KeepAwakeController.shared.enabled, style: style)
        case .temporaryHide: CompanionTemporaryHideGlyph(size: size - 0.5, style: style)
        case .notionForm: CompanionNotionFormGlyph(size: size - 0.5)
        case .cardToaster: CompanionCardToasterGlyph(size: size - 0.5)
        case .settings: outline("gear", extent: size - 0.5)
        case .clock: FloatingClockIcon(size: size)
        case .write: CompanionPencilGlyph(extent: size - 1.5)
        }
    }
}

struct CompanionPencilGlyph: View {
    let extent: CGFloat
    var hovered: Bool = false
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Capsule()
                .frame(width: hovered ? extent * 0.42 : 0, height: 1.25)
                .opacity(hovered ? 0.9 : 0)
                .offset(x: 0.6, y: 0.5)
            outline("pencil-simple", extent: extent)
                .rotationEffect(.degrees(hovered ? -6 : 0), anchor: .bottomLeading)
                .offset(x: hovered ? 2.2 : 0, y: hovered ? -0.5 : 0)
        }
        .frame(width: extent, height: extent, alignment: .bottomLeading)
    }
}

private func outline(_ name: String, extent: CGFloat) -> some View {
    let source = PhosphorShape(name: name).path(in: CGRect(x: 0, y: 0, width: 256, height: 256))
    let bounds = source.cgPath.boundingBoxOfPath
    let scale = extent / max(bounds.width, bounds.height)
    return source
        .offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        .applying(CGAffineTransform(scaleX: scale, y: scale))
        .fill()
        .frame(width: bounds.width * scale, height: bounds.height * scale)
        .accessibilityHidden(true)
}

struct CompanionNotionFormGlyph: View {
    let size: CGFloat
    var hovered: Bool = false
    var body: some View {
        let side = size * 0.94
        let radius = side * 0.22
        let stroke = max(1.05, side * 0.078)
        let inner = max(0.95, side * 0.068)
        let headerY = side * 0.34
        let colX = side * 0.38
        let rightSpan = side - colX
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.primary.opacity(hovered ? 0.28 : 0.18)).frame(width: side, height: headerY)
            Rectangle().frame(width: side - stroke * 1.4, height: inner).offset(x: stroke * 0.7, y: headerY)
            Rectangle().frame(width: inner, height: side - headerY - stroke * 0.9).offset(x: colX, y: headerY)
            Capsule()
                .frame(width: rightSpan * (hovered ? 0.66 : 0.48), height: inner)
                .offset(x: colX + rightSpan * 0.17, y: headerY + (side - headerY) * 0.33)
            Capsule()
                .frame(width: rightSpan * (hovered ? 0.56 : 0.34), height: inner)
                .offset(x: colX + rightSpan * 0.17, y: headerY + (side - headerY) * 0.65)
            RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(lineWidth: stroke)
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct CompanionCardToasterGlyph: View {
    let size: CGFloat
    var body: some View {
        let side = size * 0.94
        let stroke = max(1.05, side * 0.078)
        let inner = max(0.95, side * 0.068)
        let cardW = side * 0.62
        let cardH = side * 0.56
        let bodyH = side * 0.48
        ZStack(alignment: .bottom) {
            // Popped card peeking above the toaster slot
            RoundedRectangle(cornerRadius: side * 0.12, style: .continuous)
                .strokeBorder(lineWidth: stroke)
                .overlay(alignment: .top) {
                    VStack(spacing: inner * 1.4) {
                        Capsule().frame(width: cardW * 0.52, height: inner)
                        Capsule().frame(width: cardW * 0.36, height: inner).opacity(0.65)
                    }
                    .padding(.top, stroke * 1.9)
                }
                .frame(width: cardW, height: cardH)
                .offset(y: -bodyH + stroke * 0.9)

            // Toaster lower body
            RoundedRectangle(cornerRadius: side * 0.18, style: .continuous)
                .fill(.primary.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: side * 0.18, style: .continuous)
                        .strokeBorder(lineWidth: stroke)
                )
                .overlay(alignment: .leading) {
                    Circle().frame(width: inner * 1.6, height: inner * 1.6)
                        .padding(.leading, side * 0.18)
                }
                .overlay(alignment: .trailing) {
                    Capsule().frame(width: side * 0.24, height: inner * 1.1)
                        .padding(.trailing, side * 0.16)
                }
                .frame(width: side, height: bodyH)
        }
        .frame(width: side, height: side, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// Display keep-awake glyph tailored to Classic (pixel), Braun Charcoal (dot-matrix + vermilion), and Obsidian Glass.
struct CompanionKeepAwakeGlyph: View {
    let size: CGFloat
    var active: Bool = false
    var style: CompanionAppearanceStyle = .classic

    private static let frameRows: [String] = [
        "111111111",
        "100000001",
        "100000001",
        "100000001",
        "100000001",
        "111111111",
        "000010000",
        "001111100"
    ]

    private static let dotRows: [String] = [
        "000000000",
        "000000000",
        "000111000",
        "000111000",
        "000000000",
        "000000000",
        "000000000",
        "000000000"
    ]

    var body: some View {
        Group {
            switch style {
            case .classic:
                ZStack {
                    if active {
                        PixelMatrixShape(rows: Self.frameRows, dotMatrix: false)
                            .fill(Color(hex: 0xFBBF24))
                        PixelMatrixShape(rows: Self.dotRows, dotMatrix: false)
                            .fill(Color(hex: 0xFDE68A))
                    } else {
                        PixelMatrixShape(rows: Self.frameRows, dotMatrix: false)
                            .fill(.primary)
                    }
                }
            case .braunCharcoal:
                ZStack {
                    PixelMatrixShape(rows: Self.frameRows, dotMatrix: true)
                        .fill(Color(hex: 0xF2F0E8).opacity(active ? 0.96 : 0.85))
                    if active {
                        PixelMatrixShape(rows: Self.dotRows, dotMatrix: true)
                            .fill(Color(hex: 0xF04A1A))
                    }
                }
            case .obsidianGlass:
                let w = size * 0.96, h = size * 0.64, stroke = max(1.15, size * 0.08), radius = size * 0.16
                VStack(spacing: max(1.2, size * 0.08)) {
                    ZStack {
                        if active {
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(LinearGradient(colors: [Color(hex: 0xFDE68A).opacity(0.34), Color(hex: 0xF59E0B).opacity(0.16)], startPoint: .top, endPoint: .bottom))
                            Circle().fill(Color(hex: 0xFBBF24)).frame(width: max(3.4, size * 0.23), height: max(3.4, size * 0.23))
                        }
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(active ? Color(hex: 0xFBBF24) : Color.white.opacity(0.92), lineWidth: stroke)
                    }
                    .frame(width: w, height: h)
                    Capsule(style: .continuous)
                        .fill(active ? Color(hex: 0xFBBF24).opacity(0.92) : Color.white.opacity(0.92))
                        .frame(width: w * 0.44, height: stroke)
                }
                .shadow(color: .black.opacity(0.38), radius: 1.5, y: 0.6)
            }
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.16), value: active)
        .accessibilityHidden(true)
    }
}

struct CompanionKeepAwakeButton: View {
    let context: CompanionItemView.Context
    var style: CompanionAppearanceStyle = .classic
    @ObservedObject private var keepAwake = KeepAwakeController.shared

    var body: some View {
        let active = keepAwake.enabled
        let iconSize: CGFloat = context == .bar ? 16.5 : 15
        let tooltip = active ? L("防休眠已开启 · 点按关闭") : L("防休眠已关闭 · 点按保持常亮")

        Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                keepAwake.enabled.toggle()
            }
        } label: {
            CompanionKeepAwakeGlyph(size: iconSize, active: active, style: style)
                .trayInk()
                .frame(width: CompanionItem.keepAwake.slotWidth(), height: context == .bar ? 24 : 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(CompanionPressStyle())
        .accessibilityLabel(L("防休眠"))
        .accessibilityValue(active ? L("开") : L("关"))
        .help(tooltip)
    }
}

struct CompanionTemporaryHideGlyph: View {
    let size: CGFloat
    var style: CompanionAppearanceStyle = .classic

    // Cute sleepy closed-eye with 3 tiny lashes (compact 9×5, lighter than keepAwake)
    private static let rows: [String] = [
        "100000001",
        "011000110",
        "000111000",
        "001010100",
        "010010010"
    ]

    var body: some View {
        let w = size * 0.76
        let h = size * 0.50
        Group {
            switch style {
            case .classic:
                PixelMatrixShape(rows: Self.rows, dotMatrix: false)
                    .fill(.primary)
                    .frame(width: w, height: h)
            case .braunCharcoal:
                PixelMatrixShape(rows: Self.rows, dotMatrix: true)
                    .fill(Color(hex: 0xF2F0E8).opacity(0.92))
                    .frame(width: w, height: h)
            case .obsidianGlass:
                SleepyEyelidShape()
                    .stroke(
                        Color.white.opacity(0.92),
                        style: StrokeStyle(lineWidth: max(1.25, size * 0.088), lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: w, height: size * 0.54)
                    .shadow(color: .black.opacity(0.38), radius: 1.4, y: 0.5)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct SleepyEyelidShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let left = CGPoint(x: rect.minX + 0.5, y: rect.minY + rect.height * 0.14)
        let right = CGPoint(x: rect.maxX - 0.5, y: rect.minY + rect.height * 0.14)
        let control = CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.92)
        path.move(to: left)
        path.addQuadCurve(to: right, control: control)

        // 3 tiny cute lashes along the lower curve
        let lashLen = rect.height * 0.34
        let midBottom = CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.56)
        path.move(to: midBottom)
        path.addLine(to: CGPoint(x: midBottom.x, y: min(rect.maxY, midBottom.y + lashLen)))

        let leftLashStart = CGPoint(x: rect.minX + rect.width * 0.25, y: rect.minY + rect.height * 0.44)
        path.move(to: leftLashStart)
        path.addLine(to: CGPoint(x: leftLashStart.x - rect.width * 0.09, y: min(rect.maxY, leftLashStart.y + lashLen * 0.85)))

        let rightLashStart = CGPoint(x: rect.maxX - rect.width * 0.25, y: rect.minY + rect.height * 0.44)
        path.move(to: rightLashStart)
        path.addLine(to: CGPoint(x: rightLashStart.x + rect.width * 0.09, y: min(rect.maxY, rightLashStart.y + lashLen * 0.85)))
        return path
    }
}
