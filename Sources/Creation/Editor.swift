import AppKit
import SwiftUI
import ImageIO
import UniformTypeIdentifiers
private let bodyFixedLineHeight: CGFloat = 27
private let bodyTopInset: CGFloat = 2
private let listContinuation = try! NSRegularExpression(pattern: #"^([ \t]*)([-+*•]|[0-9]+[.)])(?:[ \t]+(\[[ xX]\][ \t]+)?(.*))?$"#)
extension NSAttributedString.Key { static let paperImage = NSAttributedString.Key("Dengzai.image")
    static let paperDivider = NSAttributedString.Key("Dengzai.divider")
    static let paperQuote = NSAttributedString.Key("Dengzai.quote") }
enum PaperStyle { static let body = NSFont.systemFont(ofSize: 16)
    static let mono = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
    static let hidden = NSFont.systemFont(ofSize: 1)
    static let headings: [NSFont] = [22, 19, 17].map { NSFont.systemFont(ofSize: $0, weight: .bold) }
    static let headingLineHeights: [CGFloat] = [36, 31, 28]
    static let imageHeight: CGFloat = 140
    static let imageLineHeight: CGFloat = imageHeight + 12
    static func glyphHeight(_ font: NSFont) -> CGFloat { ceil(font.ascender - font.descender) }
    static func baseline(_ font: NSFont, lineHeight: CGFloat) -> CGFloat { (lineHeight - glyphHeight(font)) / 2 + font.ascender }
    private static var paragraphs: [CGFloat: NSParagraphStyle] = [:]
    static func paragraph(_ height: CGFloat) -> NSParagraphStyle { if let cached = paragraphs[height] { return cached }
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = height
        paragraph.maximumLineHeight = height
        let style = paragraph.copy() as! NSParagraphStyle
        paragraphs[height] = style
        return style }
    private static var quoteParagraphs: [Int: NSParagraphStyle] = [:]
    static func quoteParagraph(indent: CGFloat) -> NSParagraphStyle {
        let key = Int((indent * 2).rounded())
        if let cached = quoteParagraphs[key] { return cached }
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = bodyFixedLineHeight
        paragraph.maximumLineHeight = bodyFixedLineHeight
        paragraph.headIndent = indent
        let style = paragraph.copy() as! NSParagraphStyle
        quoteParagraphs[key] = style
        return style
    }
    static var bodyParagraph: NSParagraphStyle { paragraph(bodyFixedLineHeight) }
    private static var derived: [String: NSFont] = [:]
    static func font(_ base: NSFont, adding trait: NSFontTraitMask) -> NSFont { let key = "\(base.fontName)-\(base.pointSize)-\(trait.rawValue)"
        if let cached = derived[key] { return cached }
        var font = NSFontManager.shared.convert(base, toHaveTrait: trait)
        if trait == .boldFontMask, font == base { font = NSFont.systemFont(ofSize: base.pointSize, weight: .semibold) }
        derived[key] = font
        return font }
    static func isFence(_ line: String) -> Bool { line.trimmingCharacters(in: .whitespaces).hasPrefix("```") }
    fileprivate static let inlineCode = try! NSRegularExpression(pattern: #"`([^`\n]+)`"#)
    fileprivate static let bold = try! NSRegularExpression(pattern: #"\*\*([^*\n]+?)\*\*"#)
    fileprivate static let italic = try! NSRegularExpression(pattern: #"(?<![*\w])\*([^*\n]+?)\*(?![*\w])"#)
    fileprivate static let strike = try! NSRegularExpression(pattern: #"~~([^~\n]+?)~~"#)
    fileprivate static let link = try! NSRegularExpression(pattern: #"\[([^\]\n]+)\]\(([^)\n]+)\)"#)
    fileprivate static let heading = try! NSRegularExpression(pattern: #"^(#{1,3}) "#)
    fileprivate static let quote = try! NSRegularExpression(pattern: #"^\s*> ?"#)
    fileprivate static let listMarker = try! NSRegularExpression(pattern: #"^[ \t]*([-*+•]|[0-9]+[.)])[ \t]+(\[[ xX]\][ \t]+)?"#)
    fileprivate static let flomoTag = try! NSRegularExpression(pattern: #"(?<!\S)#[\p{L}\p{M}\p{N}_-]+(?:/[\p{L}\p{M}\p{N}_-]+)*"#)
    fileprivate static let flomoTagTint = NSColor(srgbRed: 0.29, green: 0.44, blue: 0.87, alpha: 1) }
final class PaperLayoutDelegate: NSObject, NSLayoutManagerDelegate { func layoutManager(_ layoutManager: NSLayoutManager, shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>, in textContainer: NSTextContainer, forGlyphRange glyphRange: NSRange
    ) -> Bool { var height = bodyFixedLineHeight
        var font = PaperStyle.body
        if let storage = layoutManager.textStorage, storage.length > 0 { let index = min(layoutManager.characterIndexForGlyph(at: glyphRange.location), storage.length - 1)
            if let paragraph = storage.attribute(.paragraphStyle, at: index, effectiveRange: nil) as? NSParagraphStyle, paragraph.minimumLineHeight > 0 { height = paragraph.minimumLineHeight }
            if let lineFont = storage.attribute(.font, at: index, effectiveRange: nil) as? NSFont { font = lineFont } }
        lineFragmentRect.pointee.size.height = height
        lineFragmentUsedRect.pointee.size.height = height
        baselineOffset.pointee = PaperStyle.baseline(font, lineHeight: height)
        return true } }
final class PaperTextView: NSTextView, NSTextStorageDelegate { var showsNotebookLines = false { didSet { if oldValue != showsNotebookLines { needsDisplay = true } } }
    var placeholderLines: [String]? = nil { didSet { if oldValue != placeholderLines { needsDisplay = true } } }
    var notebookLineColor = NSColor.labelColor.withAlphaComponent(0.25) { didSet { if oldValue != notebookLineColor { needsDisplay = true } } }
    override func drawBackground(in rect: NSRect) { super.drawBackground(in: rect)
        guard showsNotebookLines, let manager = layoutManager, let container = textContainer else { return }
        let origin = textContainerOrigin
        let lines = NSBezierPath()
        lines.lineWidth = 0.75
        var bottom = origin.y
        let containerRect = rect.offsetBy(dx: -origin.x, dy: -origin.y)
        let visibleGlyphs = manager.glyphRange(forBoundingRectWithoutAdditionalLayout: containerRect, in: container)
        if visibleGlyphs.length > 0 {
            manager.enumerateLineFragments(forGlyphRange: visibleGlyphs) { fragment, _, _, _, _ in
                let y = origin.y + fragment.maxY - 1
                if fragment.height < 10 { return }
                lines.move(to: NSPoint(x: origin.x, y: y))
                lines.line(to: NSPoint(x: self.bounds.width - origin.x, y: y))
                bottom = max(bottom, origin.y + fragment.maxY) }
        }
        if manager.extraLineFragmentTextContainer === container { let extra = manager.extraLineFragmentRect
            let height = max(bodyFixedLineHeight, extra.height)
            let y = origin.y + extra.minY + height - 1
            if y >= rect.minY - 2 && y <= rect.maxY + 2 {
                lines.move(to: NSPoint(x: origin.x, y: y))
                lines.line(to: NSPoint(x: bounds.width - origin.x, y: y))
            }
            bottom = max(bottom, y + 1) }
        var y = bottom + bodyFixedLineHeight - 1
        while y < rect.maxY { if y >= rect.minY { lines.move(to: NSPoint(x: origin.x, y: y)); lines.line(to: NSPoint(x: bounds.width - origin.x, y: y)) }
            y += bodyFixedLineHeight }
        notebookLineColor.setStroke(); lines.stroke() }
    var maximumLength: Int?
    private var composing = false
    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) { composing = true
        defer { composing = false }
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange) }
    override func insertText(_ insertString: Any, replacementRange: NSRange) { let inserted = (insertString as? NSAttributedString)?.string ?? (insertString as? String ?? "")
        if !composing, selectedRange().length > 0, inserted.count == 1, let pair = MarkdownEditing.pairWrap(for: inserted) { let range = selectedRange()
            let selected = (string as NSString).substring(with: range)
            let wrapped = pair.open + selected + pair.close
            if shouldChangeText(in: range, replacementString: wrapped) { replaceCharacters(in: range, with: wrapped)
                didChangeText()
                setSelectedRange(NSRange(location: range.location + pair.open.utf16.count, length: selected.utf16.count)) }
            return }
        guard let maximumLength, !composing else { super.insertText(insertString, replacementRange: replacementRange)
            if !composing { updateSlashMenu() }
            return }
        let range = replacementRange.location == NSNotFound
            ? (hasMarkedText() ? markedRange() : selectedRange()) : replacementRange
        let accepted = ShortNotePolicy.acceptedInsertion(in: string, range: range, insertion: inserted, maximum: maximumLength)
        guard inserted.isEmpty || !accepted.isEmpty else { if hasMarkedText() { super.insertText("", replacementRange: markedRange()) }
            return }
        super.insertText(accepted, replacementRange: range)
        updateSlashMenu() }
    override func shouldChangeText(in affectedCharRange: NSRange, replacementString: String?) -> Bool { if let maximumLength, !composing, let replacementString {
            let proposed = (string as NSString).replacingCharacters(in: affectedCharRange, with: replacementString)
            if proposed.count > maximumLength { return false } }
        return super.shouldChangeText(in: affectedCharRange, replacementString: replacementString) }
    private let layoutDelegate = PaperLayoutDelegate()
    private(set) var ink: NSColor = .labelColor
    private var highlightsFlomoTags = false
    var baseDirectory: URL?
    private var fenceCount = 0
    private var pendingStyleRange: NSRange?
    private let slashMenu = MarkdownSlashMenuController()
    static func make() -> PaperTextView { let view = PaperTextView(usingTextLayoutManager: false)
        view.layoutManager?.delegate = view.layoutDelegate
        view.layoutManager?.allowsNonContiguousLayout = true
        view.textStorage?.delegate = view
        view.isRichText = false
        view.allowsUndo = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.textContainerInset = NSSize(width: 0, height: bodyTopInset)
        view.textContainer?.lineFragmentPadding = 0
        view.slashMenu.onSelect = { [weak view] command in
            view?.applySlashCommand(command) }
        return view }
    override func viewWillMove(toWindow newWindow: NSWindow?) { if newWindow == nil { slashMenu.dismiss() }
        super.viewWillMove(toWindow: newWindow) }
    override func resignFirstResponder() -> Bool { slashMenu.dismiss()
        return super.resignFirstResponder() }
    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) { var caret = rect
        caret.size.height = min(rect.height, PaperStyle.glyphHeight(caretFont()))
        caret.origin.y = rect.midY - caret.height / 2
        super.drawInsertionPoint(in: caret, color: color, turnedOn: flag) }
    private func caretFont() -> NSFont { guard let storage = textStorage, storage.length > 0 else { return PaperStyle.body }
        let ns: NSString = storage.mutableString
        let start = ns.paragraphRange(for: NSRange(location: min(selectedRange().location, ns.length), length: 0)).location
        guard start < ns.length, ns.character(at: start) != 10, let font = storage.attribute(.font, at: start, effectiveRange: nil) as? NSFont, font.pointSize > PaperStyle.hidden.pointSize
        else { return PaperStyle.body }
        return font }
    override func draw(_ rect: NSRect) { super.draw(rect)
        drawLineDecorations(in: rect)
        guard string.isEmpty, !hasMarkedText() else { return }
        let attrs: [NSAttributedString.Key: Any] = [.font: PaperStyle.body, .foregroundColor: NSColor.secondaryLabelColor]
        let font = PaperStyle.body
        let lines = placeholderLines ?? [L("刚刚想到什么？"), L("先放在这里。")]
        for (index, line) in lines.enumerated() { let top = textContainerOrigin.y + CGFloat(index) * bodyFixedLineHeight
            let y = top + PaperStyle.baseline(font, lineHeight: bodyFixedLineHeight) - font.ascender
            (line as NSString).draw(at: NSPoint(x: textContainerOrigin.x, y: y), withAttributes: attrs) } }
    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting stillSelectingFlag: Bool) { let hadDivider = selectionTouchesDivider()
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        if hadDivider || selectionTouchesDivider() { needsDisplay = true } }
    private func selectionTouchesDivider() -> Bool { guard let storage = textStorage, storage.length > 0 else { return false }
        let ns: NSString = storage.mutableString
        let loc = min(selectedRange().location, ns.length)
        let line = ns.lineRange(for: NSRange(location: loc, length: 0))
        let content = Self.contentRange(of: line, in: ns)
        guard content.length > 0 else { return false }
        return storage.attribute(.paperDivider, at: content.location, effectiveRange: nil) != nil }
    private func drawLineDecorations(in dirtyRect: NSRect) { guard let layoutManager, let textContainer, let storage = textStorage, storage.length > 0 else { return }
        let containerRect = dirtyRect.offsetBy(dx: -textContainerOrigin.x, dy: -textContainerOrigin.y)
        let glyphs = layoutManager.glyphRange(forBoundingRectWithoutAdditionalLayout: containerRect, in: textContainer)
        guard glyphs.length > 0 else { return }
        let ns: NSString = storage.mutableString
        let chars = ns.paragraphRange(for: layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
        if NSMaxRange(chars) > styledUpperBound { ensureStyled(through: min(ns.length, NSMaxRange(chars) + 2_000)) }
        let caret = selectedRange()
        var location = chars.location
        while location < NSMaxRange(chars) { let lineRange = ns.lineRange(for: NSRange(location: location, length: 0))
            let content = Self.contentRange(of: lineRange, in: ns)
            let image = storage.attribute(.paperImage, at: location, effectiveRange: nil) as? String
            let divider = storage.attribute(.paperDivider, at: location, effectiveRange: nil) != nil
            let quote = storage.attribute(.paperQuote, at: location, effectiveRange: nil) != nil
            if image != nil || divider { let glyphIndex = layoutManager.glyphIndexForCharacter(at: location)
                let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil).offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
                if fragment.intersects(dirtyRect) { if let image { drawThumbnail(image, in: fragment)
                    } else if divider { let editingDivider = caret.location >= content.location && caret.location <= NSMaxRange(content)
                        if editingDivider { let raw = ns.substring(with: content) as NSString
                            let y = fragment.minY + PaperStyle.baseline(PaperStyle.body, lineHeight: fragment.height) - PaperStyle.body.ascender
                            raw.draw(at: NSPoint(x: fragment.minX, y: y), withAttributes: [.font: PaperStyle.body, .foregroundColor: ink.withAlphaComponent(0.45)])
                        } else { drawDivider(in: fragment) } } }
            } else if quote {
                let targetRange = content.length > 0 ? content : NSRange(location: location, length: 1)
                let glyphRange = layoutManager.glyphRange(forCharacterRange: targetRange, actualCharacterRange: nil)
                if glyphRange.length > 0 {
                    let first = layoutManager.lineFragmentRect(forGlyphAt: glyphRange.location, effectiveRange: nil).offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
                    let last = layoutManager.lineFragmentRect(forGlyphAt: NSMaxRange(glyphRange) - 1, effectiveRange: nil).offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y)
                    let span = NSRect(x: first.minX, y: first.minY, width: max(first.width, last.width), height: max(first.height, last.maxY - first.minY))
                    if span.intersects(dirtyRect) {
                        let hasPrev = location > 0 && {
                            let prev = ns.lineRange(for: NSRange(location: location - 1, length: 0))
                            return prev.location < storage.length && storage.attribute(.paperQuote, at: prev.location, effectiveRange: nil) != nil
                        }()
                        let nextLoc = NSMaxRange(lineRange)
                        let hasNext = nextLoc < storage.length && storage.attribute(.paperQuote, at: nextLoc, effectiveRange: nil) != nil
                        drawQuoteBar(in: span, connectsTop: hasPrev, connectsBottom: hasNext)
                    }
                }
            }
            let next = NSMaxRange(lineRange)
            if next <= location { break }
            location = next } }
    private func drawDivider(in fragment: NSRect) { let y = fragment.midY.rounded(.down) + 0.5
        let path = NSBezierPath()
        path.lineWidth = 1
        path.move(to: NSPoint(x: fragment.minX, y: y))
        path.line(to: NSPoint(x: max(fragment.minX, bounds.maxX - textContainerOrigin.x), y: y))
        ink.withAlphaComponent(0.28).setStroke()
        path.stroke() }
    private func drawQuoteBar(in span: NSRect, connectsTop: Bool, connectsBottom: Bool) {
        let topInset: CGFloat = connectsTop ? 0 : 3
        let bottomInset: CGFloat = connectsBottom ? 0 : 3
        let height = max(4, span.height - topInset - bottomInset)
        let barRect = NSRect(x: span.minX + 1.5, y: span.minY + topInset, width: 2.5, height: height)
        let radius: CGFloat = (connectsTop && connectsBottom) ? 0 : 1.25
        let path = NSBezierPath(roundedRect: barRect, xRadius: radius, yRadius: radius)
        ink.withAlphaComponent(0.32).setFill()
        path.fill()
    }
    private func drawThumbnail(_ path: String, in fragment: NSRect) { guard let baseDirectory, let url = try? MediaFiles.imageURL(path, directory: baseDirectory), let image = ThumbnailCache.shared.image(at: url) else { return }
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
        clip.stroke() }
    private static func contentRange(of lineRange: NSRange, in ns: NSString) -> NSRange { var range = lineRange
        while range.length > 0 { let last = ns.character(at: NSMaxRange(range) - 1)
            if last == 10 || last == 13 { range.length -= 1; continue }
            break }
        return range }
    private static func countFences(_ ns: NSString) -> Int { var count = 0
        var search = NSRange(location: 0, length: ns.length)
        while true { let hit = ns.range(of: "```", options: .literal, range: search)
            guard hit.location != NSNotFound else { break }
            let line = ns.lineRange(for: NSRange(location: hit.location, length: 0))
            if PaperStyle.isFence(ns.substring(with: line)) { count += 1 }
            let next = NSMaxRange(line)
            guard next > search.location, next <= ns.length else { break }
            search = NSRange(location: next, length: ns.length - next) }
        return count }
    private static func insideCode(before location: Int, in ns: NSString) -> Bool { guard location > 0, ns.range(of: "```", options: .literal, range: NSRange(location: 0, length: location)).location != NSNotFound else { return false }
        var inside = false
        var cursor = 0
        while cursor < location { let line = ns.lineRange(for: NSRange(location: cursor, length: 0))
            if PaperStyle.isFence(ns.substring(with: line)) { inside.toggle() }
            let next = NSMaxRange(line)
            if next <= cursor { break }
            cursor = next }
        return inside }
    func style(_ storage: NSTextStorage, lines range: NSRange, colorsOnly: Bool = false) { guard storage.length > 0 else { return }
        let ns: NSString = storage.mutableString
        let start = min(range.location, ns.length)
        let target = ns.paragraphRange(for: NSRange(location: start, length: min(range.length, ns.length - start)))
        guard target.length > 0 else { return }
        let muted = ink.withAlphaComponent(0.38)
        let mutedAttr: [NSAttributedString.Key: Any] = [.foregroundColor: muted]
        let codeAttr: [NSAttributedString.Key: Any] = [.font: PaperStyle.mono, .backgroundColor: ink.withAlphaComponent(0.07)]
        let strikeAttr: [NSAttributedString.Key: Any] = [.strikethroughStyle: NSUnderlineStyle.single.rawValue]
        let underlineAttr: [NSAttributedString.Key: Any] = [.underlineStyle: NSUnderlineStyle.single.rawValue]
        let bodyBoldAttr: [NSAttributedString.Key: Any] = [.font: PaperStyle.font(PaperStyle.body, adding: .boldFontMask)]
        let bodyItalicAttr: [NSAttributedString.Key: Any] = [.font: PaperStyle.font(PaperStyle.body, adding: .italicFontMask)]
        let tagTint = PaperStyle.flomoTagTint
        let tagAttr: [NSAttributedString.Key: Any] = [.foregroundColor: ink.blended(withFraction: 0.28, of: tagTint) ?? ink, .backgroundColor: tagTint.withAlphaComponent(0.15)]
        var inCode = fenceCount > 0 ? Self.insideCode(before: target.location, in: ns) : false
        if colorsOnly { storage.addAttribute(.foregroundColor, value: ink, range: target)
            storage.removeAttribute(.backgroundColor, range: target)
        } else { storage.setAttributes([.font: PaperStyle.body, .foregroundColor: ink, .paragraphStyle: PaperStyle.bodyParagraph], range: target) }
        func apply(_ attrs: [NSAttributedString.Key: Any], _ range: NSRange) { guard range.length > 0 else { return }
            if colorsOnly { let colors = attrs.filter { $0.key == .foregroundColor || $0.key == .backgroundColor }
                if !colors.isEmpty { storage.addAttributes(colors, range: range) }
            } else { storage.addAttributes(attrs, range: range) } }
        var location = target.location
        let targetEnd = NSMaxRange(target)
        while location < targetEnd { let lineRange = ns.lineRange(for: NSRange(location: location, length: 0))
            let content = Self.contentRange(of: lineRange, in: ns)
            if content.length > 0 { let first = ns.character(at: content.location)
                let text = ns.substring(with: content)
                let whole = NSRange(location: 0, length: content.length)
                func local(_ r: NSRange) -> NSRange { NSRange(location: content.location + r.location, length: r.length) }
                if (first == 0x60 || first == 0x20 || first == 0x09) && PaperStyle.isFence(text) { apply([.font: PaperStyle.mono, .foregroundColor: muted], content)
                    inCode.toggle()
                } else if inCode { apply([.font: PaperStyle.mono], content)
                } else if content.length >= 3 && (first == 0x2D || first == 0x2A || first == 0x5F || first == 0x20) && NoteMarkup.isDividerMarker(text) { apply([.foregroundColor: NSColor.clear, .paperDivider: true], content)
                } else if (first == 0x21 || first == 0x20) && text.contains("]("), let path = imagePath(text) { let isLocal = !path.hasPrefix("http://") && !path.hasPrefix("https://")
                    if isLocal, let baseDirectory, (try? MediaFiles.imageURL(path, directory: baseDirectory)) != nil { apply([.font: PaperStyle.hidden, .foregroundColor: NSColor.clear, .paperImage: path], content)
                        apply([.paragraphStyle: PaperStyle.paragraph(PaperStyle.imageLineHeight)], lineRange)
                    } else { apply(mutedAttr, content) }
                } else { var font = PaperStyle.body, textRange = whole
                    if first == 0x23, let m = PaperStyle.heading.firstMatch(in: text, range: whole) { let level = m.range(at: 1).length - 1
                        font = PaperStyle.headings[level]
                        apply([.font: font, .paragraphStyle: PaperStyle.paragraph(PaperStyle.headingLineHeights[level])], lineRange)
                        apply(mutedAttr, local(m.range))
                        textRange = NSRange(location: m.range.length, length: whole.length - m.range.length)
                    } else if (first == 0x3E || first == 0x20 || first == 0x09), let m = PaperStyle.quote.firstMatch(in: text, range: whole) {
                        let prefix = (text as NSString).substring(with: m.range)
                        let indent = ceil((prefix as NSString).size(withAttributes: [.font: PaperStyle.body]).width)
                        apply([.paragraphStyle: PaperStyle.quoteParagraph(indent: indent)], lineRange)
                        apply([.foregroundColor: NSColor.clear, .paperQuote: true], local(m.range))
                        apply([.foregroundColor: ink.withAlphaComponent(0.72)], local(NSRange(location: m.range.length, length: whole.length - m.range.length)))
                        textRange = NSRange(location: m.range.length, length: whole.length - m.range.length)
                    } else if (first == 0x2D || first == 0x2A || first == 0x2B || first == 0x2022 || first == 0x20 || first == 0x09 || (first >= 0x30 && first <= 0x39)), let m = PaperStyle.listMarker.firstMatch(in: text, range: whole) {
                        let prefix = (text as NSString).substring(with: m.range)
                        let indent = min(160, ceil((prefix as NSString).size(withAttributes: [.font: PaperStyle.body]).width))
                        apply([.paragraphStyle: PaperStyle.quoteParagraph(indent: indent)], lineRange)
                        apply([.foregroundColor: ink.withAlphaComponent(0.5)], local(m.range))
                        textRange = NSRange(location: m.range.length, length: whole.length - m.range.length)
                        if m.range(at: 2).location != NSNotFound { let taskToken = (text as NSString).substring(with: m.range(at: 2))
                            if taskToken.hasPrefix("[x]") || taskToken.hasPrefix("[X]") { apply([.foregroundColor: ink.withAlphaComponent(0.46), .strikethroughStyle: NSUnderlineStyle.single.rawValue], local(textRange)) } } }
                    styleInline(text, range: textRange, font: font, mutedAttr: mutedAttr, codeAttr: codeAttr, strikeAttr: strikeAttr, underlineAttr: underlineAttr, bodyBoldAttr: bodyBoldAttr, bodyItalicAttr: bodyItalicAttr, tagAttr: tagAttr, offset: content.location, apply: apply)
                } }
            let next = NSMaxRange(lineRange)
            if next <= location { break }
            location = next } }
    private func styleInline(_ text: String, range: NSRange, font: NSFont, mutedAttr: [NSAttributedString.Key: Any], codeAttr: [NSAttributedString.Key: Any],
        strikeAttr: [NSAttributedString.Key: Any], underlineAttr: [NSAttributedString.Key: Any],
        bodyBoldAttr: [NSAttributedString.Key: Any], bodyItalicAttr: [NSAttributedString.Key: Any], tagAttr: [NSAttributedString.Key: Any], offset: Int, apply: ([NSAttributedString.Key: Any], NSRange) -> Void
    ) { guard range.length > 1 else { return }
        func shifted(_ r: NSRange) -> NSRange { NSRange(location: offset + r.location, length: r.length) }
        var hasTick = false, hasStar = false, hasTilde = false, hasBracket = false, hasHash = false
        for b in text.utf8 { switch b {
            case 0x60: hasTick = true
            case 0x2A: hasStar = true
            case 0x7E: hasTilde = true
            case 0x5B: hasBracket = true
            case 0x23: hasHash = true
            default: break } }
        guard hasTick || hasStar || hasTilde || hasBracket || (highlightsFlomoTags && hasHash) else { return }
        var code: [NSRange] = []
        if hasTick { for m in PaperStyle.inlineCode.matches(in: text, range: range) { code.append(m.range)
                apply(codeAttr, shifted(m.range))
                apply(mutedAttr, shifted(NSRange(location: m.range.location, length: 1)))
                apply(mutedAttr, shifted(NSRange(location: NSMaxRange(m.range) - 1, length: 1))) } }
        func outsideCode(_ r: NSRange) -> Bool { code.isEmpty || !code.contains { NSIntersectionRange($0, r).length > 0 } }
        func wrapped(_ regex: NSRegularExpression, marker: Int, _ attributes: [NSAttributedString.Key: Any]) { let matches = regex.matches(in: text, range: range)
            guard !matches.isEmpty else { return }
            for m in matches where outsideCode(m.range) { apply(attributes, shifted(m.range(at: 1)))
                apply(mutedAttr, shifted(NSRange(location: m.range.location, length: marker)))
                apply(mutedAttr, shifted(NSRange(location: NSMaxRange(m.range) - marker, length: marker))) } }
        if hasStar { let isBody = font === PaperStyle.body
            wrapped(PaperStyle.bold, marker: 2, isBody ? bodyBoldAttr : [.font: PaperStyle.font(font, adding: .boldFontMask)])
            wrapped(PaperStyle.italic, marker: 1, isBody ? bodyItalicAttr : [.font: PaperStyle.font(font, adding: .italicFontMask)]) }
        if hasTilde { wrapped(PaperStyle.strike, marker: 2, strikeAttr) }
        if hasBracket { for m in PaperStyle.link.matches(in: text, range: range) where outsideCode(m.range) { apply(underlineAttr, shifted(m.range(at: 1)))
                apply(mutedAttr, shifted(NSRange(location: m.range.location, length: 1)))
                apply(mutedAttr, shifted(NSRange(location: NSMaxRange(m.range(at: 1)), length: NSMaxRange(m.range) - NSMaxRange(m.range(at: 1))))) } }
        if highlightsFlomoTags, hasHash { for match in PaperStyle.flomoTag.matches(in: text, range: range) where outsideCode(match.range) { apply(tagAttr, shifted(match.range)) } } }
    private func imagePath(_ line: String) -> String? { let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("!["), trimmed.hasSuffix(")"), let close = trimmed.range(of: "](") else { return nil }
        let path = trimmed[close.upperBound..<trimmed.index(before: trimmed.endIndex)].trimmingCharacters(in: .whitespaces)
        return path.isEmpty ? nil : path }
    func textStorage(_ textStorage: NSTextStorage, willProcessEditing editedMask: NSTextStorageEditActions, range editedRange: NSRange, changeInLength delta: Int) { guard editedMask.contains(.editedCharacters) else { return }
        let ns: NSString = textStorage.mutableString
        var range = editedRange
        let line = ns.lineRange(for: NSRange(location: min(editedRange.location, ns.length), length: min(editedRange.length, max(0, ns.length - min(editedRange.location, ns.length)))))
        if fenceCount > 0 || ns.range(of: "```", options: .literal, range: line).location != NSNotFound { let fences = Self.countFences(ns)
            if fences != fenceCount { fenceCount = fences
                range = NSRange(location: editedRange.location, length: ns.length - editedRange.location) } }
        pendingStyleRange = pendingStyleRange.map { NSUnionRange($0, range) } ?? range }
    override func didChangeText() { super.didChangeText()
        finishPendingStyling() }
    override func unmarkText() { super.unmarkText()
        finishPendingStyling() }
    private var styledUpperBound = 0
    private static let eagerStyleLimit = 4_000
    private func ensureStyled(through location: Int) {
        guard let storage = textStorage, storage.length > 0, styledUpperBound < storage.length else { return }
        let target = min(storage.length, max(location, styledUpperBound))
        guard target > styledUpperBound else { return }
        let start = styledUpperBound
        styledUpperBound = target
        storage.beginEditing()
        style(storage, lines: NSRange(location: start, length: target - start))
        storage.endEditing()
    }
    private func finishPendingStyling() { guard !hasMarkedText() else { return }
        if let range = pendingStyleRange, let storage = textStorage { pendingStyleRange = nil
            let selection = selectedRanges
            storage.beginEditing()
            style(storage, lines: range)
            storage.endEditing()
            if NSMaxRange(range) > styledUpperBound { styledUpperBound = min(storage.length, NSMaxRange(range)) }
            selectedRanges = selection }
        typingAttributes = [.font: PaperStyle.body, .foregroundColor: ink, .paragraphStyle: PaperStyle.bodyParagraph] }
    func applyBodyTypography(ink: NSColor, highlightsFlomoTags: Bool = false) { self.ink = ink
        self.highlightsFlomoTags = highlightsFlomoTags
        pendingStyleRange = nil
        font = PaperStyle.body
        insertionPointColor = ink
        defaultParagraphStyle = PaperStyle.bodyParagraph
        typingAttributes = [.font: PaperStyle.body, .foregroundColor: ink, .paragraphStyle: PaperStyle.bodyParagraph]
        if let storage = textStorage, storage.length > 0 {
            let ns: NSString = storage.mutableString
            fenceCount = ns.length <= Self.eagerStyleLimit ? Self.countFences(ns) : (ns.range(of: "```", options: .literal).location == NSNotFound ? 0 : Self.countFences(ns))
            storage.beginEditing()
            if storage.length > Self.eagerStyleLimit {
                storage.setAttributes([.font: PaperStyle.body, .foregroundColor: ink, .paragraphStyle: PaperStyle.bodyParagraph], range: NSRange(location: 0, length: storage.length))
                let initial = min(storage.length, Self.eagerStyleLimit)
                style(storage, lines: NSRange(location: 0, length: initial))
                styledUpperBound = initial
            } else {
                style(storage, lines: NSRange(location: 0, length: storage.length))
                styledUpperBound = storage.length
            }
            storage.endEditing()
        } else { styledUpperBound = 0 }
        needsDisplay = true }
    func applyColors(ink: NSColor, highlightsFlomoTags: Bool) { guard !hasMarkedText(), ink != self.ink || highlightsFlomoTags != self.highlightsFlomoTags else { return }
        self.ink = ink
        self.highlightsFlomoTags = highlightsFlomoTags
        insertionPointColor = ink
        typingAttributes[.foregroundColor] = ink
        if let storage = textStorage, storage.length > 0 { storage.beginEditing()
            let limit = styledUpperBound > 0 ? min(storage.length, styledUpperBound) : storage.length
            if limit < storage.length {
                storage.addAttribute(.foregroundColor, value: ink, range: NSRange(location: limit, length: storage.length - limit))
                storage.removeAttribute(.backgroundColor, range: NSRange(location: limit, length: storage.length - limit))
            }
            style(storage, lines: NSRange(location: 0, length: limit), colorsOnly: true)
            storage.endEditing() }
        needsDisplay = true }
    override func insertNewline(_ sender: Any?) { if slashMenu.isVisible, let command = slashMenu.currentCommand { applySlashCommand(command)
            return }
        guard !hasMarkedText(), selectedRange().length == 0 else { super.insertNewline(sender); return }
        guard let ns: NSString = textStorage?.mutableString else { super.insertNewline(sender); return }
        let cursor = selectedRange().location
        let line = ns.lineRange(for: NSRange(location: cursor, length: 0))
        let contentRange = Self.contentRange(of: line, in: ns)
        let lineText = ns.substring(with: contentRange)
        if NoteMarkup.isDividerMarker(lineText) || MarkdownEditing.isPrefixedDivider(lineText) { if lineText != "---" { replaceCharacters(in: contentRange, with: "---") }
            let insertAt = contentRange.location + 3
            setSelectedRange(NSRange(location: insertAt, length: 0))
            insertText("\n", replacementRange: selectedRange())
            return }
        if !Self.insideCode(before: line.location, in: ns), PaperStyle.isFence(lineText), cursor == NSMaxRange(contentRange), Self.countFences(ns) % 2 == 1 { let insertion = "\n\n```"
            let range = selectedRange()
            if shouldChangeText(in: range, replacementString: insertion) { replaceCharacters(in: range, with: insertion)
                didChangeText()
                setSelectedRange(NSRange(location: range.location + 1, length: 0)) }
            return }
        guard !Self.insideCode(before: line.location, in: ns) else { super.insertNewline(sender); return }
        if let quoteEdit = MarkdownEditing.quoteNewline(in: string, cursor: cursor) { applyEdit(quoteEdit)
            return }
        let prefix = ns.substring(with: NSRange(location: line.location, length: cursor - line.location)) as NSString
        guard let m = listContinuation.firstMatch(in: prefix as String, range: NSRange(location: 0, length: prefix.length)) else { super.insertNewline(sender); return }
        let itemRange = m.range(at: 4)
        let beforeCursor = itemRange.location == NSNotFound ? "" : prefix.substring(with: itemRange)
        let afterCursor = ns.substring(with: NSRange(location: cursor, length: NSMaxRange(contentRange) - cursor))
        if (beforeCursor + afterCursor).trimmingCharacters(in: .whitespaces).isEmpty { if shouldChangeText(in: contentRange, replacementString: "") { replaceCharacters(in: contentRange, with: "")
                setSelectedRange(NSRange(location: contentRange.location, length: 0))
                didChangeText() }
            return }
        let marker = prefix.substring(with: m.range(at: 2))
        let next = Int(marker.dropLast()).map { String($0 + 1) + marker.suffix(1) } ?? marker
        let task = m.range(at: 3).location == NSNotFound ? "" : "[ ] "
        let insertion = "\n" + prefix.substring(with: m.range(at: 1)) + next + " " + task
        let sel = selectedRange()
        if Int(marker.dropLast()) != nil {
            let base = MarkdownEditing.EditResult(replaceRange: sel, replacement: insertion, newSelection: NSRange(location: sel.location + insertion.utf16.count, length: 0))
            applyEdit(MarkdownEditing.renumberOrderedLists(originalText: string, baseEdit: base, mutateFromLocation: sel.location + 1))
        } else {
            insertText(insertion, replacementRange: sel)
        } }
    override func insertTab(_ sender: Any?) { if slashMenu.isVisible, let command = slashMenu.currentCommand { applySlashCommand(command)
            return }
        guard isEditable, !hasMarkedText() else { super.insertTab(sender); return }
        guard let ns: NSString = textStorage?.mutableString else { slashMenu.dismiss(); return }
        let line = ns.lineRange(for: NSRange(location: min(selectedRange().location, ns.length), length: 0))
        if !Self.insideCode(before: line.location, in: ns), let edit = MarkdownEditing.indentList(in: string, selection: selectedRange(), outdent: false) { applyEdit(edit)
            return }
        super.insertTab(sender) }
    override func insertBacktab(_ sender: Any?) { guard isEditable, !hasMarkedText() else { super.insertBacktab(sender); return }
        guard let ns: NSString = textStorage?.mutableString else { slashMenu.dismiss(); return }
        let line = ns.lineRange(for: NSRange(location: min(selectedRange().location, ns.length), length: 0))
        if !Self.insideCode(before: line.location, in: ns), let edit = MarkdownEditing.indentList(in: string, selection: selectedRange(), outdent: true) { applyEdit(edit)
            return }
        super.insertBacktab(sender) }
    override func deleteBackward(_ sender: Any?) { if isEditable, !hasMarkedText(), selectedRange().length == 0 { let ns = string as NSString
            let cursor = selectedRange().location
            let line = ns.lineRange(for: NSRange(location: min(cursor, ns.length), length: 0))
            if !Self.insideCode(before: line.location, in: ns), let edit = MarkdownEditing.smartBackspace(in: string, cursor: cursor) { applyEdit(edit)
                updateSlashMenu()
                return } }
        super.deleteBackward(sender)
        updateSlashMenu() }
    override func doCommand(by selector: Selector) { if slashMenu.isVisible { switch selector {
            case #selector(moveUp(_:)): slashMenu.moveSelection(-1); return
            case #selector(moveDown(_:)): slashMenu.moveSelection(1); return
            case #selector(cancelOperation(_:)): slashMenu.dismiss(); return
            default: break } }
        super.doCommand(by: selector)
        if slashMenu.isVisible { updateSlashMenu() } }
    override func mouseDown(with event: NSEvent) { slashMenu.dismiss()
        if isEditable, !hasMarkedText(), event.clickCount == 1 { let point = convert(event.locationInWindow, from: nil)
            let index = characterIndexForInsertion(at: point)
            if MarkdownEditing.checkboxRange(in: string, at: index) != nil, let edit = MarkdownEditing.toggleTodo(in: string, cursor: index, convertPlainLine: false) { applyEdit(edit)
                return } }
        super.mouseDown(with: event) }
    var acceptsLocalImages = true
    var onPasteImage: ((Data, UTType) -> Void)?
    var onPasteImageError: ((String) -> Void)?
    var onImageDragging: ((Bool) -> Void)?
    static func imageFileURLs(from board: NSPasteboard) -> [(URL, UTType)] { let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        guard let urls = board.readObjects(forClasses: [NSURL.self], options: options) as? [URL] else { return [] }
        return urls.compactMap { url in
            guard let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image) else { return nil }
            return (url, type) } }
    private static func containsImage(_ board: NSPasteboard) -> Bool {
        !imageFileURLs(from: board).isEmpty || board.data(forType: .png) != nil || board.data(forType: .tiff) != nil
    }
    @discardableResult
    private func importImages(from board: NSPasteboard) -> Bool { let images = Self.imageFileURLs(from: board)
        if !images.isEmpty { for (url, type) in images { do { onPasteImage?(try MediaFiles.importImage(url), type) } catch { onPasteImageError?(error.localizedDescription); break } }
            return true }
        if let data = board.data(forType: .png) { onPasteImage?(data, .png); return true }
        if let data = board.data(forType: .tiff) { onPasteImage?(data, .tiff); return true }
        if let image = NSImage(pasteboard: board), let tiff = image.tiffRepresentation { onPasteImage?(tiff, .tiff); return true }
        return false }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { guard isEditable else { return [] }
        if Self.containsImage(sender.draggingPasteboard) { onImageDragging?(true)
            guard acceptsLocalImages else { return .generic }
            let op = super.draggingEntered(sender)
            return op.isEmpty ? .copy : op }
        return super.draggingEntered(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { guard isEditable else { return [] }
        if Self.containsImage(sender.draggingPasteboard) {
            guard acceptsLocalImages else { return .generic }
            let op = super.draggingUpdated(sender)
            return op.isEmpty ? .copy : op }
        return super.draggingUpdated(sender) }
    override func draggingExited(_ sender: NSDraggingInfo?) { onImageDragging?(false)
        super.draggingExited(sender) }
    override func draggingEnded(_ sender: NSDraggingInfo) { onImageDragging?(false)
        super.draggingEnded(sender) }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { onImageDragging?(false)
        guard isEditable else { return false }
        let board = sender.draggingPasteboard
        if Self.containsImage(board) {
            guard acceptsLocalImages else {
                NSSound.beep()
                onPasteImageError?(L("仅 Notion 与 Obsidian 支持插入图片，请先切换保存目标。"))
                return false
            }
            let point = convert(sender.draggingLocation, from: nil)
            let index = characterIndexForInsertion(at: point)
            setSelectedRange(NSRange(location: index, length: 0))
            return importImages(from: board) }
        return super.performDragOperation(sender) }
    override func paste(_ sender: Any?) { let board = NSPasteboard.general
        if importImages(from: board) { return }
        if let text = board.string(forType: .string) { if !hasMarkedText(), let linkEdit = MarkdownEditing.linkPaste(in: string, selection: selectedRange(), pasted: text) { applyEdit(linkEdit)
                return }
            if maximumLength != nil { insertText(text, replacementRange: selectedRange()); return } }
        super.paste(sender) }
    override func performKeyEquivalent(with event: NSEvent) -> Bool { guard isEditable, !hasMarkedText() else { return super.performKeyEquivalent(with: event) }
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard mods.contains(.command), !mods.contains(.control), !mods.contains(.option), let chars = event.charactersIgnoringModifiers?.lowercased() else { return super.performKeyEquivalent(with: event) }
        if mods.contains(.shift) { switch chars {
            case "x", "s": wrapSelection(open: "~~", close: "~~"); return true
            default: return super.performKeyEquivalent(with: event) } }
        if event.keyCode == 36 || chars == "\r" { toggleTodoAtCursor()
            return true }
        switch chars {
        case "b": wrapSelection(open: "**", close: "**"); return true
        case "i": wrapSelection(open: "*", close: "*"); return true
        case "e": wrapSelection(open: "`", close: "`"); return true
        case "k": insertMarkdownLink(); return true
        default: return super.performKeyEquivalent(with: event) } }
    func wrapSelection(open: String, close: String) { applyEdit(MarkdownEditing.toggleWrap(in: string, selection: selectedRange(), open: open, close: close)) }
    func insertMarkdownLink() { let clip = NSPasteboard.general.string(forType: .string)
        applyEdit(MarkdownEditing.insertLink(in: string, selection: selectedRange(), clipboardString: clip)) }
    func toggleTodoAtCursor() { guard let edit = MarkdownEditing.toggleTodo(in: string, cursor: selectedRange().location, convertPlainLine: true) else { return }
        applyEdit(edit) }
    private func applyEdit(_ edit: MarkdownEditing.EditResult) { if shouldChangeText(in: edit.replaceRange, replacementString: edit.replacement) { replaceCharacters(in: edit.replaceRange, with: edit.replacement)
            didChangeText()
            setSelectedRange(edit.newSelection) } }
    func updateSlashMenu() { guard isEditable, !hasMarkedText(), selectedRange().length == 0, let window else { slashMenu.dismiss()
            return }
        let cursor = selectedRange().location
        guard let ns: NSString = textStorage?.mutableString else { slashMenu.dismiss(); return }
        let line = ns.lineRange(for: NSRange(location: min(cursor, ns.length), length: 0))
        guard !Self.insideCode(before: line.location, in: ns), let match = MarkdownEditing.slashQuery(in: string, cursor: cursor) else { slashMenu.dismiss()
            return }
        let items = MarkdownSlashCommand.filter(match.query)
        guard !items.isEmpty else { slashMenu.dismiss(); return }
        let caretRect = firstRect(forCharacterRange: NSRange(location: cursor, length: 0), actualRange: nil)
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        slashMenu.show(items: items, anchoredAt: caretRect, in: window, dark: dark) }
    func applySlashCommand(_ command: MarkdownSlashCommand) { slashMenu.dismiss()
        applyEdit(MarkdownEditing.applySlashCommand(command, in: string, cursor: selectedRange().location)) } }
struct PaperEditor: NSViewRepresentable {
    @AppStorage("Dengzai.Text.notebookLines") private var notebookLines = false
    @Binding var text: String
    var editable: Bool
    var mediaDirectory: URL
    var inkColor: NSColor
    var highlightsFlomoTags = false
    var maximumLength: Int? = nil
    var placeholderLines: [String]? = nil
    var onImagePasted: () -> Void
    var acceptsLocalImages = true
    var onImageError: (String) -> Void = { _ in NSSound.beep() }
    var onImageDragging: (Bool) -> Void = { _ in }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView { let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.hasHorizontalScroller = false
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
        editor.placeholderLines = placeholderLines
        editor.needsDisplay = true
        editor.maximumLength = maximumLength.map { max($0, text.count) }
        editor.acceptsLocalImages = acceptsLocalImages
        editor.onPasteImage = { [weak coordinator = context.coordinator] data, type in
            coordinator?.pasteImage(data, type: type) }
        editor.onPasteImageError = { [weak coordinator = context.coordinator] message in
            coordinator?.parent.onImageError(message) }
        editor.onImageDragging = { [weak coordinator = context.coordinator] active in
            coordinator?.parent.onImageDragging(active) }
        scroll.documentView = editor
        return scroll }
    func updateNSView(_ view: NSScrollView, context: Context) { context.coordinator.parent = self
        guard let editor = view.documentView as? PaperTextView else { return }
        context.coordinator.editor = editor
        editor.showsNotebookLines = notebookLines
        editor.notebookLineColor = inkColor.withAlphaComponent(0.26)
        editor.placeholderLines = placeholderLines
        let label = L("笔记正文")
        if editor.accessibilityLabel() != label { editor.setAccessibilityLabel(label) }
        editor.acceptsLocalImages = acceptsLocalImages
        editor.onImageDragging = { [weak coordinator = context.coordinator] active in
            coordinator?.parent.onImageDragging(active) }
        let syncedFromEditor = context.coordinator.lastSyncedText == text
        if let maximumLength {
            let nextMax = syncedFromEditor ? max(maximumLength, editor.maximumLength ?? 0) : max(maximumLength, text.count)
            if editor.maximumLength != nextMax { editor.maximumLength = nextMax }
        } else if editor.maximumLength != nil {
            editor.maximumLength = nil
        }
        if !editor.hasMarkedText(), !syncedFromEditor,
           (editor.textStorage?.length ?? 0) != text.utf16.count || editor.string != text {
            editor.string = text
            context.coordinator.lastSyncedText = text
            editor.undoManager?.removeAllActions()
            editor.applyBodyTypography(ink: inkColor, highlightsFlomoTags: highlightsFlomoTags)
        } else {
            editor.applyColors(ink: inkColor, highlightsFlomoTags: highlightsFlomoTags)
        }
        if editor.isEditable != editable { editor.isEditable = editable } }
    class Coordinator: NSObject, NSTextViewDelegate { var parent: PaperEditor
        weak var editor: PaperTextView?
        var lastSyncedText: String?
        init(_ parent: PaperEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) { guard let view = notification.object as? NSTextView else { return }
            guard !view.hasMarkedText() else { return }
            let next = view.string
            lastSyncedText = next
            parent.text = next }
        func pasteImage(_ data: Data, type: UTType) { guard let editor else { return }
            guard parent.acceptsLocalImages else { parent.onImageError(L("仅 Notion 与 Obsidian 支持插入图片，请先切换保存目标。"))
                return }
            do { let disk = DraftDisk(directory: parent.mediaDirectory.deletingLastPathComponent())
                let relative = try disk.saveImage(data, type: type)
                let location = editor.selectedRange().location
                let needsBreak = location > 0 && (editor.string as NSString).character(at: location - 1) != 10
                let marker = (needsBreak ? "\n" : "") + "![](\(relative))\n"
                let range = editor.selectedRange()
                if editor.shouldChangeText(in: range, replacementString: marker) { editor.replaceCharacters(in: range, with: marker)
                    editor.didChangeText()
                    let cursor = range.location + marker.utf16.count
                    editor.setSelectedRange(NSRange(location: cursor, length: 0))
                    parent.onImagePasted()
                } else { let unused = try MediaFiles.imageURL(relative, directory: disk.directory)
                    try? FileManager.default.removeItem(at: unused)
                    parent.onImageError(L("正文剩余空间不足以插入图片，请删减后再粘贴，或在保存目标中编辑。")) }
            } catch { parent.onImageError(error.localizedDescription) } } } }
