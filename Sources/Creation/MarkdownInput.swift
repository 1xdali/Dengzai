import AppKit
import SwiftUI
enum MarkdownEditing { private static let listIndentRegex = try! NSRegularExpression(pattern: #"^([ \t]*)([-+*•]|[0-9]+[.)])[ \t]+"#)
    private static let smartPrefixRegex = try! NSRegularExpression(pattern: #"^([ \t]*)((?:[-+*•]|[0-9]+[.)])[ \t]+(?:\[[ xX]\][ \t]+)?|>[ \t]*)$"#)
    private static let quoteContinuationRegex = try! NSRegularExpression(pattern: #"^([ \t]*)(>[ \t]?)(.*)$"#)
    private static let todoPrefixRegex = try! NSRegularExpression(pattern: #"^([ \t]*[-+*•][ \t]+)\[([ xX])\]([ \t]+|$)"#)
    struct EditResult: Equatable { let replaceRange: NSRange
        let replacement: String
        let newSelection: NSRange }
    static func toggleWrap(in text: String, selection: NSRange, open: String, close: String) -> EditResult { let ns = text as NSString
        let openLen = open.utf16.count
        let closeLen = close.utf16.count
        let selected = ns.substring(with: selection)
        if selection.location >= openLen, NSMaxRange(selection) + closeLen <= ns.length { let before = ns.substring(with: NSRange(location: selection.location - openLen, length: openLen))
            let after = ns.substring(with: NSRange(location: NSMaxRange(selection), length: closeLen))
            let isDoubleStarConflict = open == "*" && close == "*" && selection.location >= 2 && NSMaxRange(selection) + 2 <= ns.length
                && ns.substring(with: NSRange(location: selection.location - 2, length: 2)) == "**"
                && ns.substring(with: NSRange(location: NSMaxRange(selection), length: 2)) == "**"
            if before == open && after == close && !isDoubleStarConflict { let outer = NSRange(location: selection.location - openLen, length: selection.length + openLen + closeLen)
                return EditResult(replaceRange: outer, replacement: selected, newSelection: NSRange(location: outer.location, length: selection.length)) } }
        if selected.utf16.count >= openLen + closeLen, selected.hasPrefix(open), selected.hasSuffix(close) { let innerLen = selection.length - openLen - closeLen
            let inner = (selected as NSString).substring(with: NSRange(location: openLen, length: innerLen))
            return EditResult(replaceRange: selection, replacement: inner, newSelection: NSRange(location: selection.location, length: innerLen)) }
        let replacement = open + selected + close
        return EditResult(replaceRange: selection, replacement: replacement, newSelection: NSRange(location: selection.location + openLen, length: selection.length)) }
    static func insertLink(in text: String, selection: NSRange, clipboardString: String?) -> EditResult { let ns = text as NSString
        let selected = ns.substring(with: selection)
        let clipboardURL = clipboardString.flatMap(validWebURL)
        if !selected.isEmpty { if let url = clipboardURL { let replacement = "[\(selected)](\(url))"
                return EditResult(replaceRange: selection, replacement: replacement, newSelection: NSRange(location: selection.location + replacement.utf16.count, length: 0)) }
            if let url = validWebURL(selected) { let replacement = "[](\(url))"
                return EditResult(replaceRange: selection, replacement: replacement, newSelection: NSRange(location: selection.location + 1, length: 0)) }
            let replacement = "[\(selected)](url)"
            let urlStart = selection.location + 1 + selected.utf16.count + 2
            return EditResult(replaceRange: selection, replacement: replacement, newSelection: NSRange(location: urlStart, length: 3)) }
        if let url = clipboardURL { let replacement = "[](\(url))"
            return EditResult(replaceRange: selection, replacement: replacement, newSelection: NSRange(location: selection.location + 1, length: 0)) }
        let replacement = "[](url)"
        return EditResult(replaceRange: selection, replacement: replacement, newSelection: NSRange(location: selection.location + 1, length: 0)) }
    static func linkPaste(in text: String, selection: NSRange, pasted: String) -> EditResult? { guard selection.length > 0, let url = validWebURL(pasted) else { return nil }
        let selected = (text as NSString).substring(with: selection)
        guard !selected.contains("\n"), !selected.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        guard validWebURL(selected) == nil else { return nil }
        let replacement = "[\(selected)](\(url))"
        return EditResult(replaceRange: selection, replacement: replacement, newSelection: NSRange(location: selection.location + replacement.utf16.count, length: 0)) }
    static func validWebURL(_ raw: String) -> String? { let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        guard let components = URLComponents(string: trimmed), let scheme = components.scheme?.lowercased(), (scheme == "http" || scheme == "https"), let host = components.host, !host.isEmpty else { return nil }
        return trimmed }
    static func pairWrap(for typed: String) -> (open: String, close: String)? { switch typed {
        case "*": return ("*", "*")
        case "`": return ("`", "`")
        case "~": return ("~", "~")
        case "[": return ("[", "]")
        default: return nil } }
    private struct ParsedListLine {
        let indentWidth: Int
        let marker: String
        let markerRange: NSRange
        let ordered: (number: Int, delimiter: Character)?
    }
    private static func parseListLine(_ line: String) -> ParsedListLine? {
        let ns = line as NSString
        guard let m = listIndentRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let indent = ns.substring(with: m.range(at: 1))
        var width = 0
        for scalar in indent.unicodeScalars { width += (scalar == "\t" ? 2 : 1) }
        let markerRange = m.range(at: 2)
        let marker = ns.substring(with: markerRange)
        let ordered: (Int, Character)?
        if let last = marker.last, (last == "." || last == ")"), let number = Int(marker.dropLast()) {
            ordered = (number, last)
        } else {
            ordered = nil
        }
        return ParsedListLine(indentWidth: width, marker: marker, markerRange: markerRange, ordered: ordered)
    }
    static func renumberOrderedLists(originalText: String, baseEdit: EditResult, mutateFromLocation: Int? = nil) -> EditResult {
        let origNS = originalText as NSString
        let intermediate = origNS.replacingCharacters(in: baseEdit.replaceRange, with: baseEdit.replacement)
        let interNS = intermediate as NSString
        guard interNS.length > 0 else { return baseEdit }
        let interChanged = NSRange(location: baseEdit.replaceRange.location, length: (baseEdit.replacement as NSString).length)
        let clampedLoc = min(interChanged.location, interNS.length)
        let clampedLen = min(interChanged.length, interNS.length - clampedLoc)
        let initialSpan = interNS.lineRange(for: NSRange(location: clampedLoc, length: clampedLen))
        var blockStart = initialSpan.location
        while blockStart > 0 {
            let prev = interNS.lineRange(for: NSRange(location: blockStart - 1, length: 0))
            let prevText = interNS.substring(with: prev).trimmingCharacters(in: .newlines)
            guard parseListLine(prevText) != nil else { break }
            blockStart = prev.location
        }
        var blockEnd = NSMaxRange(initialSpan)
        while blockEnd < interNS.length {
            let next = interNS.lineRange(for: NSRange(location: blockEnd, length: 0))
            let nextText = interNS.substring(with: next).trimmingCharacters(in: .newlines)
            guard parseListLine(nextText) != nil else { break }
            blockEnd = NSMaxRange(next)
        }
        var stack: [(indent: Int, isOrdered: Bool, delimiter: Character, count: Int)] = []
        var inRun = false
        var changed = false
        var output = ""
        let selStart = baseEdit.newSelection.location
        let selEnd = NSMaxRange(baseEdit.newSelection)
        var oldOffset = blockStart
        var newOffset = blockStart
        func mapPosition(_ pos: Int, oldLineStart: Int, oldMarkerStart: Int, oldMarkerEnd: Int, newLineStart: Int, newMarkerEnd: Int, lineDelta: Int) -> Int {
            guard pos >= oldLineStart else { return pos }
            if pos >= oldLineStart + oldMarkerEnd { return pos + lineDelta }
            if pos <= oldLineStart + oldMarkerStart { return newLineStart + (pos - oldLineStart) }
            return newLineStart + min(newMarkerEnd, pos - oldLineStart)
        }
        var mappedStart = selStart
        var mappedEnd = selEnd
        var mappedStartDone = selStart < blockStart
        var mappedEndDone = selEnd < blockStart
        var cursor = blockStart
        while cursor < blockEnd {
            let lineRange = interNS.lineRange(for: NSRange(location: cursor, length: 0))
            var contentLen = lineRange.length
            while contentLen > 0 {
                let ch = interNS.character(at: lineRange.location + contentLen - 1)
                if ch == 10 || ch == 13 { contentLen -= 1 } else { break }
            }
            let content = interNS.substring(with: NSRange(location: lineRange.location, length: contentLen))
            let newline = interNS.substring(with: NSRange(location: lineRange.location + contentLen, length: lineRange.length - contentLen))
            var newContent = content
            var markerStart = 0
            var markerEnd = 0
            var newMarkerEnd = 0
            let canMutate = mutateFromLocation.map { lineRange.location >= $0 } ?? true
            if let parsed = parseListLine(content) {
                while let last = stack.last, last.indent > parsed.indentWidth { stack.removeLast() }
                if let ordered = parsed.ordered {
                    if !canMutate {
                        if let last = stack.last, last.indent == parsed.indentWidth {
                            stack[stack.count - 1] = (parsed.indentWidth, true, ordered.delimiter, max(1, ordered.number))
                        } else {
                            stack.append((parsed.indentWidth, true, ordered.delimiter, max(1, ordered.number)))
                        }
                    } else {
                        if let last = stack.last, last.indent == parsed.indentWidth {
                            if last.isOrdered && last.delimiter == ordered.delimiter {
                                stack[stack.count - 1].count += 1
                            } else {
                                stack[stack.count - 1] = (parsed.indentWidth, true, ordered.delimiter, 1)
                            }
                        } else {
                            let startNumber = (!inRun && parsed.indentWidth == 0) ? max(1, ordered.number) : 1
                            stack.append((parsed.indentWidth, true, ordered.delimiter, startNumber))
                        }
                        let target = "\(stack[stack.count - 1].count)\(ordered.delimiter)"
                        if target != parsed.marker {
                            newContent = (content as NSString).replacingCharacters(in: parsed.markerRange, with: target)
                            markerStart = parsed.markerRange.location
                            markerEnd = NSMaxRange(parsed.markerRange)
                            newMarkerEnd = parsed.markerRange.location + (target as NSString).length
                            changed = true
                        }
                    }
                } else {
                    if let last = stack.last, last.indent == parsed.indentWidth {
                        stack[stack.count - 1] = (parsed.indentWidth, false, "-", 0)
                    } else {
                        stack.append((parsed.indentWidth, false, "-", 0))
                    }
                }
                inRun = true
            } else {
                stack.removeAll()
                inRun = false
            }
            let newLineText = newContent + newline
            let newLineLen = (newLineText as NSString).length
            let oldLineEnd = NSMaxRange(lineRange)
            let cumulativeDelta = (newOffset + newLineLen) - oldLineEnd
            if !mappedStartDone && (selStart < oldLineEnd || (selStart == oldLineEnd && oldLineEnd == blockEnd)) {
                mappedStart = mapPosition(selStart, oldLineStart: oldOffset, oldMarkerStart: markerStart, oldMarkerEnd: markerEnd, newLineStart: newOffset, newMarkerEnd: newMarkerEnd, lineDelta: cumulativeDelta)
                mappedStartDone = true
            }
            if !mappedEndDone && (selEnd < oldLineEnd || (selEnd == oldLineEnd && oldLineEnd == blockEnd)) {
                mappedEnd = mapPosition(selEnd, oldLineStart: oldOffset, oldMarkerStart: markerStart, oldMarkerEnd: markerEnd, newLineStart: newOffset, newMarkerEnd: newMarkerEnd, lineDelta: cumulativeDelta)
                mappedEndDone = true
            }
            output += newLineText
            oldOffset = oldLineEnd
            newOffset += newLineLen
            cursor = oldLineEnd
        }
        guard changed else { return baseEdit }
        let totalDelta = newOffset - blockEnd
        if !mappedStartDone { mappedStart = selStart + totalDelta }
        if !mappedEndDone { mappedEnd = selEnd + totalDelta }
        let baseDelta = (baseEdit.replacement as NSString).length - baseEdit.replaceRange.length
        let origBlockRange = NSRange(location: blockStart, length: blockEnd - blockStart - baseDelta)
        let finalStart = max(0, mappedStart)
        let finalLen = max(0, mappedEnd - finalStart)
        return EditResult(replaceRange: origBlockRange, replacement: output, newSelection: NSRange(location: finalStart, length: finalLen))
    }
    static func indentList(in text: String, selection: NSRange, outdent: Bool) -> EditResult? { let ns = text as NSString
        guard selection.location <= ns.length else { return nil }
        let lineSpan = ns.lineRange(for: selection)
        let segment = ns.substring(with: lineSpan)
        let lines = segment.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let hasTrailingNewline = segment.hasSuffix("\n")
        let effectiveCount = hasTrailingNewline ? max(1, lines.count - 1) : lines.count
        var changed = false
        var updated: [String] = []
        var firstDelta = 0
        var totalDelta = 0
        for i in 0..<lines.count { let line = lines[i]
            guard i < effectiveCount else { updated.append(line); continue }
            let isList = listIndentRegex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) != nil
            if !isList { updated.append(line)
                continue }
            if outdent { if line.hasPrefix("  ") { updated.append(String(line.dropFirst(2)))
                    if i == 0 { firstDelta = -2 }
                    totalDelta -= 2
                    changed = true
                } else if line.hasPrefix("\t") || line.hasPrefix(" ") { updated.append(String(line.dropFirst(1)))
                    if i == 0 { firstDelta = -1 }
                    totalDelta -= 1
                    changed = true
                } else { updated.append(line) }
            } else { updated.append("  " + line)
                if i == 0 { firstDelta = 2 }
                totalDelta += 2
                changed = true } }
        guard changed else { return nil }
        let replacement = updated.joined(separator: "\n")
        let newLoc = max(lineSpan.location, selection.location + firstDelta)
        let newLen = max(0, selection.length + (totalDelta - firstDelta))
        let base = EditResult(replaceRange: lineSpan, replacement: replacement, newSelection: NSRange(location: newLoc, length: newLen))
        return renumberOrderedLists(originalText: text, baseEdit: base) }
    static func smartBackspace(in text: String, cursor: Int) -> EditResult? { let ns = text as NSString
        guard cursor > 0, cursor <= ns.length else { return nil }
        let line = ns.lineRange(for: NSRange(location: cursor, length: 0))
        let prefixRange = NSRange(location: line.location, length: cursor - line.location)
        guard prefixRange.length > 0 else { return nil }
        let prefix = ns.substring(with: prefixRange)
        guard let match = smartPrefixRegex.firstMatch(in: prefix, range: NSRange(location: 0, length: (prefix as NSString).length)) else { return nil }
        let indentRange = match.range(at: 1)
        if indentRange.length >= 2 { let remove = NSRange(location: line.location, length: 2)
            let base = EditResult(replaceRange: remove, replacement: "", newSelection: NSRange(location: cursor - 2, length: 0))
            return renumberOrderedLists(originalText: text, baseEdit: base) }
        if indentRange.length == 1 { let remove = NSRange(location: line.location, length: 1)
            let base = EditResult(replaceRange: remove, replacement: "", newSelection: NSRange(location: cursor - 1, length: 0))
            return renumberOrderedLists(originalText: text, baseEdit: base) }
        return EditResult(replaceRange: prefixRange, replacement: "", newSelection: NSRange(location: line.location, length: 0)) }
    static func quoteNewline(in text: String, cursor: Int) -> EditResult? { let ns = text as NSString
        guard cursor <= ns.length else { return nil }
        let line = ns.lineRange(for: NSRange(location: cursor, length: 0))
        var content = line
        while content.length > 0 { let ch = ns.character(at: NSMaxRange(content) - 1)
            if ch == 10 || ch == 13 { content.length -= 1 } else { break } }
        let prefix = ns.substring(with: NSRange(location: line.location, length: cursor - line.location))
        guard let match = quoteContinuationRegex.firstMatch(in: prefix, range: NSRange(location: 0, length: (prefix as NSString).length)) else { return nil }
        let prefixNS = prefix as NSString
        let indent = prefixNS.substring(with: match.range(at: 1))
        let before = prefixNS.substring(with: match.range(at: 3))
        let after = ns.substring(with: NSRange(location: cursor, length: NSMaxRange(content) - cursor))
        if (before + after).trimmingCharacters(in: .whitespaces).isEmpty { return EditResult(replaceRange: content, replacement: "", newSelection: NSRange(location: content.location, length: 0)) }
        let insertion = "\n" + indent + "> "
        return EditResult(replaceRange: NSRange(location: cursor, length: 0), replacement: insertion, newSelection: NSRange(location: cursor + insertion.utf16.count, length: 0)) }
    static func toggleTodo(in text: String, cursor: Int, convertPlainLine: Bool) -> EditResult? { let ns = text as NSString
        guard cursor <= ns.length else { return nil }
        let line = ns.lineRange(for: NSRange(location: cursor, length: 0))
        let lineText = ns.substring(with: line)
        let lineNS = lineText as NSString
        if let match = todoPrefixRegex.firstMatch(in: lineText, range: NSRange(location: 0, length: lineNS.length)) { let markRange = match.range(at: 2)
            let current = lineNS.substring(with: markRange)
            let toggled = current == " " ? "x" : " "
            let globalMark = NSRange(location: line.location + markRange.location, length: markRange.length)
            return EditResult(replaceRange: globalMark, replacement: toggled, newSelection: NSRange(location: cursor, length: 0)) }
        guard convertPlainLine else { return nil }
        let insert = "- [ ] "
        return EditResult(replaceRange: NSRange(location: line.location, length: 0), replacement: insert, newSelection: NSRange(location: cursor + insert.utf16.count, length: 0)) }
    static func checkboxRange(in text: String, at characterIndex: Int) -> NSRange? { let ns = text as NSString
        guard characterIndex >= 0, characterIndex < ns.length else { return nil }
        let line = ns.lineRange(for: NSRange(location: characterIndex, length: 0))
        let lineText = ns.substring(with: line)
        let lineNS = lineText as NSString
        guard let match = todoPrefixRegex.firstMatch(in: lineText, range: NSRange(location: 0, length: lineNS.length)) else { return nil }
        let mark = match.range(at: 2)
        let bracketRange = NSRange(location: line.location + mark.location - 1, length: 3)
        return NSLocationInRange(characterIndex, bracketRange) ? bracketRange : nil }
    static func slashQuery(in text: String, cursor: Int) -> (replaceRange: NSRange, query: String)? { let ns = text as NSString
        guard cursor > 0, cursor <= ns.length else { return nil }
        let line = ns.lineRange(for: NSRange(location: cursor, length: 0))
        let before = ns.substring(with: NSRange(location: line.location, length: cursor - line.location))
        guard let slashIdx = before.lastIndex(of: "/") else { return nil }
        if slashIdx > before.startIndex { let prev = before[before.index(before: slashIdx)]
            guard prev == " " || prev == "\t" else { return nil } }
        let query = String(before[before.index(after: slashIdx)...])
        guard !query.contains(where: { $0.isWhitespace || $0 == "/" }) else { return nil }
        let slashOffset = String(before[..<slashIdx]).utf16.count
        let start = line.location + slashOffset
        return (NSRange(location: start, length: cursor - start), query) }
    static func applySlashCommand(_ command: MarkdownSlashCommand, in text: String, cursor: Int) -> EditResult { let ns = text as NSString
        let line = ns.lineRange(for: NSRange(location: min(cursor, ns.length), length: 0))
        let queryRange = slashQuery(in: text, cursor: cursor)?.replaceRange ?? NSRange(location: cursor, length: 0)
        let beforeSlash = ns.substring(with: NSRange(location: line.location, length: max(0, queryRange.location - line.location)))
        let beforeSlashNS = beforeSlash as NSString
        let replaceRange: NSRange
        let needsLeadingNewline: Bool
        if beforeSlash.trimmingCharacters(in: .whitespaces).isEmpty { replaceRange = NSRange(location: line.location, length: NSMaxRange(queryRange) - line.location)
            needsLeadingNewline = false
        } else if smartPrefixRegex.firstMatch(in: beforeSlash, range: NSRange(location: 0, length: beforeSlashNS.length)) != nil { replaceRange = NSRange(location: line.location, length: NSMaxRange(queryRange) - line.location)
            needsLeadingNewline = false
        } else { replaceRange = queryRange
            needsLeadingNewline = true }
        let insertion = (needsLeadingNewline ? "\n" : "") + command.insertion
        let newCursor = replaceRange.location + insertion.utf16.count - command.caretOffsetFromEnd
        return EditResult(replaceRange: replaceRange, replacement: insertion, newSelection: NSRange(location: newCursor, length: 0)) }
    static func isPrefixedDivider(_ line: String) -> Bool { let ns = line as NSString
        guard let m = listIndentRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return false }
        let rest = ns.substring(from: NSMaxRange(m.range))
        return NoteMarkup.isDividerMarker(rest) } }
struct MarkdownSlashCommand: Identifiable, Equatable { let id: String
    let title: String
    let badge: String
    let icon: String
    let insertion: String
    let caretOffsetFromEnd: Int
    let keywords: [String]
    static let all: [MarkdownSlashCommand] = [.init(id: "h1", title: "一级标题", badge: "#", icon: "textformat.size.larger", insertion: "# ", caretOffsetFromEnd: 0, keywords: ["h1", "heading1", "title", "标题", "一级标题", "#"]),
        .init(id: "h2", title: "二级标题", badge: "##", icon: "textformat.size", insertion: "## ", caretOffsetFromEnd: 0, keywords: ["h2", "heading2", "subtitle", "标题", "二级标题", "##"]),
        .init(id: "h3", title: "三级标题", badge: "###", icon: "textformat.size.smaller", insertion: "### ", caretOffsetFromEnd: 0, keywords: ["h3", "heading3", "标题", "三级标题", "###"]),
        .init(id: "bullet", title: "无序列表", badge: "-", icon: "list.bullet", insertion: "- ", caretOffsetFromEnd: 0, keywords: ["bullet", "list", "ul", "列表", "无序列表", "-"]),
        .init(id: "numbered", title: "有序列表", badge: "1.", icon: "list.number", insertion: "1. ", caretOffsetFromEnd: 0, keywords: ["numbered", "order", "ol", "list", "列表", "有序列表", "1."]),
        .init(id: "todo", title: "待办清单", badge: "[ ]", icon: "checklist", insertion: "- [ ] ", caretOffsetFromEnd: 0, keywords: ["todo", "task", "check", "checklist", "待办", "清单", "任务"]),
        .init(id: "quote", title: "引用", badge: ">", icon: "text.quote", insertion: "> ", caretOffsetFromEnd: 0, keywords: ["quote", "blockquote", "引用", ">"]),
        .init(id: "code", title: "代码块", badge: "```", icon: "chevron.left.forwardslash.chevron.right", insertion: "```\n\n```", caretOffsetFromEnd: 4, keywords: ["code", "codeblock", "fence", "代码", "代码块"]),
        .init(id: "divider", title: "分割线", badge: "---", icon: "minus", insertion: "---\n", caretOffsetFromEnd: 0, keywords: ["divider", "hr", "line", "rule", "分割线", "---"]), ]
    static func filter(_ query: String) -> [MarkdownSlashCommand] { let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { cmd in
            L(cmd.title).lowercased().contains(q) || cmd.title.lowercased().contains(q) || cmd.keywords.contains { $0.lowercased().contains(q) } } } }
@MainActor final class MarkdownSlashMenuState: ObservableObject {
    @Published var items: [MarkdownSlashCommand] = MarkdownSlashCommand.all
    @Published var selectedIndex: Int = 0
    @Published var isDark: Bool = false
    func update(items: [MarkdownSlashCommand], dark: Bool) { self.items = items
        self.isDark = dark
        if selectedIndex >= items.count { selectedIndex = 0 } }
    func move(_ delta: Int) { guard !items.isEmpty else { return }
        selectedIndex = (selectedIndex + delta + items.count) % items.count }
    var current: MarkdownSlashCommand? { guard items.indices.contains(selectedIndex) else { return nil }
        return items[selectedIndex] } }
@MainActor final class MarkdownSlashMenuController { private let state = MarkdownSlashMenuState()
    private var panel: NSPanel?
    private weak var parentWindow: NSWindow?
    var onSelect: ((MarkdownSlashCommand) -> Void)?
    var isVisible: Bool { panel?.isVisible == true }
    var currentCommand: MarkdownSlashCommand? { state.current }
    func show(items: [MarkdownSlashCommand], anchoredAt screenRect: NSRect, in parent: NSWindow, dark: Bool) { guard !items.isEmpty else { dismiss(); return }
        state.update(items: items, dark: dark)
        let panel = self.panel ?? makePanel()
        panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let rowHeight: CGFloat = 30
        let height = min(CGFloat(items.count) * rowHeight + 12, 232)
        let width: CGFloat = 216
        let screen = parent.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var x = screenRect.minX
        if x + width > screen.maxX - 8 { x = screen.maxX - width - 8 }
        x = max(screen.minX + 8, x)
        var y = screenRect.minY - height - 4
        if y < screen.minY + 8 { y = screenRect.maxY + 4 }
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
        if parentWindow !== parent { if let old = parentWindow { old.removeChildWindow(panel) }
            parent.addChildWindow(panel, ordered: .above)
            parentWindow = parent }
        panel.orderFront(nil) }
    func moveSelection(_ delta: Int) { state.move(delta) }
    func dismiss() { guard let panel else { return }
        if let parentWindow { parentWindow.removeChildWindow(panel); self.parentWindow = nil }
        panel.orderOut(nil) }
    private func makePanel() -> NSPanel { let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 216, height: 220), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.hidesOnDeactivate = true
        p.contentView = NSHostingView(rootView: MarkdownSlashMenuView(state: state) { [weak self] cmd in
            self?.onSelect?(cmd)})
        self.panel = p
        return p } }
private struct MarkdownSlashMenuView: View {
    @ObservedObject var state: MarkdownSlashMenuState
    let select: (MarkdownSlashCommand) -> Void
    var body: some View { let bg = state.isDark ? Color(hex: 0x242529) : Color(hex: 0xFFFFFF)
        let border = state.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.10)
        let ink = state.isDark ? Color.white.opacity(0.92) : Color(hex: 0x1D1D1F)
        let muted = state.isDark ? Color.white.opacity(0.45) : Color(hex: 0x86868B)
        let highlight = state.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.065)
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) { VStack(spacing: 2) { ForEach(Array(state.items.enumerated()), id: \.element.id) { index, item in
                        let selected = index == state.selectedIndex
                        Button { select(item)
                        } label: { HStack(spacing: 8) { Image(systemName: item.icon).font(.system(size: 11.5, weight: .medium)).foregroundStyle(selected ? ink : muted).frame(width: 16)
                                Text(L(item.title)).font(.system(size: 12.5, weight: selected ? .medium : .regular)).foregroundStyle(ink).lineLimit(1)
                                Spacer(minLength: 8)
                                Text(item.badge).font(.system(size: 10.5, weight: .medium, design: .monospaced)).foregroundStyle(muted)
                            }.padding(.horizontal, 9).frame(height: 28).background(selected ? highlight : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous)).contentShape(Rectangle())
                        }.buttonStyle(.plain).id(item.id) }
                }.padding(6)
            }.onChange(of: state.selectedIndex) { idx in
                if state.items.indices.contains(idx) { proxy.scrollTo(state.items[idx].id, anchor: .center) } }
        }.background(bg, in: RoundedRectangle(cornerRadius: 11, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(border, lineWidth: 0.75)) } }
