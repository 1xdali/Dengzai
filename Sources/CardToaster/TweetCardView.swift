import AppKit
import CoreGraphics
import SwiftUI

// MARK: - X / Twitter 原生视觉色板（纯白 + 纯黑 Lights Out）

enum TweetCardPalette {
    struct Colors {
        let background: Color
        let primaryText: Color
        let secondaryText: Color
        let linkBlue: Color
        let divider: Color
        let cardBorder: Color
        let quoteBorder: Color
        let quoteBackground: Color
        let mediaBorder: Color
        let exportMat: Color
        let avatarFallbackFill: Color
        let isDark: Bool
    }

    static func colors(for theme: TweetCardTheme) -> Colors {
        switch theme {
        case .light:
            return Colors(
                background: Color(hex: 0xFFFFFF),
                primaryText: Color(hex: 0x0F1419),
                secondaryText: Color(hex: 0x536471),
                linkBlue: Color(hex: 0x1D9BF0),
                divider: Color(hex: 0xEFF3F4),
                cardBorder: Color(hex: 0xE1E8ED),
                quoteBorder: Color(hex: 0xCFD9DE),
                quoteBackground: Color(hex: 0xFFFFFF),
                mediaBorder: Color(hex: 0x0F1419).opacity(0.08),
                exportMat: Color(hex: 0xF3F5F7),
                avatarFallbackFill: Color(hex: 0xE1E8ED),
                isDark: false
            )
        case .dark:
            return Colors(
                background: Color(hex: 0x000000),
                primaryText: Color(hex: 0xE7E9EA),
                secondaryText: Color(hex: 0x71767B),
                linkBlue: Color(hex: 0x1D9BF0),
                divider: Color(hex: 0x2F3336),
                cardBorder: Color(hex: 0x2F3336),
                quoteBorder: Color(hex: 0x2F3336),
                quoteBackground: Color(hex: 0x000000),
                mediaBorder: Color(hex: 0xFFFFFF).opacity(0.12),
                exportMat: Color(hex: 0x0D0F12),
                avatarFallbackFill: Color(hex: 0x1D1F23),
                isDark: true
            )
        }
    }
}

// MARK: - 原生 X 矢量标识

struct XBrandMark: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24
        let sy = rect.height / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        var path = Path()
        // Outer X silhouette matching official X mark geometry
        path.move(to: p(18.244, 2.25))
        path.addLine(to: p(21.552, 2.25))
        path.addLine(to: p(14.325, 10.51))
        path.addLine(to: p(22.827, 21.75))
        path.addLine(to: p(16.17, 21.75))
        path.addLine(to: p(10.956, 14.933))
        path.addLine(to: p(4.99, 21.75))
        path.addLine(to: p(1.68, 21.75))
        path.addLine(to: p(9.41, 12.915))
        path.addLine(to: p(1.254, 2.25))
        path.addLine(to: p(8.08, 2.25))
        path.addLine(to: p(12.793, 8.481))
        path.closeSubpath()

        // Inner cutout
        path.move(to: p(17.083, 19.77))
        path.addLine(to: p(18.916, 19.77))
        path.addLine(to: p(7.084, 4.126))
        path.addLine(to: p(5.117, 4.126))
        path.closeSubpath()
        return path
    }
}

// MARK: - 推文正文字体高亮（@提及 / #话题 / URL）

enum TweetTextFormatter {
    private static let pattern = try? NSRegularExpression(
        pattern: #"(https?://[^\s]+|@[A-Za-z0-9_]{1,15}|#[^\s#@.,!?;:()\[\]{}\"'，。！？；：（）【】]+)"#
    )
    private static var attrCache: [String: AttributedString] = [:]

    @MainActor
    static func attributedText(_ raw: String, fontSize: CGFloat, primary: Color, link: Color, isDark: Bool = false) -> AttributedString {
        let key = "\(isDark ? 1 : 0)|\(Int((fontSize * 10).rounded()))|\(raw)"
        if let cached = attrCache[key] { return cached }
        var result = AttributedString(raw)
        result.font = .system(size: fontSize, weight: .regular)
        result.foregroundColor = primary
        if let regex = pattern {
            let ns = raw as NSString
            let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            for match in matches {
                guard let swiftRange = Range(match.range, in: raw),
                      let attrRange = Range(swiftRange, in: result) else { continue }
                result[attrRange].foregroundColor = link
            }
        }
        if attrCache.count > 64 { attrCache.removeAll(keepingCapacity: true) }
        attrCache[key] = result
        return result
    }

    static func formatCount(_ count: Int) -> String {
        if count >= 100_000_000 {
            return String(format: "%.1f亿", Double(count) / 100_000_000)
        }
        if count >= 10_000 {
            let val = Double(count) / 10_000
            return val >= 100 ? String(format: "%.0f万", val) : String(format: "%.1f万", val)
        }
        if count >= 1_000 {
            let val = Double(count) / 1_000
            return val >= 10 ? String(format: "%.0fK", val) : String(format: "%.1fK", val)
        }
        return "\(count)"
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm · yyyy年M月d日"
        return f
    }()

    static func formatDate(_ date: Date?) -> String {
        guard let date else { return "" }
        return dateFormatter.string(from: date)
    }
}

// MARK: - X / Twitter 原生风格只读推文卡片

struct TweetCardView: View, Equatable {
    let payload: TweetCardPayload
    let assets: TweetCardAssetBundle
    var textOverride: String? = nil
    var mediaOverride: [NSImage]? = nil
    var showQuote: Bool = true
    var showFooter: Bool = true
    var compactHeader: Bool = false
    var width: CGFloat = 234
    var fixedHeight: CGFloat? = nil
    var isExport: Bool = false
    var pageIndex: Int = 1
    var pageCount: Int = 1
    var maxMediaHeightOverride: CGFloat? = nil

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.payload == rhs.payload
            && lhs.textOverride == rhs.textOverride
            && lhs.showQuote == rhs.showQuote
            && lhs.showFooter == rhs.showFooter
            && lhs.compactHeader == rhs.compactHeader
            && lhs.width == rhs.width
            && lhs.fixedHeight == rhs.fixedHeight
            && lhs.isExport == rhs.isExport
            && lhs.pageIndex == rhs.pageIndex
            && lhs.pageCount == rhs.pageCount
            && lhs.maxMediaHeightOverride == rhs.maxMediaHeightOverride
            && lhs.assets.avatar === rhs.assets.avatar
            && lhs.assets.quotedAvatar === rhs.assets.quotedAvatar
            && lhs.assets.media.count == rhs.assets.media.count
            && zip(lhs.assets.media, rhs.assets.media).allSatisfy { $0 === $1 }
            && lhs.assets.quotedMedia.count == rhs.assets.quotedMedia.count
            && zip(lhs.assets.quotedMedia, rhs.assets.quotedMedia).allSatisfy { $0 === $1 }
    }

    private var colors: TweetCardPalette.Colors { TweetCardPalette.colors(for: payload.theme) }
    private var s: CGFloat { isExport ? 1.0 : max(0.68, width / 350.0) }

    private var resolvedText: String { textOverride ?? payload.text }
    private var resolvedMedia: [NSImage] { mediaOverride ?? assets.media }
    private var useLazyParagraphs: Bool { !isExport && resolvedText.count > 260 }
    private var bodyParagraphs: [String] {
        resolvedText
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map(String.init)
    }

    var body: some View {
        let padH: CGFloat = isExport ? 20 : 14
        let padV: CGFloat = isExport ? 18 : 13

        Group {
            if useLazyParagraphs {
                LazyVStack(alignment: .leading, spacing: 9) {
                    tweetInnerBlocks
                }
            } else {
                VStack(alignment: .leading, spacing: isExport ? 12 : 9) {
                    tweetInnerBlocks
                }
            }
        }
        .padding(.horizontal, padH)
        .padding(.vertical, padV)
        .frame(width: width, alignment: .leading)
        .frame(minHeight: fixedHeight, alignment: .topLeading)
        .background(colors.background)
    }

    @ViewBuilder
    private var tweetInnerBlocks: some View {
        if compactHeader {
            compactAuthorHeader
        } else {
            fullAuthorHeader
        }

        if !resolvedText.isEmpty {
            if useLazyParagraphs {
                ForEach(Array(bodyParagraphs.enumerated()), id: \.offset) { _, line in
                    if line.trimmingCharacters(in: .whitespaces).isEmpty {
                        Color.clear.frame(height: 2)
                    } else {
                        Text(TweetTextFormatter.attributedText(
                            line,
                            fontSize: 11.5,
                            primary: colors.primaryText,
                            link: colors.linkBlue,
                            isDark: colors.isDark
                        ))
                        .lineSpacing(3.6)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                Text(TweetTextFormatter.attributedText(
                    resolvedText,
                    fontSize: isExport ? 15.5 : 11.5,
                    primary: colors.primaryText,
                    link: colors.linkBlue,
                    isDark: colors.isDark
                ))
                .lineSpacing(isExport ? 5.2 : 3.6)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        if !resolvedMedia.isEmpty {
            mediaGrid(resolvedMedia, maxHeight: maxMediaHeightOverride ?? (isExport ? 270 : 168))
        }

        if showQuote, let quoted = payload.quoted {
            quotedCard(quoted)
        }

        if fixedHeight != nil {
            Spacer(minLength: isExport ? 8 : 4)
        }

        if showFooter {
            footerSection
        } else if pageCount > 1 {
            pageContinuationFooter
        }
    }

    // MARK: - 作者头

    private var fullAuthorHeader: some View {
        let avatarSize: CGFloat = isExport ? 42 : 32
        return HStack(alignment: .center, spacing: isExport ? 10 : 8) {
            avatarView(image: assets.avatar, name: payload.authorName, size: avatarSize)

            VStack(alignment: .leading, spacing: isExport ? 1.5 : 1) {
                HStack(spacing: 4) {
                    Text(payload.authorName)
                        .font(.system(size: isExport ? 15 : 11.5, weight: .bold))
                        .foregroundStyle(colors.primaryText)
                        .lineLimit(1)
                    if let badge = payload.verifiedType {
                        verifiedBadge(type: badge, size: isExport ? 14 : 11)
                    }
                }
                if !payload.authorHandle.isEmpty {
                    Text("@\(payload.authorHandle)")
                        .font(.system(size: isExport ? 13 : 10, weight: .regular))
                        .foregroundStyle(colors.secondaryText)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            XBrandMark()
                .fill(colors.primaryText.opacity(0.88), style: FillStyle(eoFill: true))
                .frame(width: isExport ? 18 : 13.5, height: isExport ? 18 : 13.5)
        }
    }

    private var compactAuthorHeader: some View {
        let avatarSize: CGFloat = isExport ? 22 : 18
        return HStack(alignment: .center, spacing: 7) {
            avatarView(image: assets.avatar, name: payload.authorName, size: avatarSize)
            Text(payload.authorName)
                .font(.system(size: isExport ? 13 : 10.5, weight: .bold))
                .foregroundStyle(colors.primaryText)
                .lineLimit(1)
            if !payload.authorHandle.isEmpty {
                Text("@\(payload.authorHandle)")
                    .font(.system(size: isExport ? 12 : 9.5))
                    .foregroundStyle(colors.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            XBrandMark()
                .fill(colors.secondaryText.opacity(0.72), style: FillStyle(eoFill: true))
                .frame(width: isExport ? 13 : 10, height: isExport ? 13 : 10)
        }
    }

    @ViewBuilder
    private func avatarView(image: NSImage?, name: String, size: CGFloat) -> some View {
        if let image {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(colors.mediaBorder, lineWidth: 0.5))
        } else {
            let initial = name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1).uppercased()
            ZStack {
                Circle().fill(colors.avatarFallbackFill)
                Text(initial.isEmpty ? "X" : initial)
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(colors.secondaryText)
            }
            .frame(width: size, height: size)
        }
    }

    private func verifiedBadge(type: String, size: CGFloat) -> some View {
        let tint: Color = switch type.lowercased() {
        case "business", "gold": Color(hex: 0xE2B719)
        case "government", "gray", "grey": Color(hex: 0x829AAB)
        default: Color(hex: 0x1D9BF0)
        }
        return Image(systemName: "checkmark.seal.fill")
            .font(.system(size: size))
            .foregroundStyle(tint)
    }

    // MARK: - X 原生 1~4 图网格

    @ViewBuilder
    private func mediaGrid(_ images: [NSImage], maxHeight: CGFloat) -> some View {
        let radius: CGFloat = isExport ? 14 : 10
        let gap: CGFloat = isExport ? 2.5 : 2
        Group {
            switch images.count {
            case 1:
                let img = images[0]
                let aspect = max(0.65, min(2.0, img.size.width / max(1, img.size.height)))
                let contentW = width - (isExport ? 40 : 28)
                let h = min(maxHeight, contentW / aspect)
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity)
                    .frame(height: h)
                    .clipped()
            case 2:
                let h = min(maxHeight, isExport ? 205 : 124)
                HStack(spacing: gap) {
                    mediaTile(images[0], height: h)
                    mediaTile(images[1], height: h)
                }
            case 3:
                let h = min(maxHeight, isExport ? 220 : 134)
                HStack(spacing: gap) {
                    mediaTile(images[0], height: h)
                    VStack(spacing: gap) {
                        mediaTile(images[1], height: (h - gap) / 2)
                        mediaTile(images[2], height: (h - gap) / 2)
                    }
                }
            default:
                let h = min(maxHeight, isExport ? 228 : 138)
                let rowH = (h - gap) / 2
                VStack(spacing: gap) {
                    HStack(spacing: gap) {
                        mediaTile(images[0], height: rowH)
                        mediaTile(images[1], height: rowH)
                    }
                    HStack(spacing: gap) {
                        mediaTile(images[2], height: rowH)
                        mediaTile(images[3], height: rowH)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(colors.mediaBorder, lineWidth: 0.75)
        )
    }

    private func mediaTile(_ image: NSImage, height: CGFloat) -> some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            )
            .clipped()
    }

    // MARK: - 引用推文嵌套卡

    private func quotedCard(_ quoted: TweetQuotedPayload) -> some View {
        let radius: CGFloat = isExport ? 13 : 9.5
        return VStack(alignment: .leading, spacing: isExport ? 7 : 5) {
            HStack(spacing: 5) {
                avatarView(image: assets.quotedAvatar, name: quoted.authorName, size: isExport ? 18 : 14)
                Text(quoted.authorName)
                    .font(.system(size: isExport ? 13 : 10, weight: .bold))
                    .foregroundStyle(colors.primaryText)
                    .lineLimit(1)
                if let badge = quoted.verifiedType {
                    verifiedBadge(type: badge, size: isExport ? 11.5 : 9)
                }
                if !quoted.authorHandle.isEmpty {
                    Text("@\(quoted.authorHandle)")
                        .font(.system(size: isExport ? 12 : 9.5))
                        .foregroundStyle(colors.secondaryText)
                        .lineLimit(1)
                }
            }

            if !quoted.text.isEmpty {
                Text(TweetTextFormatter.attributedText(
                    quoted.text,
                    fontSize: isExport ? 13.5 : 10,
                    primary: colors.primaryText.opacity(0.94),
                    link: colors.linkBlue,
                    isDark: colors.isDark
                ))
                .lineSpacing(isExport ? 3.8 : 2.6)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !assets.quotedMedia.isEmpty {
                mediaGrid(assets.quotedMedia, maxHeight: isExport ? 155 : 96)
            }
        }
        .padding(isExport ? 12 : 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.quoteBackground, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(colors.quoteBorder, lineWidth: 0.9)
        )
    }

    // MARK: - 精致页尾（时间 + 细线 + 克制互动数据 + 页码）

    private var footerSection: some View {
        VStack(alignment: .leading, spacing: isExport ? 9 : 6.5) {
            let dateStr = TweetTextFormatter.formatDate(payload.publishedAt)
            if !dateStr.isEmpty || (payload.views ?? 0) > 0 {
                HStack(spacing: 4) {
                    if !dateStr.isEmpty {
                        Text(dateStr)
                    }
                    if let views = payload.views, views > 0 {
                        if !dateStr.isEmpty { Text("·") }
                        Text("\(TweetTextFormatter.formatCount(views)) \(L("查看"))")
                    }
                }
                .font(.system(size: isExport ? 12.5 : 9.5, weight: .regular))
                .foregroundStyle(colors.secondaryText)
                .lineLimit(1)
            }

            Rectangle()
                .fill(colors.divider)
                .frame(height: 0.75)

            HStack(spacing: isExport ? 16 : 11) {
                footerStat(icon: "bubble.left", count: payload.replies)
                footerStat(icon: "arrow.2.squarepath", count: payload.retweets)
                footerStat(icon: "heart", count: payload.likes)
                if let bookmarks = payload.bookmarks, bookmarks > 0 {
                    footerStat(icon: "bookmark", count: bookmarks)
                }
                Spacer(minLength: 0)
                if pageCount > 1 {
                    Text("\(pageIndex) / \(pageCount)")
                        .font(.system(size: isExport ? 11 : 8.5, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(colors.secondaryText.opacity(0.85))
                }
            }
        }
        .padding(.top, isExport ? 2 : 1)
    }

    private var pageContinuationFooter: some View {
        VStack(alignment: .leading, spacing: isExport ? 7 : 5) {
            Rectangle().fill(colors.divider).frame(height: 0.75)
            HStack {
                Text("@\(payload.authorHandle)")
                    .font(.system(size: isExport ? 11 : 8.5))
                    .foregroundStyle(colors.secondaryText.opacity(0.78))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("\(pageIndex) / \(pageCount)")
                    .font(.system(size: isExport ? 11 : 8.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(colors.secondaryText.opacity(0.85))
            }
        }
        .padding(.top, isExport ? 2 : 1)
    }

    private func footerStat(icon: String, count: Int) -> some View {
        HStack(spacing: isExport ? 4 : 3) {
            Image(systemName: icon)
                .font(.system(size: isExport ? 11.5 : 8.5, weight: .regular))
            Text(TweetTextFormatter.formatCount(count))
                .font(.system(size: isExport ? 12 : 9, weight: .regular))
                .monospacedDigit()
        }
        .foregroundStyle(colors.secondaryText)
    }
}

// MARK: - 高清 3x 推文卡片分页渲染器

@MainActor
enum TweetCardRenderer {
    static let exportScale: CGFloat = 3.0

    private struct PageSpec {
        var text: String
        var media: [NSImage]
        var showQuote: Bool
        var showFooter: Bool
        var compactHeader: Bool
        var maxMediaHeight: CGFloat?
    }

    static func renderPages(
        payload: TweetCardPayload,
        assets: TweetCardAssetBundle,
        options: CardExportOptions = CardExportOptions()
    ) -> [CGImage] {
        let scale = exportScale
        let targetCanvasPt = options.aspectRatio.canvasPointSize
        let cardWidthPt: CGFloat = targetCanvasPt?.width ?? 390

        func renderCard(_ spec: PageSpec, pageIndex: Int = 1, pageCount: Int = 1, fixedHeight: CGFloat? = nil, renderScale: CGFloat? = nil) -> CGImage? {
            let content = TweetCardView(
                payload: payload,
                assets: assets,
                textOverride: spec.text,
                mediaOverride: spec.media,
                showQuote: spec.showQuote,
                showFooter: true,
                compactHeader: spec.compactHeader,
                width: cardWidthPt,
                fixedHeight: fixedHeight,
                isExport: true,
                pageIndex: pageIndex,
                pageCount: pageCount,
                maxMediaHeightOverride: spec.maxMediaHeight
            )
            let preferred = renderScale ?? scale
            if renderScale != nil {
                let renderer = ImageRenderer(content: content)
                renderer.scale = preferred
                return renderer.cgImage
            }
            let maxPixelHeight = 15_800
            for s in [preferred, 2.0, 1.5, 1.0] {
                let renderer = ImageRenderer(content: content)
                renderer.scale = s
                if let cg = renderer.cgImage, cg.height <= maxPixelHeight {
                    return cg
                }
            }
            // Extreme ultra-long fallback: compute exact scale with safety margin under 16,384px PNG limit
            let probe = ImageRenderer(content: content)
            probe.scale = 1.0
            if let base = probe.cgImage, base.height > maxPixelHeight {
                let fittedScale = max(0.25, (CGFloat(maxPixelHeight) / CGFloat(base.height)) * 0.98)
                let fitted = ImageRenderer(content: content)
                fitted.scale = fittedScale
                return fitted.cgImage
            }
            return nil
        }

        // Fast 1x layout probe (~9x fewer pixels than 3x) used solely for pagination math
        func measureHeightPt(_ spec: PageSpec, pageCount: Int = 9) -> CGFloat {
            guard let img = renderCard(spec, pageIndex: 1, pageCount: pageCount, fixedHeight: nil, renderScale: 1.0) else {
                return .greatestFiniteMagnitude
            }
            return CGFloat(img.height)
        }

        let fullSpec = PageSpec(
            text: payload.text,
            media: assets.media,
            showQuote: payload.quoted != nil,
            showFooter: true,
            compactHeader: false,
            maxMediaHeight: nil
        )

        // Auto long-image mode: full bleed pure white / pure black, no outer mat
        guard let canvasPt = targetCanvasPt else {
            guard let img = renderCard(fullSpec) else { return [] }
            return [img]
        }

        let maxCardHPt = canvasPt.height

        // Single long card mode (when splitLongCard is off): pure white / pure black, no outer mat
        if !options.splitLongCard {
            guard let img = renderCard(fullSpec, fixedHeight: canvasPt.height) else { return [] }
            return [img]
        }

        // First try fitting the entire tweet on 1 page
        let singleMediaCap: CGFloat? = assets.media.isEmpty ? nil : min(340, max(140, maxCardHPt - 180))
        let fittedFull = PageSpec(
            text: payload.text,
            media: assets.media,
            showQuote: payload.quoted != nil,
            showFooter: true,
            compactHeader: false,
            maxMediaHeight: singleMediaCap
        )
        if measureHeightPt(fittedFull, pageCount: 1) <= maxCardHPt {
            if let img = renderCard(fittedFull, fixedHeight: canvasPt.height) {
                return [img]
            }
        }

        // Semantic multi-page pagination: every page has the footer stats and fills pure white / pure black canvas
        let paragraphs = CardPaginator.nonEmptyParagraphs(in: payload.text)

        var queue = paragraphs
        var specs: [PageSpec] = []
        var placedMedia = assets.media.isEmpty
        var placedQuote = payload.quoted == nil
        let mediaCap = max(140, maxCardHPt - 210)

        while !queue.isEmpty || !placedMedia || !placedQuote {
            let isFirst = specs.isEmpty
            var lines: [String] = []

            while let nextPara = queue.first {
                let candidateText = (lines + [nextPara]).joined(separator: "\n\n")
                let candidate = PageSpec(
                    text: candidateText,
                    media: [],
                    showQuote: false,
                    showFooter: true,
                    compactHeader: !isFirst,
                    maxMediaHeight: nil
                )
                if measureHeightPt(candidate) <= maxCardHPt {
                    lines.append(nextPara)
                    queue.removeFirst()
                } else if lines.isEmpty {
                    let (head, tail) = CardPaginator.splitParagraph(nextPara) { piece in
                        let test = PageSpec(text: piece, media: [], showQuote: false, showFooter: true, compactHeader: !isFirst, maxMediaHeight: nil)
                        return measureHeightPt(test) <= maxCardHPt
                    }
                    lines.append(head)
                    queue.removeFirst()
                    if !tail.isEmpty { queue.insert(tail, at: 0) }
                    break
                } else {
                    break
                }
            }

            let currentText = lines.joined(separator: "\n\n")
            var pageMedia: [NSImage] = []
            var pageQuote = false

            if queue.isEmpty && !placedMedia {
                let withMedia = PageSpec(text: currentText, media: assets.media, showQuote: false, showFooter: true, compactHeader: !isFirst, maxMediaHeight: mediaCap)
                if measureHeightPt(withMedia) <= maxCardHPt {
                    pageMedia = assets.media
                    placedMedia = true
                } else if currentText.isEmpty {
                    pageMedia = assets.media
                    placedMedia = true
                }
            }

            if queue.isEmpty && placedMedia && !placedQuote {
                let withQuote = PageSpec(text: currentText, media: pageMedia, showQuote: true, showFooter: true, compactHeader: !isFirst, maxMediaHeight: pageMedia.isEmpty ? nil : mediaCap)
                if measureHeightPt(withQuote) <= maxCardHPt {
                    pageQuote = true
                    placedQuote = true
                } else if currentText.isEmpty && pageMedia.isEmpty {
                    pageQuote = true
                    placedQuote = true
                }
            }

            specs.append(PageSpec(
                text: currentText,
                media: pageMedia,
                showQuote: pageQuote,
                showFooter: true,
                compactHeader: !isFirst,
                maxMediaHeight: pageMedia.isEmpty ? nil : mediaCap
            ))

            if specs.count >= 20 { break }
        }

        if specs.isEmpty {
            specs.append(fullSpec)
        }

        let total = specs.count
        return specs.enumerated().compactMap { idx, spec in
            renderCard(spec, pageIndex: idx + 1, pageCount: total, fixedHeight: canvasPt.height, renderScale: scale)
        }
    }
}
