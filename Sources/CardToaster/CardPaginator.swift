import CoreGraphics
import Foundation

/// Shared fast paragraph splitter for both Specimen cards and Tweet cards.
enum CardPaginator {
    static func splitParagraph(_ paragraph: String, fits: (String) -> Bool) -> (String, String) {
        let chars = Array(paragraph)
        guard chars.count > 1 else { return (paragraph, "") }
        var low = 1
        var high = chars.count
        var best = 1
        while low <= high {
            let mid = (low + high) / 2
            if fits(String(chars[..<mid])) {
                best = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        var splitAt = best
        if best < chars.count {
            let floorIdx = max(1, best - 14)
            for i in stride(from: best, through: floorIdx, by: -1) {
                let c = chars[i - 1]
                if c.isWhitespace || "，。！？；：、.,!?;:".contains(c) {
                    splitAt = i
                    break
                }
            }
        }
        let head = String(chars[..<splitAt]).trimmingCharacters(in: .whitespaces)
        let tail = String(chars[splitAt...]).trimmingCharacters(in: .whitespaces)
        return (head.isEmpty ? String(chars[..<best]) : head, tail)
    }

    static func nonEmptyParagraphs(in text: String) -> [String] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
