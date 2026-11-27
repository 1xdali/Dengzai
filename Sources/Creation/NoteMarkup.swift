import Foundation

enum NoteBlock: Equatable {
    case paragraph(String)
    case heading(Int, String)
    case bullet(String)
    case numbered(String)
    case todo(Bool, String)
    case quote(String)
    case code(String)
    case divider
    case image(String)
}

enum NoteMarkup {
    static func parse(_ body: String) -> [NoteBlock] {
        let lines = normalizedLines(body).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var blocks: [NoteBlock] = []
        var plain: [String] = []
        var index = 0

        /// 每个非空行单独成 Notion paragraph；空行只作分段，不并进同一块。
        func flushPlain() {
            guard !plain.isEmpty else { return }
            let pending = plain
            plain = []
            for line in pending {
                guard !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                // 长度由 children 按 rich_text 切分，这里先切会拆断 ** 等行内标记。
                blocks.append(.paragraph(line))
            }
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                flushPlain()
                index += 1
                continue
            }
            if trimmed.hasPrefix("```") {
                flushPlain()
                index += 1
                var codeLines: [String] = []
                while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[index]); index += 1
                }
                if index < lines.count { index += 1 }
                blocks.append(.code(codeLines.joined(separator: "\n")))
                continue
            }
            if let image = imagePath(trimmed) {
                flushPlain(); blocks.append(.image(image)); index += 1; continue
            }
            if isDividerMarker(trimmed) {
                flushPlain(); blocks.append(.divider); index += 1; continue
            }
            if let heading = heading(trimmed) {
                flushPlain(); blocks.append(heading); index += 1; continue
            }
            if trimmed.hasPrefix("> ") || trimmed == ">" {
                flushPlain()
                let text = trimmed.hasPrefix("> ") ? String(trimmed.dropFirst(2)) : ""
                blocks.append(.quote(text)); index += 1; continue
            }
            if let todo = todoItem(trimmed) {
                flushPlain(); blocks.append(.todo(todo.checked, todo.text)); index += 1; continue
            }
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                flushPlain()
                blocks.append(.bullet(String(trimmed.dropFirst(2)))); index += 1; continue
            }
            if let numbered = numberedItem(trimmed) {
                flushPlain(); blocks.append(numbered); index += 1; continue
            }
            plain.append(line)
            index += 1
        }
        flushPlain()
        return blocks
    }

    /// 本地图片在 `deferLocalImages` 时先占位（`localImageKey`），等真正要发送那一批再上传。
    static let localImageKey = "__local_image"

    static func children(_ blocks: [NoteBlock], uploads: [String: String] = [:], deferLocalImages: Bool = false) throws -> [[String: Any]] {
        var result: [[String: Any]] = []
        for block in blocks {
            switch block {
            case .paragraph(let text):
                result += richBlocks("paragraph", text)
            case .heading(let level, let text):
                let key = "heading_\(min(3, max(1, level)))"
                result += richBlocks(key, text)
            case .bullet(let text):
                result += richBlocks("bulleted_list_item", text)
            case .numbered(let text):
                result += richBlocks("numbered_list_item", text)
            case .todo(let checked, let text):
                result += richBlocks("to_do", text, extra: ["checked": checked])
            case .quote(let text):
                result += richBlocks("quote", text)
            case .code(let text):
                let tokens = Payload.chunks(text.isEmpty ? " " : text).map { Payload.textToken($0) }
                for start in stride(from: 0, to: tokens.count, by: maxRichTextItems) {
                    let part = Array(tokens[start..<min(tokens.count, start + maxRichTextItems)])
                    result.append([
                        "object": "block", "type": "code",
                        "code": ["rich_text": part, "language": "plain text"]
                    ])
                }
            case .divider:
                result.append(["object": "block", "type": "divider", "divider": [:] as [String: Any]])
            case .image(let path):
                if path.hasPrefix("http://") || path.hasPrefix("https://") {
                    result.append([
                        "object": "block", "type": "image",
                        "image": ["type": "external", "external": ["url": path]]
                    ])
                } else if let upload = uploads[path] {
                    result.append(uploadedImage(upload))
                } else if deferLocalImages {
                    result.append(["object": "block", "type": "image", localImageKey: path])
                } else {
                    throw NoteError(message: LF("找不到本地图片 %@，请重新粘贴后再保存。", path))
                }
            }
        }
        return result
    }

    static func uploadedImage(_ uploadID: String) -> [String: Any] {
        ["object": "block", "type": "image", "image": ["type": "file_upload", "file_upload": ["id": uploadID]]]
    }

    static func localImagePaths(_ blocks: [NoteBlock]) -> [String] {
        blocks.compactMap {
            if case .image(let path) = $0, isLocalImage(path) { return path }
            return nil
        }
    }

    /// Notion 每个 rich_text 数组最多 100 项。
    static let maxRichTextItems = 100

    /// 统一 CRLF / CR 换行，避免行尾残留 \r 让标记识别失败。
    static func normalizedLines(_ body: String) -> String {
        body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    /// `- [ ] ` / `- [x] `（也接受 `*` 开头）。
    static func todoItem(_ line: String) -> (checked: Bool, text: String)? {
        guard line.count >= 6, line.hasPrefix("- [") || line.hasPrefix("* [") else { return nil }
        let marker = line.dropFirst(3).prefix(3)
        switch marker {
        case " ] ": return (false, String(line.dropFirst(6)))
        case "x] ", "X] ": return (true, String(line.dropFirst(6)))
        default: return nil
        }
    }

    /// Notion 只接受 http(s) 等完整链接；相对路径或非法链接会让整页请求 400。
    static func notionLink(_ url: String) -> String? {
        guard url.utf16.count <= 2000, let parts = URLComponents(string: url),
              ["http", "https", "mailto"].contains(parts.scheme?.lowercased() ?? "") else { return nil }
        return url
    }

    static func inlineRich(_ text: String) -> [[String: Any]] {
        var result: [[String: Any]] = []
        var remaining = text
        while !remaining.isEmpty {
            if let match = firstInline(remaining) {
                if match.lower > remaining.startIndex {
                    result.append(contentsOf: Payload.chunks(String(remaining[remaining.startIndex..<match.lower])).map { Payload.plainText($0) }.flatMap { $0 })
                }
                result.append(contentsOf: splitToken(match.token))
                remaining = String(remaining[match.upper...])
            } else {
                result.append(contentsOf: Payload.chunks(remaining).map { Payload.plainText($0) }.flatMap { $0 })
                break
            }
        }
        return result.isEmpty ? Payload.rich("") : result
    }

    /// 粗体、链接等片段同样受 2000 字符限制，超长时按字符切开并保留样式。
    private static func splitToken(_ token: [String: Any]) -> [[String: Any]] {
        guard var text = token["text"] as? [String: Any], let content = text["content"] as? String,
              content.utf16.count > Payload.chunkLimit else { return [token] }
        return Payload.chunks(content).map { chunk in
            var copy = token
            text["content"] = chunk
            copy["text"] = text
            return copy
        }
    }

    /// rich_text 超过 100 项时拆成多个同类型块，而不是让 Notion 拒绝整页。
    private static func richBlocks(_ type: String, _ text: String, extra: [String: Any] = [:]) -> [[String: Any]] {
        let tokens = inlineRich(text)
        return stride(from: 0, to: tokens.count, by: maxRichTextItems).map { start in
            var content = extra
            content["rich_text"] = Array(tokens[start..<min(tokens.count, start + maxRichTextItems)])
            return ["object": "block", "type": type, type: content]
        }
    }

    /// Notion / CommonMark：整行仅有 3 个及以上的 `-` / `*` / `_` 即为分割线。
    static func isDividerMarker(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else { return false }
        let first = trimmed[trimmed.startIndex]
        guard "-*_".contains(first), trimmed.allSatisfy({ $0 == first }) else { return false }
        return true
    }

    private static func heading(_ line: String) -> NoteBlock? {
        if line.hasPrefix("### ") { return .heading(3, String(line.dropFirst(4))) }
        if line.hasPrefix("## ") { return .heading(2, String(line.dropFirst(3))) }
        if line.hasPrefix("# ") { return .heading(1, String(line.dropFirst(2))) }
        return nil
    }

    private static func numberedItem(_ line: String) -> NoteBlock? {
        guard let dot = line.firstIndex(of: "."), dot > line.startIndex else { return nil }
        let number = line[line.startIndex..<dot]
        guard number.allSatisfy(\.isNumber), line[dot...].hasPrefix(". ") else { return nil }
        return .numbered(String(line[line.index(dot, offsetBy: 2)...]))
    }

    static func isLocalImage(_ path: String) -> Bool {
        !path.hasPrefix("http://") && !path.hasPrefix("https://")
    }

    static func imagePath(_ line: String) -> String? {
        guard line.hasPrefix("![") , let close = line.firstIndex(of: "]"), line[close...].hasPrefix("]("), line.hasSuffix(")") else { return nil }
        let start = line.index(close, offsetBy: 2)
        let end = line.index(before: line.endIndex)
        let path = String(line[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : path
    }

    private struct InlineMatch {
        let lower: String.Index
        let upper: String.Index
        let token: [String: Any]
    }

    private static func firstInline(_ text: String) -> InlineMatch? {
        var best: InlineMatch?
        func consider(_ match: InlineMatch?) {
            guard let match else { return }
            if best == nil || match.lower < best!.lower { best = match }
        }
        consider(findWrapped(text, open: "***", close: "***", bold: true, italic: true))
        consider(findWrapped(text, open: "**", close: "**", bold: true, italic: false))
        consider(findWrapped(text, open: "*", close: "*", bold: false, italic: true))
        consider(findWrapped(text, open: "~~", close: "~~", strike: true))
        consider(findWrapped(text, open: "`", close: "`", code: true))
        consider(findLink(text))
        return best
    }

    private static func findWrapped(
        _ text: String, open: String, close: String,
        bold: Bool = false, italic: Bool = false, strike: Bool = false, code: Bool = false
    ) -> InlineMatch? {
        guard let start = text.range(of: open) else { return nil }
        let after = start.upperBound
        guard after < text.endIndex, let end = text.range(of: close, range: after..<text.endIndex), end.lowerBound > after else { return nil }
        let content = String(text[after..<end.lowerBound])
        guard !content.isEmpty else { return nil }
        return InlineMatch(
            lower: start.lowerBound,
            upper: end.upperBound,
            token: Payload.textToken(content, bold: bold, italic: italic, strike: strike, code: code)
        )
    }

    private static func findLink(_ text: String) -> InlineMatch? {
        guard let labelStart = text.firstIndex(of: "["),
              let labelEnd = text[labelStart...].firstIndex(of: "]"),
              labelEnd > text.index(after: labelStart),
              labelEnd < text.endIndex,
              text[labelEnd...].hasPrefix("]("),
              let urlEnd = text[text.index(labelEnd, offsetBy: 2)...].firstIndex(of: ")")
        else { return nil }
        let label = String(text[text.index(after: labelStart)..<labelEnd])
        let urlStart = text.index(labelEnd, offsetBy: 2)
        let url = String(text[urlStart..<urlEnd]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty, !url.isEmpty else { return nil }
        return InlineMatch(lower: labelStart, upper: text.index(after: urlEnd), token: Payload.textToken(label, link: notionLink(url)))
    }
}
