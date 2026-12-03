import AppKit
import ImageIO
import UniformTypeIdentifiers
import SwiftUI

enum SpecimenPalette {
    static let paper = Color(hex: 0xF8F8F4)
    static let paperEdge = Color(hex: 0xE6E5DF)
    static let gridTint = Color(hex: 0xD6E2F5)
    static let ink = Color(hex: 0x111112)
    static let bodyInk = Color(hex: 0x525257)
    static let muted = Color(hex: 0x7A7A76)
    static let hairline = Color(hex: 0x111112).opacity(0.10)
    static let vermilion = Color(hex: 0xF04A1A)
    static let exportMat = Color(hex: 0xECEBE5)
    static let receiptPaper = Color(hex: 0xF5F6F3)
    static let receiptInk = Color(hex: 0x1E1F22)
    static let receiptRule = Color(hex: 0x1E1F22).opacity(0.28)
    static let telemetryBase = Color(hex: 0x141517)
    static let telemetryWell = Color(hex: 0x0B0C0E)
    static let telemetryAmber = Color(hex: 0xFFB84D)
    static let telemetryAmberBg = Color(hex: 0x2A1D0D)
    static let telemetryMuted = Color(hex: 0x8B909B)
    static let telemetryHairline = Color.white.opacity(0.11)
    static let filmBase = Color(hex: 0x161618)
    static let filmGold = Color(hex: 0xE4A23C)
    static let filmCream = Color(hex: 0xF6F4EC)
    static let passPaper = Color(hex: 0xF8F7F2)
    static let passBorder = Color(hex: 0x18181A).opacity(0.24)
}

/// 5 种藏品小卡统一视图（实时展示启用 Metal 单纹理缓存，导出 @3x 保持矢量锐度）。
struct SpecimenCardView: View, Equatable {
    let serialText: String
    let dateText: String
    let timeText: String
    let text: String
    let images: [NSImage]
    var style: CardStyle = .specimen
    var width: CGFloat = 256
    var isExport: Bool = false
    var lexiconRevision: Int = 0

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.serialText == rhs.serialText && lhs.dateText == rhs.dateText && lhs.timeText == rhs.timeText
            && lhs.text == rhs.text && lhs.style == rhs.style && lhs.width == rhs.width
            && lhs.isExport == rhs.isExport && lhs.lexiconRevision == rhs.lexiconRevision
            && lhs.images.count == rhs.images.count && zip(lhs.images, rhs.images).allSatisfy { $0 === $1 }
    }

    private var paragraphs: [String] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private var bodyFontSize: CGFloat { isExport ? 15.5 : 12.5 }

    var body: some View {
        Group {
            switch style {
            case .specimen: specimenBody
            case .receipt: receiptBody
            case .telemetry: telemetryBody
            case .film: filmBody
            case .boardingPass: boardingPassBody
            }
        }
        .modifier(SpecimenMetalRasterizer(enabled: !isExport))
        .preferredColorScheme(style == .telemetry ? .dark : .light)
    }

    // MARK: - 1. 印刷标本

    private var specimenBody: some View {
        let p = paragraphs, hInset: CGFloat = isExport ? 26 : 18, radius: CGFloat = isExport ? 0 : 12
        return ZStack {
            SpecimenPalette.paper
            SpecimenPixelGridBackdrop(cell: isExport ? 18 : 14).allowsHitTesting(false)
            SpecimenCornerMarks(inset: isExport ? 10 : 7.5, size: isExport ? 6.5 : 5.5).allowsHitTesting(false)
            VStack {
                HStack {
                    Spacer(minLength: 0)
                    Text("SPECIMEN")
                        .font(.system(size: isExport ? 7.5 : 6.5, weight: .semibold, design: .monospaced))
                        .tracking(1.6).foregroundStyle(SpecimenPalette.ink.opacity(0.28))
                        .rotationEffect(.degrees(90)).fixedSize()
                        .frame(width: isExport ? 14 : 10, height: isExport ? 62 : 52)
                        .padding(.top, isExport ? 32 : 24).padding(.trailing, isExport ? 4 : 2)
                }
                Spacer(minLength: 0)
            }.allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 0) {
                if !images.isEmpty {
                    SpecimenPhotoGrid(images: images, containerWidth: max(120, width - hInset * 2), isExport: isExport)
                        .padding(.bottom, isExport ? 16 : 12)
                }
                HStack(spacing: 8) {
                    Text("SPECIMEN // \(serialText)")
                        .font(.system(size: isExport ? 10.5 : 8, weight: .bold, design: .monospaced))
                        .tracking(isExport ? 1.0 : 0.6).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(.white)
                        .padding(.horizontal, isExport ? 8.5 : 6).padding(.vertical, isExport ? 4 : 3)
                        .background(SpecimenPalette.vermilion, in: RoundedRectangle(cornerRadius: 2.5, style: .continuous))
                    Spacer(minLength: 0)
                    cardCountMeta(color: SpecimenPalette.muted, slashColor: SpecimenPalette.ink.opacity(0.42))
                }.padding(.bottom, isExport ? 14 : 10)
                highlightedBody(paragraphs: p, darkSurface: false).padding(.bottom, p.isEmpty ? 0 : (isExport ? 20 : 14))
                Rectangle().fill(SpecimenPalette.hairline).frame(height: 0.75).padding(.bottom, isExport ? 9 : 6.5)
                standardFooter(dateColor: SpecimenPalette.muted, brandColor: SpecimenPalette.ink.opacity(0.68))
            }
            .padding(.top, isExport ? 26 : 18).padding(.bottom, isExport ? 22 : 15).padding(.horizontal, hInset)
        }
        .frame(width: width)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay {
            if !isExport {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(SpecimenPalette.ink.opacity(0.10), lineWidth: 0.8)
            }
        }
    }

    // MARK: - 2. 热敏小票

    private var receiptBody: some View {
        let p = paragraphs, toothH: CGFloat = isExport ? 6 : 4.5, inset: CGFloat = isExport ? 24 : 16
        let shape = ReceiptSerratedShape(toothWidth: isExport ? 12 : 9, toothHeight: toothH)
        return ZStack {
            SpecimenPalette.receiptPaper
            VStack(alignment: .leading, spacing: 0) {
                if !images.isEmpty {
                    SpecimenPhotoGrid(images: images, containerWidth: max(120, width - inset * 2 - (isExport ? 12 : 8)), isExport: isExport)
                        .padding(isExport ? 6 : 4)
                        .overlay(RoundedRectangle(cornerRadius: 2).stroke(SpecimenPalette.receiptRule, style: StrokeStyle(lineWidth: 0.9, dash: [4, 3])))
                        .padding(.bottom, isExport ? 14 : 10)
                }
                dashedRule.padding(.bottom, 2)
                dashedRule.padding(.bottom, isExport ? 8 : 6)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("RECEIPT // \(serialText)")
                        .font(.system(size: isExport ? 12 : 9.5, weight: .bold, design: .monospaced))
                        .tracking(0.8).foregroundStyle(SpecimenPalette.receiptInk).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    cardCountMeta(color: SpecimenPalette.muted, slashColor: SpecimenPalette.muted)
                }.padding(.bottom, isExport ? 8 : 6)
                dashedRule.padding(.bottom, isExport ? 13 : 9)
                highlightedBody(paragraphs: p, darkSurface: false).padding(.bottom, p.isEmpty ? 0 : (isExport ? 16 : 12))
                dashedRule.padding(.bottom, isExport ? 9 : 6.5)
                standardFooter(dateColor: SpecimenPalette.receiptInk.opacity(0.75), brandColor: SpecimenPalette.receiptInk)
                    .padding(.bottom, isExport ? 10 : 7)
                ReceiptBarcodeView(seed: "\(serialText)-\(dateText)-\(timeText)").frame(height: isExport ? 26 : 19)
            }
            .padding(.horizontal, inset)
            .padding(.top, toothH + (isExport ? 18 : 13)).padding(.bottom, toothH + (isExport ? 16 : 12))
        }
        .frame(width: width)
        .overlay { if !isExport { shape.stroke(SpecimenPalette.ink.opacity(0.10), lineWidth: 1.0) } }
        .clipShape(shape)
    }

    // MARK: - 3. 暗黑金融终端

    private var telemetryBody: some View {
        let p = paragraphs, radius: CGFloat = isExport ? 14 : 12, inset: CGFloat = isExport ? 26 : 18
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack {
            LinearGradient(colors: [Color(hex: 0x1A1C1F), SpecimenPalette.telemetryBase, Color(hex: 0x101113)], startPoint: .top, endPoint: .bottom)
            TelemetryRulerMarks(inset: isExport ? 8 : 5.5).allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 0) {
                if !images.isEmpty {
                    SpecimenPhotoGrid(images: images, containerWidth: max(120, width - inset * 2 - (isExport ? 10 : 6)), isExport: isExport)
                        .padding(isExport ? 5 : 3)
                        .background(RoundedRectangle(cornerRadius: isExport ? 7 : 5, style: .continuous).fill(SpecimenPalette.telemetryWell))
                        .overlay(RoundedRectangle(cornerRadius: isExport ? 7 : 5, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))
                        .padding(.bottom, isExport ? 16 : 12)
                }
                HStack(spacing: 8) {
                    Text("TELEMETRY // \(serialText)")
                        .font(.system(size: isExport ? 10 : 7.8, weight: .bold, design: .monospaced))
                        .tracking(isExport ? 1.0 : 0.6).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(SpecimenPalette.telemetryAmber)
                        .padding(.horizontal, isExport ? 9 : 6.5).padding(.vertical, isExport ? 4 : 3)
                        .background(SpecimenPalette.telemetryAmberBg, in: Capsule(style: .continuous))
                        .overlay(Capsule(style: .continuous).strokeBorder(SpecimenPalette.telemetryAmber.opacity(0.42), lineWidth: 0.7))
                    Spacer(minLength: 0)
                    HStack(spacing: 5) {
                        cardCountMeta(color: SpecimenPalette.telemetryMuted, slashColor: SpecimenPalette.telemetryMuted)
                        Circle().fill(SpecimenPalette.telemetryAmber).frame(width: isExport ? 5 : 4, height: isExport ? 5 : 4)
                            .shadow(color: SpecimenPalette.telemetryAmber.opacity(0.85), radius: 2.5)
                    }
                }.padding(.bottom, isExport ? 14 : 10)
                highlightedBody(paragraphs: p, darkSurface: true).padding(.bottom, p.isEmpty ? 0 : (isExport ? 20 : 14))
                Rectangle().fill(SpecimenPalette.telemetryHairline).frame(height: 0.75).padding(.bottom, isExport ? 9 : 6.5)
                standardFooter(dateColor: SpecimenPalette.telemetryMuted, brandColor: Color.white.opacity(0.88))
            }
            .padding(.top, isExport ? 24 : 17).padding(.bottom, isExport ? 20 : 14).padding(.horizontal, inset)
        }
        .frame(width: width)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.05), .black.opacity(0.45)], startPoint: .top, endPoint: .bottom), lineWidth: 0.9)
        }
    }

    // MARK: - 4. 35mm 胶片负片

    private var filmBody: some View {
        let p = paragraphs, railW: CGFloat = isExport ? 30 : 21, radius: CGFloat = isExport ? 5 : 8
        let innerW = max(110, width - railW * 2 - (isExport ? 8 : 6))
        let shape = FilmStripShape(cornerRadius: radius, isExport: isExport)
        return ZStack {
            SpecimenPalette.filmBase
            HStack(spacing: 0) {
                FilmSprocketRail(isExport: isExport, leadingSide: true).frame(width: railW)
                Spacer(minLength: 0)
                FilmSprocketRail(isExport: isExport, leadingSide: false).frame(width: railW)
            }.allowsHitTesting(false)

            VStack(alignment: .leading, spacing: isExport ? 10 : 7.5) {
                if !images.isEmpty {
                    SpecimenPhotoGrid(images: images, containerWidth: innerW - (isExport ? 10 : 8), isExport: isExport)
                        .padding(isExport ? 5 : 4)
                        .background(SpecimenPalette.filmCream, in: RoundedRectangle(cornerRadius: isExport ? 5 : 4, style: .continuous))
                }
                HStack(spacing: 6) {
                    Text("FRAME // \(serialText)")
                        .font(.system(size: isExport ? 10 : 7.8, weight: .bold, design: .monospaced))
                        .tracking(0.8).foregroundStyle(SpecimenPalette.filmBase).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    cardCountMeta(color: SpecimenPalette.filmBase.opacity(0.82), slashColor: SpecimenPalette.filmBase.opacity(0.82))
                }
                .padding(.horizontal, isExport ? 9 : 7).padding(.vertical, isExport ? 4.5 : 3.5)
                .background(SpecimenPalette.filmGold, in: RoundedRectangle(cornerRadius: 3.5, style: .continuous))

                VStack(alignment: .leading, spacing: 0) {
                    highlightedBody(paragraphs: p, darkSurface: false).padding(.bottom, p.isEmpty ? 0 : (isExport ? 14 : 10))
                    Rectangle().fill(SpecimenPalette.hairline).frame(height: 0.75).padding(.bottom, isExport ? 7 : 5.5)
                    standardFooter(dateColor: SpecimenPalette.muted, brandColor: SpecimenPalette.ink.opacity(0.75))
                }
                .padding(.horizontal, isExport ? 12 : 9).padding(.vertical, isExport ? 12 : 9)
                .background(SpecimenPalette.filmCream, in: RoundedRectangle(cornerRadius: isExport ? 5 : 4, style: .continuous))
            }
            .padding(.horizontal, railW + (isExport ? 4 : 3)).padding(.vertical, isExport ? 16 : 11)
        }
        .frame(width: width)
        .overlay { if !isExport { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 0.7) } }
        .clipShape(shape, style: FillStyle(eoFill: true))
    }

    // MARK: - 5. 瑞士登机存根

    private var boardingPassBody: some View {
        let p = paragraphs, stubH: CGFloat = isExport ? 64 : 46, notchR: CGFloat = isExport ? 9 : 6.5, inset: CGFloat = isExport ? 24 : 16
        let shape = BoardingPassTicketShape(cornerRadius: 12, notchRadius: notchR, notchYFromBottom: stubH + 0.5)
        return ZStack {
            SpecimenPalette.passPaper
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    if !images.isEmpty {
                        SpecimenPhotoGrid(images: images, containerWidth: max(120, width - inset * 2), isExport: isExport)
                            .padding(.bottom, isExport ? 14 : 10)
                    }
                    VStack(spacing: 0) {
                        Rectangle().fill(SpecimenPalette.passBorder).frame(height: 0.85)
                        HStack(spacing: 0) {
                            Text("PASS // \(serialText)")
                                .font(.system(size: isExport ? 12 : 9.2, weight: .bold, design: .monospaced))
                                .tracking(0.6).foregroundStyle(SpecimenPalette.ink).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                                .padding(.vertical, isExport ? 7 : 5)
                            Spacer(minLength: 6)
                            Rectangle().fill(SpecimenPalette.passBorder).frame(width: 0.75, height: isExport ? 26 : 20)
                            Text(images.isEmpty ? "TEXT" : String(format: "%02d IMG", images.count))
                                .font(.system(size: isExport ? 9 : 7.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(SpecimenPalette.ink.opacity(0.75)).padding(.horizontal, isExport ? 9 : 6)
                            Rectangle().fill(SpecimenPalette.passBorder).frame(width: 0.75, height: isExport ? 26 : 20)
                            Text("1/1").font(.system(size: isExport ? 9 : 7.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(SpecimenPalette.muted).padding(.leading, isExport ? 9 : 6)
                        }
                        Rectangle().fill(SpecimenPalette.passBorder).frame(height: 0.85)
                    }.padding(.bottom, isExport ? 14 : 10)
                    highlightedBody(paragraphs: p, darkSurface: false)
                }
                .padding(.horizontal, inset).padding(.top, isExport ? 22 : 16).padding(.bottom, isExport ? 18 : 13)

                dashedRule.padding(.horizontal, notchR + 4)

                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: isExport ? 5 : 3.5) {
                        HStack(spacing: 4.5) {
                            Circle().fill(SpecimenPalette.vermilion).frame(width: isExport ? 6 : 4.5, height: isExport ? 6 : 4.5)
                            Text("Delight").font(.system(size: isExport ? 11 : 9, weight: .bold, design: .monospaced))
                                .tracking(0.8).foregroundStyle(SpecimenPalette.ink)
                        }
                        Text("\(dateText)  \(timeText)")
                            .font(.system(size: isExport ? 9.5 : 7.8, weight: .medium, design: .monospaced))
                            .tracking(0.5).foregroundStyle(SpecimenPalette.muted)
                    }
                    Spacer(minLength: 0)
                    ReceiptBarcodeView(seed: "PASS-\(serialText)").frame(width: isExport ? 76 : 56, height: isExport ? 24 : 18)
                }
                .padding(.horizontal, inset).frame(height: stubH)
            }
        }
        .frame(width: width)
        .overlay { if !isExport { shape.stroke(SpecimenPalette.ink.opacity(0.12), lineWidth: 1.0) } }
        .clipShape(shape)
    }

    // MARK: - 共享基础部件（零 GeometryReader 开销）

    private var dashedRule: some View {
        HorizontalLine()
            .stroke(SpecimenPalette.receiptRule, style: StrokeStyle(lineWidth: 0.9, dash: [3.5, 2.5]))
            .frame(height: 1)
    }

    private func cardCountMeta(color: Color, slashColor: Color) -> some View {
        HStack(spacing: 5) {
            if !images.isEmpty { Text(String(format: "%02d IMG", images.count)) }
            Text("1/1").foregroundStyle(slashColor)
        }
        .font(.system(size: isExport ? 9.5 : 8, weight: .semibold, design: .monospaced))
        .tracking(0.8).foregroundStyle(color)
    }

    @ViewBuilder
    private func highlightedBody(paragraphs: [String], darkSurface: Bool) -> some View {
        if !paragraphs.isEmpty {
            VStack(alignment: .leading, spacing: isExport ? 10 : 7) {
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(SpecimenTextHighlighter.attributedString(for: paragraph, fontSize: bodyFontSize, darkSurface: darkSurface))
                        .lineSpacing(isExport ? 6 : 4.2).fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Spacer(minLength: isExport ? 14 : 8)
        }
    }

    private func standardFooter(dateColor: Color, brandColor: Color) -> some View {
        HStack(alignment: .center) {
            Text("\(dateText)  \(timeText)")
                .font(.system(size: isExport ? 9.5 : 8, weight: .medium, design: .monospaced))
                .tracking(0.6).foregroundStyle(dateColor)
            Spacer(minLength: 0)
            HStack(spacing: 4.5) {
                Circle().fill(SpecimenPalette.vermilion).frame(width: isExport ? 5 : 4, height: isExport ? 5 : 4)
                Text("Delight").font(.system(size: isExport ? 10 : 8.5, weight: .semibold, design: .monospaced))
                    .tracking(0.8).foregroundStyle(brandColor)
            }
        }
    }
}

private struct HorizontalLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path(); p.move(to: CGPoint(x: rect.minX, y: rect.midY)); p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)); return p
    }
}

private struct SpecimenMetalRasterizer: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View { if enabled { content.drawingGroup() } else { content } }
}

/// 5 种卡片统一轮廓 Shape
struct CardSilhouetteShape: Shape {
    let style: CardStyle
    var isExport: Bool = false

    func path(in rect: CGRect) -> Path {
        switch style {
        case .specimen, .telemetry:
            return RoundedRectangle(cornerRadius: isExport ? (style == .telemetry ? 14 : 0) : 12, style: .continuous).path(in: rect)
        case .receipt:
            return ReceiptSerratedShape(toothWidth: isExport ? 12 : 9, toothHeight: isExport ? 6 : 4.5).path(in: rect)
        case .film:
            return FilmStripShape(cornerRadius: isExport ? 5 : 8, isExport: isExport).path(in: rect)
        case .boardingPass:
            return BoardingPassTicketShape(cornerRadius: 12, notchRadius: isExport ? 9 : 6.5, notchYFromBottom: (isExport ? 64 : 46) + 0.5).path(in: rect)
        }
    }
}

struct FilmStripShape: Shape {
    let cornerRadius: CGFloat
    let isExport: Bool

    func path(in rect: CGRect) -> Path {
        var path = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: rect)
        let railW: CGFloat = isExport ? 30 : 21, holeW: CGFloat = isExport ? 11 : 8, holeH: CGFloat = isExport ? 15 : 10.5
        let r: CGFloat = isExport ? 2.4 : 1.8, step: CGFloat = isExport ? 26 : 18.5
        let lx = rect.minX + (railW - holeW) * 0.5 + 1.5, rx = rect.maxX - railW + (railW - holeW) * 0.5 - 1.5
        var y = rect.minY + (isExport ? 12 : 9)
        while y + holeH < rect.maxY - 6 {
            path.addRoundedRect(in: CGRect(x: lx, y: y, width: holeW, height: holeH), cornerSize: CGSize(width: r, height: r))
            path.addRoundedRect(in: CGRect(x: rx, y: y, width: holeW, height: holeH), cornerSize: CGSize(width: r, height: r))
            y += step
        }
        return path
    }
}

struct ReceiptSerratedShape: Shape {
    let toothWidth: CGFloat
    let toothHeight: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let count = max(8, Int(round(rect.width / toothWidth))), step = rect.width / CGFloat(count)
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + toothHeight))
        for i in 0..<count {
            p.addLine(to: CGPoint(x: rect.minX + (CGFloat(i) + 0.5) * step, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.minX + CGFloat(i + 1) * step, y: rect.minY + toothHeight))
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - toothHeight))
        for i in (0..<count).reversed() {
            p.addLine(to: CGPoint(x: rect.minX + (CGFloat(i) + 0.5) * step, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX + CGFloat(i) * step, y: rect.maxY - toothHeight))
        }
        p.closeSubpath()
        return p
    }
}

struct BoardingPassTicketShape: Shape {
    let cornerRadius: CGFloat
    let notchRadius: CGFloat
    let notchYFromBottom: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = min(cornerRadius, min(rect.width, rect.height) * 0.25)
        let ny = max(rect.minY + r + notchRadius + 4, rect.maxY - notchYFromBottom)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX, y: ny - notchRadius))
        p.addArc(center: CGPoint(x: rect.maxX, y: ny), radius: notchRadius, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: true)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX, y: ny + notchRadius))
        p.addArc(center: CGPoint(x: rect.minX, y: ny), radius: notchRadius, startAngle: .degrees(90), endAngle: .degrees(-90), clockwise: true)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

struct ReceiptBarcodeView: View {
    let seed: String
    var body: some View {
        Canvas { ctx, size in
            var h: UInt64 = 14695981039346656037
            for b in seed.utf8 { h ^= UInt64(b); h &*= 1099511628211 }
            var x: CGFloat = 0
            let unit = max(1.1, size.width / 82)
            while x < size.width - unit {
                h = h &* 6364136223846793005 &+ 1442695040888963407
                let bar = CGFloat((h >> 32) % 3 + 1), gap = CGFloat((h >> 40) % 2 + 1)
                let w = min(bar * unit, size.width - x)
                ctx.fill(Path(CGRect(x: x, y: 0, width: w, height: size.height)), with: .color(SpecimenPalette.receiptInk.opacity(0.88)))
                x += (bar + gap) * unit
            }
        }
    }
}

struct TelemetryRulerMarks: View {
    let inset: CGFloat
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 24, i = 0
            while y < size.height - 24 {
                let len: CGFloat = (i % 5 == 0) ? 5.5 : 3.0, a = (i % 5 == 0) ? 0.24 : 0.12
                ctx.fill(Path(CGRect(x: inset, y: y, width: len, height: 0.75)), with: .color(.white.opacity(a)))
                ctx.fill(Path(CGRect(x: size.width - inset - len, y: y, width: len, height: 0.75)), with: .color(.white.opacity(a)))
                y += 11; i += 1
            }
            let d: CGFloat = 3.2
            for pt in [CGPoint(x: inset + 2, y: inset + 2), CGPoint(x: size.width - inset - d - 2, y: inset + 2),
                       CGPoint(x: inset + 2, y: size.height - inset - d - 2), CGPoint(x: size.width - inset - d - 2, y: size.height - inset - d - 2)] {
                ctx.fill(Path(ellipseIn: CGRect(origin: pt, size: CGSize(width: d, height: d))), with: .color(.white.opacity(0.16)))
            }
        }
    }
}

struct FilmSprocketRail: View {
    let isExport: Bool
    let leadingSide: Bool
    var body: some View {
        VStack {
            Text("DELIGHT 400")
                .font(.system(size: isExport ? 6.5 : 5, weight: .bold, design: .monospaced))
                .tracking(0.8).foregroundStyle(SpecimenPalette.filmGold.opacity(0.82))
                .rotationEffect(.degrees(leadingSide ? -90 : 90)).fixedSize()
                .frame(width: isExport ? 10 : 8, height: isExport ? 58 : 44).padding(.top, isExport ? 22 : 16)
            Spacer(minLength: 0)
        }.offset(x: leadingSide ? -(isExport ? 9 : 6.5) : (isExport ? 9 : 6.5))
    }
}

struct SpecimenPhotoGrid: View {
    let images: [NSImage]
    let containerWidth: CGFloat
    var isExport: Bool = false

    private var gutter: CGFloat { isExport ? 6 : 4 }
    private var radius: CGFloat { isExport ? 4 : 3.5 }

    var body: some View {
        switch images.count {
        case 1: tile(images[0], maxW: containerWidth, maxH: isExport ? 440 : 220)
        case 2:
            VStack(spacing: gutter) {
                tile(images[0], maxW: containerWidth, maxH: isExport ? 280 : 148)
                tile(images[1], maxW: containerWidth, maxH: isExport ? 280 : 148)
            }
        case 3:
            let half = max(40, (containerWidth - gutter) * 0.5)
            VStack(spacing: gutter) {
                tile(images[0], maxW: containerWidth, maxH: isExport ? 260 : 138)
                HStack(spacing: gutter) {
                    tile(images[1], maxW: half, maxH: isExport ? 200 : 108)
                    tile(images[2], maxW: half, maxH: isExport ? 200 : 108)
                }
            }
        default: EmptyView()
        }
    }

    private func tile(_ image: NSImage, maxW: CGFloat, maxH: CGFloat) -> some View {
        let ratio = image.size.height > 0 ? max(0.25, min(4.0, image.size.width / image.size.height)) : 1.5
        let h = min(maxH, maxW / ratio), w = min(maxW, h * ratio)
        return Image(nsImage: image).resizable().frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(SpecimenPalette.ink.opacity(0.08), lineWidth: 0.6))
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

struct SpecimenPixelGridBackdrop: View {
    let cell: CGFloat
    var body: some View {
        Canvas { ctx, size in
            let cols = Int(ceil(size.width / cell)), rows = Int(ceil(size.height / cell))
            for r in 0..<rows {
                for c in 0..<cols where r <= 1 || r >= rows - 2 || c <= 1 || c >= cols - 2 {
                    let mod = abs((r &* 73856093) ^ (c &* 19349663)) % 7
                    if mod == 0 || mod == 3 {
                        ctx.fill(Path(CGRect(x: CGFloat(c) * cell, y: CGFloat(r) * cell, width: cell, height: cell)),
                                 with: .color(SpecimenPalette.gridTint.opacity(mod == 0 ? 0.28 : 0.14)))
                    }
                }
            }
        }
    }
}

struct SpecimenCornerMarks: View {
    let inset: CGFloat
    let size: CGFloat
    var body: some View {
        Canvas { ctx, bounds in
            let u = size / 3
            for o in [CGPoint(x: inset, y: inset), CGPoint(x: bounds.width - inset - size, y: inset),
                      CGPoint(x: inset, y: bounds.height - inset - size), CGPoint(x: bounds.width - inset - size, y: bounds.height - inset - size)] {
                for r in [CGRect(x: o.x + u, y: o.y, width: u, height: u), CGRect(x: o.x, y: o.y + u, width: u, height: u),
                          CGRect(x: o.x + u * 2, y: o.y + u, width: u, height: u), CGRect(x: o.x + u, y: o.y + u * 2, width: u, height: u)] {
                    ctx.fill(Path(r), with: .color(SpecimenPalette.ink.opacity(0.68)))
                }
            }
        }
    }
}

@MainActor
enum SpecimenCardRenderer {
    /// 渲染专为手机阅读优化的高清无大底 PNG（390pt @3x = 1170px 宽）。
    static func render(card: CardNoteRecord, images: [NSImage]) -> CGImage? {
        let renderer = ImageRenderer(content: SpecimenCardView(
            serialText: card.formattedSerial, dateText: card.formattedDate, timeText: card.formattedTime,
            text: card.text, images: images, style: card.style, width: 390, isExport: true
        ))
        renderer.scale = 3.0
        return renderer.cgImage
    }

    nonisolated static func encodePNG(_ bitmap: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { throw CardNoteError.renderFailed }
        CGImageDestinationAddImage(dest, bitmap, nil)
        guard CGImageDestinationFinalize(dest) else { throw CardNoteError.renderFailed }
        return data as Data
    }
}
