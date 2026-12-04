import Foundation
enum HTTPRetryAfter { static let maxDelay: TimeInterval = 3600
    static func delay(_ value: String?, fallback: TimeInterval, now: Date = Date(), maxDelay: TimeInterval = maxDelay) -> TimeInterval { let cap = max(0, maxDelay)
        guard let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return min(cap, max(0, fallback)) }
        if let seconds = Double(raw), seconds.isFinite, seconds >= 0 { return min(cap, seconds) }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = TimeZone(secondsFromGMT: 0); formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        if let date = formatter.date(from: raw) { return min(cap, max(0, date.timeIntervalSince(now))) }
        return min(cap, max(0, fallback)) }
    static func wait(_ seconds: TimeInterval) async throws { guard seconds.isFinite, seconds > 0 else { return }
        var remaining = seconds
        while remaining > 0 { let chunk = min(60, remaining)
            try await Task.sleep(nanoseconds: UInt64(chunk * 1_000_000_000))
            remaining -= chunk } } }
