import Foundation

enum ShortNotePolicy {
    static let limit = 1000

    /// Clamp only the newly inserted portion; preserve the existing suffix.
    static func acceptedInsertion(in current: String, range: NSRange, insertion: String, maximum: Int) -> String {
        let base = (current as NSString).replacingCharacters(in: range, with: "")
        let proposed = (current as NSString).replacingCharacters(in: range, with: insertion)
        if proposed.count <= maximum { return insertion }
        return String(insertion.prefix(max(0, maximum - base.count)))
    }

    static func constrain(_ proposed: String, current: String, maximum: Int) -> String {
        let ceiling = max(maximum, current.count) // Keep legacy long drafts intact; allow shrinking them.
        guard proposed.count > ceiling else { return proposed }
        let old = Array(current), new = Array(proposed)
        var prefix = 0, suffix = 0
        while prefix < min(old.count, new.count), old[prefix] == new[prefix] { prefix += 1 }
        while suffix < min(old.count, new.count) - prefix,
              old[old.count - suffix - 1] == new[new.count - suffix - 1] { suffix += 1 }
        let kept = prefix + suffix
        let inserted = new[prefix..<(new.count - suffix)].prefix(max(0, ceiling - kept))
        return String(old.prefix(prefix)) + String(inserted) + String(old.suffix(suffix))
    }
}
