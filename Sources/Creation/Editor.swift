import AppKit
import SwiftUI
import ImageIO
import UniformTypeIdentifiers

/// 正文固定行高（min=max）；字形与光标在行内垂直居中，见 PaperLayoutDelegate。
private let bodyFixedLineHeight: CGFloat = 25
private let bodyTopInset: CGFloat = 2
private let listContinuation = try! NSRegularExpression(pattern: #"^([ \t]*)([-+*•]|[0-9]+[.)])(?:[ \t]+(\[[ xX]\][ \t]+)?(.*))?$"#)

extension NSAttributedString.Key {
    /// 图片行：值为相对路径（如 media/x.png），绘制缩略图代替源码
    static let paperImage = NSAttributedString.Key("Dengzai.image")
    /// 分割线行：绘制整行横线代替 `---`
    static let paperDivider = NSAttributedString.Key("Dengzai.divider")
    /// 引用行：在行首绘制竖条装饰
    static let paperQuote = NSAttributedString.Key("Dengzai.quote")
}

/// Markdown 轻排版：源码一字不改（保存时照常解析），只用字体、字色、行高呈现层级。
enum PaperStyle {
    static let body = NSFont.systemFont(ofSize: 16)
    static let mono = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
    /// 图片行的源码缩成极小字号，光标停在行首而不是一长串隐形路径后面
    static let hidden = NSFont.systemFont(ofSize: 1)
    static let headings: [NSFont] = [22, 19, 17].map { NSFont.systemFont(ofSize: $0, weight: .bold) }
    static let headingLineHeights: [CGFloat] = [36, 31, 28]
    static let imageHeight: CGFloat = 140
    static let imageLineHeight: CGFloat = imageHeight + 12

    static func glyphHeight(_ font: NSFont) -> CGFloat { ceil(font.ascender - font.descender) }
    /// 行顶到基线：字形盒在行内垂直居中；中英混排（PingFang 回退）也用同一条基线。
    static func baseline(_ font: NSFont, lineHeight: CGFloat) -> CGFloat {
        (lineHeight - glyphHeight(font)) / 2 + font.ascender
    }

    private static var paragraphs: [CGFloat: NSParagraphStyle] = [:]
    static func paragraph(_ height: CGFloat) -> NSParagraphStyle {
        if let cached = paragraphs[height] { return cached }
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = height
        paragraph.maximumLineHeight = height
        let style = paragraph.copy() as! NSParagraphStyle
        paragraphs[height] = style
        return style
    }
    static var bodyParagraph: NSParagraphStyle { paragraph(bodyFixedLineHeight) }

    private static var derived: [String: NSFont] = [:]
    static func font(_ base: NSFont, adding trait: NSFontTraitMask) -> NSFont {
        let key = "\(base.fontName)-\(base.pointSize)-\(trait.rawValue)"
        if let cached = derived[key] { return cached }
        var font = NSFontManager.shared.convert(base, toHaveTrait: trait)
        if trait == .boldFontMask, font == base { font = NSFont.systemFont(ofSize: base.pointSize, weight: .semibold) }
        derived[key] = font
        return font
    }

    static func isFence(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).hasPrefix("```")
    }

    fileprivate static let inlineCode = try! NSRegularExpression(pattern: #"`([^`\n]+)`"#)
    fileprivate static let bold = try! NSRegularExpression(pattern: #"\*\*([^*\n]+?)\*\*"#)
    fileprivate static let italic = try! NSRegularExpression(pattern: #"(?<![*\w])\*([^*\n]+?)\*(?![*\w])"#)
    fileprivate static let strike = try! NSRegularExpression(pattern: #"~~([^~\n]+?)~~"#)
    fileprivate static let link = try! NSRegularExpression(pattern: #"\[([^\]\n]+)\]\(([^)\n]+)\)"#)
    fileprivate static let heading = try! NSRegularExpression(pattern: #"^(#{1,3}) "#)
    fileprivate static let quote = try! NSRegularExpression(pattern: #"^\s*> ?"#)
    fileprivate static let listMarker = try! NSRegularExpression(pattern: #"^\s*([-*+]|[0-9]+[.)]) (\[[ xX]\] )?"#)
    fileprivate static let flomoTag = try! NSRegularExpression(pattern: #"(?<!\S)#[\p{L}\p{M}\p{N}_-]+(?:/[\p{L}\p{M}\p{N}_-]+)*"#)
    fileprivate static let flomoTagTint = NSColor(srgbRed: 0.29, green: 0.44, blue: 0.87, alpha: 1)
}

/// 每行按段落样式取行高，按该行字体把基线居中：系统默认把字形压在行底，上方空一截。
final class PaperLayoutDelegate: NSObject, NSLayoutManagerDelegate {
    func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<NSRect>,
        baselineOffset: UnsafeMutablePointer<CGFloat>,
        in textContainer: NSTextContainer,
        forGlyphRange glyphRange: NSRange
    ) -> Bool {
        var height = bodyFixedLineHeight
        var font = PaperStyle.body
        if let storage = layoutManager.textStorage, storage.length > 0 {
            let index = min(layoutManager.characterIndexForGlyph(at: glyphRange.location), storage.length - 1)
            if let paragraph = storage.attribute(.paragraphStyle, at: index, effectiveRange: nil) as? NSParagraphStyle,
               paragraph.minimumLineHeight > 0 {
                height = paragraph.minimumLineHeight
            }
            if let lineFont = storage.attribute(.font, at: index, effectiveRange: nil) as? NSFont { font = lineFont }
        }
        lineFragmentRect.pointee.size.height = height
        lineFragmentUsedRect.pointee.size.height = height
        baselineOffset.pointee = PaperStyle.baseline(font, lineHeight: height)
        return true
    }
}

final class PaperTextView: NSTextView, NSTextStorageDelegate {
    var showsNotebookLines = false { didSet { if oldValue != showsNotebookLines { needsDisplay = true } } }
    var notebookLineColor = NSColor.labelColor.withAlphaComponent(0.25)
    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard showsNotebookLines, let manager = layoutManager, let container = textContainer else { return }
        manager.ensureLayout(for: container)
        let origin = textContainerOrigin
        let lines = NSBezierPath()
        lines.lineWidth = 0.75
        var bottom = origin.y
        let range = NSRange(location: 0, length: manager.numberOfGlyphs)
        manager.enumerateLineFragments(forGlyphRange: range) { fragment, _, _, _, _ in
            let y = origin.y + fragment.maxY - 1
            if fragment.height < 10 { return }
            lines.move(to: NSPoint(x: origin.x, y: y))
            lines.line(to: NSPoint(x: self.bounds.width - origin.x, y: y))
            bottom = max(bottom, origin.y + fragment.maxY)
        }
        // TextKit represents the empty line after Return separately from glyphs.
        if manager.extraLineFragmentTextContainer === container {
            let extra = manager.extraLineFragmentRect
            let height = max(bodyFixedLineHeight, extra.height)
            let y = origin.y + extra.minY + height - 1
            lines.move(to: NSPoint(x: origin.x, y: y))
            lines.line(to: NSPoint(x: bounds.width - origin.x, y: y))
            bottom = max(bottom, y + 1)
        }
        var y = bottom + bodyFixedLineHeight - 1
        while y < rect.maxY {
            if y >= rect.minY { lines.move(to: NSPoint(x: origin.x, y: y)); lines.line(to: NSPoint(x: bounds.width - origin.x, y: y)) }
            y += bodyFixedLineHeight
        }
        notebookLineColor.setStroke(); lines.stroke()
    }
    var maximumLength: Int?
    private var composing = false

    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        composing = true
        defer { composing = false }
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
    }

    override func insertText(_ insertString: Any, replacementRange: NSRange) {
        let inserted = (insertString as? NSAttributedString)?.string ?? (insertString as? String ?? "")
        if !composing, selectedRange().length > 0, inserted.count == 1,
           let pair = MarkdownEditing.pairWrap(for: inserted) {
            let range = selectedRange()
            let selected = (string as NSString).substring(with: range)
            let wrapped = pair.open + selected + pair.close
            if shouldChangeText(in: range, replacementString: wrapped) {
                replaceCharacters(in: range, with: wrapped)
                didChangeText()
                setSelectedRange(NSRange(location: range.location + pair.open.utf16.count, length: selected.utf16.count))
            }
            return
        }
        guard let maximumLength, !composing else {
            super.insertText(insertString, replacementRange: replacementRange)
            if !composing { updateSlashMenu() }
            return
        }
        let range = replacementRange.location == NSNotFound
            ? (hasMarkedText() ? markedRange() : selectedRange()) : replacementRange
        let accepted = ShortNotePolicy.acceptedInsertion(in: string, range: range, insertion: inserted, maximum: maximumLength)
        guard inserted.isEmpty || !accepted.isEmpty else {
            // Discard only the temporary composition; do not strand pinyin at
            // the limit or remove any already committed text.
            if hasMarkedText() { super.insertText("", replacementRange: markedRange()) }
            return
        }
        super.insertText(accepted, replacementRange: range)
        updateSlashMenu()
    }

    override func shouldChangeText(in affectedCharRange: NSRange, replacementString: String?) -> Bool {
        if let maximumLength, !composing, let replacementString {
            let proposed = (string as NSString).replacingCharacters(in: affectedCharRange, with: replacementString)
            if proposed.count > maximumLength { return false }
        }
        return super.shouldChangeText(in: affectedCharRange, replacementString: replacementString)
    }
    private let layoutDelegate = PaperLayoutDelegate()
    private(set) var ink: NSColor = .labelColor
    private var highlightsFlomoTags = false
    /// 图片相对路径的根目录（草稿目录）
    var baseDirectory: URL?
    /// 文中 ``` 行数；变化时代码块范围会移动，需要从编辑处重排到文末
    private var fenceCount = 0
    private var pendingStyleRange: NSRange?
    private let slashMenu = MarkdownSlashMenuController()

    /// 显式走 TextKit 1：避免先建 TextKit 2、首次访问 layoutManager 时再中途降级（光标/行高会跳一次）。
    static func make() -> PaperTextView {
        let view = PaperTextView(usingTextLayoutManager: false)
        view.layoutManager?.delegate = view.layoutDelegate
        view.layoutManager?.allowsNonContiguousLayout = true
        view.textStorage?.delegate = view
        view.isRichText = false
        view.allowsUndo = true
        // Markdown 源码：智能引号/破折号会把 `---` 换成「—」，分割线就失效了
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.textContainerInset = NSSize(width: 0, height: bodyTopInset)
        view.textContainer?.lineFragmentPadding = 0
        view.slashMenu.onSelect = { [weak view] command in
            view?.applySlashCommand(command)
        }
        return view
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { slashMenu.dismiss() }
        super.viewWillMove(toWindow: newWindow)
    }

    override func resignFirstResponder() -> Bool {
        slashMenu.dismiss()
        return super.resignFirstResponder()
    }

    // MARK: 光标

    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        // 系统给的是整行高；收成该行字形高度并居中，跨行、空行、标题、中英混排都一致
        var caret = rect
        caret.size.height = min(rect.height, PaperStyle.glyphHeight(caretFont()))
        caret.origin.y = rect.midY - caret.height / 2
        super.drawInsertionPoint(in: caret, color: color, turnedOn: flag)
    }

    private func caretFont() -> NSFont {
        guard let storage = textStorage, storage.length > 0 else { return PaperStyle.body }
        let ns = storage.string as NSString
        let start = ns.paragraphRange(for: NSRange(location: min(selectedRange().location, ns.length), length: 0)).location
        guard start < ns.length, ns.character(at: start) != 10,
              let font = storage.attribute(.font, at: start, effectiveRange: nil) as? NSFont,
              font.pointSize > PaperStyle.hidden.pointSize
        else { return PaperStyle.body }
        return font
    }

    // MARK: 绘制

    override func draw(_ rect: NSRect) {
        super.draw(rect)
        drawLineDecorations(in: rect)
        guard string.isEmpty, !hasMarkedText() else { return }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: PaperStyle.body,
            .foregroundColor: NSColor.secondaryLabelColor
        ]
        // 与正文同一条基线：按行手动定位，占位符不会比光标低半行
        let font = PaperStyle.body
        for (index, line) in [L("刚刚想到什么？"), L("先放在这里。")].enumerated() {
            let top = textContainerOrigin.y + CGFloat(index) * bodyFixedLineHeight
            let y = top + PaperStyle.baseline(font, lineHeight: bodyFixedLineHeight) - font.ascender
            (line as NSString).draw(at: NSPoint(x: textContainerOrigin.x, y: y), withAttributes: attrs)
        }
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting stillSelectingFlag: Bool) {
        let hadDivider = selectionTouchesDivider()
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        if hadDivider || selectionTouchesDivider() { needsDisplay = true }
    }

    private func selectionTouchesDivider() -> Bool {
        guard let storage = textStorage, storage.length > 0 else { return false }
        let ns = storage.string as NSString
        let loc = min(selectedRange().location, ns.length)
        let line = ns.lineRange(for: NSRange(location: loc, length: 0))
        let content = Self.contentRange(of: line, in: ns)
        guard content.length > 0 else { return false }
        return storage.attribute(.paperDivider, at: content.location, effectiveRange: nil) != nil
    }

    /// 分割线画成整行横线、图片行画缩略图（源码仍是 markdown）。只处理脏区内的行。
    private func drawLineDecorations(in dirtyRect: NSRect) {
        guard let layoutManager, let textContainer, let storage = textStorage, storage.length > 0 else { return }
        let containerRect = dirtyRect.offsetBy(dx: -textContainerOrigin.x, dy: -textContainerOrigin.y)
        let glyphs = layoutManager.glyphRange(forBoundingRectWithoutAdditionalLayout: containerRect, in: textContainer)
        guard glyphs.length > 0 else { return }
        let ns = storage.string as NSString
        let chars = ns.paragraphRange(for: layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
        let caret = selectedRange()
        var location = chars.location
        while location < NSMaxRange(chars) {
            let lineRange = ns.lineRange(for: NSRange(location: location, length: 0))
            let content = Self.contentRange(of: lineRange, in: ns)
            let image = storage.attribute(.paperImage, at: location, effectiveRange: nil) as? String
            let divider = storage.attribute(.paperDivider, at: location, effectiveRange: nil) != nil
            let quote = storage.attribute(.paperQuote, at: location, effectiveRange: nil) != nil
            if image != nil || divider || quote {
                let glyphIndex = layoutManager.glyphIndexForCharacter(at: location)
                let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
                    .offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
                if fragment.intersects(dirtyRect) {
                    if let image {
                        drawThumbnail(image, in: fragment)
                    } else if divider {
                        let editingDivider = caret.location >= content.location && caret.location <= NSMaxRange(content)
                        if editingDivider {
                            let raw = ns.substring(with: content) as NSString
                            let y = fragment.minY + PaperStyle.baseline(PaperStyle.body, lineHeight: fragment.height) - PaperStyle.body.ascender
                            raw.draw(at: NSPoint(x: fragment.minX, y: y), withAttributes: [
                                .font: PaperStyle.body,
                                .foregroundColor: ink.withAlphaComponent(0.45)
                            ])
                        } else {
                            drawDivider(in: fragment)
                        }
                    } else if quote {
                        drawQuoteBar(in: fragment)
                    }
                }
            }
            let next = NSMaxRange(lineRange)
            if next <= location { break }
            location = next
        }
    }

    private func drawDivider(in fragment: NSRect) {
        let y = fragment.midY.rounded(.down) + 0.5
        let path = NSBezierPath()
        path.lineWidth = 1
        path.move(to: NSPoint(x: fragment.minX, y: y))
        path.line(to: NSPoint(x: max(fragment.minX, bounds.maxX - textContainerOrigin.x), y: y))
        ink.withAlphaComponent(0.28).setStroke()
        path.stroke()
    }

    private func drawQuoteBar(in fragment: NSRect) {
        let barRect = NSRect(x: fragment.minX + 1.5, y: fragment.minY + 3, width: 2.5, height: max(4, fragment.height - 6))
        let path = NSBezierPath(roundedRect: barRect, xRadius: 1.25, yRadius: 1.25)
        ink.withAlphaComponent(0.32).setFill()
        path.fill()
    }

    private func drawThumbnail(_ path: String, in fragment: NSRect) {
        guard let baseDirectory, let url = try? MediaFiles.imageURL(path, directory: baseDirectory),
              let image = ThumbnailCache.shared.image(at: url) else { return }
        let maxWidth = max(1, bounds.width - textContainerOrigin.x * 2)
        let scale = min(PaperStyle.imageHeight / max(1, image.size.height), maxWidth / max(1, image.size.width))
        let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        let frame = NSRect(x: fragment.minX, y: fragment.minY + (fragment.height - size.height) / 2, width: size.width, height: size.height)
        let clip = NSBezierPath(roundedRect: frame, xRadius: 6, yRadius: 6)
        NSGraphicsContext.saveGraphicsState()
        clip.addClip()
        image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        NSGraphicsContext.restoreGraphicsState()
        ink.withAlphaComponent(0.12).setStroke()
        clip.lineWidth = 0.8
        clip.stroke()
    }

    // MARK: 排版

    private static func contentRange(of lineRange: NSRange, in ns: NSString) -> NSRange {
        var range = lineRange
        while range.length > 0 {
            let last = ns.character(at: NSMaxRange(range) - 1)
            if last == 10 || last == 13 { range.length -= 1; continue }
            break
        }
        return range
    }

    private static func countFences(_ ns: NSString) -> Int {
        var count = 0
        var search = NSRange(location: 0, length: ns.length)
        while true {
            let hit = ns.range(of: "```", options: .literal, range: search)
            guard hit.location != NSNotFound else { break }
            let line = ns.lineRange(for: NSRange(location: hit.location, length: 0))
            if PaperStyle.isFence(ns.substring(with: line)) { count += 1 }
            let next = NSMaxRange(line)
            guard next > search.location, next <= ns.length else { break }
            search = NSRange(location: next, length: ns.length - next)
        }
        return count
    }

    /// `location` 之前是否处在未闭合的代码块里。全文没有 ``` 时直接返回。
    private static func insideCode(before location: Int, in ns: NSString) -> Bool {
        guard location > 0, ns.range(of: "```", options: .literal, range: NSRange(location: 0, length: location)).location != NSNotFound else { return false }
        var inside = false
        var cursor = 0
        while cursor < location {
            let line = ns.lineRange(for: NSRange(location: cursor, length: 0))
            if PaperStyle.isFence(ns.substring(with: line)) { inside.toggle() }
            let next = NSMaxRange(line)
            if next <= cursor { break }
            cursor = next
        }
        return inside
    }

    /// 给若干整行套样式。`colorsOnly` 时只换字色（换主题用），不动字体与行高，避免整篇重新排版。
    func style(_ storage: NSTextStorage, lines range: NSRange, colorsOnly: Bool = false) {
        guard storage.length > 0 else { return }
        let ns = storage.string as NSString
        let start = min(range.location, ns.length)
        let target = ns.paragraphRange(for: NSRange(location: start, length: min(range.length, ns.length - start)))
        guard target.length > 0 else { return }
        let muted = ink.withAlphaComponent(0.38)
        var inCode = Self.insideCode(before: target.location, in: ns)
        if colorsOnly {
            storage.addAttribute(.foregroundColor, value: ink, range: target)
            storage.removeAttribute(.backgroundColor, range: target)
        } else {
            storage.setAttributes([.font: PaperStyle.body, .foregroundColor: ink, .paragraphStyle: PaperStyle.bodyParagraph], range: target)
        }

        func apply(_ attrs: [NSAttributedString.Key: Any], _ range: NSRange) {
            guard range.length > 0 else { return }
            if colorsOnly {
                let colors = attrs.filter { $0.key == .foregroundColor || $0.key == .backgroundColor }
                if !colors.isEmpty { storage.addAttributes(colors, range: range) }
            } else {
                storage.addAttributes(attrs, range: range)
            }
        }

        var location = target.location
        while location < NSMaxRange(target) {
            let lineRange = ns.lineRange(for: NSRange(location: location, length: 0))
            let content = Self.contentRange(of: lineRange, in: ns)
            let text = ns.substring(with: content)
            let whole = NSRange(location: 0, length: (text as NSString).length)
            func local(_ r: NSRange) -> NSRange { NSRange(location: content.location + r.location, length: r.length) }

            if PaperStyle.isFence(text) {
                apply([.font: PaperStyle.mono, .foregroundColor: muted], content)
                inCode.toggle()
            } else if inCode {
                apply([.font: PaperStyle.mono], content)
            } else if content.length >= 3, NoteMarkup.isDividerMarker(text) {
                apply([.foregroundColor: NSColor.clear, .paperDivider: true], content)
            } else if let path = imagePath(text) {
                let isLocal = !path.hasPrefix("http://") && !path.hasPrefix("https://")
                if isLocal, let baseDirectory, (try? MediaFiles.imageURL(path, directory: baseDirectory)) != nil {
                    apply([.font: PaperStyle.hidden, .foregroundColor: NSColor.clear, .paperImage: path], content)
                    apply([.paragraphStyle: PaperStyle.paragraph(PaperStyle.imageLineHeight)], lineRange)
                } else {
                    apply([.foregroundColor: muted], content)
                }
            } else {
                var font = PaperStyle.body
                var textRange = whole
                if let m = PaperStyle.heading.firstMatch(in: text, range: whole) {
                    let level = m.range(at: 1).length - 1
                    font = PaperStyle.headings[level]
                    apply([.font: font, .paragraphStyle: PaperStyle.paragraph(PaperStyle.headingLineHeights[level])], lineRange)
                    apply([.foregroundColor: muted], local(m.range))
                    textRange = NSRange(location: m.range.length, length: whole.length - m.range.length)
                } else if let m = PaperStyle.quote.firstMatch(in: text, range: whole) {
                    apply([.foregroundColor: NSColor.clear, .paperQuote: true], local(m.range))
                    apply([.foregroundColor: ink.withAlphaComponent(0.72)], local(NSRange(location: m.range.length, length: whole.length - m.range.length)))
                    textRange = NSRange(location: m.range.length, length: whole.length - m.range.length)
                } else if let m = PaperStyle.listMarker.firstMatch(in: text, range: whole) {
                    apply([.foregroundColor: ink.withAlphaComponent(0.5)], local(m.range))
                    textRange = NSRange(location: m.range.length, length: whole.length - m.range.length)
                    if m.range(at: 2).location != NSNotFound {
                        let taskToken = (text as NSString).substring(with: m.range(at: 2))
                        if taskToken.hasPrefix("[x]") || taskToken.hasPrefix("[X]") {
                            apply([
                                .foregroundColor: ink.withAlphaComponent(0.46),
                                .strikethroughStyle: NSUnderlineStyle.single.rawValue
                            ], local(textRange))
                        }
                    }
                }
                styleInline(text, range: textRange, font: font, muted: muted, offset: content.location, apply: apply)
            }

            let next = NSMaxRange(lineRange)
            if next <= location { break }
            location = next
        }
    }

    private func styleInline(
        _ text: String, range: NSRange, font: NSFont, muted: NSColor, offset: Int,
        apply: ([NSAttributedString.Key: Any], NSRange) -> Void
    ) {
        guard range.length > 1 else { return }
        func shifted(_ r: NSRange) -> NSRange { NSRange(location: offset + r.location, length: r.length) }
        var code: [NSRange] = []
        let bytes = text.utf8
        if bytes.contains(0x60) { // `
            for m in PaperStyle.inlineCode.matches(in: text, range: range) {
                code.append(m.range)
                apply([.font: PaperStyle.mono, .backgroundColor: ink.withAlphaComponent(0.07)], shifted(m.range))
                apply([.foregroundColor: muted], shifted(NSRange(location: m.range.location, length: 1)))
                apply([.foregroundColor: muted], shifted(NSRange(location: NSMaxRange(m.range) - 1, length: 1)))
            }
        }
        func outsideCode(_ r: NSRange) -> Bool { !code.contains { NSIntersectionRange($0, r).length > 0 } }
        func wrapped(_ regex: NSRegularExpression, marker: Int, inner: @autoclosure () -> [NSAttributedString.Key: Any]) {
            let matches = regex.matches(in: text, range: range)
            guard !matches.isEmpty else { return }
            let attributes = inner()
            for m in matches where outsideCode(m.range) {
                apply(attributes, shifted(m.range(at: 1)))
                apply([.foregroundColor: muted], shifted(NSRange(location: m.range.location, length: marker)))
                apply([.foregroundColor: muted], shifted(NSRange(location: NSMaxRange(m.range) - marker, length: marker)))
            }
        }
        if bytes.contains(0x2A) { // *
            wrapped(PaperStyle.bold, marker: 2, inner: [.font: PaperStyle.font(font, adding: .boldFontMask)])
            wrapped(PaperStyle.italic, marker: 1, inner: [.font: PaperStyle.font(font, adding: .italicFontMask)])
        }
        if bytes.contains(0x7E) { // ~
            wrapped(PaperStyle.strike, marker: 2, inner: [.strikethroughStyle: NSUnderlineStyle.single.rawValue])
        }
        if bytes.contains(0x5B) { // [
            for m in PaperStyle.link.matches(in: text, range: range) where outsideCode(m.range) {
                apply([.underlineStyle: NSUnderlineStyle.single.rawValue], shifted(m.range(at: 1)))
                apply([.foregroundColor: muted], shifted(NSRange(location: m.range.location, length: 1)))
                apply([.foregroundColor: muted], shifted(NSRange(location: NSMaxRange(m.range(at: 1)), length: NSMaxRange(m.range) - NSMaxRange(m.range(at: 1)))))
            }
        }
        if highlightsFlomoTags, bytes.contains(0x23) { // #
            let tint = PaperStyle.flomoTagTint
            let tagInk = ink.blended(withFraction: 0.28, of: tint) ?? ink
            for match in PaperStyle.flomoTag.matches(in: text, range: range) where outsideCode(match.range) {
                apply([.foregroundColor: tagInk, .backgroundColor: tint.withAlphaComponent(0.15)], shifted(match.range))
            }
        }
    }

    private func imagePath(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("!["), trimmed.hasSuffix(")"), let close = trimmed.range(of: "](") else { return nil }
        let path = trimmed[close.upperBound..<trimmed.index(before: trimmed.endIndex)].trimmingCharacters(in: .whitespaces)
        return path.isEmpty ? nil : path
    }

    /// 只重排被编辑的行：原先每次按键都给全文重设属性，长文会整篇重新排版。
    /// 代码块围栏增减时，后面的行归属会变，才从编辑处排到文末。
    func textStorage(_ textStorage: NSTextStorage, willProcessEditing editedMask: NSTextStorageEditActions, range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else { return }
        let ns = textStorage.string as NSString
        var range = editedRange
        let fences = Self.countFences(ns)
        if fences != fenceCount {
            fenceCount = fences
            range = NSRange(location: editedRange.location, length: ns.length - editedRange.location)
        }
        // 此时只记录范围。把样式修改混入字符编辑事务会扩大 editedRange，
        // 让 TextKit 按整段更新插入点；输入法的 marked text 也可能被重置。
        pendingStyleRange = pendingStyleRange.map { NSUnionRange($0, range) } ?? range
    }

    override func didChangeText() {
        super.didChangeText()
        finishPendingStyling()
    }

    override func unmarkText() {
        super.unmarkText()
        finishPendingStyling()
    }

    private func finishPendingStyling() {
        guard !hasMarkedText() else { return }
        if let range = pendingStyleRange, let storage = textStorage {
            pendingStyleRange = nil
            let selection = selectedRanges
            storage.beginEditing()
            style(storage, lines: range)
            storage.endEditing()
            selectedRanges = selection
        }
        // 打字属性回到正文：避免标题/粗体后回车，新的空行沿用大字号与行高
        typingAttributes = [.font: PaperStyle.body, .foregroundColor: ink, .paragraphStyle: PaperStyle.bodyParagraph]
    }

    func applyBodyTypography(ink: NSColor, highlightsFlomoTags: Bool = false) {
        self.ink = ink
        self.highlightsFlomoTags = highlightsFlomoTags
        pendingStyleRange = nil // The full pass supersedes any pending edit range.
        font = PaperStyle.body
        insertionPointColor = ink
        defaultParagraphStyle = PaperStyle.bodyParagraph
        typingAttributes = [.font: PaperStyle.body, .foregroundColor: ink, .paragraphStyle: PaperStyle.bodyParagraph]
        if let storage = textStorage, storage.length > 0 {
            fenceCount = Self.countFences(storage.string as NSString)
            storage.beginEditing()
            style(storage, lines: NSRange(location: 0, length: storage.length))
            storage.endEditing()
        }
        needsDisplay = true
    }

    func applyColors(ink: NSColor, highlightsFlomoTags: Bool) {
        guard !hasMarkedText(), ink != self.ink || highlightsFlomoTags != self.highlightsFlomoTags else { return }
        self.ink = ink
        self.highlightsFlomoTags = highlightsFlomoTags
        insertionPointColor = ink
        typingAttributes[.foregroundColor] = ink
        if let storage = textStorage, storage.length > 0 {
            storage.beginEditing()
            style(storage, lines: NSRange(location: 0, length: storage.length), colorsOnly: true)
            storage.endEditing()
        }
        needsDisplay = true
    }

    // MARK: 输入

    override func insertNewline(_ sender: Any?) {
        if slashMenu.isVisible, let command = slashMenu.currentCommand {
            applySlashCommand(command)
            return
        }
        guard !hasMarkedText(), selectedRange().length == 0 else { super.insertNewline(sender); return }
        let ns = string as NSString, cursor = selectedRange().location
        let line = ns.lineRange(for: NSRange(location: cursor, length: 0))
        let contentRange = Self.contentRange(of: line, in: ns)
        let lineText = ns.substring(with: contentRange)
        // 回车确认分割线：规范化为 ---，并另起一行（含 `2. ---` 等列表前缀后输入分割线）
        if NoteMarkup.isDividerMarker(lineText) || MarkdownEditing.isPrefixedDivider(lineText) {
            if lineText != "---" {
                replaceCharacters(in: contentRange, with: "---")
            }
            let insertAt = contentRange.location + 3
            setSelectedRange(NSRange(location: insertAt, length: 0))
            insertText("\n", replacementRange: selectedRange())
            return
        }
        // 自动闭合代码块围栏：行尾输入 ``` 后回车，自动补齐闭合 ``` 并将光标留在中间行。
        if !Self.insideCode(before: line.location, in: ns),
           PaperStyle.isFence(lineText),
           cursor == NSMaxRange(contentRange),
           Self.countFences(ns) % 2 == 1 {
            let insertion = "\n\n```"
            let range = selectedRange()
            if shouldChangeText(in: range, replacementString: insertion) {
                replaceCharacters(in: range, with: insertion)
                didChangeText()
                setSelectedRange(NSRange(location: range.location + 1, length: 0))
            }
            return
        }
        // 代码块里的序号是原文，不自动续项或退出。
        guard !Self.insideCode(before: line.location, in: ns) else { super.insertNewline(sender); return }
        // 引用行续写与空引用回车退出
        if let quoteEdit = MarkdownEditing.quoteNewline(in: string, cursor: cursor) {
            applyEdit(quoteEdit)
            return
        }
        let prefix = ns.substring(with: NSRange(location: line.location, length: cursor - line.location)) as NSString
        guard let m = listContinuation.firstMatch(in: prefix as String, range: NSRange(location: 0, length: prefix.length)) else { super.insertNewline(sender); return }
        let itemRange = m.range(at: 4)
        let beforeCursor = itemRange.location == NSNotFound ? "" : prefix.substring(with: itemRange)
        let afterCursor = ns.substring(with: NSRange(location: cursor, length: NSMaxRange(contentRange) - cursor))
        if (beforeCursor + afterCursor).trimmingCharacters(in: .whitespaces).isEmpty {
            // 空项整行清掉，包括缩进和残留空格；停在原行，下一次输入就是正文。
            if shouldChangeText(in: contentRange, replacementString: "") {
                replaceCharacters(in: contentRange, with: "")
                setSelectedRange(NSRange(location: contentRange.location, length: 0))
                didChangeText()
            }
            return
        }
        let marker = prefix.substring(with: m.range(at: 2))
        let next = Int(marker.dropLast()).map { String($0 + 1) + marker.suffix(1) } ?? marker
        let task = m.range(at: 3).location == NSNotFound ? "" : "[ ] "
        insertText("\n" + prefix.substring(with: m.range(at: 1)) + next + " " + task, replacementRange: selectedRange())
    }

    override func insertTab(_ sender: Any?) {
        if slashMenu.isVisible, let command = slashMenu.currentCommand {
            applySlashCommand(command)
            return
        }
        guard isEditable, !hasMarkedText() else { super.insertTab(sender); return }
        let ns = string as NSString
        let line = ns.lineRange(for: NSRange(location: min(selectedRange().location, ns.length), length: 0))
        if !Self.insideCode(before: line.location, in: ns),
           let edit = MarkdownEditing.indentList(in: string, selection: selectedRange(), outdent: false) {
            applyEdit(edit)
            return
        }
        super.insertTab(sender)
    }

    override func insertBacktab(_ sender: Any?) {
        guard isEditable, !hasMarkedText() else { super.insertBacktab(sender); return }
        let ns = string as NSString
        let line = ns.lineRange(for: NSRange(location: min(selectedRange().location, ns.length), length: 0))
        if !Self.insideCode(before: line.location, in: ns),
           let edit = MarkdownEditing.indentList(in: string, selection: selectedRange(), outdent: true) {
            applyEdit(edit)
            return
        }
        super.insertBacktab(sender)
    }

    override func deleteBackward(_ sender: Any?) {
        if isEditable, !hasMarkedText(), selectedRange().length == 0 {
            let ns = string as NSString
            let cursor = selectedRange().location
            let line = ns.lineRange(for: NSRange(location: min(cursor, ns.length), length: 0))
            if !Self.insideCode(before: line.location, in: ns),
               let edit = MarkdownEditing.smartBackspace(in: string, cursor: cursor) {
                applyEdit(edit)
                updateSlashMenu()
                return
            }
        }
        super.deleteBackward(sender)
        updateSlashMenu()
    }

    override func doCommand(by selector: Selector) {
        if slashMenu.isVisible {
            switch selector {
            case #selector(moveUp(_:)):
                slashMenu.moveSelection(-1); return
            case #selector(moveDown(_:)):
                slashMenu.moveSelection(1); return
            case #selector(cancelOperation(_:)):
                slashMenu.dismiss(); return
            default:
                break
            }
        }
        super.doCommand(by: selector)
        if slashMenu.isVisible { updateSlashMenu() }
    }

    override func mouseDown(with event: NSEvent) {
        slashMenu.dismiss()
        if isEditable, !hasMarkedText(), event.clickCount == 1 {
            let point = convert(event.locationInWindow, from: nil)
            let index = characterIndexForInsertion(at: point)
            if MarkdownEditing.checkboxRange(in: string, at: index) != nil,
               let edit = MarkdownEditing.toggleTodo(in: string, cursor: index, convertPlainLine: false) {
                applyEdit(edit)
                return
            }
        }
        super.mouseDown(with: event)
    }

    var onPasteImage: ((Data, UTType) -> Void)?
    var onPasteImageError: ((String) -> Void)?

    static func imageFileURLs(from board: NSPasteboard) -> [(URL, UTType)] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        guard let urls = board.readObjects(forClasses: [NSURL.self], options: options) as? [URL] else { return [] }
        return urls.compactMap { url in
            guard let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image) else { return nil }
            return (url, type)
        }
    }

    @discardableResult
    private func importImages(from board: NSPasteboard) -> Bool {
        let images = Self.imageFileURLs(from: board)
        if !images.isEmpty {
            for (url, type) in images {
                do { onPasteImage?(try MediaFiles.importImage(url), type) }
                catch { onPasteImageError?(error.localizedDescription); break }
            }
            return true
        }
        if let data = board.data(forType: .png) {
            onPasteImage?(data, .png); return true
        }
        if let data = board.data(forType: .tiff) {
            onPasteImage?(data, .tiff); return true
        }
        if let image = NSImage(pasteboard: board), let tiff = image.tiffRepresentation {
            onPasteImage?(tiff, .tiff); return true
        }
        return false
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard isEditable else { return [] }
        let board = sender.draggingPasteboard
        if !Self.imageFileURLs(from: board).isEmpty || board.data(forType: .png) != nil || board.data(forType: .tiff) != nil {
            let op = super.draggingEntered(sender)
            return op.isEmpty ? .copy : op
        }
        return super.draggingEntered(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard isEditable else { return [] }
        let board = sender.draggingPasteboard
        if !Self.imageFileURLs(from: board).isEmpty || board.data(forType: .png) != nil || board.data(forType: .tiff) != nil {
            let op = super.draggingUpdated(sender)
            return op.isEmpty ? .copy : op
        }
        return super.draggingUpdated(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard isEditable else { return false }
        let board = sender.draggingPasteboard
        let hasImage = !Self.imageFileURLs(from: board).isEmpty
            || board.data(forType: .png) != nil
            || board.data(forType: .tiff) != nil
        if hasImage {
            let point = convert(sender.draggingLocation, from: nil)
            let index = characterIndexForInsertion(at: point)
            setSelectedRange(NSRange(location: index, length: 0))
            return importImages(from: board)
        }
        return super.performDragOperation(sender)
    }

    override func paste(_ sender: Any?) {
        let board = NSPasteboard.general
        if importImages(from: board) { return }
        if let text = board.string(forType: .string) {
            if !hasMarkedText(),
               let linkEdit = MarkdownEditing.linkPaste(in: string, selection: selectedRange(), pasted: text) {
                applyEdit(linkEdit)
                return
            }
            if maximumLength != nil {
                insertText(text, replacementRange: selectedRange()); return
            }
        }
        super.paste(sender)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isEditable, !hasMarkedText() else {
            return super.performKeyEquivalent(with: event)
        }
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard mods.contains(.command), !mods.contains(.control), !mods.contains(.option),
              let chars = event.charactersIgnoringModifiers?.lowercased() else {
            return super.performKeyEquivalent(with: event)
        }
        if mods.contains(.shift) {
            switch chars {
            case "x", "s": wrapSelection(open: "~~", close: "~~"); return true
            default: return super.performKeyEquivalent(with: event)
            }
        }
        if event.keyCode == 36 || chars == "\r" {
            toggleTodoAtCursor()
            return true
        }
        switch chars {
        case "b": wrapSelection(open: "**", close: "**"); return true
        case "i": wrapSelection(open: "*", close: "*"); return true
        case "e": wrapSelection(open: "`", close: "`"); return true
        case "k": insertMarkdownLink(); return true
        default: return super.performKeyEquivalent(with: event)
        }
    }

    func wrapSelection(open: String, close: String) {
        applyEdit(MarkdownEditing.toggleWrap(in: string, selection: selectedRange(), open: open, close: close))
    }

    func insertMarkdownLink() {
        let clip = NSPasteboard.general.string(forType: .string)
        applyEdit(MarkdownEditing.insertLink(in: string, selection: selectedRange(), clipboardString: clip))
    }

    func toggleTodoAtCursor() {
        guard let edit = MarkdownEditing.toggleTodo(in: string, cursor: selectedRange().location, convertPlainLine: true) else { return }
        applyEdit(edit)
    }

    private func applyEdit(_ edit: MarkdownEditing.EditResult) {
        if shouldChangeText(in: edit.replaceRange, replacementString: edit.replacement) {
            replaceCharacters(in: edit.replaceRange, with: edit.replacement)
            didChangeText()
            setSelectedRange(edit.newSelection)
        }
    }

    func updateSlashMenu() {
        guard isEditable, !hasMarkedText(), selectedRange().length == 0, let window else {
            slashMenu.dismiss()
            return
        }
        let cursor = selectedRange().location
        let ns = string as NSString
        let line = ns.lineRange(for: NSRange(location: min(cursor, ns.length), length: 0))
        guard !Self.insideCode(before: line.location, in: ns),
              let match = MarkdownEditing.slashQuery(in: string, cursor: cursor) else {
            slashMenu.dismiss()
            return
        }
        let items = MarkdownSlashCommand.filter(match.query)
        guard !items.isEmpty else { slashMenu.dismiss(); return }
        let caretRect = firstRect(forCharacterRange: NSRange(location: cursor, length: 0), actualRange: nil)
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        slashMenu.show(items: items, anchoredAt: caretRect, in: window, dark: dark)
    }

    func applySlashCommand(_ command: MarkdownSlashCommand) {
        slashMenu.dismiss()
        applyEdit(MarkdownEditing.applySlashCommand(command, in: string, cursor: selectedRange().location))
    }
}

struct PaperEditor: NSViewRepresentable {
    @AppStorage("Dengzai.Text.notebookLines") private var notebookLines = false
    @Binding var text: String
    var editable: Bool
    var mediaDirectory: URL
    var inkColor: NSColor
    var highlightsFlomoTags = false
    var maximumLength: Int? = nil
    var onImagePasted: () -> Void
    var acceptsLocalImages = true
    var onImageError: (String) -> Void = { _ in NSSound.beep() }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let editor = PaperTextView.make()
        editor.baseDirectory = mediaDirectory.deletingLastPathComponent()
        editor.drawsBackground = false
        editor.isHorizontallyResizable = false
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.applyBodyTypography(ink: inkColor, highlightsFlomoTags: highlightsFlomoTags)
        editor.delegate = context.coordinator
        editor.setAccessibilityLabel(L("笔记正文"))
        context.coordinator.editor = editor
        editor.showsNotebookLines = notebookLines
        editor.notebookLineColor = inkColor.withAlphaComponent(0.26)
        editor.needsDisplay = true
        editor.maximumLength = maximumLength.map { max($0, text.count) }
        editor.onPasteImage = { [weak coordinator = context.coordinator] data, type in
            coordinator?.pasteImage(data, type: type)
        }
        editor.onPasteImageError = { [weak coordinator = context.coordinator] message in
            coordinator?.parent.onImageError(message)
        }
        scroll.documentView = editor
        return scroll
    }
    func updateNSView(_ view: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = view.documentView as? PaperTextView else { return }
        context.coordinator.editor = editor
        editor.showsNotebookLines = notebookLines
        editor.notebookLineColor = inkColor.withAlphaComponent(0.26)
        editor.setAccessibilityLabel(L("笔记正文"))
        editor.needsDisplay = true
        editor.maximumLength = maximumLength.map { max($0, text.count) }
        // 打字时 text 正是刚从编辑器回传的值，先比长度再比内容，省掉大多数整串比较
        if !editor.hasMarkedText(), (editor.string as NSString).length != (text as NSString).length || editor.string != text {
            editor.string = text
            editor.undoManager?.removeAllActions()
            editor.applyBodyTypography(ink: inkColor, highlightsFlomoTags: highlightsFlomoTags)
        } else {
            editor.applyColors(ink: inkColor, highlightsFlomoTags: highlightsFlomoTags)
        }
        if editor.isEditable != editable { editor.isEditable = editable }
    }
    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PaperEditor
        weak var editor: PaperTextView?
        init(_ parent: PaperEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            guard !view.hasMarkedText() else { return }
            parent.text = view.string
        }
        func pasteImage(_ data: Data, type: UTType) {
            guard let editor else { return }
            guard parent.acceptsLocalImages else {
                parent.onImageError(L("flomo 不支持粘贴图片。可切换到 Apple 备忘录、Notion 或 Obsidian。"))
                return
            }
            do {
                let disk = DraftDisk(directory: parent.mediaDirectory.deletingLastPathComponent())
                let relative = try disk.saveImage(data, type: type)
                let location = editor.selectedRange().location
                let needsBreak = location > 0 && (editor.string as NSString).character(at: location - 1) != 10
                let marker = (needsBreak ? "\n" : "") + "![](\(relative))\n"
                let range = editor.selectedRange()
                if editor.shouldChangeText(in: range, replacementString: marker) {
                    editor.replaceCharacters(in: range, with: marker)
                    editor.didChangeText()
                    let cursor = range.location + marker.utf16.count
                    editor.setSelectedRange(NSRange(location: cursor, length: 0))
                    parent.onImagePasted()
                } else {
                    // This unique file was just created and never referenced.
                    let unused = try MediaFiles.imageURL(relative, directory: disk.directory)
                    try? FileManager.default.removeItem(at: unused)
                    parent.onImageError(L("正文剩余空间不足以插入图片，请删减后再粘贴，或在保存目标中编辑。"))
                }
            } catch {
                parent.onImageError(error.localizedDescription)
            }
        }
    }
}
