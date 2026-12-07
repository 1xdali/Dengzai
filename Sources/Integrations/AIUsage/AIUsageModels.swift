import AppKit
import Foundation
import SwiftUI

enum AIUsageProvider: String, CaseIterable, Identifiable, Codable, Sendable {
    case codex
    case claude
    case antigravity
    case grok

    var id: String { rawValue }

    var name: String {
        switch self {
        case .codex: return "Codex"
        case .claude: return "Claude"
        case .antigravity: return "Antigravity"
        case .grok: return "Grok"
        }
    }

    var shortCode: String {
        switch self {
        case .codex: return "CDX"
        case .claude: return "CLD"
        case .antigravity: return "AGY"
        case .grok: return "GRK"
        }
    }

    var brandHex: UInt {
        switch self {
        case .codex: return 0x10B981
        case .claude: return 0xE07A5F
        case .antigravity: return 0x60A5FA
        case .grok: return 0xE2E8F0
        }
    }

    var lightSurfaceHex: UInt {
        switch self {
        case .codex: return 0x10B981
        case .claude: return 0xD97757
        case .antigravity: return 0x2563EB
        case .grok: return 0x18181B
        }
    }

    var hostDomain: String {
        switch self {
        case .codex: return "chatgpt.com"
        case .claude: return "claude.ai"
        case .antigravity: return "cloudcode-pa.googleapis.com"
        case .grok: return "~/.grok/auth.json"
        }
    }

    var loginURL: URL {
        switch self {
        case .codex: return URL(string: "https://chatgpt.com")!
        case .claude: return URL(string: "https://claude.ai")!
        case .antigravity: return URL(string: "https://antigravity.google")!
        case .grok: return URL(string: "https://docs.x.ai/build/overview")!
        }
    }
}

enum AIUsageDisplayMode: String, CaseIterable, Identifiable, Sendable {
    case used
    case remaining

    var id: String { rawValue }
    var title: String {
        switch self {
        case .used: return L("已用")
        case .remaining: return L("剩余")
        }
    }
}

enum AIUsageWindowPreference: String, CaseIterable, Identifiable, Sendable {
    case fiveHour
    case weekly

    var id: String { rawValue }
    var title: String {
        switch self {
        case .fiveHour: return L("5 小时")
        case .weekly: return L("当周")
        }
    }
}

struct AIUsageWindow: Equatable, Identifiable, Sendable {
    let id: String
    let label: String
    let usedPercent: Int
    let resetsAt: Date?

    var isFiveHour: Bool {
        let lowerId = id.lowercased()
        let lowerLabel = label.lowercased()
        return lowerId.contains("5h") || lowerId.contains("primary") || lowerLabel.contains("5h")
    }

    var isWeekly: Bool {
        let lowerId = id.lowercased()
        let lowerLabel = label.lowercased()
        return lowerId.contains("weekly") || lowerId.contains("secondary")
            || label.contains("每周") || label.contains("每週") || lowerLabel.contains("weekly")
    }

    func displayPercent(mode: AIUsageDisplayMode) -> Int {
        let clamped = max(0, min(100, usedPercent))
        return mode == .used ? clamped : (100 - clamped)
    }

    func resetText(from now: Date = Date()) -> String {
        guard let resetsAt else { return "" }
        let seconds = Int(resetsAt.timeIntervalSince(now))
        if seconds <= 30 { return L("现在重置") }
        let days = seconds / 86400
        let hours = (seconds % 86400) / 3600
        let minutes = max(1, (seconds % 3600) / 60)
        if days > 0 {
            return hours > 0 ? LF("%d天 %d小时后重置", days, hours) : LF("%d天后重置", days)
        }
        if hours > 0 {
            return minutes > 0 ? LF("%d小时 %d分钟后重置", hours, minutes) : LF("%d小时后重置", hours)
        }
        return LF("%d分钟后重置", minutes)
    }
}

struct AIUsageSnapshot: Equatable, Sendable {
    var provider: AIUsageProvider
    var accountLabel: String? = nil
    var windows: [AIUsageWindow] = []
    var remainingPercent: Int?
    var windowLabel: String?
    var resetsAt: Date?
    var todayTokens: Int
    var todaySessions: Int
    var updatedAt: Date

    var isAuthenticated: Bool {
        (accountLabel?.isEmpty == false) || !windows.isEmpty
    }

    var hasData: Bool {
        isAuthenticated || remainingPercent != nil || todayTokens > 0 || todaySessions > 0
    }

    func preferredWindow(for preference: AIUsageWindowPreference) -> AIUsageWindow? {
        switch preference {
        case .fiveHour:
            return windows.first(where: \.isFiveHour) ?? windows.first
        case .weekly:
            return windows.first(where: \.isWeekly) ?? windows.first
        }
    }

    /// Compact readout for Notch bar and Clock top marquee.
    func compactReadout(
        mode: AIUsageDisplayMode = .remaining,
        windowPreference: AIUsageWindowPreference = .fiveHour
    ) -> String {
        if let target = preferredWindow(for: windowPreference) {
            return "\(target.displayPercent(mode: mode))%"
        }
        if let remainingPercent {
            let clamped = max(0, min(100, remainingPercent))
            return "\(mode == .remaining ? clamped : (100 - clamped))%"
        }
        if todayTokens > 0 {
            return AIUsageFormat.tokens(todayTokens)
        }
        if todaySessions > 0 {
            return "\(todaySessions)S"
        }
        return "—"
    }

    var compactReadout: String {
        compactReadout(mode: .remaining, windowPreference: .fiveHour)
    }

    func displayPercent(
        mode: AIUsageDisplayMode,
        windowPreference: AIUsageWindowPreference = .fiveHour
    ) -> Int? {
        if let target = preferredWindow(for: windowPreference) {
            return target.displayPercent(mode: mode)
        }
        if let remainingPercent {
            let clamped = max(0, min(100, remainingPercent))
            return mode == .remaining ? clamped : (100 - clamped)
        }
        return nil
    }

    /// Secondary tag for Clock marquee (reset countdown or session count).
    func secondaryTag(windowPreference: AIUsageWindowPreference = .fiveHour) -> String? {
        let resetDate = preferredWindow(for: windowPreference)?.resetsAt ?? resetsAt
        if let resetDate, resetDate > Date() {
            return AIUsageFormat.countdown(until: resetDate)
        }
        if (!windows.isEmpty || remainingPercent != nil), todayTokens > 0 {
            return AIUsageFormat.tokens(todayTokens)
        }
        if todaySessions > 0 && todayTokens > 0 {
            return "\(todaySessions)S"
        }
        return nil
    }

    var secondaryTag: String? {
        secondaryTag(windowPreference: .fiveHour)
    }

    func detailLine(
        mode: AIUsageDisplayMode = .remaining,
        windowPreference: AIUsageWindowPreference = .fiveHour
    ) -> String {
        var parts: [String] = []
        if let target = preferredWindow(for: windowPreference) {
            let pct = target.displayPercent(mode: mode)
            let modeLabel = mode == .used ? L("已用") : L("剩余")
            parts.append("\(target.label) \(modeLabel) \(pct)%")
            let reset = target.resetText()
            if !reset.isEmpty { parts.append(reset) }
        } else if let remainingPercent {
            let win = windowLabel.map { "\($0) " } ?? ""
            let pct = mode == .remaining ? max(0, min(100, remainingPercent)) : (100 - max(0, min(100, remainingPercent)))
            parts.append(mode == .used ? LF("%@已用 %d%%", win, pct) : LF("%@剩余 %d%%", win, pct))
        }
        if todayTokens > 0 {
            parts.append(LF("今日 %@", AIUsageFormat.tokens(todayTokens)))
        }
        if todaySessions > 0 {
            parts.append(LF("%d 个会话", todaySessions))
        }
        return parts.isEmpty ? L("今日暂无本地记录") : parts.joined(separator: " · ")
    }

    var detailLine: String {
        detailLine(mode: .remaining)
    }

    static func empty(for provider: AIUsageProvider, at date: Date = Date()) -> Self {
        Self(provider: provider, windows: [], remainingPercent: nil, windowLabel: nil, resetsAt: nil, todayTokens: 0, todaySessions: 0, updatedAt: date)
    }
}

enum AIUsageFormat {
    static func tokens(_ count: Int) -> String {
        let value = max(0, count)
        if value >= 1_000_000_000 {
            return String(format: "%.1fB", Double(value) / 1_000_000_000.0)
        }
        if value >= 1_000_000 {
            return String(format: "%.1fM", Double(value) / 1_000_000.0)
        }
        if value >= 1_000 {
            return String(format: "%.0fK", Double(value) / 1_000.0)
        }
        return "\(value)"
    }

    static func countdown(until date: Date, from now: Date = Date()) -> String {
        let seconds = max(0, Int(date.timeIntervalSince(now)))
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours > 0 {
            return "\(hours)h\(minutes)m"
        }
        return "\(max(1, minutes))m"
    }

    static func relativeUpdatedText(from date: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 45 { return L("刚刚更新") }
        let minutes = seconds / 60
        if minutes < 60 { return LF("更新于 %d 分钟前", minutes) }
        let hours = minutes / 60
        return LF("更新于 %d 小时前", hours)
    }
}

enum AIProviderIconAssets {
    private static var cache: [AIUsageProvider: NSImage] = [:]
    private static let lock = NSLock()

    static func image(for provider: AIUsageProvider) -> NSImage? {
        lock.lock()
        if let cached = cache[provider] { lock.unlock(); return cached }
        lock.unlock()

        let url = Bundle.main.url(forResource: provider.rawValue, withExtension: "png", subdirectory: "AIProviderIcons")
        let loaded = url.flatMap { NSImage(contentsOf: $0) }
        if let loaded {
            lock.lock()
            cache[provider] = loaded
            lock.unlock()
        }
        return loaded
    }

    static func menuIcon(for provider: AIUsageProvider) -> NSImage? {
        guard let base = image(for: provider), let copy = base.copy() as? NSImage else { return nil }
        copy.size = NSSize(width: 14, height: 14)
        return copy
    }
}

struct AIProviderBadge: View {
    let provider: AIUsageProvider
    var size: CGFloat = 14
    var monochromeTint: Color? = nil
    var onLightSurface: Bool = false

    private var isMonochromeLogo: Bool {
        provider == .codex || provider == .grok
    }

    var body: some View {
        let cornerRadius = size * 0.27
        let iconSize = onLightSurface && monochromeTint == nil ? size * 0.72 : size * 0.84
        ZStack {
            if onLightSurface && monochromeTint == nil {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.white)
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.09), lineWidth: 0.75)
            }
            if let nsImage = AIProviderIconAssets.image(for: provider) {
                let useTemplate = monochromeTint != nil || (!onLightSurface && isMonochromeLogo)
                let tintColor = monochromeTint ?? Color.white.opacity(0.92)
                Image(nsImage: nsImage)
                    .resizable()
                    .renderingMode(useTemplate ? .template : .original)
                    .interpolation(.high)
                    .scaledToFit()
                    .foregroundStyle(tintColor)
                    .frame(width: iconSize, height: iconSize)
            } else {
                Text(provider.shortCode.prefix(1))
                    .font(.system(size: size * 0.5, weight: .bold))
                    .foregroundStyle(monochromeTint ?? Color(hex: onLightSurface ? provider.lightSurfaceHex : provider.brandHex))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
