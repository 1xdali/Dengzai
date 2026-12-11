import Foundation

enum AppURLCommand: Equatable {
    case note(text: String?, title: String?, append: Bool)
    case notionForm
    case clock
    case companion
    case settings(PreferencesPage)
    case card(CardToasterAction)
    case healthDrink
    case healthPauseToday
    case healthResume
    case healthPreview(EdgeLightScene)
}

enum AppURLRouter {
    static let scheme = "dengzai"

    static func parse(_ url: URL) -> AppURLCommand? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == scheme else {
            return nil
        }

        let host = components.host?.lowercased() ?? ""
        let pathSegments = components.path
            .split(separator: "/")
            .map { $0.lowercased() }

        var query: [String: String] = [:]
        for item in components.queryItems ?? [] {
            let key = item.name.lowercased()
            if query[key] == nil, let value = item.value {
                query[key] = value
            }
        }

        let primary = host.isEmpty ? (pathSegments.first ?? "") : host
        let subpaths = host.isEmpty ? Array(pathSegments.dropFirst()) : pathSegments
        let sub = subpaths.first ?? ""

        switch primary {
        case "", "open":
            return nil

        case "note", "write", "creation":
            let text = nonEmpty(query["text"] ?? query["body"] ?? query["content"])
            let title = nonEmpty(query["title"])
            let append = parseBool(query["append"])
            return .note(text: text, title: title, append: append)

        case "notion-form", "notionform", "table", "form":
            return .notionForm

        case "clock":
            return .clock

        case "companion", "notch", "bar":
            return .companion

        case "settings", "preferences", "prefs":
            let rawPage = nonEmpty(query["page"]) ?? (sub.isEmpty ? nil : sub)
            return .settings(parseSettingsPage(rawPage) ?? .general)

        case "tweet", "x":
            if let tweetURL = nonEmpty(query["url"] ?? query["link"]) {
                return .card(.tweet(url: tweetURL))
            }
            return .card(.compose(text: nil, style: nil))

        case "card", "cards", "toaster":
            let action = (nonEmpty(query["action"]) ?? sub).lowercased()
            switch action {
            case "new", "compose", "write":
                let text = nonEmpty(query["text"] ?? query["body"] ?? query["content"])
                let style = parseCardStyle(query["style"] ?? query["theme"])
                return .card(.compose(text: text, style: style))
            case "tweet", "x":
                if let tweetURL = nonEmpty(query["url"] ?? query["link"]) {
                    return .card(.tweet(url: tweetURL))
                }
                return .card(.compose(text: nil, style: nil))
            case "draw", "pop", "random":
                return .card(.draw)
            case "archive", "pack", "list":
                return .card(.archive)
            case "", "open":
                if let text = nonEmpty(query["text"] ?? query["body"] ?? query["content"]) {
                    let style = parseCardStyle(query["style"] ?? query["theme"])
                    return .card(.compose(text: text, style: style))
                }
                if let tweetURL = nonEmpty(query["url"] ?? query["link"]) {
                    return .card(.tweet(url: tweetURL))
                }
                return .card(.open)
            default:
                return nil
            }

        case "health":
            let action = (nonEmpty(query["action"]) ?? sub).lowercased()
            switch action {
            case "", "settings", "open":
                return .settings(.health)
            case "drink", "water", "hydrate":
                return .healthDrink
            case "pause", "mute", "snooze":
                return .healthPauseToday
            case "resume", "unmute", "start":
                return .healthResume
            case "preview", "light", "glow":
                let scene = parseHealthScene(query["scene"] ?? query["kind"] ?? subpaths.dropFirst().first) ?? .hydration
                return .healthPreview(scene)
            default:
                return nil
            }

        default:
            return nil
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : value
    }

    private static func parseBool(_ value: String?) -> Bool {
        guard let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return false }
        return raw == "1" || raw == "true" || raw == "yes"
    }

    private static func parseSettingsPage(_ raw: String?) -> PreferencesPage? {
        guard let key = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return nil }
        switch key {
        case "general": return .general
        case "shortcuts", "shortcut", "automation", "url": return .shortcuts
        case "network", "privacy", "data", "network-privacy", "networkprivacy": return .networkPrivacy
        case "creation", "note", "notes": return .creation
        case "card", "cards", "toaster": return .card
        case "companion", "notch", "bar": return .companion
        case "clock": return .clock
        case "ai", "ai-usage", "aiusage", "usage": return .aiUsage
        case "health", "hydration", "light": return .health
        case "about": return .about
        default: return nil
        }
    }

    private static func parseCardStyle(_ raw: String?) -> CardStyle? {
        guard let key = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return nil }
        switch key {
        case "specimen": return .specimen
        case "receipt": return .receipt
        case "telemetry", "terminal": return .telemetry
        case "film": return .film
        case "boardingpass", "boarding-pass", "pass", "ticket": return .boardingPass
        case "eink", "e-ink", "kindle": return .eink
        default: return nil
        }
    }

    private static func parseHealthScene(_ raw: String?) -> EdgeLightScene? {
        guard let key = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return nil }
        switch key {
        case "hydration", "water", "drink": return .hydration
        case "lookfar", "look-far", "eye", "eyes": return .lookFar
        case "standup", "stand-up", "stand": return .standUp
        case "deepbreath", "deep-breath", "breath", "breathe": return .deepBreath
        default: return nil
        }
    }
}
