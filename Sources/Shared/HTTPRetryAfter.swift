import Foundation

/// Shared HTTP Retry-After parsing; invalid or non-finite values use the caller's policy.
enum HTTPRetryAfter {
    static func delay(_ value: String?, fallback: TimeInterval, now: Date = Date()) -> TimeInterval {
        guard let value else { return fallback }
        if let seconds = Double(value), seconds.isFinite, seconds >= 0 { return seconds }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        if let date = formatter.date(from: value) { return max(0, date.timeIntervalSince(now)) }
        return fallback
    }

    static func wait(_ seconds: TimeInterval) async throws {
        var remaining = seconds
        while remaining > 0 {
            let chunk = min(60, remaining)
            try await Task.sleep(nanoseconds: UInt64(chunk * 1_000_000_000))
            remaining -= chunk
        }
    }
}
