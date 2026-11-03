import Foundation

enum NoteBlock: Equatable {
    case paragraph(String)
    case heading(Int, String)
    case bullet(String)
    case numbered(String)
    case quote(String)
    case code(String)
    case divider
    case image(String)
}

enum NoteMarkup {
    static func parse(_ body: String) -> [NoteBlock] {
        let lines = body.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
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
                for chunk in Payload.chunks(line) where !chunk.isEmpty {
                    blocks.append(.paragraph(chunk))
                }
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
                result.append(richBlock("paragraph", text))
            case .heading(let level, let text):
                let key = "heading_\(min(3, max(1, level)))"
                result.append(richBlock(key, text))
            case .bullet(let text):
                result.append(richBlock("bulleted_list_item", text))
            case .numbered(let text):
                result.append(richBlock("numbered_list_item", text))
            case .quote(let text):
                result.append(richBlock("quote", text))
            case .code(let text):
                for chunk in Payload.chunks(text.isEmpty ? " " : text) {
                    result.append([
                        "object": "block", "type": "code",
                        "code": ["rich_text": Payload.rich(chunk), "language": "plain text"]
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
                    throw NoteError(message: "找不到本地图片 \(path)，请重新粘贴后再保存。")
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
            if case .image(let path) = $0, !path.hasPrefix("http://"), !path.hasPrefix("https://") { return path }
            return nil
        }
    }

    static func inlineRich(_ text: String) -> [[String: Any]] {
        var result: [[String: Any]] = []
        var remaining = text
        while !remaining.isEmpty {
            if let match = firstInline(remaining) {
                if match.lower > remaining.startIndex {
                    result.append(contentsOf: Payload.chunks(String(remaining[remaining.startIndex..<match.lower])).map { Payload.plainText($0) }.flatMap { $0 })
                }
                result.append(match.token)
                remaining = String(remaining[match.upper...])
            } else {
                result.append(contentsOf: Payload.chunks(remaining).map { Payload.plainText($0) }.flatMap { $0 })
                break
            }
        }
        return result.isEmpty ? Payload.rich("") : result
    }

    private static func richBlock(_ type: String, _ text: String) -> [String: Any] {
        ["object": "block", "type": type, type: ["rich_text": inlineRich(text)]]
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

    private static func imagePath(_ line: String) -> String? {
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
        return InlineMatch(lower: labelStart, upper: text.index(after: urlEnd), token: Payload.textToken(label, link: url))
    }
}
